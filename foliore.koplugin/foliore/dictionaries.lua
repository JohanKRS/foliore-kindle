--[[--
The server's dictionaries (Settings › Dictionaries on the web: Wiktionary, in
StarDict, the format KOReader reads), kept on the Kindle for KOReader's lookup.

Each sync asks for the list (GET device/dictionaries): a dictionary the server
no longer has leaves the Kindle at once, and one that is new or changed is
downloaded after the books, file by file, in a process of its own so that the
Kindle stays free to use meanwhile. Its files go into a folder beside the
others and take their place whole once all came, so KOReader never sees half a
dictionary; a download cut short goes on from the files that came.

They live in KOReader's own dictionary folder (data/dict/foliore/<id>), each
folder with a .version file: the version the server gave, which is all there
is to know which one the Kindle has.
]]
local Api = require("foliore/api")
local DataStorage = require("datastorage")
local Store = require("foliore/store")
local Paths = require("foliore/paths")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local Dictionaries = {
    downloading = false,
    generation = 0,
}

-- A dictionary's id: the language of its words, then of its definitions (pt-en, roa-gpm-pt).
local ID = "^[a-z][a-z][a-z]?%-[a-z][a-z][a-z]?[%-a-z]*$"

--- KOReader's dictionary folder, as its lookup finds it (readerdictionary.lua).
local function koreaderDir()
    return G_defaults:readSetting("STARDICT_DATA_DIR") or os.getenv("STARDICT_DATA_DIR")
        or DataStorage:getDataDir() .. "/data/dict"
end

--- The folder of Foliore's dictionaries, inside KOReader's.
function Dictionaries.dir()
    return koreaderDir() .. "/foliore"
end

local function isDir(path)
    return lfs.attributes(path, "mode") == "directory"
end

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local text = f:read("*a")
    f:close()
    return text
end

--- The version of a dictionary here (nil when it is not here).
function Dictionaries.version(id)
    if type(id) ~= "string" or not id:match(ID) then return nil end
    local text = readFile(Dictionaries.dir() .. "/" .. id .. "/.version")
    return text and text:match("^%s*(%S+)")
end

--- A file's name as the server gives it, safe to write: "pt-en.idx", "res/a.png".
local function safeName(name)
    if type(name) ~= "string" or name == "" or #name > 200 then
        return false
    end
    local base = name:match("^res/(.+)$") or name
    return not base:find("/", 1, true) and not base:find("^%.") and not base:find("%.%.") and base:match("^[%w%._%-]+$") ~= nil
end

