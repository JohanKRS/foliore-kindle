--[[--
Keeps the device's copy of the library in step with the server.

One sync: send what was done here while offline (places read, ratings, read
marks), fetch the list (an unchanged list costs one 304), forget the books
that left the library, then fetch what changed: first every missing cover, so
the grid fills quickly, then each book's EPUB and large cover. Each request
runs on its own tick of the UI, so the screen can show the covers arriving.

Listeners get events: { phase = "list" | "covers" | "books" | "done" |
"offline" | "signed_out" | "error", done, total, id }.
]]
local Api = require("foliore/api")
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
    Settings.signOut()
    Sync.running = false
    emit({ phase = "signed_out" })
end

--- Sends the changes made here; stops at the first one the network refuses.
local function sendQueue()
    local queue = Store.queue()
    while #queue > 0 do
        local entry = queue[1]
        local result = Api.request({ method = "POST", route = entry.route, body = entry.body })
        if result.error == "network" then
            return false
        end
        if result.status == 401 then
            return "signed_out"
        end
        -- Sent, or refused for good (a book gone): either way it leaves the queue.
        table.remove(queue, 1)
        Store.save()
    end
    return true
end

local function fetchAccountDetails()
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

--- Sends a change made here now when it can, or at the next sync.
function Sync.send(route, body, replace)
    Store.enqueue({ route = route, body = body, replace = replace })
    if Sync.running then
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

return Sync
