#import "data.typ": icons, cur, fb

// ---------------------------------------------------------------- setup
#let P = cur                       // the palette on screen now (wallpaper)
#let px = 0.8pt                    // one QML pixel, for drawn samples
#let ic = icons.to-dict()
#let w(a) = rgb(100%, 100%, 100%, a)   // see-through white step
#let glass-bg = gradient.linear(P.source.darken(30%), P.base, P.solidRaised, angle: 35deg)

#let tok = (
  inner: w(4.5%), raised: w(6%), hair: w(8%), selBg: w(10%), hoverBg: w(12%),
  revealGlow: w(10%), revealEdge: w(28%), highlight: w(5%),
  border: rgb("#959ba4aa"), panel: rgb(33, 37, 43, 2%),
)

#set document(title: "shade design system", author: "shade")
#set page(paper: "a4", margin: (x: 18mm, top: 20mm, bottom: 18mm), fill: P.base,
  footer: context {
    set text(size: 7pt, fill: P.textFaint)
    grid(columns: (1fr, auto), [shade design system · Quickshell], counter(page).display())
  })
#set text(font: "Maple Mono", weight: 500, size: 8.6pt, fill: P.textBody)
#set par(leading: 0.62em, justify: false)
#show raw: set text(font: "Maple Mono", weight: 500, size: 7.6pt, fill: P.textPrimary)
#show raw.where(block: true): it => block(width: 100%, fill: P.solidBase, inset: 8pt, radius: 4pt, stroke: 0.6pt + P.line, it)
#show raw.where(block: false): it => box(fill: w(6%), inset: (x: 2pt), outset: (y: 2pt), radius: 2pt, it)
#show strong: set text(weight: 800, fill: P.textPrimary)
#show link: set text(fill: P.primary)

#let ph(name, size: 11pt, color: P.primary, fill: false) = text(
  font: if fill { "Phosphor-Fill" } else { "Phosphor" }, size: size, fill: color, ic.at(name, default: "?"))
#let caps(s, size: 8pt, color: P.textMuted, weight: 700) = text(size: size, weight: weight, tracking: 0.16em, fill: color, upper(s))

#show heading.where(level: 1): it => {
  v(2pt)
  block(below: 10pt, {
    text(size: 18pt, weight: 800, fill: P.textPrimary, it.body)
    v(-6pt)
    line(length: 100%, stroke: 0.6pt + P.divider)
  })
}
#show heading.where(level: 2): it => block(above: 14pt, below: 7pt,
  caps(it.body, size: 8.6pt, color: P.primary, weight: 800))
#show heading.where(level: 3): it => block(above: 10pt, below: 5pt,
  text(size: 9pt, weight: 800, fill: P.textPrimary, it.body))

#set table(stroke: (x, y) => (bottom: 0.5pt + P.line), inset: (x: 5pt, y: 4.5pt))
#show table.cell.where(y: 0): set text(weight: 800, fill: P.textMuted, size: 7.4pt)
#show table: set text(size: 7.8pt)

#let note(body, color: P.primary, icon: "list") = block(width: 100%, inset: 8pt, radius: 4pt,
  fill: color.transparentize(88%), stroke: (left: 2pt + color),
  grid(columns: (auto, 1fr), gutter: 7pt, ph(icon, color: color), body))

// ---------------------------------------------------------------- drawn samples (QML px)
#let panel(body, width: auto, pad: 14) = block(width: width, fill: glass-bg, radius: 5 * px,
  stroke: 2 * px + tok.border, inset: pad * px, body)
#let swatch(c, wd: 26pt, ht: 16pt) = box(width: wd, height: ht, radius: 3pt, fill: c, stroke: 0.5pt + w(15%))
#let btn(label, kind: "default", icon: none, size: 28) = {
  let accent = (primary: P.primary, ok: P.green, danger: P.red).at(kind, default: none)
  let ink = if kind == "primary" { P.onPrimary } else if accent != none { P.onPrimary } else if kind == "forget" { P.red } else { P.textPrimary }
  box(height: size * px, inset: (x: (if size >= 36 { 14 } else { 10 }) * px), radius: 4 * px,
    fill: if accent != none { accent } else if kind == "ghost" { none } else { tok.inner },
    stroke: if accent != none or kind == "ghost" { none } else { 1 * px + P.line },
    align(horizon, {
      if icon != none { ph(icon, size: 11 * px * 1.25, color: ink); if label != "" { h(5 * px) } }
      text(size: 12 * px * 1.25, weight: 800, fill: ink, label)
    }))
}
#let iconbtn(name, on: false, size: 32) = box(width: size * px, height: size * px, radius: 4 * px,
  fill: if on { P.primary.transparentize(84%) } else { tok.inner },
  stroke: if on { 2 * px + P.primary } else { 1 * px + P.line },
  align(center + horizon, ph(name, size: size / 2 * px * 1.25, color: if on { P.primary } else { P.textBody })))
