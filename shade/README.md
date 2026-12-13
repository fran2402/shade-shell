# shade — designs J + G (full-height drawer)

Big date + today timeline, quick settings, month grid + calendar toggles, agenda,
notifications. Quickshell layer panel on the right edge, between the waybars.
Keys: ←/→ day, ↑/↓ week, PgUp/PgDn month, t today, esc close. Started from hyprland.lua (`qs -c shade`).

- Toggle: `SUPER+A`, or left-click the waybar clock (right-click = gcalcli as before)
- IPC: `qs -c shade ipc call shade toggle | show | hide | toggleDnd`
- Close: Esc or click anywhere outside

Tiles: left-click toggles, right-click opens the full tool
(Wi-Fi → nmtui, Bluetooth → blueman-manager, Microphone → pavucontrol).

| Piece          | Uses                                    |
|----------------|-----------------------------------------|
| Wi-Fi          | nmcli                                   |
| Bluetooth      | bluetoothctl                            |
| Night light    | hyprsunset (`-t 4000`, `nightTemp` in shell.qml) |
| Power mode     | powerprofilesctl (cycles balanced → performance → power-saver) |
| Volume / mic   | PipeWire (Quickshell service)           |
| Brightness     | brightnessctl (row hidden without a backlight) |
| Calendar       | scripts/events.py → chroncal.db, read-only (today.py holds the shared parsing) |
| Notifications  | Quickshell is the notification daemon; pop-ups in Toasts.qml (glass cards: app icon + name, image, value bar, action buttons, time-left line). dunst must not hold the bus name: `systemctl --user mask --now dunst` |

A missing tool greys its tile out ("unavailable"); nothing else breaks.

Test the calendar for another day: `SHADE_DATE=2026-10-08 python3 scripts/today.py`

Look: one design system for everything — tokens in `Glass.qml` (+ wallpaper accents in `Pal.qml`),
building blocks `GText` / `Ph` / `Ui*.qml`. See **DESIGN.md**, the live gallery
(`qs -c shade ipc call gallery toggle`) and `templates/` for new widgets. Backups of the edited configs:
`hypr/hyprland.lua.bak-shade`, `waybar/themes/default/modules.json.bak-shade`.

## Bar popovers (design language v2) — open on click

Built from the "Foundations / Controls / Feedback & data" sheets: no header and no key footer
(keys still work, Esc closes); a title row with the tool's identity colour (BATTERY yellow,
TODAY blue, SOUND magenta, WI-FI cyan, WORKSPACES orange, USAGE green), one well for the hero,
sections split by `#2c313a` hairlines, flat rows (selected a step lighter), radii ≤ 5; the window
itself is the utilities' frosted glass with their 2 px outline (like the color picker), inset
14 × 16, 120 ms fade + 4 px rise. Workspaces sits in the wallpaper frame's corner (gap + adjust).
Usage opens from waybar (`on-click: qs -c shade ipc call pop toggle usage` on cpu · temperature ·
memory · disk · power): its zone in popovers.json has `"click": false` and only places it, since
the readouts change width and a fixed zone ran over the tool buttons.
Accents come from the wallpaper, Material You style: `Pal.qml` watches `wall/config.json` and on
every save runs `scripts/wallcolors.py` (quantize → score by hue population + chroma → source;
dark "tonal spot" roles in OKLCH: primary at tone ~80, secondary = toned down, tertiary = hue + 60°,
plus dark inks for text on fills). Identity: TODAY · BATTERY primary, WI-FI · USAGE secondary,
SOUND · WORKSPACES tertiary; focus / selection / button outlines / toggles = primary; chart series
primary · tertiary · secondary. Status colours keep One Dark (red alert, green live / ok, yellow warn).
The same language (and `Pal.primary`) now also dresses 2FA, the emoji / icon picker, the desktop
calendar · mail · timer · repositories cards and the idle screen's cards (`IdleHead` = a v2 title
row). The idle screen's neo backdrop is the popups' glass (`#21252b` at 2 % over the same blur) and
its cards are plain `Card`s, so it frosts like a popup. Clipboard and search have no key footer.
Tokens: `Glass.qml` (body · well · rowBg · hoverBg · selBg · ctrl · hair · tick); pieces:
`UiTitle UiSection UiHair UiWell UiRow UiSlider UiToggle UiButton UiIconButton UiTile UiSeg UiBadge
UiKv UiEmpty UiLegend`. Charts: grid `#2c313a`, baseline `#3e4451`, 9 px `#5c6370` axis text at the
ends and middle, 1.5 px lines, 18 % fills. Open one from a shell: `qs -c shade ipc call pop open battery`.

