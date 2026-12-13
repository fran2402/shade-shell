# shade design system

One system for every widget, popover, tool, card and dialog in shade. Build new things only
from the pieces below; if something is missing, add it here as a `Ui*` component instead of
styling it inline.

- **See it live:** `qs -c shade ipc call gallery toggle` (Gallery.qml draws every token and
  component with the real code).
- **Start from a template:** `templates/ToolTemplate.qml` (a keyboard-first tool window) or
  `templates/PopTemplate.qml` (a bar popover panel). The header of each says how to register it.

## Rules

1. Colours, sizes, radii, spacing and motion come from `Glass.*` (and accents from `Pal.*`).
   No hex literals in components; add a token to `Glass.qml` if you need a new one.
2. Every hover surface gets reveal: Ui* controls have it; a hand-made hover Rectangle adds `UiReveal {}` as its first child.
3. Text is `GText`: the Settings font (`Glass.font`, from `Cfg.font`; Maple Mono by default) in three
   weights, SemiBold the lightest: `Glass.wBody` (default) · `wStrong` (Bold) · `wHeavy` (ExtraBold).
   A raw `Text`/`TextInput` that sets the family must also set `font.styleName: ""` (qt6ct's "Regular"
   otherwise pins every weight to Regular) and a weight; Canvas text uses `Glass.canvasFont(px)`.
   Never another family (exceptions: the emoji font in the picker, monospace data in the colour picker).