#let badge(s, tint: P.green, solid: true) = box(height: 16 * px, inset: (x: 5 * px), radius: 2 * px,
  fill: if solid { tint } else { tint.transparentize(82%) },
  align(horizon, text(size: 9 * px * 1.25, weight: 800, tracking: 0.08em, fill: if solid { P.onPrimary } else { tint }, upper(s))))
#let toggle(on) = box(width: 34 * px, height: 20 * px, radius: 4 * px,
  fill: if on { P.primary } else { tok.inner }, stroke: 1 * px + (if on { P.primary } else { P.line }),
  place(left + horizon, dx: (if on { 18 } else { 4 }) * px,
    box(width: 12 * px, height: 12 * px, radius: 2 * px, fill: if on { P.onPrimary } else { P.tick })))
#let slider(v, icon: "speaker", readout: none, fill: P.tertiary, width: 100%) = block(width: width, height: 30 * px,
  radius: 5 * px, fill: tok.inner, stroke: 1 * px + P.line, {
    place(left + top, dx: 4 * px, dy: 4 * px,
      block(width: v * (100% - 8 * px), height: 22 * px, radius: 4 * px, fill: fill))
    place(left + horizon, dx: 12 * px, ph(icon, size: 11pt * 0.8, color: P.onTertiary))
    place(right + horizon, dx: -10 * px,
      text(size: 8pt, weight: 800, fill: P.textPrimary, if readout == none [#calc.round(v * 100)%] else { readout }))
  })
#let seg(v, n: 24) = box(width: 100%, height: 8 * px, {
  let lit = calc.round(v * n)
  grid(columns: (1fr,) * n, gutter: 2 * px, ..range(n).map(i => box(width: 100%, height: 8 * px, radius: 1 * px,
    fill: if i < lit { P.primary } else { P.line })))
})
#let row(body, selected: false, hover: false) = block(width: 100%, height: 30 * px, radius: 4 * px,
  inset: (x: 10 * px), fill: if selected { tok.selBg } else if hover { tok.hoverBg } else { none },
  align(horizon, body))
#let title(icon, t, ctx) = grid(columns: (auto, auto, 1fr), gutter: 6pt, align: horizon,
  ph(icon, size: 12pt, color: P.primary), caps(t, color: P.primary, size: 9.6 * 1pt, weight: 800),
  text(size: 9.6pt, weight: 500, fill: P.textMuted, ctx))
#let section(icon, label, note: "") = grid(columns: (auto, auto, 1fr, auto), gutter: 6pt, align: horizon,
  ph(icon, size: 11pt, color: P.textMuted), caps(label, size: 8.4pt),
  [], text(size: 7.6pt, weight: 500, tracking: 0.06em, fill: P.textFaint, note))
#let hair = line(length: 100%, stroke: 1 * px + P.divider)
#let keycap(k) = box(height: 20 * px, inset: (x: 6 * px), radius: 4 * px, fill: rgb("#30343c"),
  stroke: (paint: P.line, thickness: 1 * px), align(horizon, text(size: 8pt, weight: 800, fill: P.textPrimary, k)))

// ================================================================= cover
#page(margin: 0pt, footer: none, fill: P.base, {
  place(top + left, rect(width: 100%, height: 100%, fill: glass-bg))
  // the wallpaper frame
  place(top + left, dx: 14mm, dy: 14mm,
    rect(width: 100% - 28mm, height: 100% - 28mm, radius: 5pt, stroke: 2pt + tok.border))
  place(top + left, dx: 30mm, dy: 60mm, block(width: 150mm, {
    ph("palette", size: 34pt)
    v(10pt)
    text(size: 38pt, weight: 800, fill: P.textPrimary, "shade")
    v(-14pt)
    text(size: 15pt, weight: 500, fill: P.textMuted, "design system for the Quickshell desktop")
    v(16pt)
    caps("elements · tokens · rules · preferences", color: P.primary, size: 9pt, weight: 800)
    v(36pt)
    set text(size: 8.6pt)
    grid(columns: (auto, 1fr), column-gutter: 12pt, row-gutter: 7pt,
      text(fill: P.textFaint)[source], [`~/.config/quickshell/shade` — `DESIGN.md`, `Glass.qml`, `Pal.qml`, `Ui*.qml`, `README.md`, `templates/`],
      text(fill: P.textFaint)[live], [`qs -c shade ipc call gallery toggle` draws every token and component with the real code],
      text(fill: P.textFaint)[palette], [colours shown are the ones the current wallpaper produces (`hans-kuPm6…unsplash.jpg`); every value follows the wallpaper],
      text(fill: P.textFaint)[compiled], [27 November 2026],
    )
  }))
  // a sample popup hanging off the frame's bottom edge
  place(bottom + right, dx: -30mm, dy: -14mm - 1pt, block(width: 92mm, fill: glass-bg, stroke: (top: 2pt + tok.border, x: 2pt + tok.border),
    radius: (top: 5pt), inset: 10pt, {
      title("speaker", "Sound", "PipeWire")
      v(6pt)
      slider(0.62)
      v(6pt)
      hair
      v(5pt)
      section("headphones", "Devices", note: "2 sinks")
      v(3pt)
      row(selected: true, grid(columns: (1fr, auto), text(fill: P.textPrimary, weight: 800, size: 8pt)[Ryzen HD Audio], ph("check", size: 9pt)))
      row(text(fill: P.textPrimary, weight: 800, size: 8pt)[Pixel 7 · this PC])
    }))
})

