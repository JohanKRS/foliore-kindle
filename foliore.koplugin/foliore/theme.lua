--[[--
Foliore's look on the Kindle: sizes, type, colours and the small drawing
helpers the screens share.

Sizes are written in the mockups' units, a screen 632 wide (the Colorsoft's
1264 pixels at half), and scaled to the screen's width, so the layout keeps its
proportions on any Kindle. On a colour screen (Kindle Colorsoft) the brass and
moss of the web are used; on other Kindles, black and greys.
]]
local bit = require("bit")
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

local band, floor, min, max, sqrt = bit.band, math.floor, math.min, math.max, math.sqrt

local Theme = {}

local BASE_WIDTH = 632
local BASE_INV = 1 / BASE_WIDTH

--- A length from the mockups, in this screen's pixels.
function Theme.S(px)
    local width = min(Screen:getWidth(), Screen:getHeight())
    return floor(px * width * BASE_INV + 0.5)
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
spark is the ✦ on a pill in the ink's colour (the web's gold on its dark pill).
]]
function Theme.palette()
    local dark = reading and readingDark() or (not reading and Theme.dark())
    local inverted = reading and Screen.night_mode
    local color = Theme.color()
    local key = (color and 4 or 0) + (dark and 2 or 0) + (inverted and 1 or 0)
    local cached = palettes[key]
    if cached then
        return cached
    end
    local hex
    if color and not dark then
        hex = {
            bg = "#ffffff", ink = "#24231f", muted = "#6e6860", line = "#d8cfc1", soft = "#ddd3c4",
            brass = "#a87335", brass_ink = "#684216", moss = "#405a4a", abandoned = "#a8583d", spark = "#e7c467",
            placeholder = "#e9e1d4", rule = "#c9c4bb", diamond = "#b5afa5", field = "#9d968c",
            tint = "#f3e6cf", track = "#cccccc", on_bg = "#f3e6cf", on_border = "#a87335", on_ink = "#684216",
            faint = "#e3e3e3", heat0 = "#eee7dc", heat1 = "#e6cfa6", heat2 = "#d2a865", heat3 = "#b9843f", heat4 = "#8f5b1f",
            chosen = "#eadccb", edge = "#b9ad9b",
        }
    elseif color and dark then
        hex = {
            bg = "#000000", ink = "#f0e7d8", muted = "#c1b7a7", line = "#3a352e", soft = "#2a2620",
            brass = "#d39b57", brass_ink = "#e2ab68", moss = "#89a18e", abandoned = "#e09a80", spark = "#a87335",
            placeholder = "#242820", rule = "#4a4339", diamond = "#5a5247", field = "#6a6257",
            tint = "#3a2a16", track = "#4a4339", on_bg = "#3a2a16", on_border = "#d39b57", on_ink = "#e2ab68",
            faint = "#2a2620", heat0 = "#1d1a15", heat1 = "#3d2e1a", heat2 = "#6b4c26", heat3 = "#a5733a", heat4 = "#d39b57",
            chosen = "#3d2c18", edge = "#5a5247",
        }
    elseif not dark then
        hex = {
            bg = "#ffffff", ink = "#000000", muted = "#555555", line = "#bbbbbb", soft = "#cccccc",
            brass = "#000000", brass_ink = "#000000", moss = "#444444", abandoned = "#555555", spark = "#ffffff",
            placeholder = "#e6e6e6", rule = "#c9c9c9", diamond = "#b5b5b5", field = "#9a9a9a",
            tint = "#e2e2e2", track = "#cccccc", on_bg = "#111111", on_border = "#111111", on_ink = "#ffffff",
            faint = "#e3e3e3", heat0 = "#ececec", heat1 = "#c8c8c8", heat2 = "#939393", heat3 = "#555555", heat4 = "#111111",
            chosen = "#d4d4d4", edge = "#999999",
        }
    else
        hex = {
            bg = "#000000", ink = "#ffffff", muted = "#aaaaaa", line = "#444444", soft = "#333333",
            brass = "#ffffff", brass_ink = "#ffffff", moss = "#bbbbbb", abandoned = "#aaaaaa", spark = "#000000",
            placeholder = "#222222", rule = "#555555", diamond = "#666666", field = "#777777",
            tint = "#333333", track = "#555555", on_bg = "#eeeeee", on_border = "#eeeeee", on_ink = "#000000",
            faint = "#333333", heat0 = "#1a1a1a", heat1 = "#444444", heat2 = "#777777", heat3 = "#aaaaaa", heat4 = "#eeeeee",
            chosen = "#444444", edge = "#777777",
        }
    end
    if inverted then
        for role, value in pairs(hex) do
            hex[role] = invertHex(value)
        end
    end
    local palette = { hex = hex, dark = dark }
    for role, value in pairs(hex) do
        if not color then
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

