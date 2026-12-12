-- pandoc Lua filter for sticky notes (StickyNote.qml): every $…$ / $$…$$ / \(…\) / \[…\] becomes
-- an <img> of the equation, typeset by latex + dvipng in the note's text colour, for Qt rich text.
-- PNGs are cached by content in ~/.cache/shade/math, at the screen's 1× (Qt scales rich-text
-- images without smoothing, so a 2× image shown at 1× loses its thin strokes). Gamma 2: at
-- ~115 dpi dvipng's default anti-aliasing leaves TeX's thin strokes faint and soft.
-- env: NOTE_FG (hex colour, default dedfd4), NOTE_PX (text pixel size, default 14)
--   pandoc -f markdown+hard_line_breaks+tex_math_single_backslash -t html --lua-filter notemath.lua

local fg = (os.getenv("NOTE_FG") or "dedfd4"):gsub("^#", "")
local textpx = tonumber(os.getenv("NOTE_PX") or "14")
local cache = (os.getenv("HOME") or "/tmp") .. "/.cache/shade/math"
os.execute("mkdir -p '" .. cache .. "'")

-- 10 pt TeX at D dpi is 10/72.27·D px; a little over the note's text size, since Computer
-- Modern's x-height is smaller than Maple Mono's
local dpi = math.floor(textpx * 1.15 * 72.27 / 10 + 0.5)

local function exists(p) local f = io.open(p, "r"); if f then f:close() return true end return false end

local function png_size(p)
  local f = io.open(p, "rb"); if not f then return nil end
  local h = f:read(24); f:close()
  if not h or #h < 24 then return nil end
  local function u32(i) local a, b, c, d = h:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
  return u32(17), u32(21)
end

local function render(src, display)
  local tex = display and ("\\[" .. src .. "\\]") or ("$" .. src .. "$")
  local key = pandoc.sha1(table.concat({ "bold", "g2", fg, dpi, display and "d" or "i", src }, "\0"))
  local png = cache .. "/" .. key .. ".png"
  if not exists(png) then
    local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p '" .. dir .. "'")
    local f = io.open(dir .. "/m.tex", "w")
    f:write("\\documentclass{article}\\usepackage{amsmath,amssymb,xcolor}\\pagestyle{empty}",
      "\\definecolor{fg}{HTML}{" .. fg .. "}\\begin{document}\\color{fg}\\boldmath",   -- bold: matches the SemiBold text
      display and "" or "\\noindent ", tex, "\\end{document}\n")
    f:close()
    local ok = os.execute("cd '" .. dir .. "' && latex -interaction=nonstopmode -halt-on-error m.tex >/dev/null 2>&1"
      .. " && dvipng -q -T tight -bg Transparent --gamma 2 -D " .. dpi .. " -o '" .. png .. "' m.dvi >/dev/null 2>&1")
    os.execute("rm -rf '" .. dir .. "'")
    if not ok then os.remove(png); return nil end
  end
  local w, h = png_size(png)
  if not w then return nil end
  return string.format('<img src="file://%s" width="%d" height="%d" align="middle">', png, w, h)
end

local function failed(src, display)
  local s = (display and "$$" or "$") .. src .. (display and "$$" or "$")
  return pandoc.RawInline("html", '<code style="color:#fd9976">' .. s:gsub("&", "&amp;"):gsub("<", "&lt;") .. "</code>")
end

local function Math(m)
  local display = m.mathtype == "DisplayMath"
  local img = render(m.text, display)
  if not img then return failed(m.text, display) end
  return pandoc.RawInline("html", img)
end

-- a paragraph that is only display math: centre it (Qt only centres an image line that also
-- holds text, hence the no-break spaces)
local function Para(p)
  if #p.content == 1 and p.content[1].t == "Math" and p.content[1].mathtype == "DisplayMath" then
    local img = render(p.content[1].text, true)
    if img then return pandoc.RawBlock("html", '<p align="center">&nbsp;' .. img .. "&nbsp;</p>") end
  end
end

-- paragraphs first: pandoc would otherwise turn the maths into images before Para sees it
return { { Para = Para }, { Math = Math } }
