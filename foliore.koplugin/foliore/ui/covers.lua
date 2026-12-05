--[[--
The covers as the screens paint them: each one decoded once at the size it is
shown and kept for the next paints (the last few dozen), its proportions read
from the file's header without decoding it, and a drawn cover for the books
whose image has not come yet.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Paths = require("foliore/paths")
local RenderImage = require("ui/renderimage")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local ffi = require("ffi")

local Covers = {}

-- Three pages of the library at the medium size, the one shown and the next ones decoded ahead.
local MAX = 54
local cache, order = {}, {}
local ratios = {}

local function remember(key, bb)
    cache[key] = bb
    order[#order + 1] = key
    while #order > MAX do
        local old = table.remove(order, 1)
        if cache[old] then
            cache[old]:free()
            cache[old] = nil
        end
    end
end

--- Forgets the decoded covers (memory is short, or the files changed).
function Covers.forget(id)
    for i = #order, 1, -1 do
        local key = order[i]
        if not id or key:sub(1, #id + 1) == id .. "|" then
            if cache[key] then
                cache[key]:free()
                cache[key] = nil
            end
            table.remove(order, i)
        end
    end
    if id then
        ratios[id .. "|0"], ratios[id .. "|1"] = nil, nil
    else
        ratios = {}
    end
end

local function u16(data, i)
    return data:byte(i) * 256 + data:byte(i + 1)
end

local function u32(data, i)
    return ((data:byte(i) * 256 + data:byte(i + 1)) * 256 + data:byte(i + 2)) * 256 + data:byte(i + 3)
end

--- An image file's width and height, from its header (JPEG, PNG), or nil.
function Covers.size(path)
    local file = io.open(path, "rb")
    if not file then
        return nil
    end
    local data = file:read(65536) or ""
    file:close()
    if data:sub(1, 8) == "\137PNG\r\n\26\n" and #data >= 24 then
        return u32(data, 17), u32(data, 21)
    end
    if data:byte(1) == 0xFF and data:byte(2) == 0xD8 then
        local i = 3
        while i + 8 < #data do
            if data:byte(i) ~= 0xFF then
                return nil
            end
            local marker = data:byte(i + 1)
            local length = u16(data, i + 2)
            if marker >= 0xC0 and marker <= 0xCF and marker ~= 0xC4 and marker ~= 0xC8 and marker ~= 0xCC then
                return u16(data, i + 7), u16(data, i + 5)
            end
            i = i + 2 + length
        end
    end
    return nil
end

--[[--
A book's cover height over width: from its file when it is here, 1.5 (2:3,
the drawn cover's) otherwise. Kept between square and 5:8.
]]
function Covers.ratio(id, full)
    local key = id .. "|" .. (full and 1 or 0)
    if ratios[key] then
        return ratios[key]
    end
    local path = Paths.cover(id, full)
    local ratio = 1.5
    if Paths.exists(path) then
        local w, h = Covers.size(path)
        if w and h and w > 0 then
            ratio = math.max(1, math.min(1.6, h / w))
        end
        ratios[key] = ratio
    end
    return ratio
end

-- How much more colour a cover gets on a colour screen: the Kaleido panel mutes
-- what it shows, and the Kindle's own library brightens its covers the same way.
local VIVID = 1.3

--- Gives a decoded cover more colour, in place (RGB images only).
local function vivid(bb)
    local kind = bb:getType()
    local size = kind == Blitbuffer.TYPE_BBRGB32 and 4 or kind == Blitbuffer.TYPE_BBRGB24 and 3 or nil
    if not size then
        return
    end
    local data = ffi.cast("uint8_t*", bb.data)
    local stride = tonumber(bb.stride)
    local floor = math.floor
    for y = 0, bb:getHeight() - 1 do
        local row = y * stride
        for x = 0, bb:getWidth() - 1 do
            local i = row + x * size
            local r, g, b = data[i], data[i + 1], data[i + 2]
            local l = 0.299 * r + 0.587 * g + 0.114 * b
            r, g, b = l + (r - l) * VIVID, l + (g - l) * VIVID, l + (b - l) * VIVID
            data[i] = r < 0 and 0 or r > 255 and 255 or floor(r + 0.5)
            data[i + 1] = g < 0 and 0 or g > 255 and 255 or floor(g + 0.5)
            data[i + 2] = b < 0 and 0 or b > 255 and 255 or floor(b + 0.5)
        end
    end
end

--- The cover as a blitbuffer w × h, or nil when it isn't here.
function Covers.get(id, w, h, full)
    local path = Paths.cover(id, full)
    local version = Store.have(id)[full and "coverFull" or "cover"] or ""
    local key = id .. "|" .. (full and "F" or "T") .. version .. "|" .. w .. "x" .. h
    local bb = cache[key]
    if bb then
        return bb
    end
    if not Paths.exists(path) then
        return nil
    end
    local ok, image = pcall(RenderImage.renderImageFile, RenderImage, path, false)
    if not ok or not image then
        return nil
    end
    bb = RenderImage:scaleBlitBuffer(image, w, h, true)
    if Theme.color() then
        vivid(bb)
    end
    remember(key, bb)
    return bb
end

--- Paints the round corners of a box in the background colour (over an image's square ones).
function Covers.corners(bb, x, y, w, h, r, color)
    if r < 2 then
        return
    end
    for dy = 0, r - 1 do
        local yy = r - dy - 0.5
        local inset = math.floor(r - math.sqrt(math.max(0, r * r - yy * yy)) + 0.5)
        if inset > 0 then
            Theme.rect(bb, x, y + dy, inset, 1, color)
            Theme.rect(bb, x + w - inset, y + dy, inset, 1, color)
            Theme.rect(bb, x, y + h - 1 - dy, inset, 1, color)
            Theme.rect(bb, x + w - inset, y + h - 1 - dy, inset, 1, color)
        end
    end
end

--- A drawn cover: the title and the author in a frame, for a book whose image has not come.
function Covers.placeholder(bb, book, x, y, w, h)
    local p = Theme.palette()
    Theme.rect(bb, x, y, w, h, p.placeholder)
    local inset = math.floor(w * 0.07 + 0.5)
    Theme.border(bb, x + inset, y + inset, w - 2 * inset, h - 2 * inset, math.max(1, Theme.S(1)), p.line, 0)
    local scale = w / Theme.S(160)
    local face = Theme.face(Theme.SERIF, 17 * scale)
    local lines = Theme.wrap(book.title or "", face, w - 4 * inset, 3)
    local line_h = Theme.lineHeight(face, 1.15)
    local ty = y + math.floor(h * 0.22) + Theme.ascent(face)
    for _, line in ipairs(lines) do
        local lw = Theme.textWidth(line, face)
        Theme.text(bb, x + math.floor((w - lw) / 2), ty, line, face, p.muted)
        ty = ty + line_h
    end
    local author = book.authors and book.authors[1]
    if author then
        local af = Theme.face(Theme.SERIF, 11 * scale)
        local text = Theme.fit(author, af, w - 4 * inset)
        local aw = Theme.textWidth(text, af)
        Theme.text(bb, x + math.floor((w - aw) / 2), y + h - inset - Theme.S(10 * scale), text, af, p.muted)
    end
end

--[[--
Paints a book's cover in the box (x, y, w, h): its image, or the drawn one,
with round corners on bg.
]]
function Covers.paint(bb, book, x, y, w, h, full, radius)
    local p = Theme.palette()
    local image = Covers.get(book.id, w, h, full)
    if not image and full then
        image = Covers.get(book.id, w, h, false)
    end
    if image then
        bb:blitFrom(image, x, y, 0, 0, image:getWidth(), image:getHeight())
    else
        Covers.placeholder(bb, book, x, y, w, h)
    end
    Covers.corners(bb, x, y, w, h, radius or Theme.S(4), p.bg)
    return image ~= nil
end

return Covers