-- Type: Cormorant Garamond for titles, Noto Serif for the About text (long paragraphs), Noto Sans for the rest.
Theme.SERIF = pluginFont("CormorantGaramond-Medium.ttf")
Theme.SERIF_REGULAR = pluginFont("CormorantGaramond-Regular.ttf")
Theme.SERIF_BOLD = pluginFont("CormorantGaramond-SemiBold.ttf")
Theme.SERIF_ITALIC = pluginFont("CormorantGaramond-Italic.ttf")
Theme.SERIF_BOLDER = pluginFont("CormorantGaramond-Bold.ttf")
Theme.SANS = "NotoSans-Regular.ttf"
Theme.SANS_MEDIUM = pluginFont("NotoSans-Medium.ttf")
Theme.SANS_SEMIBOLD = pluginFont("NotoSans-SemiBold.ttf")
Theme.SANS_BOLD = "NotoSans-Bold.ttf"
Theme.TEXT = "NotoSerif-Regular.ttf"
Theme.TEXT_MEDIUM = pluginFont("NotoSerif-Medium.ttf")
Theme.TEXT_SEMIBOLD = pluginFont("NotoSerif-SemiBold.ttf")

local FONT_FILES = {
    [Theme.SERIF] = "CormorantGaramond-Medium.ttf",
    [Theme.SERIF_REGULAR] = "CormorantGaramond-Regular.ttf",
    [Theme.SERIF_BOLD] = "CormorantGaramond-SemiBold.ttf",
    [Theme.SERIF_BOLDER] = "CormorantGaramond-Bold.ttf",
}

--[[--
The size and weight of the text one reads in the app (the library's books, a
book's page, its About), as Settings › Text chose: a size (a factor of the
sizes drawn) and a weight, each face a step heavier.
]]
Theme.TEXT_SIZES = { { "normal", 1 }, { "large", 1.15 }, { "larger", 1.3 }, { "largest", 1.5 } }
Theme.TEXT_WEIGHTS = { "normal", "medium", "strong" }
local TEXT_SCALE = { normal = 1, large = 1.15, larger = 1.3, largest = 1.5 }
local WEIGHTED = {
    normal = { title = Theme.SERIF_BOLD, serif = Theme.SERIF, text = Theme.TEXT, body = Theme.SANS, bold = Theme.SANS_BOLD },
    medium = { title = Theme.SERIF_BOLDER, serif = Theme.SERIF_BOLD, text = Theme.TEXT_MEDIUM, body = Theme.SANS_MEDIUM,
        bold = Theme.SANS_BOLD },
    strong = { title = Theme.SERIF_BOLDER, serif = Theme.SERIF_BOLDER, text = Theme.TEXT_SEMIBOLD, body = Theme.SANS_SEMIBOLD,
        bold = Theme.SANS_BOLD },
}

function Theme.textScale()
    return TEXT_SCALE[Settings.get("text_size")] or 1
end

function Theme.textWeight()
    local chosen = Settings.get("text_weight")
    return WEIGHTED[chosen] and chosen or "normal"
end

