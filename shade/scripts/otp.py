#!/usr/bin/env python3
"""TOTP vault daemon for TwoFa.qml (design brief 4).

Talks JSON lines: commands on stdin, events on stdout. Secrets stay in this process; the
UI only ever receives codes, labels and a masked secret. Nothing secret is written to
stdout/stderr logs, notifications or window titles.

Vault: ~/.local/share/2fa/vault.enc — AES-256-GCM with a random 256-bit key kept in
~/.local/share/2fa/vault.key (mode 0600). No password: the vault opens by itself, the
secrets stay encrypted at rest, and they're dropped from memory after 5 idle minutes
(re-read on the next request).

Commands: status · lock · touch · copy {id, next} · pin {id}
          · add {uri | manual{issuer,label,secret,algorithm,digits,period}}
          · confirm · discard · remove {id} · reveal {id}
Events:   status {state: unlocked|error, idle_left}
          codes {now, accounts:[…]} (each second while unlocked) · pending {items}
          · copied {id, which} · error {message} · reveal {id, secret} · drift {seconds}

  otp.py serve     run the daemon
  otp.py selftest  RFC 6238 test vectors
"""
import base64
import hashlib
import hmac
import json
import os
import re
import select
import struct
import subprocess
import sys
import threading
import time
import urllib.parse

DATA = os.environ.get("HYPR_2FA_DIR") or os.path.expanduser("~/.local/share/2fa")   # override for testing
VAULT = os.path.join(DATA, "vault.enc")
KEYFILE = os.path.join(DATA, "vault.key")
CLIPSE = os.path.expanduser("~/.config/clipse/clipboard_history.json")
IDLE_LOCK = 300
CLIP_CLEAR = 30
ALGOS = {"SHA1": hashlib.sha1, "SHA256": hashlib.sha256, "SHA512": hashlib.sha512}


# ---------------- OTP ----------------
def b32(secret):
    s = re.sub(r"[\s-]", "", secret).upper()
    return base64.b32decode(s + "=" * (-len(s) % 8))


def hotp(key, counter, digits=6, algo="SHA1"):
    mac = hmac.new(key, struct.pack(">Q", counter), ALGOS[algo]).digest()
    o = mac[-1] & 0x0F
    v = struct.unpack(">I", mac[o:o + 4])[0] & 0x7FFFFFFF
    return str(v % 10 ** digits).zfill(digits)


