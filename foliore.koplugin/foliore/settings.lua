--[[--
The device's sign-in and preferences: the server's address, the device's
token (never the password), the account, the language.
]]
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")

local Settings = {}

local store

local function open()
    if not store then
        store = LuaSettings:open(DataStorage:getSettingsDir() .. "/foliore.lua")
    end
    return store
end

function Settings.get(key, default)
    local value = open():readSetting(key)
    if value == nil then
        return default
    end
    return value
end

function Settings.set(key, value)
    local s = open()
    if value == nil then
        s:delSetting(key)
    else
        s:saveSetting(key, value)
    end
    s:flush()
end

function Settings.signedIn()
    return Settings.get("token") ~= nil and Settings.get("server") ~= nil
end

--- Forgets the sign-in (the device was disconnected, or signs out).
function Settings.signOut()
    local s = open()
    s:delSetting("token")
    s:delSetting("account")
    s:flush()
end

return Settings