--[[--
What the server lists (its answer to device/dictionaries), checked: { id, words,
definitions, name, version, files = { { name, size } }, bytes }.
]]
function Dictionaries.parse(json)
    if type(json) ~= "table" or not Store.isArray(json.dictionaries) then return nil end
    local list, ids = {}, {}
    for _, entry in ipairs(json.dictionaries) do
        if type(entry) == "table" and type(entry.id) == "string" and entry.id:match(ID) and type(entry.version) == "string"
            and #entry.id <= 64 and not ids[entry.id] and #entry.version <= 128 and entry.version:match("^%w+$") and Store.isArray(entry.files) then
            ids[entry.id] = true
            local files, names, bytes = {}, {}, 0
            for _, file in ipairs(entry.files) do
                if type(file) == "table" and safeName(file.name) and not names[file.name:lower()]
                    and type(file.size) == "number" and file.size >= 0 and file.size == math.floor(file.size) then
                    names[file.name:lower()] = true
                    files[#files + 1] = { name = file.name, size = tonumber(file.size) or 0 }
                    bytes = bytes + file.size
                else return nil end
            end
            local id = entry.id
            if not names[id .. ".ifo"] or not names[id .. ".idx"]
                or not (names[id .. ".dict"] or names[id .. ".dict.dz"]) then return nil end
            list[#list + 1] = {
                id = entry.id,
                words = type(entry.words) == "string" and entry.words or entry.id:match("^(.-)%-[a-z]+$"),
                definitions = type(entry.definitions) == "string" and entry.definitions or entry.id:match("%-([a-z]+)$"),
                name = type(entry.name) == "string" and entry.name or entry.id,
                version = entry.version,
                files = files,
                bytes = bytes,
            }
        else return nil end
    end
    return list
end

--- The dictionaries here, by id (the server's last list, those the Kindle has).
function Dictionaries.known()
    local saved = Store.get("dictionaries")
    local known = {}
    for _, entry in ipairs(type(saved) == "table" and saved.list or {}) do
        if Dictionaries.version(entry.id) then
            known[entry.id] = entry
        end
    end
    return known
end

--- The languages of the definitions in the order the reader wants them (the server's, the reader's own first).
function Dictionaries.order()
    local saved = Store.get("dictionaries")
    return type(saved) == "table" and saved.definitions or {}
end

--[[--
KOReader reads its list of dictionaries once: it is read again (now in the
reader open, or when the next book opens), and Foliore's come first, in the
order of the languages of their definitions.
]]
function Dictionaries.reload()
    local ok, ReaderDictionary = pcall(require, "apps/reader/modules/readerdictionary")
    if ok and ReaderDictionary then
        -- The list is a local of KOReader's module, which its own downloader resets the same way.
        local i = 1
        while true do
            local name = debug.getupvalue(ReaderDictionary.init, i)
            if not name then
                break
            end
            if name == "available_ifos" then
                debug.setupvalue(ReaderDictionary.init, i, nil)
                break
            end
            i = i + 1
        end
    end
    Dictionaries.setOrder()
    local ReaderUI = package.loaded["apps/reader/readerui"]
    local reader = ReaderUI and ReaderUI.instance
    if reader and reader.dictionary then
        local done, err = pcall(function()
            reader.dictionary.dicts_order = G_reader_settings:readSetting("dicts_order", {})
            reader.dictionary:init()
            if Dictionaries.prefer then
                Dictionaries.prefer(reader)
            end
        end)
        if not done then
            logger.warn("Foliore: KOReader's dictionaries could not be read again", err)
        end
    end
end

--- KOReader's order of dictionaries: Foliore's first, by the languages of their definitions.
function Dictionaries.setOrder()
    local order = G_reader_settings:readSetting("dicts_order", {})
    local rank = {}
    for i, code in ipairs(Dictionaries.order()) do
        rank[code] = i
    end
    local ours = {}
    for id, entry in pairs(Dictionaries.known()) do
        ours[#ours + 1] = { file = Dictionaries.dir() .. "/" .. id .. "/" .. id .. ".ifo", entry = entry }
    end
    table.sort(ours, function(a, b)
        local ra, rb = rank[a.entry.definitions] or 99, rank[b.entry.definitions] or 99
        if ra ~= rb then
            return ra < rb
        end
        return a.entry.id < b.entry.id
    end)
    local dir = Dictionaries.dir() .. "/"
    for file in pairs(order) do
        if file:sub(1, #dir) == dir then
            order[file] = nil
        end
    end
    -- The Kindle's own (any added to KOReader by hand) keep their order, after Foliore's.
    local manual = {}
    for file in pairs(order) do manual[#manual + 1] = file end
    table.sort(manual, function(a, b)
        return order[a] < order[b] or order[a] == order[b] and a < b
    end)
    for i, file in ipairs(manual) do order[file] = i + #ours end
    for i, item in ipairs(ours) do
        order[item.file] = i
    end
    G_reader_settings:saveSetting("dicts_order", order)
end

function Dictionaries.cancel()
    Dictionaries.generation = Dictionaries.generation + 1
    Dictionaries.downloading = false
end

--- Forget this account’s downloaded dictionaries after an explicit disconnect.
function Dictionaries.forget()
    local dir = Dictionaries.dir()
    if not Paths.removeTree(dir) then return false end
    if isDir(koreaderDir()) and not require("ffi/util").fsyncDirectory(koreaderDir()) then return false end
    Dictionaries.reload()
    return true
end

--[[--
After the list of books: the server's list of dictionaries. Those it no longer
has leave the Kindle; gives back what is to be downloaded ({ entry, files }),
or nil when the server has no dictionaries to give (before Foliore Web 0.28).
]]
function Dictionaries.check(no_save)
    local result = Api.request({ route = "device/dictionaries", timeout = { 10, 30 } })
    if result.status == 404 then return nil end
    if result.status ~= 200 or not result.json then return nil, result.error or "dictionary" end
    local list = Dictionaries.parse(result.json)
    if not list then return nil, "invalid_manifest" end
    local definitions = {}
    for _, code in ipairs(type(result.json.definitions) == "table" and result.json.definitions or {}) do
        if type(code) == "string" then
            definitions[#definitions + 1] = code
        end
    end
    Store.set("dictionaries", { list = list, definitions = definitions })
    if not no_save then
        Store.save()
    end

    local wanted = {}
    for _, entry in ipairs(list) do
        wanted[entry.id] = entry
    end
    local dir = Dictionaries.dir()
    if lfs.symlinkattributes(dir, "mode") == "link" then return nil, "disk" end
    util.makePath(dir)
    local changed = false
    for name in lfs.dir(dir) do
        local path = dir .. "/" .. name
        if name ~= "." and name ~= ".." and isDir(path) then
            local id = name:match("^%.new%-(.+)$") or name
            local entry = wanted[id]
            local old_id = name:match("^%.old%-(.+)$")
            if old_id and wanted[old_id] and not isDir(dir .. "/" .. old_id) then
                -- Power was lost between the two renames.
                if not os.rename(path, dir .. "/" .. old_id) then return nil, "disk" end
                changed = true
            elseif old_id or not id:match(ID) or not entry
                or (id ~= name and readFile(path .. "/.version") ~= entry.version) then
                -- Gone from the server, a download of another version, or what a swap left behind.
                if not Paths.removeTree(path) then return nil, "disk" end
                changed = changed or id == name
            end
        end
    end

    local jobs = {}
    for _, entry in ipairs(list) do
        if Dictionaries.version(entry.id) ~= entry.version then
            jobs[#jobs + 1] = entry
        end
    end
    if changed then
        Dictionaries.reload()
    else
        Dictionaries.setOrder()
    end
    return jobs
end

--- Downloads one file in a process of its own; done(status) runs when it ends.
local function fetchFile(entry, file, path, done)
    Api.defer(function()
        done(Api.request({
            route = "device/dictionary-file", query = { id = entry.id, file = file.name },
            file = path, directory = Dictionaries.dir(), size = file.size, timeout = { 30, 3600 },
        }))
    end)
end

--- Puts a dictionary whose files all came in place of the one before it.
local function swap(entry)
    local dir = Dictionaries.dir()
    local new, current, old = dir .. "/.new-" .. entry.id, dir .. "/" .. entry.id, dir .. "/.old-" .. entry.id
    if isDir(old) and not Paths.removeTree(old) then return false end
    if isDir(current) and not os.rename(current, old) then
        return false
    end
    if not os.rename(new, current) then
        os.rename(old, current)
        return false
    end
    if not require("ffi/util").fsyncDirectory(dir) then return false end
    return Paths.removeTree(old)
end

--[[--
Downloads the dictionaries check() gave, one after the other, each file in a
process of its own. report({ done, total, id }) as each dictionary starts,
and with done = total at the end; then finished(failures, cause, ids of those that did not come), or offline(reason)
when the network went away (reason "signed_out": the device was disconnected).
]]
function Dictionaries.download(jobs, report, finished, offline)
    if Dictionaries.downloading or not jobs or #jobs == 0 then
        return false
    end
    Dictionaries.downloading = true
    local generation = Dictionaries.generation
    local dir = Dictionaries.dir()
    local index, failures = 0, 0
    -- The ids of the dictionaries that did not come.
    local missed = {}
    local function fail(entry)
        failures = failures + 1
        missed[#missed + 1] = entry.id
    end
    local nextDictionary

    local function finish(callback, ...)
        Dictionaries.downloading = false
        if callback then
            callback(...)
        end
    end

    nextDictionary = function()
        if generation ~= Dictionaries.generation then return end
        index = index + 1
        local entry = jobs[index]
        if not entry then
            report({ done = #jobs, total = #jobs })
            return finish(finished, failures, nil, missed)
        end
        report({ done = index - 1, total = #jobs, id = entry.id })
        local new = dir .. "/.new-" .. entry.id
        if not Paths.confined(dir, new .. "/res") or not Paths.confined(dir, new .. "/.version") then
            fail(entry)
            return UIManager:nextTick(nextDictionary)
        end
        util.makePath(new .. "/res")
        local marker = new .. "/.version"
        if readFile(marker) ~= entry.version then
            if not util.writeToFile(entry.version, marker, true) or readFile(marker) ~= entry.version then
                fail(entry)
                return UIManager:nextTick(nextDictionary)
            end
        end
        local file_index = 0
        local function nextFile()
            if generation ~= Dictionaries.generation then return end
            file_index = file_index + 1
            local file = entry.files[file_index]
            if not file then
                if swap(entry) then
                    Dictionaries.reload()
                else
                    fail(entry)
                end
                return UIManager:scheduleIn(0.05, nextDictionary)
            end
            local path = new .. "/" .. file.name
            if not Paths.confined(dir, path) then
                fail(entry)
                return UIManager:nextTick(nextDictionary)
            end
            -- A file that came before a sync cut short (written whole, or not at all).
            if lfs.symlinkattributes(path, "mode") == "file" and lfs.attributes(path, "size") == file.size then
                return UIManager:nextTick(nextFile)
            end
            fetchFile(entry, file, path, function(result)
                if generation ~= Dictionaries.generation then return end
                if result.error == "network" or result.error == "cancelled" then
                    return finish(offline)
                end
                if result.status == 401 then
                    return finish(offline, result)
                end
                if result.error == "space" then return finish(finished, failures + #jobs - index + 1, "space", missed) end
                if result.status ~= 200 or result.error then
                    -- This dictionary waits for the next sync; the others come.
                    logger.warn("Foliore: a dictionary's file did not come", entry.id, file.name, result.error or result.status)
                    fail(entry)
                    return UIManager:scheduleIn(0.05, nextDictionary)
                end
                UIManager:scheduleIn(0.05, nextFile)
            end)
        end
        nextFile()
    end
    UIManager:nextTick(nextDictionary)
    return true
end

-- Wiktionary's codes for the languages of words that books name otherwise.
local ALIASES = {
    sr = { "sh" }, hr = { "sh" }, bs = { "sh" }, cnr = { "sh" },
    nb = { "no", "nb" }, nn = { "no", "nn" }, no = { "no", "nb" },
    fil = { "tl" }, tl = { "tl", "fil" },
    iw = { "he" }, ["in"] = { "id" }, ji = { "yi" },
    cmn = { "zh" }, yue = { "zh", "yue" },
    ckb = { "ku" }, kmr = { "ku" },
}

--- The codes of the words of a book's language: "pt-BR" → { "pt" }, "sr" → { "sh" }.
function Dictionaries.wordsFor(language)
    local base = tostring(language or ""):lower():gsub("_", "-"):match("^([a-z]+)")
    if not base or base == "" then
        return {}
    end
    base = require("foliore/languages").THREE[base] or base
    return ALIASES[base] or { base }
end

return Dictionaries
