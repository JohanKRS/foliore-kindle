--[[--
Foliore instead of KOReader's file browser: KOReader starts on Foliore's
library, and leaving a book comes back to it. Also keeps the first run quiet
(no KOReader quick start, no colour notice on a Kindle Colorsoft).

Runs after KOReader's interface is ready (a "2-" patch), before anything is
shown.
]]
local DataStorage = require("datastorage")
local Device = require("device")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local root
for _, dir in ipairs({ "plugins/foliore.koplugin", DataStorage:getDataDir() .. "/plugins/foliore.koplugin" }) do
    if lfs.attributes(dir .. "/foliore/app.lua", "mode") == "file" then
        root = dir
        break
    end
end
if not root then
    logger.warn("Foliore: the plugin is missing; KOReader starts as usual")
    return
end
package.path = root .. "/?.lua;" .. package.path

local function app()
    return require("foliore/app")
end

-- Amazon must own input when it asks for the PIN on wake.
if Device:isKindle() and os.getenv("FOLIORE_KEEP_PASSCODE") == "yes" then
    Device.intoScreenSaver = function() app().leave(true) end
end

-- Always start on Foliore's library, never on the last book or KOReader's quick start guide.
G_reader_settings:saveSetting("start_with", "filemanager")
local QuickStart = require("ui/quickstart")
QuickStart.isShown = function()
    return true
end
if Device:hasColorScreen() and not G_reader_settings:has("color_rendering") then
    G_reader_settings:makeTrue("color_rendering")
end
-- Kindle Colorsoft / Scribe Colorsoft: Kaleido waveforms (GL16/GLRC16/GCC16) and clean UI updates.
local ok_eink, err_eink = pcall(function()
    require("foliore/ui/eink").setup()
end)
if not ok_eink then
    logger.warn("Foliore: e-ink display setup failed", err_eink)
end

-- KOReader's reader made Foliore's: its menus, status bar and gestures give way to Foliore's bars.
require("foliore/reader/koreader").setup()

-- The sleep screen: the cover of the book being read (and how much was read, when chosen).
require("foliore/sleep").setup()

-- The Wi-Fi as Foliore runs it (off, automatic or on), on KOReader's sleep, wake and network events,
-- with or without a book open; and a sync whenever the Wi-Fi connects. The battery's log
-- (foliore/battery.lua) notes the same events, and the charger's.
do
    local Wifi = require("foliore/wifi")
    Wifi.setup()
    local Battery = require("foliore/battery")
    Battery.setup()
    local for_wifi = { onSuspend = true, onResume = true, onNetworkConnected = true }
    local for_battery = { onSuspend = true, onResume = true, onCharging = true, onNotCharging = true,
        onNetworkConnected = true, onNetworkDisconnected = true }
    local UIManager = require("ui/uimanager")
    local broadcast = UIManager.broadcastEvent
    function UIManager:broadcastEvent(event)
        local handled = broadcast(self, event)
        local name = event and event.handler
        if name and for_battery[name] then
            local ok, err = pcall(Battery.event, name:sub(3))
            if not ok then logger.warn("Foliore: the battery log could not follow", name, err) end
        end
        if name and for_wifi[name] then
            local ok, err = pcall(Wifi.event, name:sub(3))
            if not ok then logger.warn("Foliore: the Wi-Fi could not follow", name, err) end
        end
        return handled
    end
end

local FileManager = require("apps/filemanager/filemanager")
FileManager.showFiles = function()
    app().showHome()
end

local ReaderUI = require("apps/reader/readerui")
ReaderUI.showFileManager = function()
    app().showHome()
end