def totp(key, t, period=30, digits=6, algo="SHA1"):
    return hotp(key, int(t // period), digits, algo)


def selftest():
    key = b"12345678901234567890"
    cases = [(59, "94287082"), (1111111109, "07081804"), (1111111111, "14050471"),
             (1234567890, "89005924"), (2000000000, "69279037"), (20000000000, "65353130")]
    ok = all(totp(key, t, 30, 8, "SHA1") == want for t, want in cases)
    six = totp(key, 59, 30, 6, "SHA1")
    print(json.dumps({"rfc6238_sha1_8": ok, "t59_6digits": six, "pass": ok and six == "287082"}))
    return 0 if ok and six == "287082" else 1


# ---------------- vault crypto ----------------
def private_write(path, data):
    os.makedirs(DATA, mode=0o700, exist_ok=True)
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        fh.write(data)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)


def vault_key():
    """The 256-bit vault key; made on first use."""
    if not os.path.exists(KEYFILE):
        private_write(KEYFILE, os.urandom(32).hex())
    return bytes.fromhex(open(KEYFILE).read().strip())


def seal(obj, key):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    nonce = os.urandom(12)
    ct = AESGCM(key).encrypt(nonce, json.dumps(obj).encode(), b"hypr-2fa v2")
    e = lambda b: base64.b64encode(b).decode()
    return json.dumps({"v": 2, "nonce": e(nonce), "ct": e(ct)})


def unseal(text, key):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM
    d = json.loads(text)
    if d.get("v") != 2:
        raise ValueError("this vault was made with a password (old format); move vault.enc away to start a new one")
    dec = base64.b64decode
    return json.loads(AESGCM(key).decrypt(dec(d["nonce"]), dec(d["ct"]), b"hypr-2fa v2"))


def write_vault(obj, key):
    private_write(VAULT, seal(obj, key))


# ---------------- otpauth parsing ----------------
def parse_uri(uri):
    uri = uri.strip()
    if uri.startswith("otpauth-migration://"):
        return parse_migration(uri)
    u = urllib.parse.urlparse(uri)
    if u.scheme != "otpauth" or u.netloc.lower() != "totp":
        raise ValueError("only otpauth://totp/… links are supported")
    q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
    path = urllib.parse.unquote(u.path.lstrip("/"))
    issuer, _, label = path.partition(":") if ":" in path else ("", "", path)
    issuer = q.get("issuer", issuer).strip()
    acct = dict(issuer=issuer or label, label=label.strip(), secret=q["secret"],
                algorithm=q.get("algorithm", "SHA1").upper(), digits=int(q.get("digits", 6)),
                period=int(q.get("period", 30)))
    return [validate(acct)]


def _varint(b, i):
    shift = v = 0
    while True:
        c = b[i]; i += 1
        v |= (c & 0x7F) << shift
        if not c & 0x80:
            return v, i
        shift += 7


def _fields(b):
    i, out = 0, []
    while i < len(b):
        key, i = _varint(b, i)
        f, wt = key >> 3, key & 7
        if wt == 0:
            v, i = _varint(b, i)
        elif wt == 2:
            n, i = _varint(b, i); v = b[i:i + n]; i += n
        elif wt == 1:
            v = b[i:i + 8]; i += 8
        elif wt == 5:
            v = b[i:i + 4]; i += 4
        else:
            raise ValueError("bad protobuf")
        out.append((f, v))
    return out


def parse_migration(uri):
    q = urllib.parse.parse_qs(urllib.parse.urlparse(uri).query)
    data = base64.b64decode(urllib.parse.unquote(q["data"][0]) + "==")
    accts = []
    for f, v in _fields(data):
        if f != 1:
            continue
        p = dict(_fields(v))
        if p.get(6, 2) != 2:          # HOTP: not supported
            continue
        name = p.get(2, b"").decode()
        issuer = p.get(3, b"").decode()
        if ":" in name and not issuer:
            issuer, name = name.split(":", 1)
        elif name.startswith(issuer + ":"):
            name = name[len(issuer) + 1:]
        accts.append(validate(dict(issuer=issuer or name, label=name, secret=base64.b32encode(p[1]).decode().rstrip("="),
                                   algorithm={1: "SHA1", 2: "SHA256", 3: "SHA512"}.get(p.get(4, 1), "SHA1"),
                                   digits={1: 6, 2: 8}.get(p.get(5, 1), 6), period=30)))
    if not accts:
        raise ValueError("no TOTP accounts in that export")
    return accts


def validate(a):
    a["secret"] = re.sub(r"[\s-]", "", a["secret"]).upper()
    b32(a["secret"])                                  # raises on bad base32
    if a["algorithm"] not in ALGOS:
        raise ValueError("algorithm must be SHA1, SHA256 or SHA512")
    if a["digits"] not in (6, 8):
        raise ValueError("digits must be 6 or 8")
    if a["period"] not in (30, 60):
        raise ValueError("period must be 30 or 60")
    if not a.get("issuer"):
        raise ValueError("issuer is required")
    return a


# ---------------- daemon ----------------
class Daemon:
    def __init__(self):
        self.lock_ = threading.Lock()
        self.accounts = None        # list of dicts while loaded; None when dropped from memory
        self.pending = []
        self.last = time.time()
        self.clip = None            # (code, deadline)

    def emit(self, **kw):
        sys.stdout.write(json.dumps(kw) + "\n")
        sys.stdout.flush()

    def load(self):
        """Open the vault (creating an empty one the first time)."""
        if self.accounts is not None:
            return
        key = vault_key()
        if not os.path.exists(VAULT):
            write_vault({"accounts": []}, key)
        self.accounts = unseal(open(VAULT).read(), key).get("accounts", [])

    def status(self):
        try:
            self.load()
        except Exception as e:
            self.emit(ev="status", state="error", idle_left=0)
            self.emit(ev="error", message=str(e))
            return
        self.emit(ev="status", state="unlocked", idle_left=int(IDLE_LOCK - (time.time() - self.last)))
        self.tick(force=True)

    def wipe(self):
        # best effort: drop every reference so the secrets can be collected
        if self.accounts:
            for a in self.accounts:
                a["secret"] = "0" * len(a["secret"])
        self.accounts = None
        self.pending = []

    def save(self):
        write_vault({"accounts": self.accounts}, vault_key())

    def view(self, now):
        out = []
        for a in self.accounts or []:
            key = b32(a["secret"])
            per = a["period"]
            out.append(dict(id=a["id"], issuer=a["issuer"], label=a["label"], icon=a.get("icon", ""),
                            pinned=a.get("pinned", False),
                            code=totp(key, now, per, a["digits"], a["algorithm"]),
                            next=totp(key, now + per, per, a["digits"], a["algorithm"]),
                            remaining=per - int(now) % per, period=per, digits=a["digits"], algorithm=a["algorithm"],
                            added=a.get("added", ""), masked=a["secret"][:4] + " •••• •••• " + a["secret"][-4:]))
        out.sort(key=lambda x: (not x["pinned"], x["issuer"].lower()))
        return out

    def find(self, i):
        for a in self.accounts or []:
            if a["id"] == i:
                return a
        raise ValueError("no such account")

    def handle(self, m):
        c = m.get("cmd")
        if c not in ("status", "touch"):
            self.last = time.time()
            if c != "lock":
                self.load()
        if c == "status":
            self.last = time.time()
            self.status()
        elif c == "touch":
            self.last = time.time()
        elif c == "lock":
            self.wipe(); self.status()
        elif c == "copy":
            a = self.find(m["id"])
            now = time.time()
            code = totp(b32(a["secret"]), now + (a["period"] if m.get("next") else 0), a["period"], a["digits"], a["algorithm"])
            subprocess.run(["wl-copy", "--", code], check=False)
            self.clip = (code, now + CLIP_CLEAR)
            threading.Timer(1.5, scrub_clipse, args=(code,)).start()
            self.emit(ev="copied", id=a["id"], which="next" if m.get("next") else "current")
            del code
        elif c == "pin":
            a = self.find(m["id"]); a["pinned"] = not a.get("pinned", False); self.save(); self.tick(force=True)
        elif c == "edit":   # name, username and Phosphor icon name ("" = matched from the name)
            a = self.find(m["id"])
            issuer, label = str(m.get("issuer", "")).strip(), str(m.get("label", "")).strip()
            icon = str(m.get("icon", "")).strip().lower()
            if not issuer:
                raise ValueError("name is required")
            if len(issuer) > 100 or len(label) > 200:
                raise ValueError("name or username is too long")
            if icon and not re.fullmatch(r"[a-z0-9-]{1,64}", icon):
                raise ValueError("icon must be a Phosphor icon name, like github-logo")
            a["issuer"], a["label"] = issuer, label
            if icon:
                a["icon"] = icon
            else:
                a.pop("icon", None)
            self.save()
            self.emit(ev="edited", id=a["id"])
            self.tick(force=True)
        elif c == "add":
            if m.get("uri"):
                items = parse_uri(m["uri"])
            else:
                mm = m["manual"]
                items = [validate(dict(issuer=mm.get("issuer", "").strip(), label=mm.get("label", "").strip(),
                                       secret=mm.get("secret", ""), algorithm=mm.get("algorithm", "SHA1").upper(),
                                       digits=int(mm.get("digits", 6)), period=int(mm.get("period", 30))))]
            self.pending = items
            now = time.time()
            self.emit(ev="pending", items=[dict(issuer=a["issuer"], label=a["label"],
                                                code=totp(b32(a["secret"]), now, a["period"], a["digits"], a["algorithm"]))
                                           for a in items])
        elif c == "confirm":
            if not self.pending:
                raise ValueError("nothing to add")
            today = time.strftime("%-d %b %Y")
            for a in self.pending:
                a["id"] = os.urandom(6).hex(); a["added"] = today; a["pinned"] = False
                self.accounts.append(a)
            n = len(self.pending)
            self.pending = []
            self.save()
            self.emit(ev="added", count=n)
            self.tick(force=True)
        elif c == "discard":
            self.pending = []
        elif c == "remove":
            self.accounts = [a for a in self.accounts if a["id"] != m["id"]]
            self.save(); self.tick(force=True)
        elif c == "reveal":
            self.emit(ev="reveal", id=m["id"], secret=self.find(m["id"])["secret"])
        else:
            raise ValueError("unknown command")

    def tick(self, force=False):
        now = time.time()
        if self.accounts is not None and now - self.last > IDLE_LOCK:
            self.wipe(); self.status()
        if self.clip and now >= self.clip[1]:
            code = self.clip[0]
            self.clip = None
            try:
                cur = subprocess.run(["wl-paste", "-n"], capture_output=True, text=True, timeout=2).stdout
                if cur.strip() == code:
                    subprocess.run(["wl-copy", "--clear"], check=False)
            except Exception:
                pass
            scrub_clipse(code)
        if self.accounts is not None:
            self.emit(ev="codes", now=now, idle_left=int(IDLE_LOCK - (now - self.last)), accounts=self.view(now))

    def drift(self):
        try:
            r = subprocess.run(["timedatectl", "timesync-status"], capture_output=True, text=True, timeout=3)
            m = re.search(r"Offset:\s*([+-]?[\d.]+)(us|ms|s|min)", r.stdout)
            if m:
                v = float(m.group(1)) * {"us": 1e-6, "ms": 1e-3, "s": 1, "min": 60}[m.group(2)]
                self.emit(ev="drift", seconds=v)
        except Exception:
            pass

    def watch_logind(self):
        # lock on screen lock and on suspend
        try:
            p = subprocess.Popen(["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"],
                                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            for line in p.stdout:
                if "PrepareForSleep (true" in line or ".Session.Lock ()" in line:
                    with self.lock_:
                        if self.accounts is not None:
                            self.wipe(); self.status()
        except Exception:
            pass

    def serve(self):
        threading.Thread(target=self.watch_logind, daemon=True).start()
        self.status()
        buf = ""
        next_tick = time.time()
        while True:
            timeout = max(0.0, next_tick - time.time())
            r, _, _ = select.select([sys.stdin], [], [], timeout)
            if r:
                chunk = os.read(sys.stdin.fileno(), 65536).decode(errors="replace")
                if not chunk:
                    self.wipe()
                    return
                buf += chunk
                while "\n" in buf:
                    line, buf = buf.split("\n", 1)
                    if not line.strip():
                        continue
                    with self.lock_:
                        try:
                            self.handle(json.loads(line))
                        except Exception as e:
                            self.emit(ev="error", message=str(e) or e.__class__.__name__)
            if time.time() >= next_tick:
                with self.lock_:
                    self.tick()
                next_tick = int(time.time()) + 1.0


def scrub_clipse(code):
    """Drop the code from clipse's history (it records everything wl-copy offers)."""
    try:
        with open(CLIPSE) as fh:
            d = json.load(fh)
        hist = d.get("clipboardHistory", [])
        keep = [e for e in hist if str(e.get("value", "")).strip() != code]
        if len(keep) != len(hist):
            d["clipboardHistory"] = keep
            tmp = CLIPSE + ".tmp"
            with open(tmp, "w") as fh:
                json.dump(d, fh, indent=4)
            os.replace(tmp, CLIPSE)
    except Exception:
        pass


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "selftest":
        sys.exit(selftest())
    Daemon().serve()
