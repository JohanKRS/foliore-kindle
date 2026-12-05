--[[--
Where Foliore keeps its files on the device.

On a Kindle the books live in /mnt/us/foliore, outside documents/, so the
Kindle's own library never lists them. Elsewhere (KOReader's desktop build,
used for development) they live in KOReader's data folder.
]]
local DataStorage = require("datastorage")
local Device = require("device")
local lfs = require("libs/libkoreader-lfs")
local ffiUtil = require("ffi/util")
local util = require("util")

local Paths = {}

local root

--- The folder that holds the books, the covers and the library's state.
function Paths.root()
    if not root then
        if Device:isKindle() then
            root = "/mnt/us/foliore"
        else
            root = DataStorage:getFullDataDir() .. "/foliore"
        end
        util.makePath(root .. "/books")
        util.makePath(root .. "/covers")
        util.makePath(root .. "/cache")
    end
    return root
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

function Paths.book(id)
    return Paths.root() .. "/books/" .. id .. ".epub"
end

--- A book's cover: the grid's (thumb) or the large one (full).
function Paths.cover(id, full)
    return Paths.root() .. "/covers/" .. id .. (full and "-full" or "") .. ".jpg"
end

function Paths.state()
    return Paths.root() .. "/library.lua"
end

function Paths.cache(name)
    return Paths.root() .. "/cache/" .. name
end

function Paths.exists(path)
    return lfs.attributes(path, "mode") == "file"
end

--- Removes a book's file and KOReader's notes about it (its .sdr folder).
function Paths.removeBook(id)
    local file = Paths.book(id)
    os.remove(file)
    local sdr = Paths.root() .. "/books/" .. id .. ".sdr"
    if lfs.attributes(sdr, "mode") == "directory" then
        ffiUtil.purgeDir(sdr)
    end
    os.remove(Paths.cover(id, false))
    os.remove(Paths.cover(id, true))
end

return Paths