4. Icons are `Ph { icon: Glass.ic.name }` and always draw Bold (fill stays fill; `exact: true`
   keeps another weight, for weight previews only). Add missing Phosphor glyphs to `Glass.ic` as
   `[regular, duotoneBack, duotoneFront]` (the picker's `icons.json` has all three codepoints).
5. Popups grow out of the wallpaper frame: `EdgePopup` (directly, or via `GlassWindow` /
   `PopWindow`). Their body is the frame's own blurred wallpaper and the frame outline runs
   around them with concave fillets. Dialogs, toasts and desk cards that float free are a
   `UiPanel` (or `UiCard`). Layer-shell namespaces start with `shade` so the blur rule applies.
6. Accents follow the wallpaper: use `Pal.primary` for "the accent". `Glass.red/green/yellow`
   keep their meaning (danger / ok / warning).

## Tokens — `Glass.qml`

| Group | Tokens |
|---|---|
| Surfaces | `panel` (glass), `panelSolid` (over frozen screenshots), `border`, `borderWidth` (2), `well` / `rowBg` / `inner`, `hoverBg`, `selBg`, `raised`; `revealGlow` / `revealEdge` / `revealReach` (UiReveal) |
| Text colour | `textPrimary` (values, titles), `textBody` (default), `textMuted` (labels), `textFaint` (notes), `tick` (disabled, axis) |
| Lines | `divider` (between sections), `ctrl` (control borders, tracks), `hair` (chart grid) |
| Status | `red`, `green`, `yellow`, `orange`, `cyan`, `magenta`, `blue`; `soft(c, a)` = tinted fill; `appColor(name)` |
| Accent (`Pal.qml`) | `primary` / `primaryInk`, `secondary`, `tertiary` (wallpaper, Material You); `ink` = text on any fill; `accents` = those three + a tone deeper (`*Dim`), for categorical colours (`Glass.appColor`, treemap) |
| Type | `font` (Settings, `Cfg.font`), `wBody` / `wStrong` / `wHeavy`, `canvasFont(px)`; `fsMicro` 9 · `fsCaption` 10 · `fsSmall` 11 · `fsBody` 12 (default) · `fsLarge` 13 · `fsTitle` 15 · `fsDisplay` 22 |
| Shape | `rounding` 5 (= Hyprland) → `rWindow`, `rControl`, `rChip`; frame popups `popRadius` / `popFillet` (= rounding); selected / on buttons and tiles `selOutline` 2 (hover lightens to `hoverBg`, no outline) |
| Spacing | `s1` 4 · `s2` 8 · `s3` 12 · `s4` 16 · `s5` 24; window inset `padX` 16 × `padY` 14 |
| Motion | `motionMs` 120 (popovers), `openMs` 140 / `closeMs` 90 (utilities), `reducedMotion` |
| Icons | `ic.*` (Phosphor), fonts `phRegular` … `phDuotone` |

## Building blocks

**Text and icons**

| Component | Use | Key properties |
|---|---|---|
| `GText` | all text | `font.pixelSize: Glass.fs*`, `font.weight: Glass.wStrong` / `wHeavy` |
| `Ph` | Phosphor icon | `icon`, `weight` regular/bold/fill/duotone/light/thin, `size`, `color` |

**Surfaces and layout**

| Component | Use | Key properties |
|---|---|---|
| `EdgePopup` | a window that grows out of the frame edge (slides out, outline + fillets) | `open`, `edge` top/bottom/left/right or a corner (top-left …), `along` (centre px, -1 = far end), `bodyLength` × `bodyDepth`, `pad`, `inset`, `exclusiveFocus`, `grabFocus`, `dismissed()`, `opened()` |
| `GlassWindow` | utility window: an EdgePopup from the bottom edge, right end | `open`, `namespace`, `panelWidth/Height`, `screen`, `dismissed()`, `opened()` |
| `PopWindow` | bar popover (in Popovers.qml): an EdgePopup next to its bar module | `pop`, `name`, `edge`, `along`, `content` |
| `UiPanel` | free-floating glass surface (dialogs, toasts, OSD) | `solid` |
| `UiCard` | desktop / idle card | `pad`, `spacing`, `clickable`, `clicked()` |
| `UiReveal` | Windows 10 reveal hover on anything hoverable (rows, tiles, buttons): cursor-following light on the hovered one, outlines of every one within `reach` lit near the cursor (seeps across gaps; one cursor per window via the `Reveal` singleton). First child of the Rectangle that draws the hover; built into UiRow / UiTile / UiButton / UiIconButton | `area` (item whose hover it tracks, default its parent), `enabled`, `reach`, `glow`, `edge` |
| `UiWell` | the one hero area per view | `pad`, `spacing` |
| `Inner` | plain inner surface (rows, fields) | — |
| `UiHair` | divider between sections | — |

**Headings and content**

| Component | Use | Key properties |
|---|---|---|
| `UiTitle` | popup / card title row | `icon`, `tint`, `title`, `context`, children go right |
| `UiSection` | section label (icon + CAPS) | `icon`, `label`, `note`, children go right |
| `GLabel` | section label in the utilities | `icon`, `tint`, `text`, `note` |
| `UiRow` | list row, hover / selected | `selected`, `interactive`, `clicked()`, `rightClicked()` |
| `UiKv` | key / value row | `key`, `value`, `valueColor`, `filled` |
| `UiNote` | quiet wrapped line (loading, errors) | `text` |
| `UiEmpty` | empty state | `icon`, `text`, `sub` |
| `UiLegend` | chart legend entry | `swatch`, `text` |

**Controls**

| Component | Use | Key properties |
|---|---|---|
| `UiButton` | button | `text`, `icon`, `kind` default/primary/ok/danger/forget/ghost, `size` |
| `UiIconButton` | square icon button | `icon`, `on`, `tint`, `tip`, `size` |
| `UiToggle` | switch | `on`, `toggled()` |
| `UiSlider` | framed bar slider: inset fill in `Pal.tertiary` (grey when muted), icon left, readout right; `ink` on the fill | `value`, `fill`, `ink`, `icon`, `iconColor`, `iconClickable` + `iconClicked()`, `readout`, `step`, `moved(v)` |
| `UiSeg` | segmented meter | `value`, `count`, `fill`, `colorAt` |
| `UiTile` | quick-settings tile | `icon`, `label`, `sub`, `on`, `available`, `centered`, `tint` |
| `UiBadge` | small CAPS badge | `text`, `tint`, `solid` |
| `UiField` | text field | `text`, `placeholder`, `icon`, `secret`, `input` (the TextInput) |
| `Keycaps` / `Keycap` | key-hint footer | `hints: [[["↑","↓"], "select"], …]`, `status` |
| `UiChecker` | transparency checkerboard | `cell`, `dark`, `light` |

**The bar** — `Bar.qml` draws the top, side and bottom bars on every screen (modules placed by
Settings' `bar.layout`); each module is a `BarItem` (hover + reveal, clicks, `pop`: the popover it
opens, anchored next to it); readouts come from `BarData` (singleton). A new module: a `Component`
in `Bar.qml`'s `module()` map, and its id in shade-settings' BarLayout.qml `info`.

`WallFrame` (singleton) knows the frame: `bands(monitor)` / `bandsFor(screen)` give the inner
edge per side (`L T R B`, = bars' reserved space + gap + adjust), plus the wall config (image,
blur, dim, outline).

Domain widgets (`Folder`, `DeskIcon`, graphs, `MonthGrid`, `WsMap` …) are built from these and
live next to the screens that use them.

**The desk** — `Desk.qml` owns the layout (`desk.json`, grid `Desk.cell` = 2 × Hyprland gaps_in, `kinds` table: name,
icon, once/online, usual size, corner) and edit mode (`editing` = the `DeskTray` is open). A new
desk widget: a card file, a `kinds` entry (with `about`, `min`, and `once` if there is only one) and
a `Component` in `DeskItem.qml`'s loader map; the tray, drag, grid, resize and parking come with
it, and `offerKinds()` parks a new one-of kind in the tray. Cards read `UiCard.limit` / `room` and
choose what fits (no clipping at `min`); a card fetches its own data while it is on the desk. Edit mode lifts `DeskSurface` to the Top layer.

**The on-screen keyboard** — `Osk.qml` (rows, modifiers, store, window) + `OskBoard.qml` (one board:
tools strip, keys, per-finger touch, hold choices); output through `scripts/osk.py`.

## Recipes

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

## Settings

`Cfg` (Cfg.qml) is ~/.config/shade/settings.json, live, as shade-settings writes it: `Cfg.get(key, default)`.
Tokens that follow it: `rounding` / `borderWidth` (glass.rounding / glass.border via WallFrame, = Hyprland's),
`panel` (glass.solid → opaque), `reveal` (glass.reveal), `motionScale` / `openMs` / `closeMs` / `reducedMotion`
(motion: off · fast · smooth; scale hand-written durations by `Glass.motionScale`). Colours: Pal, from
wallcolors.py with colors.source / colors.style. Behaviour: Lock.qml (lock.*), Automation.qml (idle.*, power,
night, phone), Toasts / NotificationsPane (notify.*), Bar (bar.layout, bar.seconds, workspaces.count, updates.every).
