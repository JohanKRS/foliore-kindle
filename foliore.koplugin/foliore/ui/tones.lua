--[[--
Each book's colour, for the spines on the statistics' shelf and the dots of
the years of publication, as the web finds it: the colour that covers most of
its cover (the fullest bucket of a small copy, averaged), or its drawn cover's
colour while it has none. Measured once per cover and kept on the Kindle.
]]
local bit = require("bit")
local Blitbuffer = require("ffi/blitbuffer")
local Paths = require("foliore/paths")
local Store = require("foliore/store")
local UIManager = require("ui/uimanager")
local ffi = require("ffi")

local rshift = bit.rshift

local Tones = {}

-- The drawn covers' colours (the web's .cover.placeholder.tone-N).
local TONES = { "#a87335", "#4f6b58", "#9a5b43", "#4d5f78", "#6f5470" }

local function load()
    local tones = Store.get("cover_tones")
    if not tones then
        tones = {}
        Store.set("cover_tones", tones)
    end
    return tones
end

local save_pending = false
local function save()
    if save_pending then return end
    save_pending = true
    UIManager:scheduleIn(2, function()
        save_pending = false
        Store.save()
    end)
end

--- Hashes the UTF-8 code points of text without allocating a table.
local function hashCodepoints(text, seed, mult)
    local s = tostring(text)
    local hash, i, n = seed, 1, #s
    while i <= n do
        local c = s:byte(i)
        local code, step
        if c < 0x80 then
            code, step = c, 1
        elseif c < 0xE0 then
            local b2 = s:byte(i + 1)
            if b2 then
                code, step = (c % 32) * 64 + (b2 % 64), 2
            else
                code, step = c, 1
            end
        elseif c < 0xF0 then
            local b2, b3 = s:byte(i + 1, i + 2)
            if b3 then
                code, step = (c % 16) * 4096 + (b2 % 64) * 64 + (b3 % 64), 3
            else
                code, step = c, 1
            end
        else
            local b2, b3, b4 = s:byte(i + 1, i + 3)
            if b4 then
                code, step = (c % 8) * 262144 + (b2 % 64) * 4096 + (b3 % 64) * 64 + (b4 % 64), 4
            else
                code, step = c, 1
            end
        end
        hash = (hash * mult + code) % 4294967296
        i = i + step
    end
    return hash
end

--- The drawn cover's colour of a book: one of five, by its id (the web's placeholderTone).
function Tones.placeholder(id)
    return TONES[hashCodepoints(id, 0, 31) % 5 + 1]
end

--- A stable small number from a text, for each spine's own width and place (the web's wobble).
function Tones.wobble(text, range)
    return (hashCodepoints(text, 7, 33) % 1000) / 1000 * range
end

--- The colour that covers most of an image: its fullest bucket of a 24 × 36 copy, averaged.
local function dominant(path)
    local RenderImage = require("ui/renderimage")
    local ok, image = pcall(RenderImage.renderImageFile, RenderImage, path, false, 24, 36)
    if not ok or not image then
        return nil
    end
    local w, h = image:getWidth(), image:getHeight()
    local kind = image:getType()
    local size = kind == Blitbuffer.TYPE_BBRGB32 and 4 or kind == Blitbuffer.TYPE_BBRGB24 and 3
        or kind == Blitbuffer.TYPE_BB8 and 1 or nil
    local buckets, best = {}, nil
    local function add(r, g, b)
        local key = rshift(r, 4) * 256 + rshift(g, 4) * 16 + rshift(b, 4)
        local bucket = buckets[key]
        if not bucket then
            bucket = { 0, 0, 0, 0 }
            buckets[key] = bucket
        end
        bucket[1], bucket[2], bucket[3], bucket[4] = bucket[1] + r, bucket[2] + g, bucket[3] + b, bucket[4] + 1
        if not best or bucket[4] > best[4] then
            best = bucket
        end
    end
    if size and image.data then
        local data = ffi.cast("uint8_t*", image.data)
        local stride = tonumber(image.stride)
        if size == 1 then
            for y = 0, h - 1 do
                local row = y * stride
                for i = row, row + w - 1 do
                    local g = data[i]
                    add(g, g, g)
                end
            end
        else
            local row_bytes = w * size
            for y = 0, h - 1 do
                local row = y * stride
                for i = row, row + row_bytes - 1, size do
                    add(data[i], data[i + 1], data[i + 2])
                end
            end
        end
    else
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local c = image:getPixel(x, y):getColorRGB32()
                add(c.r, c.g, c.b)
            end
        end
    end
    image:free()
    if not best then
        return nil
    end
    return string.format("#%02x%02x%02x", math.floor(best[1] / best[4] + 0.5),
        math.floor(best[2] / best[4] + 0.5), math.floor(best[3] / best[4] + 0.5))
end

--- A book's colour, as "#rrggbb": its cover's once measured, else its drawn cover's.
function Tones.hex(book)
    local known = book.cover and load()[book.cover]
    return known or Tones.placeholder(book.id)
end

--[[--
Measures the covers not measured yet, a few at a time between the screen's
own work; done() runs once they are all measured, when any colour was found
(one repaint, not one per cover, on e-ink). Returns a function that stops it.
]]
function Tones.measure(books, done)
    local tones = load()
    local missing = {}
    for _, book in ipairs(books) do
        if book.cover and not tones[book.cover] and Store.have(book.id).cover then
            missing[#missing + 1] = book
        end
    end
    local alive, next_one, found = true, 1, false
    local function work()
        if not alive then
            return
        end
        for _ = 1, 3 do
            local book = missing[next_one]
            if not book then
                break
            end
            next_one = next_one + 1
            local path = Paths.cover(book.id, false)
            if Paths.exists(path) then
                local hex = dominant(path)
                if hex then
                    tones[book.cover] = hex
                    found = true
                end
            end
        end
        if next_one <= #missing then
            UIManager:scheduleIn(0.1, work)
        elseif found then
            save()
            done()
        end
    end
    if #missing > 0 then
        UIManager:scheduleIn(0.5, work)
    end
    return function()
        alive = false
    end
end

--- A colour "#rrggbb" for this screen: itself on a colour screen, its grey elsewhere.
function Tones.color(hex, color_screen)
    local r, g, b = tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
    if color_screen then
        return Blitbuffer.ColorRGB32(r, g, b, 0xFF)
    end
    return Blitbuffer.Color8(math.floor(0.299 * r + 0.587 * g + 0.114 * b + 0.5))
end

--- Two colours "#rrggbb" mixed: t of b over a.
function Tones.mix(a, b, t)
    local function channel(i)
        local x, y = tonumber(a:sub(i, i + 1), 16), tonumber(b:sub(i, i + 1), 16)
        return math.floor(x + (y - x) * t + 0.5)
    end
    return string.format("#%02x%02x%02x", channel(2), channel(4), channel(6))
end

return Tones