| Click                            | Panel       | Data                                   |
|----------------------------------|-------------|----------------------------------------|
| battery % (top bar)              | Battery     | scripts/battery.py (sysfs; history in ~/.cache/shade) |
| network (top bar)                | Wi-Fi       | scripts/wifi.py (nmcli)                |
| volume (top bar)                 | Sound       | PipeWire (outputs, mic, per-app volume) |
| clock (top bar)                  | the shade   | opens the calendar drawer             |
| workspace buttons (left bar)     | Workspaces  | scripts/workspaces.py (hyprctl) + window captures |
| disk / cpu / memory (bottom bar) | Usage       | scripts/usage.py (/proc, sysfs)        |

Every left click runs `qs -c shade ipc call pop click` (a non-consuming `mouse:272` bind in
hyprland.lua, so the click still reaches waybar). Popovers.qml then reads the cursor
(`hyprctl cursorpos`) and matches it against the zones in **popovers.json**. A zone sits in one
of the wallpaper frame's blur bands (`edge`: top / bottom / left) and spans `from`..`to`
px along it; negative numbers count from the far end (right edge / bottom edge).

Tuning a zone:

    qs -c shade ipc call pop toggleZones      # draws the zones (click-through) and tracks the cursor every `pollMs`
    sleep 3; qs -c shade ipc call pop where   # hover a module within 3 s → band + position

Edit popovers.json and save — it reloads live. A panel stays open until you click its
module again, click outside, or press Esc.

Conservation mode (battery) writes to sysfs through `pkexec`, so it asks for your password.

## Desktop widgets (Desk.qml)

macOS-style widgets on the wallpaper (layer `bottom`, under windows), same glass, outline and
rounding as the shade; blurred by the `shade-blur` layer rule (namespace `shade-desk`).
Each widget is a `DeskItem.qml` on a grid as fine as the space between windows (2 × Hyprland gaps_in) of one full-screen `DeskSurface.qml` per screen;
the layout is `~/.local/share/shade/desk.json` (`{items: [{id, kind, on, screen, x, y, …}]}`).

Editing: SUPER+R opens the widget tray (`DeskTray.qml`, out of the bottom frame edge) and puts the
desk in edit mode — it rises over the windows on a dimmed, frosted, dotted grid. Drag a widget to
move it (it snaps; an outline shows where it lands), drag it onto the tray or tap its − badge to
take it off the desk, drag (or tap) a tray entry to put it back. Weather, calendar, mail and
tasks exist once; new sticky notes and folders come out of the tray endlessly (a new folder asks
which one in `shade-files --choose folder`). Parked notes and folders keep their contents; the bin
in the tray deletes them (tap twice). Esc, or a tap on the empty backdrop, ends editing. In edit mode every widget also has a resize handle (bottom-right corner;
double tap = its own size again). Cards show what fits: weather keeps now, then the next days,
the 12-hour graph, rain and conditions (those need ≥ 330 px of width); the calendar puts up next
beside the month when wide, under it when narrow and tall, and drops the month when short; mail
shows as many messages as fit; tasks scroll; folders scale. The weather's ↻ beside the place looks
the location up again (`weather.py --relocate`).
More widgets wait in the tray (off the desk until you drag them out), each fitting what its size
allows: **Clock** (time, date, week; an analog face above or beside it, day / week / year bars),
**System** (processor, memory, heat, disk; the last 10 min as lines), **Battery** (charge ring,
time left, draw; other UPower devices), **Now playing** (cover, track, controls, position),
**Timer**, **GitHub** (repos; the contribution heatmap), **Word of the day**, **Clipboard** (recent
clipse entries, tap to copy), **Apps** (your most launched, tap to start), **Updates** (pending
packages, Upgrade), **Network** (Wi-Fi, address, down / up; the last 2 min), **Sun & moon**
(daylight, moon phase, arcs across the sky). Under *New*, as many as you like: **Countdown** (tap
its name or date to change it) and **Photo frame** (a picture from a folder every 10 min, tap for
the next; hover for the folder button).
The positions below are the first layout (from the old fixed corners); each is placed at the
first free grid spot from its corner until you move it.

