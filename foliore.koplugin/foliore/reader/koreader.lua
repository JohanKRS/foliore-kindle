--[[--
KOReader's reader, made Foliore's: its menus (a tap at the top or the bottom),
its status bar and its gestures plugin give way to Foliore's bars
(reader/controls.lua) and reading line (reader/footer.lua). Called once, at
start, by patches/2-foliore.lua, before any book opens.
]]
local util = require("util")

local KOReader = {}

function KOReader.setup()
    -- KOReader's own menus never open from a tap or a swipe: a tap in the middle opens Foliore's.
    local ReaderMenu = require("apps/reader/modules/readermenu")
    ReaderMenu.initGesListener = function() end
    local ReaderConfig = require("apps/reader/modules/readerconfig")
    ReaderConfig.initGesListener = function() end

    -- KOReader's status bar is off: Foliore draws its own reading line.
    local ReaderFooter = require("apps/reader/modules/readerfooter")
    local footer = G_reader_settings:readSetting("footer") or util.tableDeepCopy(ReaderFooter.default_settings)
    footer.disabled = true
    G_reader_settings:saveSetting("footer", footer)

    -- No corner taps, two-finger swipes and the like of KOReader's gestures plugin.
    local disabled = G_reader_settings:readSetting("plugins_disabled") or {}
    disabled.gestures = true
    G_reader_settings:saveSetting("plugins_disabled", disabled)

    -- No icon in the top corner while a book is laid out again after a change (KOReader's
    -- partial re-rendering, then the full one in the background): the work goes on unseen.
    local ReaderFlipping = require("apps/reader/modules/readerflipping")
    ReaderFlipping.rolling_rendering_state_icons = {}

    -- At a book's end, no KOReader dialog: the place says it is read (the server marks it).
    G_reader_settings:saveSetting("end_document_action", "nothing")

    -- No hyphenation, as on the web (Foliore's typography sets each book too).
    G_reader_settings:makeFalse("hyphenation")

    -- The screen is never inverted outside a book: Foliore's dark interface is its own palette.
    if G_reader_settings:isTrue("night_mode") then
        G_reader_settings:makeFalse("night_mode")
        local Screen = require("device").screen
        if Screen.night_mode then
            Screen:toggleNightMode()
        end
    end
end

return KOReader
