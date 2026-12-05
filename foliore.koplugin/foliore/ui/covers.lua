--[[--
The covers as the screens paint them: each one decoded once at the size it is
shown and kept for the next paints (the last few dozen), its proportions read
from the file's header without decoding it, and a drawn cover for the books
whose image has not come yet.
]]
local bit = require("bit")
local Blitbuffer = require("ffi/blitbuffer")
local Paths = require("foliore/paths")
local RenderImage = require("ui/renderimage")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local ffi = require("ffi")

local floor, min, max, sqrt = math.floor, math.min, math.max, math.sqrt
local rshift = bit.rshift

local Covers = {}

-- Byte-budgeted LRU cache: ~32 MB on colour screens (~58 medium covers + small thumbs),
-- ~16 MB on greyscale screens (~85 medium covers), so small covers never evict grid covers.
local MAX_ENTRIES = 160
local cache = {}
local head, tail -- doubly-linked LRU: head = oldest, tail = newest
local total_bytes, total_entries = 0, 0
local dims = {}

local function maxBytes()
    return Theme.color() and (32 * 1024 * 1024) or (16 * 1024 * 1024)
end

local function unlink(node)
    if node.prev then
        node.prev.next = node.next
    else
        head = node.next
    end
    if node.next then
        node.next.prev = node.prev
    else
        tail = node.prev
    end
    node.prev, node.next = nil, nil
end

local function appendTail(node)
    node.prev = tail
    node.next = nil
    if tail then
        tail.next = node
    else
        head = node
    end
    tail = node
end

local function touch(node)
    if node ~= tail then
        unlink(node)
        appendTail(node)
    end
end

local function evict(node)
    unlink(node)
    cache[node.key] = nil
    total_bytes = total_bytes - node.bytes
    total_entries = total_entries - 1
    if node.bb then
        node.bb:free()
        node.bb = nil
    end
end

local function remember(key, bb)
    local existing = cache[key]
    if existing then
        evict(existing)
    end
    local bytes = tonumber(bb.stride) * bb:getHeight()
    local node = { key = key, bb = bb, bytes = bytes }
    cache[key] = node
    appendTail(node)
    total_bytes = total_bytes + bytes
    total_entries = total_entries + 1
    local limit = maxBytes()
    while head and head ~= node and (total_bytes > limit or total_entries > MAX_ENTRIES) do
        evict(head)
    end
end

