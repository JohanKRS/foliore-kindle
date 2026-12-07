--[[--
Where Foliore keeps its files on the device.

On a Kindle the books live in /mnt/us/foliore, outside documents/, so the
Kindle's own library never lists them. Elsewhere (KOReader's desktop build,
used for development) they live in KOReader's data folder.
]]
local DataStorage = require("datastorage")
local Device = require("device")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")

local Paths = {}

local root

--- The folder that holds the books, the covers and the library's state.
function Paths.root()
    if not root then
        local dir = Device:isKindle() and "/mnt/us/foliore" or DataStorage:getFullDataDir() .. "/foliore"
        assert(lfs.symlinkattributes(dir, "mode") ~= "link", "invalid library directory")
        for _, name in ipairs({ "books", "covers", "cache" }) do
            local path = dir .. "/" .. name
            assert(lfs.symlinkattributes(path, "mode") ~= "link", "invalid library directory")
            util.makePath(path)
        end
        root = dir
    end
    return root
end

-- Inspect each component below the managed root, including an existing target.
function Paths.confined(dir, path)
    if path:sub(1, #dir + 1) ~= dir .. "/" or lfs.symlinkattributes(dir, "mode") == "link" then return false end
    local current = dir
    for part in path:sub(#dir + 2):gmatch("[^/]+") do
        if part == "." or part == ".." then return false end
        current = current .. "/" .. part
        if lfs.symlinkattributes(current, "mode") == "link" then return false end
    end
    return true
end

-- Remove only entries beneath this directory. Unlink symbolic links as leaves.
function Paths.removeTree(path)
    local mode = lfs.symlinkattributes(path, "mode")
    if not mode then return true end
    if mode ~= "directory" then return os.remove(path) end
    for name in lfs.dir(path) do
        if name ~= "." and name ~= ".." and not Paths.removeTree(path .. "/" .. name) then return false end
    end
    return lfs.rmdir(path)
end

local plugin

--- The plugin's own folder (icons, fonts), as an absolute path.
function Paths.plugin()
    if not plugin then
        local source = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("^%./", "")
        plugin = source:gsub("/foliore/paths%.lua$", "")
        if plugin:sub(1, 1) ~= "/" then
            plugin = lfs.currentdir() .. "/" .. plugin
        end
    end
    return plugin
end

-- Book IDs are single path components on both Unix and Kindle's FAT volume.
function Paths.validId(id)
    return type(id) == "string" and #id <= 64 and id ~= "." and id ~= ".."
        and id:match("^[A-Za-z0-9._%-]+$") ~= nil
end

function Paths.book(id)
    assert(Paths.validId(id), "invalid book id")
    return Paths.root() .. "/books/" .. id .. ".epub"
end

--- A book's cover: the grid's (thumb) or the large one (full).
function Paths.cover(id, full)
    assert(Paths.validId(id), "invalid book id")
    return Paths.root() .. "/covers/" .. id .. (full and "-full" or "") .. ".jpg"
end

function Paths.state()
    return Paths.root() .. "/library.json"
end

function Paths.cache(name)
    return Paths.root() .. "/cache/" .. name
end

function Paths.exists(path)
    return lfs.attributes(path, "mode") == "file"
end

-- This empty file survives removal of books, covers, caches and dictionaries.
-- After an interrupted removal it keeps the old library locked across restarts.
function Paths.removalPending()
    return lfs.symlinkattributes(Paths.root() .. "/account-removal.pending", "mode") ~= nil
end

function Paths.beginRemoval()
    local dir = Paths.root()
    local marker = dir .. "/account-removal.pending"
    if not Paths.confined(dir, marker) then return false end
    local file = io.open(marker, "ab")
    if not file or not file:close() then return false end
    return require("ffi/util").fsyncDirectory(dir)
end

function Paths.finishRemoval()
    local dir = Paths.root()
    return os.remove(dir .. "/account-removal.pending") and require("ffi/util").fsyncDirectory(dir)
end

-- KOReader keeps its recent books outside the Foliore library. Retain other
-- documents and remove only managed EPUBs, including the last-opened setting.
function Paths.clearHistory()
    local history = require("readhistory")
    local dir = Paths.root() .. "/books"
    local prefix = (require("ffi/util").realpath(dir) or dir) .. "/"
    local function managed(file)
        if type(file) ~= "string" or file:sub(1, #prefix) ~= prefix then return false end
        return Paths.validId(file:sub(#prefix + 1):match("^(.*)%.epub$"))
    end
    local keep, remove = {}, {}
    for index, item in ipairs(history.hist) do
        if managed(item.file) then remove[#remove + 1] = index
        else keep[#keep + 1] = { time = item.time, file = item.file } end
    end
    if #remove > 0 then
        local base = DataStorage:getDataDir()
        local file = base .. "/history.lua"
        if not Paths.confined(base, file) or not Paths.confined(base, file .. ".tmp")
            or not require("foliore/diskstate").writeBytes(file, "return " .. require("dump")(keep) .. "\n") then
            return false
        end
        for i = #remove, 1, -1 do
            local index = remove[i]
            history:removeItem(history.hist[index], index, true)
        end
    end
    if #remove > 0 or managed(G_reader_settings:readSetting("lastfile")) then
        history:ensureLastFile()
        G_reader_settings:flush()
    end
    return true
end

--- Removes a book's file and KOReader's notes about it (its .sdr folder).
function Paths.removeBook(id)
    local dir = Paths.root()
    if not Paths.validId(id) or not Paths.confined(dir, dir .. "/books") or not Paths.confined(dir, dir .. "/covers") then
        return false
    end
    for _, file in ipairs({ Paths.book(id), Paths.cover(id, false), Paths.cover(id, true) }) do
        if lfs.symlinkattributes(file) and not os.remove(file) then return false end
    end
    return Paths.removeNotes(id)
end

--- Removes only KOReader's notes about a book (its .sdr folder: the place, the layout), for a new text of it.
function Paths.removeNotes(id)
    local dir = Paths.root()
    if not Paths.validId(id) or not Paths.confined(dir, dir .. "/books") then
        return false
    end
    return Paths.removeTree(dir .. "/books/" .. id .. ".sdr")
end

function Paths.clearDownloads()
    local dir = Paths.root()
    if lfs.symlinkattributes(dir, "mode") ~= "directory" then return false end
    for _, name in ipairs({ "books", "covers", "cache" }) do
        if not Paths.removeTree(dir .. "/" .. name) then return false end
        util.makePath(dir .. "/" .. name)
    end
    return true
end

return Paths
