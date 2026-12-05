--[[--
The device's sign-in and preferences: the server's address, the device's
token (never the password), the account, the language.
]]
local DataStorage = require("datastorage")
local Disk = require("foliore/diskstate")
local Json = require("foliore/json")
local Paths = require("foliore/paths")
local lfs = require("libs/libkoreader-lfs")

local Settings = {}

local store, locked
local function path(name)
    return DataStorage:getSettingsDir() .. "/" .. name
end

local function open()
    if store then return store end
    local json = path("foliore.json")
    if lfs.symlinkattributes(json) then
        if Paths.confined(DataStorage:getSettingsDir(), json) then store = Disk.read(json, Json.decode) end
    else
        for _, name in ipairs({ "foliore.lua", "foliore.lua.old" }) do
            local file = path(name)
            if Paths.confined(DataStorage:getSettingsDir(), file) then
                store = Disk.read(file, function(bytes)
                    -- LuaSettings puts the filename in a comment before its data.
                    return Disk.legacy((bytes:gsub("^%-%- [^\n]*\n", "", 1)))
                end)
            end
            if type(store) == "table" then break end
        end
    end
    if type(store) ~= "table" then store = {} end
    return store
end

local function save(data)
    local dir, json = DataStorage:getSettingsDir(), path("foliore.json")
    if not Paths.confined(dir, json) or not Paths.confined(dir, json .. ".tmp")
        or not Disk.write(json, data, false) then return false end
    store = data
    -- After migration no legacy backup should restore an old token.
    for _, name in ipairs({ "foliore.lua", "foliore.lua.old" }) do
        local file = path(name)
        if lfs.symlinkattributes(file) and not os.remove(file) then return false end
    end
    return true
end

local function copy()
    local data = {}
    for key, value in pairs(open()) do data[key] = value end
    return data
end

function Settings.get(key, default)
    if locked and key == "token" then return nil end
    local value = open()[key]
    if value == nil then
        return default
    end
    return value
end

function Settings.set(key, value)
    if type(value) ~= "table" and open()[key] == value and lfs.symlinkattributes(path("foliore.json")) then
        return true
    end
    local data = copy()
    data[key] = value
    return save(data)
end

function Settings.signIn(answer, server, address)
    local data = copy()
    data.address, data.server, data.device, data.token = address, server, answer.device, answer.token
    if not save(data) then return false end
    locked = false
    return true
end

function Settings.lock()
    locked = true
end

function Settings.signedIn()
    return Settings.get("token") ~= nil and Settings.get("server") ~= nil
end

--- Forgets the sign-in (the device was disconnected, or signs out).
function Settings.signOut(clear_account)
    Settings.lock()
    local data = copy()
    data.token, data.account = nil, nil
    if clear_account then data.avatar_version, data.device = nil, nil end
    return save(data)
end

return Settings
