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
local logger = require("logger")

local Sync = {
    running = false,
    listeners = {},
    generation = 0,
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

--- Tells the listeners about a sync on its way that is not running yet ("connecting": the Wi-Fi being turned on for it).
function Sync.announce(event)
    emit(event)
end

local removal_required = false

function Sync.needsRemoval()
    return removal_required or Paths.removalPending()
end

local function beginRemoval()
    removal_required = true
    Settings.lock()
    return Paths.beginRemoval()
end

local function finishRemoval()
    require("foliore/ui/covers").forget(nil, true)
    require("foliore/ui/chrome").forgetAvatar()
    if not (Store.clear() and Dictionaries.forget() and Settings.signOut(true) and Paths.finishRemoval()) then
        return false
    end
    removal_required = false
    return true
end

-- Used for a confirmed account change or to resume an interrupted removal.
function Sync.clearAccount()
    return beginRemoval() and finishRemoval()
end

function Sync.cancel()
    Sync.generation = Sync.generation + 1
    Api.cancel()
    Dictionaries.cancel()
    Sync.running = false
    emit({ phase = "cancelled" })
end

local function signedOut(result)
    if not Settings.signedIn() then return end
    local revoked = result.error == "device_revoked" and result.details and result.details.code == "device_revoked"
    Settings.lock()
    local marked = revoked and beginRemoval()
    Sync.cancel()
    -- Closing the reader can write its last sidecar. Close it before removal.
    emit({ phase = "session_locked" })
    local ok
    if revoked then ok = marked and finishRemoval()
    else ok = Settings.signOut() end
    Sync.running = false
    emit({ phase = "signed_out", error = not ok and "storage" or nil })
end

Api.onUnauthorized = signedOut

-- Foliore's own error, not a proxy's page with the same status.
local function refused(result, code)
    return result.error == code and result.details ~= nil and result.details.code == code
end

-- A proxy's HTML login screen can also return 200. Only a Foliore receipt
-- acknowledges a queued change. A removed book is terminal as well, and so is
-- a change Foliore refuses as invalid: sent again it gets the same answer, and
-- it would hold back the queue, and every sync, behind it for good.
local function acknowledged(entry, result)
    if result.status == 404 and refused(result, "book_not_found") then return true end
    if result.status == 400 and refused(result, "invalid_field") then
        logger.warn("Foliore: the server refused a change for good", entry.route, result.details.field)
        return true
    end
    local reply = result.json
    if result.status ~= 200 or result.error or type(reply) ~= "table" then return false end
    if entry.route == "reading/position" then
        return type(reply.saved) == "boolean" and (reply.clock == nil or type(reply.clock) == "number")
    end
    if entry.route == "reading/bookmark" or entry.route == "reading/bookmark-delete" then
        if not Store.isArray(reply.bookmarks) then return false end
        for _, mark in ipairs(reply.bookmarks) do
            if type(mark) ~= "table" or type(mark.id) ~= "string" or type(mark.locator) ~= "table" then return false end
        end
        return true
    end
    local map
    if entry.route == "books/rating" then map = reply.ratings
    elseif entry.route == "reading/status" or entry.route == "reading/finished" then map = reply.reading end
    if type(map) ~= "table" or (getmetatable(map) or {}).__jsontype == "array" then return false end
    for _, id in ipairs(entry.body.ids) do
        if entry.route == "books/rating" then
            if map[id] ~= entry.body.rating then return false end
        elseif entry.body.status ~= "unread" and entry.body.finished ~= false and type(map[id]) ~= "table" then
            return false
        end
    end
    return true
end

--- Sends the changes made here; stops at the first one the network refuses.
local sending = false
--[[--
Sends what waits, in order. Returns true when all went, or false and why it
stopped: "busy" (another send is under way), "network" (no answer), "storage",
or the server's error.
]]
local function sendQueue()
    if sending then return false, "busy" end
    sending = true
    local queue = Store.queue()
    while #queue > 0 and Settings.signedIn() do
        local entry = queue[1]
        local sealed_now = false
        if not entry.sealed then
            if entry.route == "reading/position" and entry.body.seconds then
                local random = io.open("/dev/urandom", "rb")
                local bytes = random and random:read(16)
                if random then random:close() end
                if not bytes or #bytes ~= 16 then sending = false; return false, "storage" end
                entry.body.reportId = bytes:gsub(".", function(c) return string.format("%02x", c:byte()) end)
            end
            entry.sealed = true
            sealed_now = true
        end
        -- The exact report must survive a lost acknowledgment or a restart.
        if sealed_now and not Store.save() then sending = false; return false, "storage" end
        local result = Api.request({ method = "POST", route = entry.route, body = entry.body, timeout = { 10, 20 } })
        if result.status == 401 then
            sending = false
            signedOut(result)
            return false, "signed_out"
        end
        if not acknowledged(entry, result) then
            sending = false
            return false, result.error
        end
        if entry.route == "reading/position" and result.json and result.json.saved
            and type(result.json.clock) == "number" then
            local have = Store.have(entry.body.id)
            have.clock = math.max(have.clock or 0, result.json.clock)
        elseif (entry.route == "reading/bookmark" or entry.route == "reading/bookmark-delete") and result.status == 200 then
            local bookmarks = result.json and result.json.bookmarks
            Store.have(entry.body.id).bookmarks = bookmarks
            if entry.undo then
                for _, mark in ipairs(bookmarks) do
                    local loc, wanted = mark.locator, entry.body.locator
                    if loc and loc.href == wanted.href and loc.textOffset == wanted.textOffset then
                        queue[#queue + 1] = { route = "reading/bookmark-delete", body = { id = entry.body.id, bookmark = mark.id } }
                        break
                    end
                end
            end
        end
        if queue[1] == entry then table.remove(queue, 1) end
        if not Store.save() then sending = false; return false, "storage" end
    end
    sending = false
    return true
end

--[[--
The end of a sync whose queue could not go: out of reach is "offline" (quiet
as the sync was), a send already under way waits for it, anything else is an
error.
]]
local function queueStopped(why, quiet, again)
    if why == "busy" then
        Api.defer(again, 0.5)
        return
    end
    Sync.running = false
    if why == "signed_out" then return end
    logger.warn("Foliore: what waited could not be sent:", why)
    if why == "network" then
        emit({ phase = "offline", quiet = quiet })
    else
        emit({ phase = "error", error = why })
    end
end

--- Whether the network is there to try now (no waiting on a Wi-Fi that is off).
local function connected()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    return not ok or NetworkMgr:isConnected() ~= false
end

local function fetchAccountDetails()
    local changed = false
    -- Whether the account has an AI key: the ✦ shows only then.
    local prev_ai = Store.get("ai")
    local prev_key = prev_ai and prev_ai.key == true
    local prev_openai = prev_ai and prev_ai.openai == true
    require("foliore/ai").refresh()
    local next_ai = Store.get("ai")
    if prev_key ~= (next_ai and next_ai.key == true) or prev_openai ~= (next_ai and next_ai.openai == true) then
        changed = true
    end
    local state = Api.request({ route = "state" })
    if state.json and state.json.language then
        if Settings.get("language") ~= state.json.language then
            changed = true
        end
        Settings.set("language", state.json.language)
    end
    local account = Store.get("account")
    if account and type(account.avatar) == "string" and account.avatar ~= Settings.get("avatar_version") then
        local path = Paths.cache("avatar.jpg")
        local url = account.avatar:match("api=([^&]+)")
        local query = {}
        for key, value in account.avatar:gmatch("[?&]([^=&]+)=([^&]*)") do
            if key ~= "api" then
                query[key] = value
            end
        end
        local result = url == "profile/avatar" and Api.request({ route = url, query = query, file = path })
        if result and result.status == 200 and not result.error then
            Settings.set("avatar_version", account.avatar)
            changed = true
        end
    elseif account and not account.avatar then
        if Settings.get("avatar_version") ~= nil or Paths.exists(Paths.cache("avatar.jpg")) then
            os.remove(Paths.cache("avatar.jpg"))
            Settings.set("avatar_version", nil)
            changed = true
        end
    end
    return changed
end

--- The server's dictionaries: what is to be downloaded after the books (nil when nothing is).
local function checkDictionaries(no_save)
    local ok, jobs, err = pcall(Dictionaries.check, no_save)
    if not ok then
        logger.warn("Foliore: the dictionaries could not be checked", jobs)
        return nil, "dictionary"
    end
    return jobs, err
end

--- Downloads the dictionaries checkDictionaries() gave, after the books, with the Kindle free meanwhile.
local function downloadDictionaries(jobs, failures, missed, changed)
    local function finish(count, cause, ids)
        Sync.running = false
        for _, id in ipairs(ids or {}) do
            missed[#missed + 1] = { kind = "dictionary", id = id }
        end
        emit({ phase = "done", failures = failures + count, error = cause, changed = changed, missed = missed })
    end
    if not Dictionaries.download(jobs, function(p)
        emit({ phase = "dictionaries", done = p.done, total = p.total, id = p.id })
    end, finish, function(reason)
        Sync.running = false
        if type(reason) == "table" and reason.status == 401 then
            signedOut(reason)
        else
            emit({ phase = "offline" })
        end
    end) then finish(0) end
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
        elseif book.file and not have.text and type(book.contentHash) == "string" then
            -- The file here is the current one: its text is the list's.
            have.text = book.contentHash
        end
        if book.coverFull and (have.coverFull ~= book.coverFull or not Paths.exists(Paths.cover(book.id, true))) then
            table.insert(files, { kind = "coverFull", id = book.id, version = book.coverFull })
        end
    end
    return covers, files
end

local function acceptList(result)
    local list = result.json
    local owner = Store.get("account")
    if type(list) ~= "table" or type(list.account) ~= "table" or type(list.account.id) ~= "string"
        or not owner or list.account.id ~= owner.id or not Store.setBooks(list.books, Api.header(result, "ETag")) then
        return false
    end
    Store.set("account", list.account)
    return true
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
        if not result.error and (result.status == 200 or result.status == 304) then
            -- A file can change again between the catalog and this response.
            local etag = Api.header(result, "ETag")
            have.file = etag and etag:match('^"([^"]+)"$') or (result.status == 304 and have.file) or task.version
            local book = Store.book(task.id)
            local text = book and type(book.contentHash) == "string" and book.contentHash or nil
            if result.status == 200 and text and have.text and have.text ~= text then
                -- Another text of the book (its EPUB replaced on the web): KOReader's notes of the
                -- old one go, and the book opens at the place the server found in the new one.
                Paths.removeNotes(task.id)
                Store.dropPlace(task.id)
                have.clock = nil
            end
            have.text = text or have.text
        end
        return result
    end
    local full = task.kind == "coverFull"
    local query = { id = task.id, v = task.version }
    if full then
        query.size = "full"
    end
    local result = Api.request({ route = "books/cover", query = query, file = Paths.cover(task.id, full) })
    if result.status == 200 and not result.error then
        Store.have(task.id)[task.kind] = task.version
    end
    return result
end

--[[--
Starts a sync, unless one is running. opts.quiet: a sync in the background,
whose "offline" event (the server out of reach) says so, for no message.
]]
function Sync.start(opts)
    opts = opts or {}
    if Sync.running or Sync.needsRemoval() or not Settings.signedIn() then return false end
    if not Store.healthy() then
        emit({ phase = "error", error = "storage" })
        return false
    end
    Sync.running = true
    local generation = Sync.generation
    emit({ phase = "list" })

    local function run()
        if Sync.generation ~= generation or not Settings.signedIn() then return end
        local sent, why = sendQueue()
        if Sync.generation ~= generation or not Settings.signedIn() then return end
        if not sent then return queueStopped(why, opts.quiet, run) end
        local list = Api.request({ route = "device/library", etag = Store.get("etag") })
        if Sync.generation ~= generation then return end
        if list.error == "network" then
            Sync.running = false
            emit({ phase = "offline", quiet = opts.quiet })
            return
        end
        if list.status == 401 then
            return signedOut(list)
        end
        local list_changed = list.status == 200
        if not list_changed and list.status ~= 304 then
            Sync.running = false
            emit({ phase = "error", error = list.error })
            return
        end
        if list_changed and not acceptList(list) then
            Sync.running = false
            emit({ phase = "error", error = list.error })
            return
        end
        Store.set("synced_at", os.time())
        local details_changed = fetchAccountDetails()
        if Sync.generation ~= generation then return end
        local dictionaries, dictionary_error = checkDictionaries(true)
        if Sync.generation ~= generation then return end

        -- Books that left the library (deleted, or moved to the Trash) leave the device.
        local s = Store.load()
        -- What did not come, for the line that names it: { kind, id }.
        local missed = {}
        local failures = dictionary_error and 1 or 0
        if dictionary_error then
            missed[1] = { kind = "dictionaries" }
        end
        local removed = false
        for id in pairs(s.have) do
            if not Store.book(id) then
                if Paths.removeBook(id) then
                    s.have[id] = nil
                    removed = true
                else
                    failures = failures + 1
                end
            end
        end
        local saved = Store.save()

        local covers, files = plan()
        local tasks = {}
        for _, task in ipairs(covers) do
            table.insert(tasks, task)
        end
        for _, task in ipairs(files) do
            table.insert(tasks, task)
        end
        local changed = list_changed or details_changed or removed or #tasks > 0
        local total_covers, total_books = #covers, 0
        for _, task in ipairs(files) do
            if task.kind == "file" then
                total_books = total_books + 1
            end
        end
        local done_covers, done_books = 0, 0
        local index = 0
        local function step()
            index = index + 1
            local task = tasks[index]
            if generation ~= Sync.generation then return end
            if not task then
                if (#tasks > 0 and not Store.save()) or (#tasks == 0 and not saved) then
                    failures = failures + 1
                end
                downloadDictionaries(dictionaries, failures, missed, changed)
                return
            end
            local result = fetch(task)
            if generation ~= Sync.generation then return end
            if result.status == 401 then
                return signedOut(result)
            end
            if result.error == "network" or result.error == "cancelled" then
                -- The Wi-Fi went away: what came is kept, the rest comes next time.
                Store.save()
                Sync.running = false
                emit({ phase = "offline" })
                return
            end
            if result.error == "space" then
                Store.save()
                Sync.running = false
                emit({ phase = "done", failures = failures + #tasks - index + 1, error = "space", changed = true, missed = missed })
                return
            end
            if result.error or result.status ~= 200 and result.status ~= 304 then
                logger.warn("Foliore: a download did not come", task.kind, task.id, result.error or result.status)
                failures = failures + 1
                missed[#missed + 1] = { kind = task.kind, id = task.id }
            end
            if task.kind == "cover" then
                done_covers = done_covers + 1
                emit({ phase = "covers", done = done_covers, total = total_covers, id = task.id })
            elseif task.kind == "file" then
                done_books = done_books + 1
                emit({ phase = "books", done = done_books, total = total_books, id = task.id })
            end
            Api.defer(step, 0.01)
        end
        if #tasks == 0 then
            step()
        else
            Api.defer(step, 0.01)
        end
    end
    Api.defer(run)
    return true
end

--- Sends what waits now, when the network is there (on the next tick of the UI).
function Sync.flush()
    if Sync.running or not Settings.signedIn() or #Store.queue() == 0 or not connected() then
        return
    end
    Api.defer(function()
        if not Sync.running then
            sendQueue()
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
    return sendQueue()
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
    local generation = Sync.generation
    local function run()
        if Sync.generation ~= generation or not Settings.signedIn() then return end
        local sent, why = sendQueue()
        if Sync.generation ~= generation or not Settings.signedIn() then return end
        if not sent then return queueStopped(why, true, run) end
        local list = Api.request({ route = "device/library", etag = Store.get("etag"), timeout = { 10, 30 } })
        if generation ~= Sync.generation then return end
        Sync.running = false
        if list.status == 401 then
            return signedOut(list)
        end
        local changed = false
        if list.status == 200 and acceptList(list) then
            Store.save()
            changed = true
        end
        if changed or list.status == 304 then
            Store.set("synced_at", os.time())
            if done then
                done(changed)
            end
        end
    end
    Api.defer(run)
    return true
end

return Sync
