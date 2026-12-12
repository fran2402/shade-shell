# wall — framed wallpaper, drawn live (replaces hyprpaper)

Any image, cover-scaled to each monitor's resolution, blurred, with a sharp rounded
window inset by the space the waybars reserve (+ `gap`), outlined like a Hyprland
window border. No pre-made framed images needed.

    qs -c wall                                         # started from hyprland.lua
    qs -c wall ipc call wall set ~/Pictures/x.jpg      # change wallpaper (saved to config.json)
    qs -c wall ipc call wall get

config.json (watched — edits apply immediately):

| key          | meaning                                            |
|--------------|----------------------------------------------------|
| image        | path to any jpg/png (~ allowed)                    |
| gap          | px between the bars' reserved space and the frame  |
| adjust       | extra px per side [left, top, right, bottom]; negative moves that edge outward |
| blur         | 0..1 strength of the margin blur                   |
| dim          | how much darker the margin is (0 = not at all)     |
| outline      | #AARRGGBB, default = hyprland active_border        |
| outlineWidth | px, default = hyprland border_size                 |
| rounding     | px, default = hyprland decoration rounding         |

Frame insets come from `hyprctl -j monitors` → `reserved`, re-read every 2 s for the
first 30 s (bars start late), then every 30 s and on monitor add/remove/config reload.
