--[[--
The library as this device knows it: the last list from the server, which of
each book's files it has (by version), and the changes made here that wait to
be sent (places read, ratings). Kept as JSON, with the previous complete copy beside it.
]]
local Paths = require("foliore/paths")
local Disk = require("foliore/diskstate")
local Json = require("foliore/json")
local logger = require("logger")


local Store = {}

local state
local primary_good, unreadable

local function blank()
    return { books = {}, have = {}, queue = {}, etag = nil, account = nil, synced_at = nil }
end

local function array(items)
    if type(items) ~= "table" then return false end
    local mt = getmetatable(items)
    if mt and mt.__jsontype == "object" then return false end
    local count = 0
    for key in pairs(items) do
        if type(key) ~= "number" or key < 1 or key ~= math.floor(key) then return false end
        count = count + 1
    end
    return count == #items
end

Store.isArray = array

function Store.validBooks(books)
    if not array(books) then return false end
    local ids = {}
    for _, book in ipairs(books) do
        if type(book) ~= "table" or not Paths.validId(book.id) or ids[book.id:lower()] then return false end
        ids[book.id:lower()] = true
    end
    return true
end

local function validChange(entry)
    if type(entry) ~= "table" or type(entry.body) ~= "table" then return false end
    local body, route = entry.body, entry.route
    if route == "books/rating" or route == "reading/status" or route == "reading/finished" then
        if not array(body.ids) or #body.ids == 0 then return false end
        for _, id in ipairs(body.ids) do if not Paths.validId(id) then return false end end
        return true
    end
    if not Paths.validId(body.id) then return false end
    if route == "reading/position" then
        return type(body.at) == "number" and (body.seconds == nil or type(body.seconds) == "number")
            and (body.locator == nil or type(body.locator) == "table")
            and (body.contentHash == nil or type(body.contentHash) == "string")
    end
    if route == "reading/bookmark" then return type(body.locator) == "table" end
    return route == "reading/bookmark-delete" and type(body.bookmark) == "string"
end

local function valid(s)
    if type(s) ~= "table" or not Store.validBooks(s.books) or type(s.have) ~= "table" or not array(s.queue) then
        return false
    end
    for id, have in pairs(s.have) do
        if not Paths.validId(id) or type(have) ~= "table" then return false end
    end
    for _, entry in ipairs(s.queue) do
        if not validChange(entry) then return false end
    end
    return s.account == nil or type(s.account) == "table" and type(s.account.id) == "string"
end

function Store.load()
    if state then return state end
    local path = Paths.state()
    local legacy = Paths.root() .. "/library.lua"
    local function load(file, decode)
        if not Paths.confined(Paths.root(), file) then return nil end
        local data = Disk.read(file, decode)
        return valid(data) and data or nil
    end
    local function snapshot(bytes) return Json.decode(bytes, true) end
    state = load(path, snapshot)
    primary_good = state ~= nil
    if not state then state = load(path .. ".bak", snapshot) end
    if not state then state = load(legacy, Disk.legacy) end
    if not state then
        unreadable = Paths.exists(path) or Paths.exists(path .. ".bak") or Paths.exists(legacy)
        if unreadable then logger.warn("Foliore: could not recover the offline library") end
        state = blank()
    end
    Store.index()
    return state
end

function Store.healthy()
    Store.load()
    return not unreadable
end

--- Rebuilds the lookup of books by id.
function Store.index()
    state.by_id = {}
    for i, book in ipairs(state.books) do
        state.by_id[book.id] = book
        book._order = i
    end
end

function Store.save()
    if not state then return true end
    if unreadable then return false end
    local path = Paths.state()
    if not Paths.confined(Paths.root(), path) or not Paths.confined(Paths.root(), path .. ".tmp")
        or not Paths.confined(Paths.root(), path .. ".bak") then return false end
    local by_id = state.by_id
    state.by_id = nil
    state.books, state.queue = Json.array(state.books), Json.array(state.queue)
    local ok = Disk.write(Paths.state(), state, primary_good)
    state.by_id = by_id
    if ok then
        primary_good = true
        -- A legacy library is already represented by the durable JSON snapshot.
        os.remove(Paths.root() .. "/library.lua")
    else
        primary_good = Paths.exists(Paths.state()) and primary_good
        logger.warn("Foliore: could not save the offline library")
    end
    return ok
end

function Store.books()
    return Store.load().books
end

function Store.book(id)
    return Store.load().by_id[id]
end

--- What this device has of a book: { file = version, cover = version, coverFull = version }.
function Store.have(id)
    assert(Paths.validId(id), "invalid book id")
    local s = Store.load()
    s.have[id] = s.have[id] or {}
    return s.have[id]