- Top left — Weather (`WeatherCard.qml`; `scripts/weather.py`, Open-Meteo + its air-quality
  API, every 15 min): now; the next 12 hours as a graph with a y axis (`MetricGraph.qml`) —
  scroll over it or use ‹ › for temperature, chance of rain, precipitation, UV, wind,
  pressure, humidity; the next 5 days; the moon's path in its current phase over the
  sun's (`SkyArc.qml`; moonrise/set and phase computed locally, a SunCalc port in
  weather.py); UV, pressure, air quality (EU AQI), wind, today's precipitation. Place found
  once from your connection and cached in `~/.cache/shade/place.json`; edit it to pin another.
- Beside the weather — GitHub (`GitHubCard.qml`, `scripts/github.py`, every 10 min): your 4 most
  recently committed repos in ~/Projects and ~/Documents/thesis with branch and state (mod,
  untracked, ahead / behind as of the last fetch — it never fetches), and the last 26 weeks
  of contributions for fran2402 via `gh api` (gh's login), total and streak. Click opens the
  profile. Under it, Timer (`TimerCard.qml`): click the time (pencil on hover) to type one (25, 4:30, 1:15:00;
  Enter), scroll the ring ±1 min, click the ring to start / pause, ↺ reset; notification +
  chime at the end.
- Under the weather — Calendar (date, this month (`MonthGrid.qml`), and up next, which scrolls;
  `scripts/events.py`, next 8 days, every 5 min; click opens
  the shade) and Mail (`scripts/mail.py`: unread in each INBOX of Herald's IMAP accounts,
  `~/.herald/conf.yaml`, read-only, every 3 min; newest 15 per account, 3 rows visible, scrolls). Tabs per account; sender initials,
  paperclip / star icons; hover a row for mark read, star / unstar (`mail.py seen|flag ACCOUNT
  UID`) and open (that message in Gmail for the Gmail account, otherwise Herald); ↻ checks
  now, ⧉ opens Herald.
- Top right — Folders (`Folder.qml`, in the theme's white): Downloads, Documents, Nextcloud,
  Projects, thesis; click opens it in shade-files. Add more from the tray.
- Bottom right — Tasks (`TasksCard.qml`): click the field, type, Enter. Click the box to tick,
  × to delete, "clear done". Saved in `~/.local/share/shade/tasks.json`.
- Anywhere — Sticky notes (`NoteCard.qml`): drag by the top strip (snaps to the grid), resize from
  the bottom-right corner, click to type. Hover the strip for colours (yellow, orange, green,
  blue, pink), + for another note, × twice to delete.
  Out of editing (Esc / click away) a note shows rendered Markdown with LaTeX maths (`$…$`, `$$…$$`,
  `\(…\)`, `\[…\]`): pandoc + `scripts/notemath.lua` (latex + dvipng, cached in `~/.cache/shade/math`);
  click it to edit the source.
  Saved in the desk layout (the old `stickies.json` was migrated once). Tint strength: the two
  `Qt.rgba(note.tint…)` lines in `NoteCard.qml`.
- New `.qml` files need a full restart (`qs -c shade kill; qs -c shade -d`); edits hot-reload.

## On-screen keyboard (Osk.qml)

For the touchscreen: SUPER+ALT+K, the bar's keyboard module, or `qs -c shade ipc call osk toggle`.
Floats over every app (layer `overlay`, never takes the keyboard focus, so keys land in the window
you were typing in). Keys go through `scripts/osk.py`, a uinput keyboard ("shade-osk") that
Hyprland treats as real: Ctrl / Alt / Super shortcuts and Hyprland's binds work; characters the US
layout can't type (accents) go through wtype.
- Full board (`OskBoard.qml`): grip moves it, the corner resizes it (sideways = width, up = taller
  keys). The split button turns it into two thumb halves in the bottom corners (grip moves them up /
  down, corner resizes). Size, mode and place: `~/.local/share/shade/osk.json`.
- Shift, Ctrl, Alt, Super: tap = for the next key, tap twice = locked, again = off (shown on the
  strip). Caps lock locks Shift. Esc, Tab, Delete, arrows on the board.
- Hold a key for more (slide to one, let go): accents on letters, F1–F12 on the digit row, symbols,
  Home / End / PgUp / PgDn on the arrows, ` ~ on Esc. Backspace, Delete, Space and arrows repeat.
- Multi-touch: every finger is tracked, so rolled two-thumb typing keeps every key.

## Gestures (scripts/gestures.py, hypr/gestures.lua)

Turn them on with `scripts/install-gestures.sh` (asks for sudo once; `--remove` undoes it).

- Swipe in with one finger from an edge of the touchpad, or of a tablet's touchscreen:
  bottom → spotlight search · bottom-left corner → music · right edge, top half → Claude Code ·
  right edge, lower half → phone (each from the edge its panel grows out of).
  `scripts/gestures.py` (started by shell.qml) reads the touch devices' raw events without
  grabbing them; the installer's udev rule (`scripts/70-shade-touch.rules`, uaccess, touchpads and
  touchscreens only) gives the seat user read access. Until then it exits and shell.qml retries
  every 30 s. A touchscreen's edges are its raw axes, so on a rotated screen they don't turn with it.
- Windows (Hyprland Lua config; the installer links `hypr/gestures.lua` into `~/.config/hypr` and
  loads it from hyprland.lua): press and hold, then move → the window moves · double tap a
  window's top-right corner → close · top-left corner → fullscreen (again → back). Clicks still
  reach the app. These are pointer binds: a touchpad or mouse, not a touchscreen's touches.

## Live metrics (scripts/sampler.py)

Started by `shell.qml` (one copy, via a lock; retried if it exits). Every 2 s it writes
`$XDG_RUNTIME_DIR/shade/metrics.json` (tmpfs): CPU/RAM for 5 min, per-thread clocks in 10 s
columns for 10 min, nvme0n1 read/write and the busiest process plus CPU/GPU/SSD temperatures
in 30 s buckets for 60 min, and TCP-connect latency every 30 s for 30 min to habrok
(gpu1.hb.hpc.rug.nl:22), virgo (kapteyn.astro.rug.nl:22, the VIRGO gateway) and nextcloud
(nextcloud.stimac.eu:443) — edit `HOSTS` in the script. Popovers read it only while open.
`scripts/loadlog.py` (every 5 min) keeps 24 h of CPU, RAM, APU W, battery W in
`~/.local/share/shade/load.json` for the power graph.

## Usage popover (PopUsage.qml) — two columns

Left: per-thread CPU, **Load · 5 min** (`LoadGraph.qml`: RAM area + CPU % line), **Core clocks**
(`CoreHeat.qml`: 16 threads × 10 min), top processes. Right: **Memory** (apps / cache / buffers /
free bar, the 4 biggest holders), **Disk I/O · nvme0** (`DiskIOGraph.qml`: read up, write down,
60 min, peak, busiest process), **Temperatures** (`LinesGraph.qml`: cpu / gpu / ssd, 60 min,
85° line; no fan sensor on this laptop).

## Wi-Fi popover — Latency · 30 min (`LatencyDots.qml`): a 1.5 px line per host, a failed try breaks it (red tick); loss %.

## Battery popover — Power · 24 h (`PowerGraph.qml`): APU, rest of the laptop (on battery),
charge rate (charging), stacked; replaces the 12 h charge bars.

## Clipboard (Clipboard.qml) — SUPER+V

`qs -c shade ipc call clipboard toggle|show|hide`. clipse keeps recording (`clipse -listen` in
hyprland.lua); this reads and edits its history (`~/.config/clipse/clipboard_history.json`,
images in `tmp_files/`) with real previews. Type to filter, ↑↓ / PgUp PgDn, Enter (or click
twice) copies and closes, Del removes, Ctrl+P pins (pinned stay on top), Esc / click outside
closes. The old picker is still `kitty --class clipse -e clipse`.

## Search (Search.qml, SearchPreview.qml) — SUPER+Space

`qs -c shade ipc call search toggle|show|hide` (rofi is still there as `menu` in hyprland.lua).
Sections: Calculator — instant for arithmetic, then SymPy (`search.py calc`) for symbolic maths,
typeset by LaTeX (latex + dvipng) in the preview: `integral of x^2 sin x`, `integral of e^(-x^2)
from -oo to oo`, `d/dx e^(2x) cos x`, `solve x^2-5x+6=0`, `x^2+y^2=1, x=y`, `limit sin(x)/x as
x->0`, `taylor cos x`, `factor|expand|simplify …`, `det([[1,2],[3,4]])`, `inv(...)`, `sqrt(8)`,
`50!`, `approx …` for decimals; Enter copies the result, Ctrl+C the LaTeX as `$$…$$` (input is
checked against an allow-list of names before SymPy evaluates it) — Conversion (`5 km in mi`,
`100 f to c`, data, time, mass, speed, energy, astro units; currency `100 eur in usd` via
frankfurter.app), Top Hit, Applications (ranked by match + how often opened, kept in
`~/.local/share/shade/search.json`), Windows (focus), System (lock, sleep, restart / shut down /
log out ask twice, Wi-Fi, Bluetooth, Do Not Disturb, screenshot, colour picker, clipboard,
quick settings), Definition (single word or `define x`: the full Wiktionary entry — a tab per
language the word exists in, pronunciation, etymology, senses), Wikipedia (summary and picture
of the best-matching article, for anything 3+ characters that isn't maths or a command), Folders and
Documents (`fd` over ~ on the local disk; sshfs / rclone mounts skipped), Events (the shade's
calendar), Mail (Herald's cache), Suggestions (as you type, from flashbang.tech's suggest endpoint, i.e. Google's), Web
(through flashbang.tech — bang redirects: `!w …`, `!yt …`, Google otherwise — and Wikipedia).
`>cmd` runs cmd in kitty.
Answers, like Spotlight's (only for queries shaped for them): Stocks (`NVDA`, `nvidia stock`;
Yahoo Finance, price, change, today's line), Crypto (`bitcoin`, `eth price`; CoinGecko, EUR + USD,
24 h line), Sports (a team name, `lakers score`; ESPN: last result and next game with crests),
Weather (`weather paris`) and World Clock (`time in tokyo`) via Open-Meteo.
Preview keys: ← → switch a word's Wiktionary language tab / scroll a Wikipedia summary;
PgUp / PgDn scroll long previews (otherwise ← → move the text cursor as usual).
Preview on the right: images, the start of text files, app icon and comment, the full
definition. Enter open · Ctrl+Enter show in folder (elio) · Ctrl+C copy · Tab next section ·
Esc clear, then close. Backend: `scripts/search.py` (also builds the full-colour icon index,
`~/.cache/shade/icons.json`: the apps' own hicolor / Flatpak / pixmaps / breeze icons, never
Adwaita's flat symbolic ones; windows get their app's icon).

The clipboard window now opens in the bottom-right corner.

## Workspace switcher (WsSwitcher.qml) — hold SUPER, Tab

SUPER+Tab opens it on the current workspace, more Tabs move on (SUPER+SHIFT+Tab back), letting go
of SUPER switches there (it takes the keyboard while open to see that). Enter / click also
switch, Esc stays. Live previews from `WsMap.qml` (shared with the workspaces popover),
data from `scripts/workspaces.py`. IPC: `qs -c shade ipc call workspaces next|prev|commit|cancel`.

## Volume / brightness pop-up (Osd.qml)

Bottom middle, like Windows': icon, bar, percentage (red "mute" when muted); hides 1.5 s after
the last change, click-through. Shows for any change — keys, the shade's sliders, pavucontrol,
other apps: volume from PipeWire's default output, brightness by reading the backlight
(`/sys/class/backlight/*/brightness`) 4× a second, since it has no change events.

## Fades

Every pop-up — the shade drawer, the bar popovers, search, the workspace switcher, the
clipboard, the volume/brightness OSD — is faded in and out by Hyprland itself (`layers`
animation, style fade, in hyprland.lua), so the blur fades with the content. The windows just
show / hide at full opacity (the popovers and drawer still slide in). Fading the content in
QML instead left the blur behind it unfaded and jittered on the way out. Only the desktop
widgets (shade-desk) and notification toasts keep `no_anim`.

## Screenshots (SUPER+SHIFT+S)

`~/.config/hypr/trim_screenshot.sh` runs `qs -c shade ipc call pop suspend` first: bar popovers
close and clicks on the bars open nothing while the area is picked; `pop resume` runs on exit,
also when the selection is cancelled (and suspend lifts itself after a minute regardless).
The search's "Screenshot (region)" uses the same script.

## Bottom bar (waybar, `~/.config/waybar/themes/default`)

Right side, compact (icon + value, no hover tooltips): network ↓↑ speed, CPU %, CPU
temperature (k10temp by device path, red at 85°), RAM %, disk %, power (`scripts/power.sh`:
draw on battery, +charge rate in green when charging), pending updates (`scripts/updates.sh`,
checkupdates hourly, hidden entirely — icon too — when 0; click runs `pacman -Syu` in kitty). Restart the bars with
`~/.config/waybar/start-bars.sh`.

## Confirm (Confirm.qml) — "are you sure?"

`qs -c shade ipc call confirm ask lock|sleep|logout|restart|shutdown` (one action: Cancel / the
action, Enter = the action) or `ask power` (all five, choosing is the yes). Used by the side
bar's power / restart / log-out buttons, SUPER+SHIFT+H (sleep), SUPER+SHIFT+R (restart),
SUPER+SHIFT+L (log out), the shade footer (lock; power → the menu) and search.

## Keyboard-first utilities (design briefs 1–5)

Same look and placement as the clipboard history: `GlassWindow.qml` is an 860 × 560 popup that grows
out of the wallpaper frame's bottom edge at its right end (`EdgePopup`: the frame's blurred wallpaper,
its outline continued with concave fillets), sliding out of the edge;
click outside closes. No
key-hint footers; status lines sit in each header. Tokens in `Glass.qml`, pieces in `GText` /
`GLabel` / `Ph` / `Inner`. Bottom waybar: a tools group before the cpu stats, then "|" (‹/› caret collapses it; state in
~/.local/state/waybar-tools via waybar/scripts/tools.sh, signal 10) (clipboard, colour picker window,
2FA, emoji; right-click emoji = Phosphor icons; no tooltips, #cccccc). Screen picking is SUPER+SHIFT+C.
Colour picker: left = HSV saturation × value square + hue / alpha, hex, stats;
middle = RGB, RGB %, HSV, CMYK, OKLAB (1–5 copy) and palettes; right = contrast over colour vision.
Screenshot: annotate in place on the frozen screen with the tools on the left edge (E toggles
draw / select, Ctrl+Z undo); copy / save include the drawings. Action and tool bars are separate
`shade-shot*` layers so they get the glass blur. (The separate annotate window is gone.)

| Keys | Tool | IPC (`qs -c shade ipc call …`) | Files |
|------|------|------|------|
| SUPER+SHIFT+C / SUPER+ALT+C | Colour picker | `colorpicker pick \| manual \| set <colour>` | ColorPicker.qml, colorlib.js; saved picks `~/.local/share/colorpicker/saved.json` |
| hold a letter | Accent picker | `accent open …` (from hypr/accent.lua) | Accent.qml, hypr/accent.lua; `~/.config/accent/{sets,exclude}.toml` |
| SUPER+SHIFT+S or Print / SHIFT+Print / CTRL+Print / SUPER+ALT+R | Screenshot | `shot region \| window \| screen \| free \| full \| record \| edit FILE` | Shot.qml, ShotButton.qml, annot.js, scripts/shot.py; `~/Pictures/Screenshots/shot_*.png` |
| SUPER+SHIFT+A | 2FA | `twofa toggle \| lock` | TwoFa.qml, scripts/otp.py; vault `~/.local/share/2fa/vault.enc` |
| SUPER+; / SUPER+SHIFT+; | Emoji & Phosphor | `picker emoji \| icons` | Picker.qml, scripts/picker_data.py; data + history in `~/.local/share/picker` |

Deviations from the briefs, and why:
- SUPER+. / SUPER+SHIFT+. already move columns, so the picker sits on SUPER+; (the Windows emoji key too);
  SUPER+SHIFT+R stays "restart", so recording is SUPER+ALT+R.
- Accent picker: the popup sits above the letter just typed (below it near the top of the screen).
  Wayland gives the caret only to input methods, so scripts/caret.py (started by Accent.qml) asks the
  focused app: kitty through remote control (kitty.conf `listen_on unix:@…`, cell = window ÷ grid),
  other apps through AT-SPI (needs the app's accessibility on). Unknown → at the pointer. The live preview is real text (BackSpace + variant via wtype) rather than an
  underlined preedit. Hold detection lives in Hyprland (Lua timer + `is_key_down`), not evdev.
  Terminals' alternate screen can't be detected from the compositor: list such apps in exclude.toml
  (`classes = ["^steam_app_", "^kitty$"]`). Fullscreen windows never trigger.
- 2FA tiles: a Phosphor icon (fill) per account, matched from the name (GitHub → github-logo, alias table
  `iconAlias` in TwoFa.qml, fallback key) unless one is chosen. Pencil / Ctrl+E edits name, username and
  icon name (otp.py `edit`; icon stored in the vault as `icon`, "" = auto). Icon list = the picker's icons.json.
- 2FA vault: no password. AES-256-GCM via python-cryptography with a random key in
  `~/.local/share/2fa/vault.key` (0600); opens by itself, secrets leave memory after 5 idle min. wl-copy can't add the `x-kde-passwordManagerHint` type, so otp.py removes the
  code from clipse's history instead (1.5 s after copying and again when it clears the clipboard at 30 s).
- Screenshot loupe is 8× (≈19 px across in 150 px); the brief's "11 × 11 at 8×" doesn't fit 150 px.

Tests: `python3 scripts/otp.py selftest` (RFC 6238 vectors) · colour maths: #61AFEF → oklch(0.730 0.121 245.3),
6.83:1 on #1e2127, ANSI 75 · emoji search: “tele” → 🔭, “:sparkles:” → ✨.
