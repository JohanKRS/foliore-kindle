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
