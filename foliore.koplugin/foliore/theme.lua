--[[--
Foliore's look on the Kindle: sizes, type, colours and the small drawing
helpers the screens share.

Sizes are written in the mockups' units, a screen 632 wide (the Colorsoft's
1264 pixels at half), and scaled to the screen's width, so the layout keeps its
proportions on any Kindle. On a colour screen (Kindle Colorsoft) the brass and
moss of the web are used; on other Kindles, black and greys.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local RenderImage = require("ui/renderimage")
local RenderText = require("ui/rendertext")
local Paths = require("foliore/paths")
local Settings = require("foliore/settings")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local Screen = Device.screen

local Theme = {}

local BASE_WIDTH = 632

--- A length from the mockups, in this screen's pixels.
function Theme.S(px)
    local width = math.min(Screen:getWidth(), Screen:getHeight())
    return math.floor(px * width / BASE_WIDTH + 0.5)
end
local S = Theme.S

function Theme.color()
    return Screen:isColorEnabled()
end

local function rgb(hex)
    hex = hex:gsub("#", "")
    return Blitbuffer.ColorRGB32(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16), 0xFF)
end

local function gray(level)
    return Blitbuffer.Color8(level)
end

--- Whether the interface is dark (Settings; the reading has its own).
function Theme.dark()
    return Settings.get("dark_ui") == true
end

local reading = false

--[[--
While a book is open, everything Foliore paints (the bars, the options, the
contents) follows the reading's light or dark instead of the interface's.
]]
function Theme.setReading(on)
    reading = on and true or false
end

local function readingDark()
    local prefs = Settings.get("reader")
    return type(prefs) == "table" and prefs.dark == true
end

local function invertHex(hex)
    local r, g, b = tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
    return string.format("#%02x%02x%02x", 255 - r, 255 - g, 255 - b)
end

local palettes = {}

--[[--
The palette, by role: the web's colours on a colour screen, greys elsewhere;
light, or dark when the interface is dark (black under light ink, the best
an e-ink screen does), or, in a book, when the reading is. Under KOReader's
night mode (a dark reading) the screen is inverted, so the colours are
inverted beforehand, to show as they are. hex: the same colours for the icons.
]]
function Theme.palette()
    local dark = reading and readingDark() or (not reading and Theme.dark())
    local inverted = reading and Screen.night_mode
    local base = (Theme.color() and "color" or "gray") .. (dark and "-dark" or "")
    local key = base .. (inverted and "-inverted" or "")
    if palettes[key] then
        return palettes[key]
    end
    local hex
    if base == "color" then
        hex = {
            bg = "#ffffff", ink = "#24231f", muted = "#6e6860", line = "#d8cfc1", soft = "#ddd3c4",
            brass = "#a87335", brass_ink = "#684216", moss = "#405a4a", abandoned = "#a8583d",
            placeholder = "#e9e1d4", rule = "#c9c4bb", diamond = "#b5afa5", field = "#9d968c",
            tint = "#f3e6cf", track = "#cccccc", on_bg = "#f3e6cf", on_border = "#a87335", on_ink = "#684216",
        }
    elseif base == "color-dark" then
        hex = {
            bg = "#000000", ink = "#f0e7d8", muted = "#c1b7a7", line = "#3a352e", soft = "#2a2620",
            brass = "#d39b57", brass_ink = "#e2ab68", moss = "#89a18e", abandoned = "#e09a80",
            placeholder = "#242820", rule = "#4a4339", diamond = "#5a5247", field = "#6a6257",
            tint = "#3a2a16", track = "#4a4339", on_bg = "#3a2a16", on_border = "#d39b57", on_ink = "#e2ab68",
        }
    elseif base == "gray" then
        hex = {
            bg = "#ffffff", ink = "#000000", muted = "#555555", line = "#bbbbbb", soft = "#cccccc",
            brass = "#000000", brass_ink = "#000000", moss = "#444444", abandoned = "#555555",
            placeholder = "#e6e6e6", rule = "#c9c9c9", diamond = "#b5b5b5", field = "#9a9a9a",
            tint = "#e2e2e2", track = "#cccccc", on_bg = "#111111", on_border = "#111111", on_ink = "#ffffff",
        }
    else
        hex = {
            bg = "#000000", ink = "#ffffff", muted = "#aaaaaa", line = "#444444", soft = "#333333",
            brass = "#ffffff", brass_ink = "#ffffff", moss = "#bbbbbb", abandoned = "#aaaaaa",
            placeholder = "#222222", rule = "#555555", diamond = "#666666", field = "#777777",
            tint = "#333333", track = "#555555", on_bg = "#eeeeee", on_border = "#eeeeee", on_ink = "#000000",
        }
    end
    if inverted then
        for role, value in pairs(hex) do
            hex[role] = invertHex(value)
        end
    end
    local palette = { hex = hex, dark = dark }
    for role, value in pairs(hex) do
        if base:match("^gray") then
            palette[role] = gray(tonumber(value:sub(2, 3), 16))
        else
            palette[role] = rgb(value)
        end
    end
    palettes[key] = palette
    return palette
