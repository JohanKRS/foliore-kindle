--[[--
Each book's colour, for the spines on the statistics' shelf and the dots of
the years of publication, as the web finds it: the colour that covers most of
its cover (the fullest bucket of a small copy, averaged), or its drawn cover's
colour while it has none. Measured once per cover and kept on the Kindle.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Paths = require("foliore/paths")
local Store = require("foliore/store")
local UIManager = require("ui/uimanager")
local dump = require("dump")
local util = require("util")

local Tones = {}

-- The drawn covers' colours (the web's .cover.placeholder.tone-N).
local TONES = { "#a87335", "#4f6b58", "#9a5b43", "#4d5f78", "#6f5470" }

local saved

local function file()
    return Paths.cache("tones.lua")
end

local function load()
    if saved then
        return saved
    end
    local ok, loaded = pcall(dofile, file())
    saved = ok and type(loaded) == "table" and loaded or {}
    return saved
end

local save_pending = false

local function save()
    if save_pending then
        return
    end
    save_pending = true
    UIManager:scheduleIn(2, function()
        save_pending = false
        util.writeToFile("return " .. dump(saved, nil, true) .. "\n", file(), true)
    end)
end

--- The code points of a text (UTF-8).
local function codepoints(text)
    local codes = {}
    for char in tostring(text):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local c, n = char:byte(1), #char
        local code = c
        if n == 2 then
            code = (c % 32) * 64 + (char:byte(2) % 64)
        elseif n == 3 then
            code = (c % 16) * 4096 + (char:byte(2) % 64) * 64 + (char:byte(3) % 64)
        elseif n >= 4 then
            code = (c % 8) * 262144 + (char:byte(2) % 64) * 4096 + (char:byte(3) % 64) * 64 + (char:byte(4) % 64)
        end
        codes[#codes + 1] = code
    end
    return codes
end

--- The drawn cover's colour of a book: one of five, by its id (the web's placeholderTone).
function Tones.placeholder(id)
    local hash = 0
    for _, code in ipairs(codepoints(id)) do
        hash = (hash * 31 + code) % 4294967296
    end
    return TONES[hash % 5 + 1]
end

--- A stable small number from a text, for each spine's own width and place (the web's wobble).
function Tones.wobble(text, range)
    local hash = 7
    for _, code in ipairs(codepoints(text)) do
        hash = (hash * 33 + code) % 4294967296
    end
    return (hash % 1000) / 1000 * range
end

--- The colour that covers most of an image: its fullest bucket of a 24 × 36 copy, averaged.
local function dominant(path)
    local RenderImage = require("ui/renderimage")
    local ok, image = pcall(RenderImage.renderImageFile, RenderImage, path, false, 24, 36)
    if not ok or not image then
        return nil
    end
    local buckets, best = {}, nil
    for y = 0, image:getHeight() - 1 do
        for x = 0, image:getWidth() - 1 do
            local c = image:getPixel(x, y):getColorRGB32()
            local key = math.floor(c.r / 16) * 256 + math.floor(c.g / 16) * 16 + math.floor(c.b / 16)
            local bucket = buckets[key]
            if not bucket then
                bucket = { 0, 0, 0, 0 }
                buckets[key] = bucket
            end
            bucket[1], bucket[2], bucket[3], bucket[4] = bucket[1] + c.r, bucket[2] + c.g, bucket[3] + c.b, bucket[4] + 1
            if not best or bucket[4] > best[4] then
                best = bucket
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