// ================================================================= contents
#text(size: 18pt, weight: 800, fill: P.textPrimary)[Contents]
#v(-4pt)
#line(length: 100%, stroke: 0.6pt + P.divider)
#outline(title: none, depth: 1, indent: 0pt)
#show outline.entry: set text(fill: P.textBody)

#pagebreak(weak: true)
= The rules
Six rules from `DESIGN.md`. They apply to every widget, popover, tool, card and dialog in shade. Build new things only from the pieces in this document. If something is missing, add it as a `Ui*` component and to `DESIGN.md` instead of styling it inline.

#let rule(n, t, body) = block(breakable: false, below: 9pt, grid(columns: (22pt, 1fr), gutter: 6pt,
  box(width: 18pt, height: 18pt, radius: 4pt, fill: P.primary, align(center + horizon, text(weight: 800, fill: P.onPrimary, str(n)))),
  [#text(weight: 800, fill: P.textPrimary, t) \ #body]))

#rule(1, "Tokens only")[Colours, sizes, radii, spacing and motion come from `Glass.*`, and accents from `Pal.*`. No hex literals in components. If you need a new value, add a token to `Glass.qml`.]
#rule(2, "Every hover surface gets reveal")[The `Ui*` controls already have it. A hover Rectangle you draw yourself takes `UiReveal {}` as its *first child*.]
#rule(3, "Text is GText")[Maple Mono, real weights, drawn two steps heavy. Never a bare `Text` and never another family. Exceptions: the emoji font in the picker and monospace data in the colour picker.]
#rule(4, [Icons are `Ph { icon: Glass.ic.name }`])[Phosphor, always drawn Bold (fill stays fill). `exact: true` keeps another weight, for weight previews only. Add missing glyphs to `Glass.ic` as `[regular, duotoneBack, duotoneFront]`. The picker's `icons.json` has all three codepoints.]
#rule(5, "Popups grow out of the wallpaper frame")[Use `EdgePopup` (directly, or through `GlassWindow` / `PopWindow`). The popup's body is the frame's own blurred wallpaper, and the frame outline runs around it with concave fillets. Dialogs, toasts and desk cards that float free are a `UiPanel` or `UiCard`. Layer-shell namespaces start with `shade` so the blur rule applies.]
#rule(6, "Accents follow the wallpaper")[`Pal.primary` is "the accent". `Glass.red / green / yellow` keep their meaning: danger / ok / warning.]

== Preferences settled along the way
These come from earlier sessions and aren't all in `DESIGN.md`. They count as rules.
#table(columns: (auto, 1fr), stroke: none, inset: (x: 4pt, y: 4pt),
  ph("blur"), [*Frosted, not live blur.* The wall band and `EdgePopup` bodies draw `~/.cache/bootsplash/bg.png` (frost.py: Hyprland's blur applied once to the raw wallpaper). A live Hyprland-blurred band (`wall-glass`) was tried on 22 Nov 2026 and rejected: the frosted look is preferred.],
  ph("cursorClick"), [*Reveal glow goes on items, not cards.* Mail rows, quick-settings tiles, buttons and list rows get `UiReveal`. Desk card frames do not.],
  ph("drop"), [*One accent for every popup.* Titles, section icons, sliders and fills all use `Pal.primary`, so the popups read as one set. Secondary and tertiary only tell chart series apart. This replaces the older per-popup identity colours that `README.md` still lists.],
  ph("layout"), [*Popovers have no header bar and no key-hint footer.* Keys still work and Esc closes. Status lines sit in the title row.],
  ph("sparkle"), [*Hyprland does the fades* (the `layers` fade animation), so the blur fades with the content. Windows show and hide at full opacity; popovers and the drawer still slide. Only `shade-desk` and toasts keep `no_anim`.],
  ph("smiley"), [*Emoji fonts must be CBDT, never sbix.* Qt mis-scales sbix line metrics. The picker uses `Noto3DEmoji.ttf` (CBDT, family "Noto 3D Emoji").],
)

#pagebreak(weak: true)
= Colour
Every colour comes from the wallpaper, Material You style. `Pal.qml` watches `wall/config.json` and, on each save, runs `scripts/wallcolors.py`: it quantizes the image, scores hue population and chroma to pick a source colour, and derives dark "tonal spot" roles in OKLCH. Primary sits at tone ≈ 80, secondary is toned down, and tertiary is hue + 60°. Status colours are turned at most 15° towards the source. Until the script answers (or if it fails), shade uses One Dark. Both are shown below: *now* is the current wallpaper, *fallback* is One Dark.

#let ctable(rows) = table(columns: (auto, 34pt, 34pt, auto, 1fr), align: (left, center, center, left, left),
  [token], [now], [fallback], [hex now], [use],
  ..rows.map(((k, use)) => (
    raw(k), swatch(P.at(k, default: black)), swatch(fb.at(if k == "onPrimary" { "primaryInk" } else { k }, default: black)),
    text(size: 7pt, fill: P.textFaint, P.at(k, default: black).to-hex()), use)).flatten())

== Accent roles — `Pal`
#ctable((
  ("primary", [the accent: titles, focus, selection, toggles, primary button, button outlines]),
  ("onPrimary", [`Pal.primaryInk` / `Glass.ink`: text on any accent fill]),
  ("secondary", [second chart series; output / device glyphs]),
  ("tertiary", [slider fills; third chart series]),
  ("primaryDim", [categorical: `Pal.accents` = primary, tertiary, secondary, then the three `*Dim`]),
  ("secondaryDim", [categorical (apps, mail senders, treemap via `Glass.appColor(name)`)]),
  ("tertiaryDim", [categorical]),
))