end

--- A book is readable here when its EPUB is on the device.
function Store.readable(id)
    local have = Store.load().have[id]
    return have ~= nil and have.file ~= nil and Paths.confined(Paths.root(), Paths.book(id)) and Paths.exists(Paths.book(id))
end

--- The server's list, as it came (the books in its order).
function Store.setBooks(books, etag)
    if not Store.validBooks(books) then return false end
    local s = Store.load()
    s.books = books
    s.etag = etag
    Store.index()
    return true
end

function Store.get(key)
    return Store.load()[key]
end

function Store.set(key, value)
    Store.load()[key] = value
end

--- A change made here, to send at the next sync: kind and its request.
function Store.enqueue(entry)
    local s = Store.load()
    -- A newer place, rating or status of the same book replaces the one waiting.
    if entry.replace then
        for i = #s.queue, 1, -1 do
            if not s.queue[i].sealed and s.queue[i].replace == entry.replace then
                table.remove(s.queue, i)
            end
        end
    end
    table.insert(s.queue, entry)
    Store.save()
end

function Store.queue()
    return Store.load().queue
end


--- A book marked unread here: it opens at its start, and the place waiting to be sent goes (its time stays).
function Store.forgetPlace(id)
    Store.have(id).restart = true
    Store.dropPlace(id)
end

--- The place waiting to be sent for a book goes (its time stays): it was of a text the book no longer has.
function Store.dropPlace(id)
    local s = Store.load()
    for i = #s.queue, 1, -1 do
        local entry = s.queue[i]
        if not entry.sealed and entry.replace == "position:" .. id then
            if entry.body.seconds then
                entry.body = { id = id, at = entry.body.at, seconds = entry.body.seconds }
                entry.replace = nil
            else
                table.remove(s.queue, i)
            end
        end
    end
end

--- Whether a change of this kind (its replace key) waits to be sent.
function Store.pending(replace)
    for _, entry in ipairs(Store.load().queue) do
        if entry.replace == replace then
            return true
        end
    end
    return false
end

local HOUR = 3600000
-- The server takes at most an hour of reading in one report.
local MOST_SECONDS = 3600

--- Adds the time of b to entry a when both are in the same hour and stay within an hour.
local function addTime(a, b)
    local seconds = (a.body.seconds or 0) + (b.seconds or 0)
    if math.floor(a.body.at / HOUR) ~= math.floor(b.at / HOUR) or seconds > MOST_SECONDS then
        return false
    end
    a.body.seconds = seconds > 0 and seconds or nil
    return true
end

--[[--
A place read and the time read since the last report (POST reading/position:
id, locator, fraction, at, seconds, and contentHash, the text the place is
in), to send. A newer place replaces the one
waiting and takes its time along, when both are in the same hour (the hour the
time counts for); otherwise that time waits on its own, with its hour.
]]
function Store.enqueueReading(body)
    local s = Store.load()
    local place, time = "position:" .. body.id, "time:" .. body.id
    local function find(key)
        for i = #s.queue, 1, -1 do
            if not s.queue[i].sealed and s.queue[i].replace == key then
                return i, s.queue[i]
            end
        end
    end
    if not body.locator then
        for _, key in ipairs({ place, time }) do
            local _, entry = find(key)
            if entry and addTime(entry, body) then
                Store.save()
                return
            end
        end
        local _, older = find(time)
        if older then
            older.replace = nil
        end
        table.insert(s.queue, { route = "reading/position", body = body, replace = time })
    else
        local i, old = find(place)
        if old then
            if not old.body.seconds or addTime({ body = body }, old.body) then
                table.remove(s.queue, i)
            else
                old.body = { id = old.body.id, at = old.body.at, seconds = old.body.seconds }
                old.replace = nil
            end
        end
        table.insert(s.queue, { route = "reading/position", body = body, replace = place })
    end
    Store.save()
end

--- Forgets everything: the device was disconnected.
function Store.clear()
    if not Paths.clearHistory() or not Paths.clearDownloads() then return false end
    for _, path in ipairs({ Paths.state(), Paths.state() .. ".bak", Paths.state() .. ".tmp",
        Paths.root() .. "/library.lua", Paths.cache("stats.lua"), Paths.cache("tones.lua"), Paths.cache("avatar.jpg") }) do
        if Paths.exists(path) and not os.remove(path) then return false end
    end
    state, primary_good, unreadable = blank(), false, false
    Store.index()
    return Store.save()
end

return Store