--- A face of the text one reads: kind "title" (the serif of titles), "serif" (Cormorant), "text" (the About's long
--- paragraphs, Noto Serif), "body" or "bold", px before the size chosen.
function Theme.reading(kind, px, lining)
    return Theme.face(WEIGHTED[Theme.textWeight()][kind], px * Theme.textScale(), lining)
end

local DIGITS = { zero = 0, one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9 }
local lining_glyphs = {}

local function u16(s, i)
    return s:byte(i) * 256 + s:byte(i + 1)
end

local function u32(s, i)
    return ((s:byte(i) * 256 + s:byte(i + 1)) * 256 + s:byte(i + 2)) * 256 + s:byte(i + 3)
end

--[[--
A font's lining figures (Cormorant's own figures are old-style; the web asks
for lining-nums where numbers stand out): the glyph of each digit named
zero.lf to nine.lf in the font's 'post' table, by digit, or false.
]]
local function liningGlyphs(file)
    if lining_glyphs[file] ~= nil then
        return lining_glyphs[file]
    end
    lining_glyphs[file] = false
    local handle = io.open(Paths.plugin() .. "/fonts/" .. file, "rb")
    if not handle then
        return false
    end
    local data = handle:read("*a")
    handle:close()
    local post, post_end
    for t = 0, u16(data, 5) - 1 do
        local record = 13 + t * 16
        if data:sub(record, record + 3) == "post" then
            post = u32(data, record + 8) + 1
            post_end = post + u32(data, record + 12)
        end
    end
    if not post or u32(data, post) ~= 0x00020000 then
        return false
    end
    local count = u16(data, post + 32)
    local indexes = post + 34
    local names, i = {}, indexes + 2 * count
    while i < post_end do
        local length = data:byte(i)
        names[#names + 1] = data:sub(i + 1, i + length)
        i = i + 1 + length
    end
    local map, found = {}, 0
    for glyph = 0, count - 1 do
        local index = u16(data, indexes + 2 * glyph)
        local name = index >= 258 and names[index - 257]
        local digit = name and DIGITS[name:match("^(%a+)%.lf$") or ""]
        if digit and not map[digit] then
            map[digit] = glyph
            found = found + 1
        end
    end
    lining_glyphs[file] = found == 10 and map or false
    return lining_glyphs[file]
end

local lining_faces = setmetatable({}, { __mode = "k" })

--[[--
A face whose glyphs are px tall in the mockups' units. lining: its figures
lining (as tall as capitals) rather than old-style, where the font has them.
]]
function Theme.face(name, px, lining)
    -- Font:getFace scales by Screen:scaleBySize (the screen's shorter side over 600).
    local size = px * 600 * BASE_INV
    local face = Font:getFace(name, size) or Font:getFace(Theme.SANS, size)
    local digits = lining and FONT_FILES[name] and liningGlyphs(FONT_FILES[name])
    if digits then
        local wrapped = lining_faces[face]
        if not wrapped then
            wrapped = setmetatable({ lining = digits }, { __index = face })
            lining_faces[face] = wrapped
        end
        return wrapped
    end
    return face
end

local lining_cache = setmetatable({}, { __mode = "k" })
local glyph_cache = setmetatable({}, { __mode = "k" })
local glyph_cache_bold = setmetatable({}, { __mode = "k" })
local kern_cache = setmetatable({}, { __mode = "k" })
local ascent_cache = setmetatable({}, { __mode = "k" })

local function regularGlyph(face, code, bold)
    local ftsize = face.ftsize
    local store = (bold and not face.is_real_bold) and glyph_cache_bold or glyph_cache
    local cache = store[ftsize]
    if not cache then
        cache = setmetatable({}, { __mode = "v" })
        store[ftsize] = cache
    end
    local glyph = cache[code]
    if not glyph then
        glyph = RenderText:getGlyph(face, code, bold)
        if glyph then
            cache[code] = glyph
        end
    end
    return glyph
end

--- A glyph of a face: its lining figure for a digit, where the face has them.
local function glyphOf(face, code, bold)
    local digits = rawget(face, "lining")
    if digits and code >= 48 and code <= 57 then
        local ftsize = face.ftsize
        local cache = lining_cache[ftsize]
        if not cache then
            cache = {}
            lining_cache[ftsize] = cache
        end
        local glyph = cache[code]
        if not glyph then
            local ok, rendered = pcall(ftsize.renderGlyphByIndex, ftsize, digits[code - 48])
            glyph = ok and rendered or regularGlyph(face, code, bold)
            cache[code] = glyph
        end
        return glyph, true
    end
    return regularGlyph(face, code, bold), false
end

local function kernOf(ftsize, prev, code)
    if prev < 0x300 and code < 0x300 then
        local cache = kern_cache[ftsize]
        if not cache then
            cache = {}
            kern_cache[ftsize] = cache
        end
        local row = cache[prev]
        if not row then
            row = {}
            cache[prev] = row
        end
        local k = row[code]
        if k == nil then
            k = ftsize:getKerning(prev, code)
            row[code] = k
        end
        return k
    end
    return ftsize:getKerning(prev, code)
end

--[[--
A choice among others, as words and not boxes (the windows' choices): the one
chosen in brass and bold, the others in the muted ink. On a screen without
colour, where the brass is black, the chosen one is underlined as well. Centred
in (x, y, w, h). face: its type; bold: the chosen one's (none: face). off: one
that can't be chosen now, faint (the chosen one still bold).
]]
function Theme.choice(bb, x, y, w, h, label, on, face, bold, off)
    local p = Theme.palette()
    local f = on and bold or face
    local tw = math.min(Theme.textWidth(label, f), w - Theme.S(8))
    local tx = x + math.floor((w - tw) / 2)
    local base = y + math.floor(h / 2) + Theme.S(5)
    Theme.text(bb, tx, base, label, f, off and p.field or on and p.brass_ink or p.muted, w - Theme.S(8))
    if on and not off and not Theme.color() then
        Theme.rect(bb, tx, base + Theme.S(6), tw, math.max(2, Theme.S(2)), p.brass)
    end
end

--[[--
A block of choices joined, as the web's (.segmented): one thin rounded edge
round them all, the choices sharing its width, the chosen ones filled. items:
{ label, on, face (its own type; none: face), px (that type's size, to centre
it; none: px), w (its own width; none: an even share) }. off: none can be
chosen now, faint. Returns each choice's box, for its tap.
]]
function Theme.segments(bb, x, y, w, h, items, face, px, off)
    local p = Theme.palette()
    local S_ = Theme.S
    local pad, gap = S_(2), S_(2)
    Theme.border(bb, x, y, w, h, math.max(1, S_(1)), off and p.faint or p.edge, S_(5))
    local n = #items
    local share = math.floor((w - pad * 2 - gap * (n - 1)) / n)
    local boxes = {}
    local cx = x + pad
    for i, item in ipairs(items) do
        local cw = item.w or (i == n and x + w - pad - cx or share)
        if item.on then
            Theme.roundRect(bb, cx, y + pad, cw, h - pad * 2, off and p.faint or p.chosen, S_(3))
        end
        local f = item.face or face
        local tw = math.min(Theme.textWidth(item.label, f), cw - S_(8))
        local base = y + math.floor(h / 2) + S_(math.floor((item.px or px or 15) * 0.36 + 0.5))
        Theme.text(bb, cx + math.floor((cw - tw) / 2), base, item.label, f,
            off and p.field or item.on and p.brass_ink or p.ink, cw - S_(8))
        boxes[i] = { x = cx, y = y, w = cw, h = h }
        cx = cx + cw + gap
    end
    return boxes
end

--- The width a block of choices takes with each as wide as its label and room on both sides (Theme.segments).
function Theme.segmentsWidth(items, face, room)
    local S_ = Theme.S
    local total = S_(2) * 2 + S_(2) * (#items - 1)
    for _, item in ipairs(items) do
        item.w = Theme.textWidth(item.label, item.face or face) + (room or S_(24))
        total = total + item.w
    end
    return total
end

--- A switch, its right end at right and its middle at cy: brass and to the right when on (off: faint, it can't be
--- turned now).
function Theme.switch(bb, right, cy, on, off)
    local p = Theme.palette()
    local w, h = Theme.S(44), Theme.S(24)
    local x, y = right - w, cy - math.floor(h / 2)
    local r = math.floor(h / 2)
    Theme.roundRect(bb, x, y, w, h, off and (on and p.field or p.faint) or on and p.brass or p.track, r)
    Theme.circle(bb, on and x + w - r or x + r, y + r, Theme.S(9), p.bg)
end

--- A section's name over its choices, in the windows: in Cormorant, as the app's titles (off: faint, as its choices).
function Theme.label(bb, x, y, text, max_width, off)
    local p = Theme.palette()
    Theme.text(bb, x, y, text, Theme.face(Theme.SERIF_BOLD, 20), off and p.field or p.ink, max_width)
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

--[[--
A bar with round ends, row by row (KOReader's rounded rectangles come out
pointed when the radius is half the height): both ends round, or only the
right one (left_square).
]]
function Theme.pill(bb, x, y, w, h, color, left_square)
    if w <= 0 or h <= 0 then
        return
    end
    local r = h / 2
    for dy = 0, h - 1 do
        local yy = dy + 0.5 - r
        local inset = math.floor(r - math.sqrt(math.max(0, r * r - yy * yy)) + 0.5)
        inset = math.min(inset, math.floor(w / 2))
        local left = left_square and 0 or inset
        Theme.rect(bb, x + left, y + dy, w - left - inset, 1, color)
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

--- Decodes the next UTF-8 codepoint starting at byte i (1-based) in text of length n.
local function nextCodepoint(text, i, n)
    local c = text:byte(i)
    if c < 0x80 then
        return c, i + 1
    elseif c < 0xE0 and i + 1 <= n then
        return band(c, 0x1F) * 64 + band(text:byte(i + 1), 0x3F), i + 2
    elseif c < 0xF0 and i + 2 <= n then
        return band(c, 0x0F) * 4096 + band(text:byte(i + 1), 0x3F) * 64 + band(text:byte(i + 2), 0x3F), i + 3
    elseif i + 3 <= n then
        return band(c, 0x07) * 262144 + band(text:byte(i + 1), 0x3F) * 4096
            + band(text:byte(i + 2), 0x3F) * 64 + band(text:byte(i + 3), 0x3F), i + 4
    end
    return c, i + 1
end

--- The width of text in a face.
function Theme.textWidth(text, face, bold)
    if not text or text == "" then
        return 0
    end
    local ftsize = face.ftsize
    local width, prev = 0, 0
    local i, n = 1, #text
    while i <= n do
        local code
        code, i = nextCodepoint(text, i, n)
        local glyph, figure = glyphOf(face, code, bold)
        if glyph then
            if prev ~= 0 and not figure then
                width = width + kernOf(ftsize, prev, code)
            end
            width = width + glyph.ax
            prev = figure and 0 or code
        end
    end
    return width
end

local ELLIPSIS_CODE = 0x2026

--- Text cut to max_width with an ellipsis.
function Theme.fit(text, face, max_width, bold)
    if not text or text == "" then
        return ""
    end
    local ftsize = face.ftsize
    local eg = glyphOf(face, ELLIPSIS_CODE, bold)
    local limit = max_width - (eg and eg.ax or 0)
    local pen_x, prev = 0, 0
    local fit_end = 0
    local i, n = 1, #text
    while i <= n do
        local code, next_i = nextCodepoint(text, i, n)
        local glyph, figure = glyphOf(face, code, bold)
        if glyph then
            if prev ~= 0 and not figure then
                pen_x = pen_x + kernOf(ftsize, prev, code)
            end
            pen_x = pen_x + glyph.ax
            if pen_x <= limit then
                fit_end = next_i - 1
            elseif pen_x > max_width then
                return text:sub(1, fit_end) .. "…"
            end
            prev = figure and 0 or code
        end
        i = next_i
    end
    return text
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
    local ftsize = face.ftsize
    local pen_x, prev = 0, 0
    local i, n = 1, #text
    while i <= n do
        local code
        code, i = nextCodepoint(text, i, n)
        local glyph, figure = glyphOf(face, code, bold)
        if glyph then
            if prev ~= 0 and not figure then
                pen_x = pen_x + kernOf(ftsize, prev, code)
            end
            local gbb = glyph.bb
            if rgb_color then
                bb:colorblitFromRGB32(gbb, x + pen_x + glyph.l, baseline - glyph.t, 0, 0, gbb:getWidth(), gbb:getHeight(), color)
            else
                bb:colorblitFrom(gbb, x + pen_x + glyph.l, baseline - glyph.t, 0, 0, gbb:getWidth(), gbb:getHeight(), color)
            end
            pen_x = pen_x + glyph.ax
            prev = figure and 0 or code
        end
    end
    return pen_x
end

--- From the top of a face's line box to its baseline, in pixels.
function Theme.ascent(face)
    local ftsize = face.ftsize
    local cached = ascent_cache[ftsize]
    if cached then
        return cached
    end
    local _, ascender = ftsize:getHeightAndAscender()
    cached = floor(ascender + 0.5)
    ascent_cache[ftsize] = cached
    return cached
end

--- The height of a line of a face (its line box).
function Theme.lineHeight(face, factor)
    return floor(face.size * (factor or 1.3) + 0.5)
end

-- Chinese and Japanese have no spaces: a line may break between any two of their characters, except
-- before a closing mark or a small kana (、。」っー…) and after an opening one (「（), as books there do.
local function isCJK(code)
    return (code >= 0x3000 and code <= 0x30FF) or (code >= 0x31F0 and code <= 0x31FF)
        or (code >= 0x3400 and code <= 0x4DBF) or (code >= 0x4E00 and code <= 0x9FFF)
        or (code >= 0xF900 and code <= 0xFAFF) or (code >= 0xFF00 and code <= 0xFFEF)
        or (code >= 0x20000 and code <= 0x2FA1F)
end

local function codeSet(text)
    local set, i, n = {}, 1, #text
    while i <= n do
        local code
        code, i = nextCodepoint(text, i, n)
        set[code] = true
    end
    return set
end

local NO_START = codeSet("、。，．・：；？！」』）】〕〉》〙〗〟’”ーゝゞヽヾ々〻ぁぃぅぇぉっゃゅょゎゕゖァィゥェォッャュョヮヵヶ…‥！），．：；？］｝｣､。)]},.;:!?%")
local NO_END = codeSet("「『（【〔〈《〘〖〝‘“（［｛｢")

--[[--
The pieces a line can break between: the words between spaces, and each character of Chinese and
Japanese (with the marks that may not start or end a line kept on their side). Each piece says
whether a space came before it.
]]
function Theme.pieces(text)
    local out = {}
    local piece, space, glue, cjk = nil, false, false, false
    local i, n = 1, #text
    while i <= n do
        local code, j = nextCodepoint(text, i, n)
        local char = text:sub(i, j - 1)
        if code == 32 or code == 9 or code == 10 or code == 13 then
            if piece then
                out[#out + 1] = { text = piece, space = space }
                piece = nil
            end
            space, glue = #out > 0, false
        else
            local this_cjk = isCJK(code)
            if piece and (glue or NO_START[code] or (not this_cjk and not cjk)) then
                piece = piece .. char
            else
                if piece then
                    out[#out + 1] = { text = piece, space = space }
                    space = false
                end
                piece = char
            end
            glue, cjk = NO_END[code] or false, this_cjk
        end
        i = j
    end
    if piece then
        out[#out + 1] = { text = piece, space = space }
    end
    return out
end

local function joined(pieces, from, to)
    local parts = {}
    for k = from, to do
        parts[#parts + 1] = (k > from and pieces[k].space and " " or "") .. pieces[k].text
    end
    return table.concat(parts)
end

--[[--
Text broken into lines no wider than width, at spaces and, in Chinese and Japanese, between
characters (no hyphenation). A last line of one short piece takes the piece before it along, so no
paragraph ends on a word alone. max_lines cuts the rest with an ellipsis.
]]
function Theme.wrap(text, face, width, max_lines, bold)
    local pieces = Theme.pieces(text)
    local count = #pieces
    if count == 0 then
        return {}
    end
    if count == 1 then
        return { pieces[1].text }
    end
    local space = Theme.textWidth(" ", face, bold)
    local lines = {} -- each line: the first and last piece
    local first, line_width = nil, 0
    for idx = 1, count do
        local piece = pieces[idx]
        local w = Theme.textWidth(piece.text, face, bold)
        local gap = piece.space and space or 0
        if not first then
            first, line_width = idx, w
        elseif line_width + gap + w <= width then
            line_width = line_width + gap + w
        else
            lines[#lines + 1] = { first, idx - 1 }
            if max_lines and #lines == max_lines then
                local rest = joined(pieces, first, count)
                local cut = Theme.fit(rest, face, width, bold)
                local out = {}
                for k = 1, max_lines - 1 do
                    out[k] = joined(pieces, lines[k][1], lines[k][2])
                end
                out[max_lines] = cut == rest and rest .. "…" or cut
                return out
            end
            first, line_width = idx, w
        end
    end
    lines[#lines + 1] = { first, count }
    local n = #lines
    if n >= 2 and lines[n][1] == lines[n][2] then
        local above = lines[n - 1]
        -- A piece goes down only when the line above keeps two: "O / Primeiro Mapa" is no better.
        if above[2] - above[1] >= 2 and Theme.textWidth(joined(pieces, above[2], count), face, bold) <= width then
            above[2] = above[2] - 1
            lines[n][1] = lines[n][1] - 1
        end
    end
    local out = {}
    for k, line in ipairs(lines) do
        out[k] = joined(pieces, line[1], line[2])
    end
    return out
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

--[[--
A progress along the header's rule (Theme.rule at y), from the left to the
fraction of the width: a line that parts at the diamond, follows both its
sides and meets again past it, never over it.
]]
function Theme.ruleProgress(bb, y, fraction, color)
    local w = bb:getWidth()
    local stop = math.floor(w * math.max(0, math.min(1, fraction)))
    if stop <= 0 then
        return
    end
    color = color or Theme.palette().brass
    local cx = math.floor(w / 2)
    local t = math.max(1, S(1))
    local thick = math.max(t + 1, S(2))
    local out = thick - t
    local r = S(6.4)
    -- Pixels x0..x1 of row y0 (h tall), only those before the stop.
    local function span(x0, x1, y0, h)
        x1 = math.min(x1, stop - 1)
        if x1 >= x0 then
            Theme.rect(bb, x0, y0, x1 - x0 + 1, h, color)
        end
    end
    -- Along the rule, the line as thick as before, its hairline at the bottom.
    span(0, cx - r - 1, y - out, thick)
    for dy = -r, r do
        local side = r - math.abs(dy)
        -- Both sides of the diamond, each over its hairline and out of it.
        span(cx - side - out, cx - side + t - 1, y + dy, 1)
        span(cx + side - t + 1, cx + side + out, y + dy, 1)
    end
    span(cx + r + 1, w - 1, y - out, thick)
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
key: names the drawing (with its colours and size) in the cache. svg: the SVG
string, or a function that returns it (called only on a cache miss).
]]
function Theme.svg(key, svg, w, h)
    local name = key .. "-" .. w .. "x" .. h
    local cached = shape_cache[name]
    if cached then
        return cached
    end
    local dir = Paths.cache("shapes")
    if lfs.attributes(dir, "mode") ~= "directory" then
        util.makePath(dir)
    end
    local file = dir .. "/" .. name:gsub("[^%w%-]", "_") .. ".svg"
    if type(svg) == "function" then
        svg = svg()
    end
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