== Status
#ctable((
  ("red", [danger, errors, muted, "forget"]),
  ("green", [ok, live, connected]),
  ("yellow", [warning]),
  ("orange", [category]), ("cyan", [category]), ("blue", [category]), ("magenta", [category]),
))
`Glass.soft(c, a)` tints a fill with any of these (default alpha 0.16).

== Neutrals — text and lines
#ctable((
  ("textPrimary", [values, titles (= kitty's foreground)]),
  ("textBody", [default text]),
  ("textMuted", [labels, section labels, context]),
  ("textFaint", [notes, sub-lines, captions]),
  ("tick", [disabled, chart axis text, toggle knob when off]),
  ("divider", [1 px between sections (`UiHair`)]),
  ("line", [`Glass.ctrl`: control borders, tracks, chart baseline, keycap edge]),
))

== Opaque surfaces
#ctable((
  ("base", [contrast reference; this document's page colour]),
  ("solidBase", [opaque backdrop (workspace map)]),
  ("solidRaised", [one step up; `panelSolid` = this at 90 % over frozen screenshots]),
  ("passBg", [contrast check: pass]),
  ("failBg", [contrast check: fail]),
))

== See-through surfaces — `Glass`
Popups are clear glass: white steps on the frosted wallpaper, each a little lighter. They are drawn here on a glass sample.
#block(width: 100%, fill: glass-bg, radius: 5pt, inset: 10pt, stroke: 2 * px + tok.border, {
  let items = (
    ("panel", tok.panel, "rgb(33,37,43) @ 2 %: the window itself; 2 % so ignore_alpha still blurs it"),
    ("inner = well = rowBg", tok.inner, "white 4.5 %: wells, inputs, rows, buttons, chips, tiles"),
    ("highlight", tok.highlight, "white 5 %: 1 px inner top edge"),
    ("raised", tok.raised, "white 6 %: hovered / selected tile (older pieces)"),
    ("hair", tok.hair, "white 8 %: chart grid"),
    ("selBg", tok.selBg, "white 10 %: selected row, active tab, on tile"),
    ("revealGlow", tok.revealGlow, "white 10 %: UiReveal light under the cursor"),
    ("hoverBg", tok.hoverBg, "white 12 %: hover, keycap"),
    ("revealEdge", tok.revealEdge, "white 28 %: UiReveal outline lit near the cursor (reach 130 px)"),
    ("border = frame", tok.border, "#959ba4 @ aa: hyprland active_border, 2 px (borderWidth)"),
  )
  grid(columns: (34pt, auto, 1fr), column-gutter: 8pt, row-gutter: 5pt, align: horizon,
    ..items.map(((n, c, u)) => (swatch(c, wd: 34pt), raw(n), text(size: 7.6pt, u))).flatten())
})

