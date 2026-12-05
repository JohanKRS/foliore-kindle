--[[--
Keeps the device's copy of the library in step with the server.

One sync: send what was done here while offline (places read, ratings, read
marks), fetch the list (an unchanged list costs one 304), forget the books
that left the library, then fetch what changed: first every missing cover, so
the grid fills quickly, then each book's EPUB and large cover. Each request
runs on its own tick of the UI, so the screen can show the covers arriving.
After the books, the server's dictionaries that are new or changed
(dictionaries.lua), each file downloaded in a process of its own.

Listeners get events: { phase = "list" | "covers" | "books" | "done" |
"dictionaries" | "offline" | "signed_out" | "error", done, total, id }.
]]
local Api = require("foliore/api")
local Dictionaries = require("foliore/dictionaries")
local Paths = require("foliore/paths")
local Settings = require("foliore/settings")
local Store = require("foliore/store")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local Sync = {
    running = false,
    listeners = {},
    progress = nil,
}

function Sync.listen(fn)
    Sync.listeners[fn] = true
    return function()
        Sync.listeners[fn] = nil
    end
end

local function emit(event)
    Sync.progress = event
    for fn in pairs(Sync.listeners) do
        local ok, err = pcall(fn, event)
        if not ok then
            logger.warn("Foliore: sync listener failed", err)
        end
    end
end

--- The device was disconnected in Settings: its copy of the library goes.
local function signedOut()
    Store.clear()
    -- The server's dictionaries go with the books.
    local ok, err = pcall(Dictionaries.forget)
    if not ok then
        logger.warn("Foliore: the dictionaries could not be deleted", err)
    end
    Settings.signOut()
    Sync.running = false
    emit({ phase = "signed_out" })
end

--- Sends the changes made here; stops at the first one the network refuses.
local function sendQueue()
    local queue = Store.queue()
    while #queue > 0 do
        local entry = queue[1]
        local result = Api.request({ method = "POST", route = entry.route, body = entry.body, timeout = { 10, 20 } })
        if result.error == "network" or (result.status or 0) >= 500 or result.status == 429 then
            return false
        end
        if result.status == 401 then
            return "signed_out"
        end
        -- The place kept: this device knows the server's place up to it.
        if entry.route == "reading/position" and result.status == 200 and result.json and result.json.saved
            and type(result.json.clock) == "number" then
            local have = Store.have(entry.body.id)
            have.clock = math.max(have.clock or 0, result.json.clock)
        end
        -- Sent, or refused for good (a book gone): either way it leaves the queue.
        table.remove(queue, 1)
        Store.save()
    end
    return true
end

--- Whether the network is there to try now (no waiting on a Wi-Fi that is off).
local function connected()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    return not ok or NetworkMgr:isConnected() ~= false
end

local function fetchAccountDetails()
    -- Whether the account has an AI key: the ✦ shows only then.
    require("foliore/ai").refresh()
    local state = Api.request({ route = "state" })
    if state.json and state.json.language then
        Settings.set("language", state.json.language)
    end
    local account = Store.get("account")
    if account and account.avatar and account.avatar ~= Settings.get("avatar_version") then
        local path = Paths.cache("avatar.jpg")
        local url = account.avatar:match("api=([^&]+)")
        local query = {}
        for key, value in account.avatar:gmatch("[?&]([^=&]+)=([^&]*)") do
            if key ~= "api" then
                query[key] = value
            end
        end
        if url and Api.request({ route = url, query = query, file = path }).status == 200 then
            Settings.set("avatar_version", account.avatar)
        end
    elseif account and not account.avatar then
        os.remove(Paths.cache("avatar.jpg"))
        Settings.set("avatar_version", nil)
    end
end

--- The server's dictionaries: what is to be downloaded after the books (nil when nothing is).
local function checkDictionaries()
    local ok, jobs = pcall(Dictionaries.check)
    if not ok then
        logger.warn("Foliore: the dictionaries could not be checked", jobs)
        return nil
    end
    return jobs
end

--- Downloads the dictionaries checkDictionaries() gave, after the books, with the Kindle free meanwhile.
local function downloadDictionaries(jobs)
    Dictionaries.download(jobs, function(progress)
        emit({ phase = "dictionaries", done = progress.done, total = progress.total, id = progress.id })
    end, nil, function(reason)
        if reason == "signed_out" then
            signedOut()
        end
    end)
end

--- What has to be fetched, in order: covers first, then each book's EPUB and large cover.
local function plan()
    local covers, files = {}, {}
    for _, book in ipairs(Store.books()) do
        local have = Store.have(book.id)
        if book.cover and (have.cover ~= book.cover or not Paths.exists(Paths.cover(book.id, false))) then
            table.insert(covers, { kind = "cover", id = book.id, version = book.cover })
        end
        if book.file and (have.file ~= book.file or not Paths.exists(Paths.book(book.id))) then
            table.insert(files, { kind = "file", id = book.id, version = book.file })
        end
        if book.coverFull and (have.coverFull ~= book.coverFull or not Paths.exists(Paths.cover(book.id, true))) then
            table.insert(files, { kind = "coverFull", id = book.id, version = book.coverFull })
        end
    end
    return covers, files
end