--- Forgets decoded covers (memory is short, or files changed). Keeps ratios/sizes unless id or drop_meta is set.
function Covers.forget(id, drop_meta)
    if not id then
        local node = head
        while node do
            local nxt = node.next
            if node.bb then
                node.bb:free()
                node.bb = nil
            end
            node = nxt
        end
        cache, head, tail, total_bytes, total_entries = {}, nil, nil, 0, 0
        if drop_meta then
            dims = {}
        end
        return
    end
    local prefix = id .. "|"
    local node = head
    while node do
        local nxt = node.next
        if node.key:sub(1, #prefix) == prefix then
            evict(node)
        end
        node = nxt
    end
    for k in pairs(dims) do
        if k:sub(1, #prefix) == prefix then
            dims[k] = nil
        end
    end
    local have = Store.load().have[id]
    if have then
        have.coverSize, have.coverFullSize = nil, nil
    end
end

local function u16(data, i)
    return data:byte(i) * 256 + data:byte(i + 1)
end

local function u32(data, i)
    return ((data:byte(i) * 256 + data:byte(i + 1)) * 256 + data:byte(i + 2)) * 256 + data:byte(i + 3)
end

local function parseSize(data)
    if data:sub(1, 8) == "\137PNG\r\n\26\n" and #data >= 24 then
        return u32(data, 17), u32(data, 21), true
    end
    if data:byte(1) == 0xFF and data:byte(2) == 0xD8 then
        local i, len = 3, #data
        while i + 8 < len do
            if data:byte(i) ~= 0xFF then
                return nil, nil, true
            end
            local marker = data:byte(i + 1)
            local length = u16(data, i + 2)
            if marker >= 0xC0 and marker <= 0xCF and marker ~= 0xC4 and marker ~= 0xC8 and marker ~= 0xCC then
                return u16(data, i + 7), u16(data, i + 5), true
            end
            i = i + 2 + length
        end
        return nil, nil, false
    end
    return nil, nil, true
end

--- An image file's width and height, from its header (JPEG, PNG), or nil.
function Covers.size(path)
    local file = io.open(path, "rb")
    if not file then
        return nil
    end
    -- Most thumbnails and PNGs put their header in the first few hundred bytes; read 4 KB first.
    local data = file:read(4096) or ""
    local w, h, done = parseSize(data)
    if not done and #data == 4096 then
        local more = file:read(61440)
        if more and more ~= "" then
            w, h = parseSize(data .. more)
        end
    end
    file:close()
    return w, h
end

--- A book's cover pixel dimensions (w, h) and clamped ratio, cached by version.
function Covers.dimensions(id, full)
    local have = Store.have(id)
    local version = have[full and "coverFull" or "cover"] or ""
    local key = id .. "|" .. (full and "F" or "T") .. version
    local entry = dims[key]
    if entry then
        return entry[1], entry[2], entry[3]
    end
    local field = full and "coverFullSize" or "coverSize"
    local saved = version ~= "" and have[field]
    if type(saved) == "table" and saved[1] == version and type(saved[2]) == "number" and type(saved[3]) == "number" and saved[2] > 0 then
        local ratio = max(1, min(1.6, saved[3] / saved[2]))
        dims[key] = { saved[2], saved[3], ratio }
        return saved[2], saved[3], ratio
    end
    local path = Paths.cover(id, full)
    if Paths.exists(path) then
        local w, h = Covers.size(path)
        local ratio = 1.5
        if w and h and w > 0 then
            ratio = max(1, min(1.6, h / w))
            if version ~= "" then
                have[field] = { version, w, h }
            end
        end
        dims[key] = { w, h, ratio }
        return w, h, ratio
    end
    return nil, nil, 1.5
end

--[[--
A book's cover height over width: from its file when it is here, 1.5 (2:3,
the drawn cover's) otherwise. Kept between square and 5:8.
]]
function Covers.ratio(id, full)
    local _, _, ratio = Covers.dimensions(id, full)
    return ratio
end

-- How much more colour a cover gets on a colour screen: the Kaleido panel mutes
-- what it shows, and the Kindle's own library brightens its covers the same way.
local VIVID = 1.3
local VIVID_BASE = 128 * 65536 + 32768
local vivid_clamp = ffi.new("uint8_t[512]")
local vivid_v = ffi.new("int32_t[256]")
local vivid_r = ffi.new("int32_t[256]")
local vivid_g = ffi.new("int32_t[256]")
local vivid_b = ffi.new("int32_t[256]")
for k = 0, 511 do
    local v = k - 128
    vivid_clamp[k] = v < 0 and 0 or v > 255 and 255 or v
end
for k = 0, 255 do
    vivid_v[k] = floor(k * VIVID * 65536 + 0.5)
    vivid_r[k] = floor(k * 0.299 * (VIVID - 1) * 65536 + 0.5)
    vivid_g[k] = floor(k * 0.587 * (VIVID - 1) * 65536 + 0.5)
    vivid_b[k] = floor(k * 0.114 * (VIVID - 1) * 65536 + 0.5)
end

--- Gives a decoded cover more colour, in place (RGB images only).
local function vivid(bb)
    local kind = bb:getType()
    local size = kind == Blitbuffer.TYPE_BBRGB32 and 4 or kind == Blitbuffer.TYPE_BBRGB24 and 3 or nil
    if not size then
        return
    end
    local data = ffi.cast("uint8_t*", bb.data)
    local w, h = bb:getWidth(), bb:getHeight()
    local stride = tonumber(bb.stride)
    local row_bytes = w * size
    if stride == row_bytes then
        for i = 0, h * row_bytes - 1, size do
            local r, g, b = data[i], data[i + 1], data[i + 2]
            local base = VIVID_BASE - vivid_r[r] - vivid_g[g] - vivid_b[b]
            data[i] = vivid_clamp[rshift(vivid_v[r] + base, 16)]
            data[i + 1] = vivid_clamp[rshift(vivid_v[g] + base, 16)]
            data[i + 2] = vivid_clamp[rshift(vivid_v[b] + base, 16)]
        end
    else
        for y = 0, h - 1 do
            local row = y * stride
            for i = row, row + row_bytes - 1, size do
                local r, g, b = data[i], data[i + 1], data[i + 2]
                local base = VIVID_BASE - vivid_r[r] - vivid_g[g] - vivid_b[b]
                data[i] = vivid_clamp[rshift(vivid_v[r] + base, 16)]
                data[i + 1] = vivid_clamp[rshift(vivid_v[g] + base, 16)]
                data[i + 2] = vivid_clamp[rshift(vivid_v[b] + base, 16)]
            end
        end
    end
end

local function cacheKey(id, w, h, full)
    local version = Store.have(id)[full and "coverFull" or "cover"] or ""
    return id .. "|" .. (full and "F" or "T") .. version .. "|" .. w .. "x" .. h
end

--- Whether a cover at w × h is already decoded in memory.
function Covers.has(id, w, h, full)
    return cache[cacheKey(id, w, h, full)] ~= nil
end

--- The cover as a blitbuffer w × h, or nil when it isn't here.
function Covers.get(id, w, h, full)
    local key = cacheKey(id, w, h, full)
    local node = cache[key]
    if node then
        touch(node)
        return node.bb
    end
    local path = Paths.cover(id, full)
    if not Paths.exists(path) then
        return nil
    end
    local ok, bb = pcall(RenderImage.renderImageFile, RenderImage, path, false, w, h)
    if not ok or not bb then
        return nil
    end
    if bb:getWidth() ~= w or bb:getHeight() ~= h then
        bb = RenderImage:scaleBlitBuffer(bb, w, h, true)
    end
    if Theme.color() then
        vivid(bb)
    end
    remember(key, bb)
    return bb
end

local corner_insets = {}

--- Paints the round corners of a box in the background colour (over an image's square ones).
function Covers.corners(bb, x, y, w, h, r, color)
    if r < 2 then
        return
    end
    local insets = corner_insets[r]
    if not insets then
        insets = {}
        local rr = r * r
        for dy = 0, r - 1 do
            local yy = r - dy - 0.5
            local inset = floor(r - sqrt(max(0, rr - yy * yy)) + 0.5)
            if inset > 0 then
                insets[#insets + 1] = { dy, inset }
            end
        end
        corner_insets[r] = insets
    end
    for i = 1, #insets do
        local dy, inset = insets[i][1], insets[i][2]
        Theme.rect(bb, x, y + dy, inset, 1, color)
        Theme.rect(bb, x + w - inset, y + dy, inset, 1, color)
        Theme.rect(bb, x, y + h - 1 - dy, inset, 1, color)
        Theme.rect(bb, x + w - inset, y + h - 1 - dy, inset, 1, color)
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