end

--[[--
The plugin's own fonts, by a path KOReader's font loader can follow: it looks
in ./fonts, so the path climbs from there to the root and down to the plugin.
]]
local function pluginFont(file)
    local depth = select(2, (lfs.currentdir() .. "/fonts"):gsub("/[^/]+", ""))
    return string.rep("../", depth) .. Paths.plugin():gsub("^/", "") .. "/fonts/" .. file
end

-- Type: Cormorant Garamond for titles and the About text (as on the web), Noto Sans for the rest.
Theme.SERIF = pluginFont("CormorantGaramond-Medium.ttf")
Theme.SERIF_REGULAR = pluginFont("CormorantGaramond-Regular.ttf")
Theme.SERIF_BOLD = pluginFont("CormorantGaramond-SemiBold.ttf")
Theme.SANS = "NotoSans-Regular.ttf"
Theme.SANS_BOLD = "NotoSans-Bold.ttf"

--- A face whose glyphs are px tall in the mockups' units.
function Theme.face(name, px)
    -- Font:getFace scales by Screen:scaleBySize (the screen's shorter side over 600).
    local size = px * 600 / BASE_WIDTH
    return Font:getFace(name, size) or Font:getFace(Theme.SANS, size)
end

--- Paints a rectangle in any colour (grey or RGB).
function Theme.rect(bb, x, y, w, h, color)
    if w <= 0 or h <= 0 then
        return
    end
    if Blitbuffer.isColor8(color) then
        bb:paintRect(x, y, w, h, color)
    else
        bb:paintRectRGB32(x, y, w, h, color)
    end
end

function Theme.roundRect(bb, x, y, w, h, color, radius)
    if Blitbuffer.isColor8(color) then
        bb:paintRoundedRect(x, y, w, h, color, radius)
    else
        bb:paintRoundedRectRGB32(x, y, w, h, color, radius)
    end
end

function Theme.border(bb, x, y, w, h, thickness, color, radius)
    if Blitbuffer.isColor8(color) then
        bb:paintBorder(x, y, w, h, thickness, color, radius, true)
    else
        bb:paintBorderRGB32(x, y, w, h, thickness, color, radius, true)
    end
end

--- A filled circle (the account's avatar, the progress dot).
function Theme.circle(bb, cx, cy, r, color)
    local c = Blitbuffer.isColor8(color) and color or (bb:getType() == Blitbuffer.TYPE_BBRGB32 and color or color:getColor8())
    bb:paintCircle(cx, cy, r, c)
end

--- Paints the outside of a circle inscribed in the box in color (an image made round).
function Theme.circleMask(bb, x, y, size, color)
    local r = size / 2
    for dy = 0, size - 1 do
        local yy = dy + 0.5 - r
        local half = math.sqrt(math.max(0, r * r - yy * yy))
        local inset = math.floor(r - half + 0.5)
        if inset > 0 then
            Theme.rect(bb, x, y + dy, inset, 1, color)
            Theme.rect(bb, x + size - inset, y + dy, inset, 1, color)
        end
    end
end

--- The width of text in a face.
function Theme.textWidth(text, face, bold)
    return RenderText:sizeUtf8Text(0, math.huge, face, text, true, bold).x
end

--- Text cut to max_width with an ellipsis.
function Theme.fit(text, face, max_width, bold)
    if Theme.textWidth(text, face, bold) <= max_width then
        return text
    end
    return RenderText:truncateTextByWidth(text, face, max_width, true, bold)
end

local function codepoints(text)
    local codes = {}
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local c, n = char:byte(1), #char
        local code
        if n == 1 then
            code = c
        elseif n == 2 then
            code = (c % 32) * 64 + (char:byte(2) % 64)
        elseif n == 3 then
            code = (c % 16) * 4096 + (char:byte(2) % 64) * 64 + (char:byte(3) % 64)
        else
            code = (c % 8) * 262144 + (char:byte(2) % 64) * 4096 + (char:byte(3) % 64) * 64 + (char:byte(4) % 64)
        end
        codes[#codes + 1] = code
    end
    return codes
end

--[[--
Paints one line of text with its baseline at y.
A colour other than grey is painted as colour on a colour screen.
Returns the width painted.
]]
function Theme.text(bb, x, y, text, face, color, max_width, bold)
    if not text or text == "" then
        return 0
    end
    if max_width then
        text = Theme.fit(text, face, max_width, bold)
    end
    color = color or Blitbuffer.COLOR_BLACK
    local baseline = y
    local rgb_color = not Blitbuffer.isColor8(color) and bb:getType() == Blitbuffer.TYPE_BBRGB32
    if not rgb_color and not Blitbuffer.isColor8(color) then
        color = color:getColor8()
    end
    local pen_x, prev = 0, 0
    for _, code in ipairs(codepoints(text)) do
        local glyph = RenderText:getGlyph(face, code, bold)
        if prev ~= 0 then
            pen_x = pen_x + face.ftsize:getKerning(prev, code)
        end
        if rgb_color then
            bb:colorblitFromRGB32(glyph.bb, x + pen_x + glyph.l, baseline - glyph.t, 0, 0, glyph.bb:getWidth(), glyph.bb:getHeight(), color)
        else
            bb:colorblitFrom(glyph.bb, x + pen_x + glyph.l, baseline - glyph.t, 0, 0, glyph.bb:getWidth(), glyph.bb:getHeight(), color)
        end
        pen_x = pen_x + glyph.ax
        prev = code
    end
    return pen_x
end

--- From the top of a face's line box to its baseline, in pixels.
function Theme.ascent(face)
    local _, ascender = face.ftsize:getHeightAndAscender()
    return math.floor(ascender + 0.5)
end

--- The height of a line of a face (its line box).
function Theme.lineHeight(face, factor)
    return math.floor(face.size * (factor or 1.3) + 0.5)
end

--[[--
Text broken into lines no wider than width, at spaces (no hyphenation). A
last line of one short word takes the word before it along, so no paragraph
ends on a word alone. max_lines cuts the rest with an ellipsis.
]]
function Theme.wrap(text, face, width, max_lines, bold)
    local lines = {}
    local words = {}
    for word in text:gmatch("%S+") do
        words[#words + 1] = word
    end
    local space = Theme.textWidth(" ", face, bold)
    local line, line_width = nil, 0
    for _, word in ipairs(words) do
        local w = Theme.textWidth(word, face, bold)
        if not line then
            line, line_width = word, w
        elseif line_width + space + w <= width then
            line, line_width = line .. " " .. word, line_width + space + w
        else
            lines[#lines + 1] = line
            line, line_width = word, w
        end
    end
    if line then
        lines[#lines + 1] = line
    end
    local n = #lines
    if n >= 2 and not lines[n]:find(" ") then
        local before, moved = lines[n - 1]:match("^(.*) (%S+)$")
        if before and Theme.textWidth(moved .. " " .. lines[n], face, bold) <= width then
            lines[n - 1] = before
            lines[n] = moved .. " " .. lines[n]
        end
    end
    if max_lines and #lines > max_lines then
        local rest = table.concat(lines, " ", max_lines)
        for i = #lines, max_lines + 1, -1 do
            lines[i] = nil
        end
        lines[max_lines] = Theme.fit(rest, face, width, bold)
        if lines[max_lines] == rest then
            lines[max_lines] = rest .. "…"
        end
    end
    return lines
end

local ENTITIES = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'", nbsp = " " }

local function utf8char(code)
    if code < 0x80 then
        return string.char(code)
    elseif code < 0x800 then
        return string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64)
    elseif code < 0x10000 then
        return string.char(0xE0 + math.floor(code / 4096), 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
    end
    return string.char(0xF0 + math.floor(code / 262144), 0x80 + math.floor(code / 4096) % 64, 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
end

--- The paragraphs of a book's About (simple HTML, as Foliore keeps it), as plain text.
function Theme.paragraphs(html)
    if not html or html == "" then
        return {}
    end
    local text = html:gsub("\r", "")
    text = text:gsub("<%s*[bB][rR]%s*/?%s*>", "\n")
    text = text:gsub("</%s*[pP]%s*>", "\n\n"):gsub("</%s*[lL][iI]%s*>", "\n"):gsub("</%s*[hH]%d%s*>", "\n\n")
    text = text:gsub("<[^>]*>", "")
    text = text:gsub("&#[xX](%x+);", function(hex)
        return utf8char(tonumber(hex, 16))
    end)
    text = text:gsub("&#(%d+);", function(dec)
        return utf8char(tonumber(dec))
    end)
    text = text:gsub("&(%a+);", function(name)
        return ENTITIES[name] or ("&" .. name .. ";")
    end)
    local paragraphs = {}
    for block in (text .. "\n\n"):gmatch("(.-)\n%s*\n") do
        block = block:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
        if block ~= "" then
            paragraphs[#paragraphs + 1] = block
        end
    end
    return paragraphs
end

--[[--
The header's rule: a hairline across the screen at y, with a small diamond in
its middle (as on the web).
]]
function Theme.rule(bb, y, color, diamond_color)
    Theme.ornament(bb, math.floor(bb:getWidth() / 2), y, nil, color, diamond_color)
end

--- A hairline from cx - half to cx + half (the whole width without half), with the diamond at cx.
function Theme.ornament(bb, cx, y, half, color, diamond_color)
    local p = Theme.palette()
    local t = math.max(1, S(1))
    if half then
        Theme.rect(bb, cx - half, y, 2 * half, t, color or p.rule)
    else
        Theme.rect(bb, 0, y, bb:getWidth(), t, color or p.rule)
    end
    local r = S(6.4)
    local edge = diamond_color or p.diamond
    for dy = -r, r do
        local side = r - math.abs(dy)
        Theme.rect(bb, cx - side, y + dy, side * 2 + 1, 1, p.bg)
        Theme.rect(bb, cx - side, y + dy, t, 1, edge)
        Theme.rect(bb, cx + side - t + 1, y + dy, t, 1, edge)
    end
end

local icon_cache = {}

--[[--
An icon from the plugin's icons/ folder (Material icons, as on the web) at
size px square, in a colour: a blitbuffer, kept for the next paints.
]]
function Theme.icon(name, size, hex)
    hex = hex or "#000000"
    local key = name .. "@" .. size .. hex
    if icon_cache[key] then
        return icon_cache[key]
    end
    local source = Paths.plugin() .. "/icons/" .. name .. ".svg"
    local dir = Paths.cache("icons")
    if lfs.attributes(dir, "mode") ~= "directory" then
        util.makePath(dir)
    end
    local tinted = dir .. "/" .. name .. "-" .. hex:gsub("#", "") .. ".svg"
    if lfs.attributes(tinted, "mode") ~= "file" then
        local file = io.open(source, "rb")
        if not file then
            return nil
        end
        local svg = file:read("*a")
        file:close()
        svg = svg:gsub("<svg ", '<svg fill="' .. hex .. '" ', 1)
        util.writeToFile(svg, tinted)
    end
    local bb = RenderImage:renderSVGImageFile(tinted, size, size)
    icon_cache[key] = bb
    return bb
end

local shape_cache = {}

--[[--
A drawing given as SVG (a shape the screens draw with curves, as the web
does), w by h pixels: a blitbuffer with its alpha, kept for the next paints.
key: names the drawing (with its colours and size) in the cache.
]]
function Theme.svg(key, svg, w, h)
    local name = key .. "-" .. w .. "x" .. h
    if shape_cache[name] then
        return shape_cache[name]
    end
    local dir = Paths.cache("shapes")
    if lfs.attributes(dir, "mode") ~= "directory" then
        util.makePath(dir)
    end
    local file = dir .. "/" .. name:gsub("[^%w%-]", "_") .. ".svg"
    util.writeToFile(svg, file)
    local ok, bb = pcall(RenderImage.renderSVGImageFile, RenderImage, file, w, h)
    if not ok or not bb then
        return nil
    end
    shape_cache[name] = bb
    return bb
end

--- Paints an icon centred in the square at (x, y) of side size.
function Theme.paintIcon(bb, name, x, y, size, hex)
    local icon = Theme.icon(name, size, hex)
    if icon then
        bb:alphablitFrom(icon, x, y, 0, 0, icon:getWidth(), icon:getHeight())
    end
end

return Theme