local function fetch(task)
    if task.kind == "file" then
        local have = Store.have(task.id)
        local result = Api.request({
            route = "device/file",
            query = { id = task.id },
            file = Paths.book(task.id),
            -- The version this device has, when its file is still here: 304 if it is current.
            etag = have.file and Paths.exists(Paths.book(task.id)) and ('"' .. have.file .. '"') or nil,
        })
        if result.status == 200 or result.status == 304 then
            have.file = task.version
        end
        return result
    end
    local full = task.kind == "coverFull"
    local query = { id = task.id, v = task.version }
    if full then
        query.size = "full"
    end
    local result = Api.request({ route = "books/cover", query = query, file = Paths.cover(task.id, full) })
    if result.status == 200 then
        Store.have(task.id)[task.kind] = task.version
    end
    return result
end

--[[--
Starts a sync, unless one is running. opts.quiet: no "offline" event when the
server can't be reached (a sync in the background).
]]
function Sync.start(opts)
    opts = opts or {}
    if Sync.running or not Settings.signedIn() then
        return false
    end
    Sync.running = true
    emit({ phase = "list" })

    UIManager:nextTick(function()
        local sent = sendQueue()
        if sent == "signed_out" then
            return signedOut()
        end
        local list = Api.request({ route = "device/library", etag = Store.get("etag") })
        if list.error == "network" then
            Sync.running = false
            if not opts.quiet then
                emit({ phase = "offline" })
            end
            return
        end
        if list.status == 401 then
            return signedOut()
        end
        if list.status == 200 and list.json and list.json.books then
            Store.setBooks(list.json.books, Api.header(list, "ETag"))
            Store.set("account", list.json.account)
        elseif list.status ~= 304 then
            Sync.running = false
            emit({ phase = "error", error = list.error })
            return
        end
        Store.set("synced_at", os.time())
        fetchAccountDetails()
        local dictionaries = checkDictionaries()

        -- Books that left the library (deleted, or moved to the Trash) leave the device.
        local s = Store.load()
        for id in pairs(s.have) do
            if not Store.book(id) then
                Paths.removeBook(id)
                s.have[id] = nil
            end
        end
        Store.save()

        local covers, files = plan()
        local tasks = {}
        for _, task in ipairs(covers) do
            table.insert(tasks, task)
        end
        for _, task in ipairs(files) do
            table.insert(tasks, task)
        end
        local total_covers, total_books = #covers, 0
        for _, task in ipairs(files) do
            if task.kind == "file" then
                total_books = total_books + 1
            end
        end
        local done_covers, done_books = 0, 0
        local index = 0
        local failures = 0

        local function step()
            index = index + 1
            local task = tasks[index]
            if not task then
                Store.save()
                Sync.running = false
                emit({ phase = "done", failures = failures, changed = #tasks > 0 })
                downloadDictionaries(dictionaries)
                return
            end
            local result = fetch(task)
            if result.status == 401 then
                return signedOut()
            end
            if result.error == "network" then
                -- The Wi-Fi went away: what came is kept, the rest comes next time.
                Store.save()
                Sync.running = false
                emit({ phase = "offline" })
                return
            end
            if result.status ~= 200 and result.status ~= 304 then
                failures = failures + 1
            end
            if task.kind == "cover" then
                done_covers = done_covers + 1
                emit({ phase = "covers", done = done_covers, total = total_covers, id = task.id })
            elseif task.kind == "file" then
                done_books = done_books + 1
                Store.save()
                emit({ phase = "books", done = done_books, total = total_books, id = task.id })
            end
            UIManager:scheduleIn(0.05, step)
        end
        UIManager:scheduleIn(0.05, step)
    end)
    return true
end

--- Sends what waits now, when the network is there (on the next tick of the UI).
function Sync.flush()
    if Sync.running or not Settings.signedIn() or #Store.queue() == 0 or not connected() then
        return
    end
    UIManager:nextTick(function()
        if not Sync.running then
            local sent = sendQueue()
            if sent == "signed_out" then
                signedOut()
            end
        end
    end)
end

--[[--
Sends what waits, now (for a screen that asks the server next and wants its
answer to include it). False when it could not all be sent.
]]
function Sync.sendQueued()
    if Sync.running or not Settings.signedIn() or not connected() then
        return false
    end
    local sent = sendQueue()
    if sent == "signed_out" then
        signedOut()
        return false
    end
    return sent
end

--- Sends a change made here now when it can, or at the next sync.
function Sync.send(route, body, replace)
    Store.enqueue({ route = route, body = body, replace = replace })
    Sync.flush()
end

--[[--
A light sync, for the reader: sends what waits and fetches the list (the
places read elsewhere), but no file. done(changed) runs after, when the list
came; nothing runs without the network.
]]
function Sync.check(done)
    if Sync.running or not Settings.signedIn() or not connected() then
        return false
    end
    Sync.running = true
    UIManager:nextTick(function()
        local sent = sendQueue()
        if sent == "signed_out" then
            return signedOut()
        end
        local list = Api.request({ route = "device/library", etag = Store.get("etag"), timeout = { 10, 30 } })
        Sync.running = false
        if list.status == 401 then
            return signedOut()
        end
        local changed = false
        if list.status == 200 and list.json and list.json.books then
            Store.setBooks(list.json.books, Api.header(list, "ETag"))
            Store.set("account", list.json.account)
            Store.save()
            changed = true
        end
        if list.status == 200 or list.status == 304 then
            Store.set("synced_at", os.time())
            if done then
                done(changed)
            end
        end
    end)
    return true
end

return Sync
