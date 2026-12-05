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

--- Removes a book's file and KOReader's notes about it (its .sdr folder).
function Paths.removeBook(id)
    if not Paths.validId(id) then return end
    local file = Paths.book(id)
    if not Paths.confined(Paths.root(), file) then return false end
    os.remove(file)
    local sdr = Paths.root() .. "/books/" .. id .. ".sdr"
    Paths.removeTree(sdr)
    if Paths.confined(Paths.root(), Paths.cover(id, false)) then os.remove(Paths.cover(id, false)) end
    if Paths.confined(Paths.root(), Paths.cover(id, true)) then os.remove(Paths.cover(id, true)) end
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
