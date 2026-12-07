--[[--
Foliore keeps itself up to date from its releases on GitHub
(github.com/JohanKRS/foliore-kindle); the Foliore server has no part in it.

Once a day, after a sync, the Kindle asks GitHub for the latest release. A
newer version is downloaded in the background: the app alone (the plugin and
the patches, about 2 MB), checked against the SHA-256 GitHub gives for the
file, and unpacked into KOReader's ota/foliore-next. The next time KOReader
starts (at once with Update, or when Foliore is opened again), its launcher
puts it in place, keeps the version it replaced and brings that one back if
the new one does not start (tools/kindle-launcher.patch). A release built on
another KOReader comes whole instead (the release's zip, about 45 MB), left as
ota/koreader.updated.tar, where KOReader's launcher looks for its own updates.
The notes of the versions it brings are kept with it (ota/foliore-notes.json),
for the window that shows them before updating (ui/changes.lua).

These requests carry nothing of the account. Network and disk work runs in a
child process (foliore/network.lua); only this side changes the app's state.
]]
local Device = require("device")
local I18n = require("foliore/i18n")
local Network = require("foliore/network")
local Paths = require("foliore/paths")
local Release = require("foliore/release")
local Settings = require("foliore/settings")
local Sync = require("foliore/sync")
local Tls = require("foliore/tls")
local UIManager = require("ui/uimanager")
local Version = require("foliore/version")
local ffiUtil = require("ffi/util")
local http = require("socket.http")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local socketutil = require("socketutil")
local url = require("socket.url")
local util = require("util")

-- The latest release's manifest (no rate limit), and GitHub's API for a release made before it had one.
local MANIFEST = Release.REPO .. "/releases/latest/download/release.json"
local LATEST = "https://api.github.com/repos/JohanKRS/foliore-kindle/releases/latest"
local DAY = 24 * 3600
-- After a failed check or download, the next try waits this long.
local RETRY = 6 * 3600
-- Room left on the Kindle beyond what an update takes.
local RESERVE = 16 * 1024 * 1024

local Updater = {
    -- nil, or { kind = "checking" | "downloading" | "ready" | "current" | "offline" | "failed", version, full }
    state = nil,
    -- nil, or { kind = "updated" | "restored", version }: the library tells it for a few seconds.
    notice = nil,
}

local function readFile(path, limit)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read(limit or "*a")
    file:close()
    return text
end

local function firstLine(path)
    local text = readFile(path, 256)
    return text and text:match("^%s*([^%s]+)")
end

-- A waiting update's new version, when it was downloaded on this one (the file's second line).
local function waiting(path)
    local text = readFile(path, 256)
    local new, from = (text or ""):match("^%s*([^%s]+)%s+([^%s]+)")
    return from == Version and Release.newer(new, Version) and new or nil
end

local function writeFile(path, text)
    local file = io.open(path, "wb")
    if not file then return false end
    local ok = file:write(text) and file:flush() and ffiUtil.fsyncOpenedFile(file)
    return file:close() and ok and true or false
end

local function sync()
    os.execute("sync")
end

