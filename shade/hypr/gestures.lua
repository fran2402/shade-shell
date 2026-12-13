-- Window gestures (dofile'd from hyprland.lua; scripts/install-gestures.sh links it to ~/.config/hypr).
-- Made for the touchpad (pointer binds: a touchscreen's touches are not clicks). Hyprland's mouse
-- binds can't be limited to one device, so a mouse does them too.
--   press and hold on a window, then move: the window comes with you (lift to drop it)
--   double tap in a window's top-right corner: close it
--   double tap in its top-left corner: fullscreen (the same again: back)
-- Clicks still reach the app (the binds don't consume them). The swipes in from the touchpad's
-- edges (spotlight, music, Claude, phone) are the shell's: scripts/gestures.py.

local ZONE_W, ZONE_H = 56, 44   -- a corner a double tap acts in, in px from the window's corner
local TAP_MS = 350              -- the most between the two taps
local SLOP = 16                 -- the most the pointer may move between them, px

local binds = {}
if _G.shade_gestures then for _, b in ipairs(_G.shade_gestures) do pcall(b.remove, b) end end   -- loaded again: no doubles
_G.shade_gestures = binds

-- hold, then move: Hyprland's own window drag, once the press has been held (a quick press or drag
-- stays the app's: clicks, selecting text)
binds[#binds + 1] = hl.bind("mouse:272", hl.dsp.window.drag(), { mouse = true, long_press = true })

-- over one of the shell's popups (top and overlay layers): not a window's corner
local function overLayer(c)
    for _, l in ipairs(hl.get_layers()) do
        if l.layer >= 2 and c.x >= l.x and c.x < l.x + l.w and c.y >= l.y and c.y < l.y + l.h then return true end
    end
    return false
end

-- which corner of the focused window the pointer is in, if any. The first tap focused the window.
local function corner(c)
    local w = hl.get_active_window()
    if not w or type(w.at) ~= "table" or type(w.size) ~= "table" then return nil end
    local x, y, ww, wh = w.at.x, w.at.y, w.size.x, w.size.y
    if c.x < x or c.x >= x + ww or c.y < y or c.y - y > ZONE_H then return nil end
    if x + ww - c.x <= ZONE_W then return "close" end
    if c.x - x <= ZONE_W then return "fullscreen" end
    return nil
end

local armed, first = false, nil
binds[#binds + 1] = hl.bind("mouse:272", function()
    local c = hl.get_cursor_pos()
    if not c then return end
    if armed and math.abs(c.x - first.x) + math.abs(c.y - first.y) <= SLOP then
        armed = false
        if overLayer(c) then return end
        local what = corner(c)
        if what == "close" then hl.dispatch(hl.dsp.window.close())
        elseif what == "fullscreen" then hl.dispatch(hl.dsp.window.fullscreen()) end
        return
    end
    armed, first = true, c
    hl.timer(function() armed = false end, { timeout = TAP_MS, type = "oneshot" })
end, { non_consuming = true })