#pagebreak(weak: true)
= Type
#grid(columns: (1fr, 1fr), gutter: 14pt, [
  The one family is *Maple Mono* (`Glass.font`), set by `GText`. Qt only fakes bold for "Maple Mono", so each weight is its own fontconfig family. Weights run *two steps heavy*:
  #table(columns: (auto, auto),
    [asked (`font.weight`)], [drawn (`Glass.face(w)`)],
    [`Font.Light`], text(weight: 500)[Maple Mono Medium],
    [`Font.Normal` (default)], text(weight: 600)[Maple Mono SemiBold],
    [`Font.Medium` and up], text(weight: 800)[Maple Mono ExtraBold],
  )
  `fontDisplay` = "Maple Mono NF CN ExtraBold", only for the big clock and the word of the day.
], [
  == Scale (px)
  #let scale = (("fsDisplay", 22, "big readouts"), ("fsTitle", 15, "card / dialog titles"), ("fsLarge", 13, "inputs, emphasis"),
    ("fsBody", 12, "default"), ("fsSmall", 11, "secondary, section labels"), ("fsCaption", 10, "notes, legends, sub-lines"),
    ("fsMicro", 9, "keycap labels, tiny badges"))
  #for (n, s, u) in scale {
    block(below: 5pt, grid(columns: (52pt, 1fr), align: horizon,
      text(size: 7pt, fill: P.textFaint)[#n · #s],
      [#text(size: s * px * 1.15, weight: 600, fill: P.textPrimary)[#if s > 12 [Brown fox 13:59] else [The quick brown fox · 13:59]] \ #text(size: 6.6pt, fill: P.textFaint, u)]))
  }
])

== Type patterns
#table(columns: (auto, 1fr, auto),
  [role], [sample], [spec],
  [title], title("speaker", "Sound", "PipeWire"), [12 px Bold CAPS, tracking 0.16 em, accent],
  [section], section("headphones", "Devices", note: "2 sinks"), [11 px DemiBold CAPS 0.16 em, textMuted],
  [badge], [#badge("saved") #badge("live", solid: false)], [9 px Bold CAPS, radius 2],
  [key / value], grid(columns: (1fr, auto), caps("Memory", size: 7.6pt, weight: 600), text(weight: 800, fill: P.textPrimary)[12.4 GB]), [10 px CAPS key, 12 px value],
  [readout], text(size: 22 * px, weight: 800, fill: P.textPrimary)[9°], [`fsDisplay`, textPrimary],
)

#pagebreak(weak: true)
= Shape, spacing, motion
== Shape
#table(columns: (auto, auto, 1fr),
  [token], [value], [use],
  [`rounding`], [5], [\= Hyprland `decoration.rounding`; `rWindow`, `rControl`, `rChip` and the popups' `popRadius` / `popFillet` all equal it],
  [controls], [4], [buttons, rows, tiles, toggles (all ≤ 5)],
  [badges], [2], [badges, toggle knob],
  [`borderWidth`], [2], [window outline],
  [`selOutline`], [2], [outline of a selected / on button or tile. Hover only lightens to `hoverBg`, with no outline],
)
== Spacing
#for (n, v) in (("s1", 4), ("s2", 8), ("s3", 12), ("s4", 16), ("s5", 24)) {
  block(below: 4pt, grid(columns: (30pt, 20pt, 1fr), align: horizon, raw(n), text(fill: P.textFaint, str(v)),
    box(width: v * 2pt, height: 8pt, radius: 1pt, fill: P.primary)))
}
Window inset `padX` 16 × `padY` 14. List rows are 30 px (devices 34–40), sliders 30, fields 34, toggles 34 × 20, badges 16, keycaps 20.

== Motion
#table(columns: (auto, auto, 1fr),
  [token], [ms], [use],
  [`motionMs`], [120], [popovers: ease-out fade + 4 px rise, no bounce; toggle knob slide (OutCubic)],
  [`openMs`], [140], [utilities: fade + scale 0.97 → 1],
  [`closeMs`], [90], [utilities: fade],
  [`reducedMotion`], [—], [`SHADE_REDUCED_MOTION=1` → fade only, no scale],
)
Layer fades come from Hyprland (`layers` animation, style fade), not QML. See the preferences on the rules page.

#pagebreak(weak: true)
= Surfaces and windows
#grid(columns: (1fr, 1fr), gutter: 14pt, [
  == The frame
  The wallpaper sits inside a frame: a 2 px outline (`#959ba4aa`), rounding 5, with a gap (8) and a per-side adjust from `wall/config.json`. `WallFrame` (singleton) gives each side's inner edge (`bands(monitor)` / `bandsFor(screen)` → `L T R B` = the bars' reserved space + gap + adjust).

  == EdgePopup
  A window that *grows out of the frame edge*. It slides out of it, and its body is the frame's own frosted wallpaper. The outline continues around it with concave fillets (`popFillet`) where it meets the frame.
  - `edge`: top / bottom / left / right or a corner
  - `along`: centre px (−1 = far end); `bodyLength` × `bodyDepth`
  - `GlassWindow`: utility window, bottom edge, right end (860 × 560)
  - `PopWindow`: bar popover, next to its bar module
], [
  #v(6pt)
  #block(width: 100%, height: 120pt, fill: glass-bg, radius: 5pt, clip: true, {
    // frame
    place(top + left, dx: 8pt, dy: 8pt, rect(width: 100% - 16pt, height: 140pt, radius: 5pt, stroke: 2pt + tok.border))
    // popup from the bottom edge (drawn coming out of it)
    place(bottom + left, dx: 60pt, dy: 0pt, block(width: 120pt, height: 64pt,
      fill: glass-bg, stroke: (x: 2pt + tok.border, top: 2pt + tok.border), radius: (top: 5pt), inset: 8pt, {
        title("music", "Music", "")
        v(4pt); slider(0.4, icon: "music", readout: "2:14")
      }))
    place(bottom + left, dx: 12pt, dy: -6pt, text(size: 6.5pt, fill: P.textFaint)[frame edge ↓ — the popup body continues it])
  })
  #v(4pt)
  == Free-floating
  `UiPanel`: glass surface for dialogs, toasts and the OSD (`solid` over frozen screenshots). `UiCard`: a padded column for desktop / idle cards, preferred width 372, starting with a `UiTitle`; `clickable` makes the whole card a button.
])

