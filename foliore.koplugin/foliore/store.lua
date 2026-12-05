--[[--
The library as this device knows it: the last list from the server, which of
each book's files it has (by version), and the changes made here that wait to
be sent (places read, ratings). Kept in one Lua file, written whole.
]]
local Paths = require("foliore/paths")
local dump = require("dump")
local logger = require("logger")
local util = require("util")

local Store = {}

local state

local function blank()
    return { books = {}, have = {}, queue = {}, etag = nil, account = nil, synced_at = nil }
end

function Store.load()
    if state then
        return state
    end
    local path = Paths.state()
    local ok, loaded = pcall(dofile, path)
    if ok and type(loaded) == "table" then
        state = loaded
        state.books = state.books or {}
        state.have = state.have or {}
        state.queue = state.queue or {}
    else
        if Paths.exists(path) then
            logger.warn("Foliore: the library's state could not be read; starting over", loaded)
        end
        state = blank()
    end
    Store.index()
    return state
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
    if not state then
        return
    end
    local by_id = state.by_id
    state.by_id = nil
    local text = "return " .. dump(state, nil, true) .. "\n"
    state.by_id = by_id
    -- Written beside it first, so that a battery running out mid-write leaves the last one whole.
    local path = Paths.state()
    if util.writeToFile(text, path .. ".tmp", true) then
        os.rename(path .. ".tmp", path)
    end
end

function Store.books()
    return Store.load().books
end

function Store.book(id)
    return Store.load().by_id[id]
end

--- What this device has of a book: { file = version, cover = version, coverFull = version }.
function Store.have(id)
    local s = Store.load()
    s.have[id] = s.have[id] or {}
    return s.have[id]
end

--- A book is readable here when its EPUB is on the device.
function Store.readable(id)
    local have = Store.load().have[id]
    return have ~= nil and have.file ~= nil and Paths.exists(Paths.book(id))
end

--- The server's list, as it came (the books in its order).
function Store.setBooks(books, etag)
    local s = Store.load()
    s.books = books
    s.etag = etag
    Store.index()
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
            if s.queue[i].replace == entry.replace then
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
    local s = Store.load()
    Store.have(id).restart = true
    for i = #s.queue, 1, -1 do
        local entry = s.queue[i]
        if entry.replace == "position:" .. id then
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
id, locator, fraction, at, seconds), to send. A newer place replaces the one
waiting and takes its time along, when both are in the same hour (the hour the
time counts for); otherwise that time waits on its own, with its hour.
]]
function Store.enqueueReading(body)
    local s = Store.load()
    local place, time = "position:" .. body.id, "time:" .. body.id
    local function find(key)
        for i = #s.queue, 1, -1 do
            if s.queue[i].replace == key then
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
    local s = Store.load()
    for id in pairs(s.have) do
        Paths.removeBook(id)
    end
    for _, book in ipairs(s.books) do
        Paths.removeBook(book.id)
    end
    state = blank()
    Store.index()
    Store.save()
end

return Store