local base
--[[--
KOReader's folder, whose launcher takes Foliore's updates; nil where Foliore
does not update itself (KOReader's desktop build, or a KOReader whose launcher
is not Foliore's). FOLIORE_UPDATE_TEST=1 lets the desktop build stage updates.
]]
function Updater.base()
    if base == nil then
        base = false
        local dir = Paths.plugin():match("^(.+)/plugins/foliore%.koplugin$")
        if dir and os.getenv("FOLIORE_UPDATE_TEST") == "1" then
            base = dir
        elseif dir and Device:isKindle() then
            local launcher = readFile(dir .. "/koreader.sh")
            if launcher and launcher:find("foliore_update_check", 1, true) then base = dir end
        end
    end
    return base or nil
end

local function ota(name)
    return Updater.base() .. "/ota/" .. name
end

-- What KOReader is this one: its release, as KOReader writes it (v2026.07.2).
local function koreaderVersion()
    return firstLine("git-rev")
end

local function header(headers, name)
    for key, value in pairs(headers or {}) do
        if type(key) == "string" and key:lower() == name then return value end
    end
end

--[[--
A GET over verified HTTPS, following GitHub's redirects to where its files
live. open() is called for each answer and gives its sink and a finish(ok),
which returns an error to stop. Returns true, or nil and an error.
]]
local function get(address, open, accept)
    for _ = 1, 6 do
        local parsed = url.parse(address)
        if not parsed or parsed.scheme ~= "https" or not parsed.host or parsed.userinfo or address:find("[%s%c\\]") then
            return nil, "redirect"
        end
        local sink, finish = open()
        if not sink then return nil, finish end
        local ok, _, status, headers = pcall(http.request, {
            url = address, method = "GET", redirect = false, create = Tls.socket, sink = sink,
            headers = { ["User-Agent"] = "Foliore-Kindle/" .. Version, Accept = accept or "application/octet-stream" },
        })
        local failure = finish(ok and status == 200)
        if failure then return nil, failure end
        if not ok or type(status) ~= "number" then return nil, "network" end
        if status == 200 then return true end
        local location = status >= 300 and status < 400 and header(headers, "location")
        if type(location) ~= "string" then return nil, "http_" .. status end
        address = url.absolute(address, location)
    end
    return nil, "redirect"
end

--- The latest release (Release.read), false when there is none to take; or { error }. Runs in the child.
function Updater.latest()
    local function fetch(address, accept, read)
        local chunks, bytes
        local ok, err = get(address, function()
            chunks, bytes = {}, 0
            return function(chunk)
                if chunk then
                    bytes = bytes + #chunk
                    if bytes > 1024 * 1024 then return nil, "too_big" end
                    chunks[#chunks + 1] = chunk
                end
                return 1
            end, function() end
        end, accept)
        if not ok then return nil, err end
        local decoded = require("foliore/json").decode(table.concat(chunks))
        return read(decoded) or false
    end
    local release, err = fetch(MANIFEST, "application/octet-stream", Release.manifest)
    -- A latest release without the manifest: GitHub's API, as before.
    if err == "http_404" then
        release, err = fetch(LATEST, "application/vnd.github+json", Release.read)
    end
    if release == nil then
        -- No release yet: the API and the download both answer 404.
        if err == "http_404" then return { release = false } end
        return { error = err }
    end
    return { release = release }
end

--[[--
Downloads a release's file to path, with room for `room` bytes on the disk,
and checks its size and its SHA-256. Returns nil, or an error. Runs in the child.
]]
function Updater.download(asset, path, room)
    local free = util.diskUsage(path:match("^(.*)/")).available
    if not free or free < (room or asset.size) + RESERVE then return "space" end
    local sha2 = require("ffi/sha2")
    local handle, append, bytes, failure
    local ok, err = get(asset.url, function()
        handle, bytes, failure = io.open(path, "wb"), 0, nil
        if not handle then return nil, "disk" end
        append = sha2.sha256()
        return function(chunk)
            if not chunk then return 1 end
            bytes = bytes + #chunk
            if bytes > asset.size then
                failure = "invalid_file"
            elseif not handle:write(chunk) then
                failure = "disk"
            end
            if failure then return nil, failure end
            append(chunk)
            return 1
        end, function(success)
            local synced = handle:flush() and (not success or ffiUtil.fsyncOpenedFile(handle))
            local closed = handle:close()
            if failure then return failure end
            if success and not (synced and closed) then return "disk" end
        end
    end)
    if ok and (bytes ~= asset.size or append() ~= asset.sha256) then ok, err = nil, "invalid_file" end
    if not ok then
        os.remove(path)
        return err
    end
end

local function safePath(path)
    -- Nothing the Kindle's FAT storage refuses, nothing out of the folder.
    if path == "" or path:find('[%c\\:*?"<>|]') or path:sub(1, 1) == "/" then return false end
    for part in path:gmatch("[^/]*") do
        if part == "." or part == ".." then return false end
    end
    return not path:find("//", 1, true)
end

--[[--
Unpacks the app's file (foliore-kindle-<version>-app.tar.gz) into dest: only
the plugin, the patches and koreader.version, no links, no path out of dest.
Checks it is that version. Returns nil and the KOReader it was built with, or
an error. Runs in the child.
]]
function Updater.unpack(archive, dest, version)
    Paths.removeTree(dest)
    util.makePath(dest)
    if lfs.attributes(dest, "mode") ~= "directory" then return "disk" end
    local reader = require("ffi/archiver").Reader:new()
    if not reader:open(archive) then return "invalid_file" end
    local failure
    for entry in reader:iterate() do
        local path = entry.path:gsub("^%./", ""):gsub("/$", "")
        local inside = path == "koreader.version" or path == "patches" or path:match("^patches/")
            or path == "plugins" or path == "plugins/foliore.koplugin" or path:match("^plugins/foliore%.koplugin/")
        if not inside or not safePath(path) then
            failure = "invalid_file"
            break
        end
        local target = dest .. "/" .. path
        if entry.mode == "directory" then
            util.makePath(target)
        elseif entry.mode == "file" then
            util.makePath(target:match("^(.*)/"))
            local content = entry.size == 0 and "" or reader:extractToMemory(entry.index)
            if not content then
                failure = "invalid_file"
                break
            end
            if not writeFile(target, content) then
                failure = "disk"
                break
            end
        else
            failure = "invalid_file"
            break
        end
    end
    if not failure and reader.err then failure = "invalid_file" end
    reader:close()
    local plugin = dest .. "/plugins/foliore.koplugin"
    local built = readFile(plugin .. "/foliore/version.lua")
    local koreader = firstLine(dest .. "/koreader.version")
    if not failure and (not built or built:match('return "([^"\n]+)"') ~= version or not koreader
        or not Paths.exists(plugin .. "/main.lua") or not Paths.exists(plugin .. "/foliore/app.lua")
        or lfs.attributes(dest .. "/patches", "mode") ~= "directory") then
        failure = "invalid_file"
    end
    if failure then
        Paths.removeTree(dest)
        return failure
    end
    return nil, koreader
end

--[[--
Turns the release's zip into the tar KOReader's launcher unpacks over KOReader
(koreader.updated.tar): what the zip has in foliore/koreader/, as koreader/.
Leaves out documents/Foliore.sh, which the Kindle would index again. Returns
nil, or an error. Runs in the child.
]]
function Updater.repack(zip, tar)
    local ffi = require("ffi")
    require("ffi/libarchive_h")
    local lib = ffi.loadlib("archive", "13")
    local reader = require("ffi/archiver").Reader:new()
    if not reader:open(zip) then return "invalid_file" end
    os.remove(tar)
    local out = ffi.gc(lib.archive_write_new(), lib.archive_free)
    if lib.archive_write_set_format_by_name(out, "gnutar") ~= lib.ARCHIVE_OK
        or lib.archive_write_open_filename(out, tar) ~= lib.ARCHIVE_OK then
        reader:close()
        return "disk"
    end
    local failure
    local found = {}
    for entry in reader:iterate() do
        local path = entry.path:match("^foliore/(koreader/.*)$")
        if path and entry.mode == "file" then
            local content = entry.size == 0 and "" or reader:extractToMemory(entry.index)
            if not safePath(path) or not content then
                failure = "invalid_file"
                break
            end
            local item = ffi.gc(lib.archive_entry_new(), lib.archive_entry_free)
            lib.archive_entry_set_pathname(item, path)
            lib.archive_entry_set_filetype(item, lib.AE_IFREG)
            lib.archive_entry_set_perm(item, tonumber("755", 8))
            lib.archive_entry_set_mtime(item, os.time(), 0)
            lib.archive_entry_set_size(item, #content)
            if lib.archive_write_header(out, item) ~= lib.ARCHIVE_OK
                or (#content > 0 and lib.archive_write_data(out, content, #content) ~= #content) then
                failure = "disk"
                break
            end
            found[path] = true
        elseif path and entry.mode ~= "directory" then
            failure = "invalid_file"
            break
        end
    end
    if not failure and reader.err then failure = "invalid_file" end
    reader:close()
    if lib.archive_write_close(out) ~= lib.ARCHIVE_OK then failure = failure or "disk" end
    for _, needed in ipairs({ "koreader/reader.lua", "koreader/koreader.sh", "koreader/ota/package.index",
        "koreader/plugins/foliore.koplugin/main.lua" }) do
        if not failure and not found[needed] then failure = "invalid_file" end
    end
    if failure then
        os.remove(tar)
        return failure
    end
end

--[[--
Keeps the notes of the versions a downloaded release brings, from this one's
next to the release's own, for the window that asks before updating. Runs in
the child; notes that can't be kept are only not shown.
]]
function Updater.keepNotes(folder, release)
    local list = Release.since(release.notes, Version, release.version)
    local Json = require("foliore/json")
    local path = folder .. "/foliore-notes.json"
    if #list == 0 or not writeFile(path, Json.encode({ version = release.version, notes = Json.array(list) })) then
        os.remove(path)
    end
end

--- Downloads and unpacks the app of a release into ota/foliore-next. Returns {}, { full = true } or { error }.
function Updater.stage(dir, release)
    local folder = dir .. "/ota"
    util.makePath(folder)
    local archive = folder .. "/foliore-download.part"
    local err = Updater.download(release.app, archive, release.app.size * 5)
    if err then return { error = err } end
    local part = folder .. "/foliore-next.part"
    local koreader
    err, koreader = Updater.unpack(archive, part, release.version)
    os.remove(archive)
    if err then return { error = err } end
    if koreader ~= koreaderVersion() then
        -- Built on another KOReader: the whole package is needed.
        Paths.removeTree(part)
        return { full = true }
    end
    -- The new version, and the one it was downloaded on: the launcher uses it on that one only.
    if not writeFile(part .. "/ready", release.version .. "\n" .. Version .. "\n") then
        Paths.removeTree(part)
        return { error = "disk" }
    end
    sync()
    Paths.removeTree(folder .. "/foliore-next")
    if not os.rename(part, folder .. "/foliore-next") then
        Paths.removeTree(part)
        return { error = "disk" }
    end
    -- A whole package that waited for an earlier version is not wanted any more.
    os.remove(folder .. "/koreader.updated.tar")
    os.remove(folder .. "/foliore-package.version")
    Updater.keepNotes(folder, release)
    sync()
    return {}
end

--- Downloads a release's whole package and leaves it for KOReader's launcher. Returns { full = true } or { error }.
function Updater.stagePackage(dir, release)
    local folder = dir .. "/ota"
    util.makePath(folder)
    local zip = folder .. "/foliore-package.part"
    -- The zip, the tar made of it, and what the tar unpacks to.
    local err = Updater.download(release.package, zip, release.package.size * 6)
    if err then return { error = err } end
    local tar = folder .. "/koreader.updated.tar.part"
    err = Updater.repack(zip, tar)
    os.remove(zip)
    if err then return { error = err } end
    if not writeFile(folder .. "/foliore-package.version", release.version .. "\n" .. Version .. "\n") then
        os.remove(tar)
        return { error = "disk" }
    end
    sync()
    Paths.removeTree(folder .. "/foliore-next")
    if not os.rename(tar, folder .. "/koreader.updated.tar") then
        os.remove(tar)
        return { error = "disk" }
    end
    Updater.keepNotes(folder, release)
    sync()
    return { full = true }
end

-- The screens that show the state: the library's top line and Settings.
local function changed()
    local App = package.loaded["foliore/app"]
    if not App then return end
    if App.library then App.library:soon(true) end
    if App.settings then App.settings:refresh() end
end

local cleared = 0
--- Sets the state, for `seconds` when given (a check's answer is shown for a while, then the plain version).
function Updater.set(state, seconds)
    Updater.state = state
    cleared = cleared + 1
    if seconds then
        local mine = cleared
        UIManager:scheduleIn(seconds, function()
            if cleared == mine then
                Updater.state = nil
                changed()
            end
        end)
    end
    changed()
end

local function notify(notice, seconds)
    Updater.notice = notice
    UIManager:scheduleIn(seconds, function()
        if Updater.notice == notice then
            Updater.notice = nil
            changed()
        end
    end)
end

local function retryLater()
    Settings.set("update_checked", os.time() - DAY + RETRY)
end

local function work(force)
    local dir = Updater.base()
    local answer = Network.run(function()
        socketutil:set_timeout(15, 30)
        return Updater.latest()
    end, 60)
    if answer.error then
        logger.warn("Foliore: the check for updates failed:", answer.error)
        if answer.error ~= "cancelled" then retryLater() end
        Updater.set(force and { kind = "offline" } or nil, force and 10 or nil)
        return
    end
    local release = answer.release
    if not release or not Release.newer(release.version, Version) or release.version == Settings.get("update_skip") then
        Settings.set("update_checked", os.time())
        Updater.set(force and { kind = "current" } or nil, force and 10 or nil)
        return
    end
    Updater.set({ kind = "downloading", version = release.version })
    local got = Network.run(function()
        socketutil:set_timeout(20, 120)
        return Updater.stage(dir, release)
    end, 1800)
    if got.full and not got.error then
        if release.package then
            got = Network.run(function()
                socketutil:set_timeout(20, 300)
                return Updater.stagePackage(dir, release)
            end, 3600)
        else
            got = { error = "no_package" }
        end
    end
    if got.error then
        logger.warn("Foliore: the update to", release.version, "failed:", got.error)
        if got.error ~= "cancelled" then retryLater() end
        Updater.set(force and { kind = "failed", version = release.version } or nil, force and 30 or nil)
        return
    end
    Settings.set("update_checked", os.time())
    Updater.set({ kind = "ready", version = release.version, full = got.full })
end

local running_since
--[[--
Asks GitHub for a newer version, at most once a day unless forced (a tap on
the version in Settings), and downloads it.
]]
function Updater.check(force)
    if not Updater.base() or http.PROXY then return end
    if running_since and os.time() - running_since < 3600 then return end
    if Updater.state and Updater.state.kind == "ready" then return end
    -- Asked for with the Wi-Fi off in Automatic: wifi.lua turns it on, and asks again once connected.
    if force and require("foliore/wifi").forUpdate() then return end
    local last = Settings.get("update_checked")
    if not force and type(last) == "number" and last <= os.time() and os.time() - last < DAY then return end
    running_since = os.time()
    if force then Updater.set({ kind = "checking" }) end
    Network.defer(function()
        local ok, err = pcall(work, force)
        running_since = nil
        if not ok then
            logger.warn("Foliore: the update check failed", err)
            Updater.set(force and { kind = "offline" } or nil, force and 10 or nil)
        end
    end)
end

--- Whether a check (or its download) is under way: the Wi-Fi it needs stays on (wifi.lua).
function Updater.busy()
    return running_since ~= nil and os.time() - running_since < 3600
end

--- Restarts KOReader on the downloaded version, showing what it does meanwhile.
function Updater.apply()
    local state = Updater.state
    if not state or state.kind ~= "ready" or Updater.applying then return end
    Updater.applying = true
    Settings.set("update_pending", state.version)
    require("foliore/ui/updating"):new{ version = state.version }:show(require("foliore/ui/refresh").SCREEN)
    UIManager:forceRePaint()
    UIManager:scheduleIn(0.5, function()
        require("foliore/app").leave(false, true)
    end)
end

--[[--
The notes of the versions the waiting update brings, newest first ({ version,
text }, as in release.json), or nil when it came without them.
]]
function Updater.notes()
    local state = Updater.state
    if not state or state.kind ~= "ready" or not Updater.base() then return nil end
    local kept = require("foliore/json").decode(readFile(ota("foliore-notes.json"), 1024 * 1024) or "")
    if type(kept) ~= "table" or kept.version ~= state.version then return nil end
    local list = Release.since(kept.notes, Version, state.version)
    return #list > 0 and list or nil
end

--[[--
Update, tapped: the notes of what it brings first, in a window by anchor ({ y,
h }: the line or row tapped), Update in it; straight to it without notes.
]]
function Updater.offer(anchor)
    local notes = Updater.notes()
    if not notes then return Updater.apply() end
    require("foliore/ui/changes"):new{ version = Updater.state.version, notes = notes, anchor = anchor }:show()
end

--- The library's top line about updates: its text, and an action's label and function; nil when there is none.
function Updater.line()
    local notice = Updater.notice
    if notice then
        return I18n.t(notice.kind == "restored" and "update.restored" or "update.updated", { version = notice.version })
    end
    local state = Updater.state
    if state and state.kind == "ready" then
        return I18n.t("update.readyLine", { version = state.version }), I18n.t("update.install"), Updater.offer
    end
end

--[[--
What Settings › About shows right of the version while there is news: its
text, and an action's label and function; nil for the plain version.
]]
function Updater.row()
    local state = Updater.state
    if not state then return nil end
    local function again() Updater.check(true) end
    if state.kind == "checking" then
        return I18n.t("update.checking")
    elseif state.kind == "downloading" then
        return I18n.t("update.downloading", { version = state.version })
    elseif state.kind == "ready" then
        return I18n.t("update.ready", { version = state.version }), I18n.t("update.install"), Updater.offer
    elseif state.kind == "current" then
        return I18n.t("update.current")
    elseif state.kind == "offline" then
        return I18n.t("update.offline"), I18n.t("sync.retry"), again
    elseif state.kind == "failed" then
        return I18n.t("update.failed", { version = state.version }), I18n.t("sync.retry"), again
    end
end

local started = false
--[[--
Once Foliore shows: tells the launcher this version started, puts in place
the shortcut it came with, says what it did since the last start, finds what
waits for the next one, and checks for updates after each sync.
]]
function Updater.started()
    if started or not Updater.base() then return end
    started = true
    local ok, err = pcall(function()
        os.remove(ota("foliore-trial"))
        local restored = firstLine(ota("foliore-restored"))
        local pending = Settings.get("update_pending")
        if restored then
            os.remove(ota("foliore-restored"))
            Settings.set("update_skip", restored)
            notify({ kind = "restored", version = restored }, 8)
        elseif pending == Version then
            notify({ kind = "updated", version = Version }, 4)
        end
        if pending ~= nil then Settings.set("update_pending", nil) end
        -- What an interrupted download left, and what KOReader keeps of its own updates.
        for _, name in ipairs({ "foliore-download.part", "foliore-package.part", "koreader.updated.tar.part", "koreader.installed.tar" }) do
            os.remove(ota(name))
        end
        Paths.removeTree(ota("foliore-next.part"))
        local ready = waiting(ota("foliore-next/ready"))
        local full = waiting(ota("foliore-package.version"))
        if ready then
            Updater.state = { kind = "ready", version = ready }
        elseif full and Paths.exists(ota("koreader.updated.tar")) then
            Paths.removeTree(ota("foliore-next"))
            Updater.state = { kind = "ready", version = full, full = true }
        else
            Paths.removeTree(ota("foliore-next"))
            os.remove(ota("foliore-package.version"))
            os.remove(ota("foliore-notes.json"))
        end
    end)
    if not ok then logger.warn("Foliore: reading the update state failed", err) end
    -- The shortcut in the Kindle's library, when this version brought a new one.
    local done, shortcut, why = pcall(function()
        local Shortcut = require("foliore/shortcut")
        return Shortcut.update(Paths.plugin() .. "/shortcut.sh", Shortcut.PATH, Shortcut.TEMP, sync)
    end)
    if shortcut ~= "same" then logger.info("Foliore: the shortcut in the Kindle's library:", done, shortcut, why) end
    Sync.listen(function(event)
        if event.phase == "done" then Updater.check() end
    end)
end

return Updater