== Layer shell
Namespaces start with `shade` (`shade-desk`, `shade-gallery`, `shade-shot*` …) so Hyprland's blur rule (`ignore_alpha 0`) applies. The `order` layer rule is exclusive-zone layout order, *not* stacking: within one layer, map order decides stacking.

#pagebreak(weak: true)
= Anatomy
== Bar popover (design language v2)
#grid(columns: (1fr, 200pt), gutter: 14pt, [
  + *`UiTitle`*: duotone icon + TITLE in the accent, context after it, status on the right
  + *one `UiWell`*: the single hero surface of the view (styled like the 2FA code card: see-through white, no border, window rounding)
  + *sections split by `UiHair`*, each opened by a `UiSection`
  + *flat rows* (`UiRow`, `UiKv`, `UiTile`); the selected one a step lighter

  Inset 14 × 16; no header, no key footer; Esc closes (`PopWindow`). Each panel may define `key(k, text, modifiers)` and returns true when it handled the key. Refresh data only while shown (`active: pop.current === "name"`).

  Start from `templates/PopTemplate.qml`. Register it in `Popovers.qml` and open it with `qs -c shade ipc call pop toggle name`.
], panel(width: 100%, {
  title("battery", "Battery", "on AC")
  v(7pt)
  block(width: 100%, fill: tok.inner, radius: 5 * px, inset: 9pt, {
    text(size: 22 * px, weight: 800, fill: P.textPrimary)[84%]; h(4pt); text(size: 7pt, fill: P.textFaint)[2 h 10 left]
    v(2pt); seg(0.84)
  })
  v(6pt); hair; v(5pt)
  section("bolt", "Power mode")
  v(4pt)
  grid(columns: (1fr, 1fr, 1fr), gutter: 4pt,
    ..(("leaf", "saver", false), ("scales", "balanced", true), ("flame", "perf", false)).map(((i, l, on)) =>
      block(width: 100%, radius: 4 * px, inset: 6pt, fill: if on { tok.selBg } else { tok.inner },
        stroke: if on { 2 * px + P.primary } else { none },
        [#ph(i, size: 10pt, color: if on { P.primary } else { P.textFaint }) \ #text(size: 7pt, weight: 800, fill: P.textPrimary, l)])))
  v(5pt); hair; v(5pt)
  section("list", "Details")
  v(3pt)
  block(width: 100%, fill: tok.inner, radius: 4 * px, inset: (x: 7pt, y: 5pt),
    grid(columns: (1fr, auto), caps("Cycles", size: 6.8pt, weight: 600), text(weight: 800, fill: P.textPrimary, size: 8pt)[212]))
}))

== Keyboard-first tool window
Same look and placement as the clipboard history: a `GlassWindow` (860 × 560) that grows out of the frame's bottom edge at its right end. Click outside closes. There are no key-hint footers; status lines sit in each header. Start from `templates/ToolTemplate.qml`, register it in `shell.qml` (`MyTool { shell: root }`) and bind a key in `hyprland.lua` (`qs -c shade ipc call mytool toggle`). Where a key footer is still used, it is `Keycaps` with `hints: [[["↑","↓"], "select"], …]`: #keycap("↑") #keycap("↓") #text(size: 7.6pt, fill: P.textFaint)[select] #h(6pt) #keycap("Esc") #text(size: 7.6pt, fill: P.textFaint)[close]

== Desktop / idle card
`UiCard` → `UiTitle` (or `IdleHead`, a v2 title row) → content → `UiNote` for loading or errors. The idle screen's backdrop is the popups' glass, so it frosts like a popup. Cards get *no* reveal on their frame (see preferences).

== Charts
Grid `Glass.hair`, baseline `Glass.ctrl`; 9 px axis text in `tick`, only at the ends and the middle; 1.5 px lines; 18 % fills. Series run primary · tertiary · secondary; categorical colours come from `Pal.accents`. `UiLegend` is the legend entry.

#pagebreak(weak: true)
= Components
== Text and icons
#table(columns: (auto, 1fr, 1fr),
  [component], [use], [key properties],
  [`GText`], [all text], [`font.pixelSize: Glass.fs*`, `font.weight` (Light … Bold)],
  [`Ph`], [Phosphor icon], [`icon`, `weight` regular / bold / fill / duotone / light / thin, `size`, `color`, `exact`],
)
== Surfaces and layout
#table(columns: (auto, 1fr, 1fr),
  [component], [use], [key properties],
  [`EdgePopup`], [window that grows out of the frame edge], [`open`, `edge`, `along`, `bodyLength` × `bodyDepth`, `pad`, `inset`, `exclusiveFocus`, `grabFocus`, `dismissed()`, `opened()`],
  [`GlassWindow`], [utility window (bottom edge, right end)], [`open`, `namespace`, `panelWidth/Height`, `screen`, `dismissed()`, `opened()`],
  [`PopWindow`], [bar popover next to its module], [`pop`, `name`, `edge`, `along`, `content`],
  [`UiPanel`], [free-floating glass surface], [`solid`],
  [`UiCard`], [desktop / idle card], [`pad`, `spacing`, `clickable`, `clicked()`],
  [`UiReveal`], [Win10 reveal hover: cursor-following light on the hovered item, nearby outlines lit within `reach`, seeping across gaps; one cursor per window (`Reveal` singleton)], [`area`, `enabled`, `reach`, `glow`, `edge`],
  [`UiWell`], [the one hero area per view], [`pad`, `spacing`],
  [`Inner`], [plain inner surface (rows, fields)], [—],
  [`UiHair`], [divider between sections], [—],
)
== Headings and content
#table(columns: (auto, 1fr, 1fr),
  [component], [use], [key properties],
  [`UiTitle`], [popup / card title row], [`icon`, `tint`, `title`, `context`; children go right],
  [`UiSection`], [section label (icon + CAPS)], [`icon`, `label`, `note`; children go right],
  [`GLabel`], [section label in the utilities], [`icon`, `tint`, `text`, `note`],
  [`UiRow`], [list row, hover / selected], [`selected`, `interactive`, `pad`, `clicked()`, `rightClicked()`],
  [`UiKv`], [key / value row], [`key`, `value`, `valueColor`, `filled`],
  [`UiNote`], [quiet wrapped line (loading, errors)], [`text`],
  [`UiEmpty`], [empty state: 32 px duotone in `ctrl`, quiet line], [`icon`, `text`, `sub`],
  [`UiLegend`], [chart legend entry], [`swatch`, `text`],
)
== Controls
#table(columns: (auto, 1fr, 1fr),
  [component], [use], [key properties],
  [`UiButton`], [button; size 28 · 36 · 44], [`text`, `icon`, `kind` default / primary / ok / danger / forget / ghost, `size`],
  [`UiIconButton`], [square icon button (32)], [`icon`, `on`, `tint`, `tip`, `size`],
  [`UiToggle`], [switch, 34 × 20, square knob], [`on`, `onColor`, `toggled()`],
  [`UiSlider`], [framed bar, inset tertiary fill (grey `tick` when muted), icon left, readout right, `ink` over the fill; drag, click or scroll], [`value`, `fill`, `ink`, `icon`, `iconColor`, `iconClickable` + `iconClicked()`, `readout`, `step`, `moved(v)`],
  [`UiSeg`], [segmented meter / countdown], [`value`, `count`, `fill`, `colorAt`],
  [`UiTile`], [quick-settings tile; on = `selBg` + 2 px tint outline], [`icon`, `label`, `sub`, `on`, `available`, `centered`, `tint`],
  [`UiBadge`], [small CAPS badge], [`text`, `tint`, `solid`],
  [`UiField`], [text field; primary border while focused], [`text`, `placeholder`, `icon`, `secret`, `input`],
  [`Keycaps` / `Keycap`], [key-hint footer], [`hints`, `status`],
  [`UiChecker`], [transparency checkerboard], [`cell`, `dark`, `light`],
)
Domain widgets (`Folder`, `DeskIcon`, graphs, `MonthGrid`, `WsMap` …) are built from these and live next to the screens that use them.

#pagebreak(weak: true)
= Components, drawn
Drawn here at their real proportions in the current palette.
#panel(width: 100%, pad: 16, {
  section("cursorClick", "UiButton")
  v(5pt)
  btn("default") ; h(5pt); btn("primary", kind: "primary", icon: "check"); h(5pt); btn("ok", kind: "ok"); h(5pt)
  btn("danger", kind: "danger"); h(5pt); btn("forget", kind: "forget"); h(5pt); btn("ghost", kind: "ghost"); h(5pt)
  btn("size 36", size: 36)
  v(9pt); hair; v(7pt)
  grid(columns: (1fr, 1fr, 1fr), gutter: 10pt, [
    #section("squaresFour", "UiIconButton") #v(4pt)
    #iconbtn("gear") #h(4pt) #iconbtn("moon", on: true) #h(4pt) #iconbtn("power")
  ], [
    #section("sliders", "UiToggle") #v(4pt)
    #toggle(false) #h(6pt) #toggle(true)
  ], [
    #section("tag", "UiBadge") #v(4pt)
    #badge("solid") #h(3pt) #badge("soft", solid: false) #h(3pt) #badge("warn", tint: P.yellow)
  ])
  v(8pt); hair; v(7pt)
  section("sliders", "UiSlider")
  v(4pt)
  slider(0.6)
  v(4pt)
  slider(0.4, icon: "sun", fill: P.tick)
  v(8pt); hair; v(7pt)
  section("chart", "UiSeg")
  v(5pt); seg(0.55)
  v(8pt); hair; v(7pt)
  grid(columns: (1fr, 1fr), gutter: 12pt, [
    #section("rows", "UiRow")
    #v(3pt)
    #row(text(fill: P.textPrimary, weight: 800, size: 8pt)[normal row])
    #row(hover: true, text(fill: P.textPrimary, weight: 800, size: 8pt)[hovered · hoverBg])
    #row(selected: true, grid(columns: (1fr, auto), text(fill: P.textPrimary, weight: 800, size: 8pt)[selected · selBg], ph("check", size: 9pt)))
  ], [
    #section("squaresFour", "UiTile")
    #v(3pt)
    #grid(columns: (1fr, 1fr), gutter: 5pt,
      block(width: 100%, radius: 4 * px, inset: 7pt, fill: tok.selBg, stroke: 2 * px + P.primary,
        [#ph("wifi", size: 11pt) \ #text(weight: 800, fill: P.textPrimary, size: 8pt)[Wi-Fi] \ #text(size: 6.8pt, fill: P.textFaint)[home]]),
      block(width: 100%, radius: 4 * px, inset: 7pt, fill: tok.inner,
        [#ph("bluetooth", size: 11pt, color: P.textFaint) \ #text(weight: 800, fill: P.textPrimary, size: 8pt)[Bluetooth] \ #text(size: 6.8pt, fill: P.textFaint)[off]]))
  ])
  v(8pt); hair; v(7pt)
  grid(columns: (1fr, 1fr), gutter: 12pt, [
    #section("textT", "UiField")
    #v(4pt)
    #block(width: 100%, height: 34 * px, radius: 5 * px, fill: tok.inner, stroke: 1 * px + P.primary, inset: (x: 10 * px),
      align(horizon, [#ph("search", size: 10pt, color: P.textFaint) #h(4pt) #text(fill: P.textPrimary)[search…]]))
  ], [
    #section("stack", "UiEmpty")
    #v(2pt)
    #align(center, [#ph("waveform", size: 22pt, color: P.line) \ #text(size: 7.6pt, fill: P.textFaint)[nothing playing]])
  ])
})

#pagebreak(weak: true)
= Icons
Phosphor (`@phosphor-icons/web` 2.1.2), drawn with `Ph { icon: Glass.ic.name }`. Everything in shade draws *Bold*; *fill* stays fill; title, section, tile and empty-state glyphs ask for *duotone* (back layer at 20 % + front). All six weights are installed in `~/.local/share/fonts` (`phRegular` … `phDuotone`). Below are the #icons.len() glyphs currently in `Glass.ic`, in Bold. To add one, copy its three codepoints from the picker's `icons.json`.
#v(4pt)
#set text(size: 6pt)
#grid(columns: (1fr,) * 6, row-gutter: 6pt, column-gutter: 3pt,
  ..icons.map(((n, c)) => block(width: 100%, breakable: false,
    grid(columns: (14pt, 1fr), align: horizon, text(font: "Phosphor", size: 11pt, fill: P.textPrimary, c),
      text(fill: P.textMuted, n)))))
#set text(size: 8.6pt)

#pagebreak(weak: true)
= Recipes
A popover section:
```qml
UiHair {}
UiSection { icon: Glass.ic.wifi; label: "Networks"; note: "3 found" }
UiRow { GText { text: "home"; Layout.fillWidth: true } UiBadge { text: "saved"; solid: false } }
```
A setting with a switch:
```qml
UiRow {
    GText { text: "Do not disturb"; Layout.fillWidth: true }
    UiToggle { on: shell.dnd; onToggled: shell.dnd = !shell.dnd }
}
```
A desktop card:
```qml
UiCard {
    UiTitle { icon: Glass.ic.cloudRain; title: "Weather"; context: "Groningen" }
    GText { text: "9°"; font.pixelSize: Glass.fsDisplay; color: Glass.textPrimary }
    UiNote { visible: loading; text: "loading…" }
}
```
A hand-made hover surface (rule 2):
```qml
Rectangle {
    color: ma.containsMouse ? Glass.hoverBg : Glass.rowBg
    radius: Glass.rControl
    UiReveal {}                       // first child
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true }
}
```

#pagebreak(weak: true)
= Working on shade
#table(columns: (auto, 1fr), stroke: none, inset: (x: 4pt, y: 4pt),
  ph("refresh"), [*Live reload can miss an edit* (editors that replace the file drop the watch). Check `qs log -c shade --log-times | grep Reloading` for a reload *after* the file's mtime; if there isn't one, `touch ~/.config/quickshell/shade/shell.qml`. A clean log does not prove the reload happened.],
  ph("code"), [*Shaders are cached for the life of the process.* After editing `shaders/reveal.frag`, rebuild the `.qsb` with `qsb`, then restart: `qs kill -c shade; qs -c shade -d`.],
  ph("timer"), [In an `onXChanged` handler, bindings that depend on X may still hold the old value. Decide in a Timer or `Qt.callLater`, or read X directly.],
  ph("terminal"), [`qs -c shade ipc call <target> show` prints help instead of calling `show`. Script with `toggle` or another name.],
  ph("palette"), [See it live: `qs -c shade ipc call gallery toggle`. `Gallery.qml` is the catalogue; keep it in step when you add a token or component.],
)
