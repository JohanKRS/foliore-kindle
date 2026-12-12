--[[--
Settings (mockup 11): the account and its server, the library kept on the
Kindle and its last sync, how often it syncs by itself (foliore/wifi.lua),
the sleep screen (the cover, or the cover and how
much was read), the app's light or dark (the reading has its own, in Tт),
the battery (its page: foliore/ui/battery.lua), the version (and its
updates: foliore/updater.lua) and the licenses and acknowledgements; and
"Back to the Kindle", which leaves Foliore for the Kindle's home without
restarting it.
]]
local Chrome = require("foliore/ui/chrome")
local Base = require("foliore/ui/base")
local Geom = require("ui/geometry")
local I18n = require("foliore/i18n")
local Paths = require("foliore/paths")
local Event = require("ui/event")
local Settings = require("foliore/settings")
local Store = require("foliore/store")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local Refresh = require("foliore/ui/refresh")
local Updater = require("foliore/updater")
local Version = require("foliore/version")
local Wifi = require("foliore/wifi")
local lfs = require("libs/libkoreader-lfs")

local S = Theme.S

-- As Tт draws its options (reader/options.lua): each section's name in Cormorant, the choices in joined blocks, no
-- lines between the rows (Johan, 12/12/2026). Tight enough that the battery's row fits above "Back to the Kindle".
local SECTION = 40
local ROW = 40
local BLOCK = 34
local CHIPS = 42

local SettingsScreen = Base:extend{
    name = "foliore_settings",
}

--- How long ago a time was, in words ("3 minutes ago").
local function ago(time)
    if not time then
        return I18n.t("settings.never")
    end
    local seconds = math.max(0, os.time() - time)
    if seconds < 60 then
        return I18n.t("settings.justNow")
    elseif seconds < 3600 then
        local n = math.floor(seconds / 60)
        return I18n.t(n == 1 and "settings.minuteAgo" or "settings.minutesAgo", { n = n })
    elseif seconds < 86400 then
        local n = math.floor(seconds / 3600)
        return I18n.t(n == 1 and "settings.hourAgo" or "settings.hoursAgo", { n = n })
    end
    local n = math.floor(seconds / 86400)
    return I18n.t(n == 1 and "settings.dayAgo" or "settings.daysAgo", { n = n })
end

--- The books kept on the Kindle: how many, and the room they take.
local function kept()
    local count, bytes = 0, 0
    for _, book in ipairs(Store.books()) do
        local size = lfs.attributes(Paths.book(book.id), "size")
        if size then
            count = count + 1
            bytes = bytes + size
        end
    end
    local mb = bytes / (1024 * 1024)
    local room = mb >= 1024 and string.format("%.1f GB", mb / 1024) or string.format("%d MB", math.floor(mb + 0.5))
    if I18n.language() == "pt-BR" then
        room = room:gsub("%.", ",")
    end
    return count .. " · " .. room
end

--- The server's address, without its scheme.
local function server()
    return (Settings.get("server") or ""):gsub("^https?://", ""):gsub("/+$", "")
end

--- SettingsScreen:new{ onBack }.
function SettingsScreen:setup()
    self.kept = kept()
end

function SettingsScreen:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    Theme.rect(bb, 0, 0, w, h, p.bg)

    -- ← Settings
    local icon = S(26)
    Theme.paintIcon(bb, "back", S(36), S(19), icon, p.hex.ink)
    Theme.text(bb, S(36) + icon + S(14), S(43), I18n.t("settings.title"), Theme.face(Theme.SERIF, 30), p.ink)
    self:tap(0, 0, S(240), S(Chrome.HEADER), self.onBack)
    Theme.rect(bb, 0, S(Chrome.HEADER) - math.max(1, S(1)), w, math.max(1, S(1)), p.rule)

    local left, right = S(32), w - S(32)
    local face = Theme.face(Theme.SANS, 16)
    local block_face = Theme.face(Theme.SANS, 15)
    local y = S(Chrome.HEADER) + S(6)

    local function section(text)
        Theme.label(bb, left, y + S(30), text, right - left)
        y = y + S(SECTION)
    end
    local function row(label, value)
        Theme.text(bb, left, y + S(26), label, face, p.ink)
        local vw = Theme.textWidth(value, face)
        local room = right - left - Theme.textWidth(label, face) - S(24)
        Theme.text(bb, right - math.min(vw, room), y + S(26), value, face, p.ink, room)
        y = y + S(ROW)
    end
    -- A block of choices from edge to edge, under its section's name.
    local function block(x, width, choices, current, choose)
        local items = {}
        for i, choice in ipairs(choices) do
            items[i] = { label = choice[2], on = current == choice[1], face = choice.face, px = choice.px }
        end
        local boxes = Theme.segments(bb, x, y + S(2), width, S(BLOCK), items, block_face, 15)
        for i, choice in ipairs(choices) do
            local b = boxes[i]
            self:tap(b.x, y, b.w, S(CHIPS), function()
                choose(choice[1])
            end)
        end
    end

    local account = Store.get("account")
    section(I18n.t("settings.account"))
    row(I18n.t("settings.server"), server())
    row(I18n.t("settings.user"), account and account.username or "")

    section(I18n.t("settings.library"))
    row(I18n.t("settings.books"), self.kept)
    row(I18n.t("settings.synced"), ago(Store.get("synced_at")))

    if Wifi.available() then
        -- How often it syncs by itself: the label, and its block on the same line, at its right.
        Theme.text(bb, left, y + S(28), I18n.t("settings.syncEvery"), face, p.ink)
        local chosen = Wifi.every()
        local items = {}
        for i, hours in ipairs(Wifi.EVERY) do
            items[i] = { label = hours == 0 and I18n.t("wifi.off") or I18n.t("settings.hours", { n = hours }), on = chosen == hours }
        end
        -- Each as wide as its words and some room, the hours' no narrower than a finger.
        Theme.segmentsWidth(items, block_face, S(20))
        local bw = S(2) * 2 + S(2) * (#items - 1)
        for _, item in ipairs(items) do
            item.w = math.max(item.w, S(48))
            bw = bw + item.w
        end
        local boxes = Theme.segments(bb, right - bw, y + S(5), bw, S(BLOCK), items, block_face, 15)
        for i, hours in ipairs(Wifi.EVERY) do
            local b = boxes[i]
            self:tap(b.x, y, b.w, S(44), function()
                if hours ~= Wifi.every() then
                    Wifi.setEvery(hours)
                    self:refresh()
                end
            end)
        end
        y = y + S(44)
    end

    section(I18n.t("settings.sleep"))
    local sleep_y = y
    block(left, right - left, { { false, I18n.t("settings.sleepCover") }, { true, I18n.t("settings.sleepProgress") } },
        Settings.get("sleep_progress") == true, function(value)
            if value == (Settings.get("sleep_progress") == true) then
                return
            end
            Settings.set("sleep_progress", value)
            self:refresh("ui", Geom:new{ x = left, y = sleep_y, w = right - left, h = S(CHIPS) })
        end)
    y = y + S(CHIPS)

    section(I18n.t("settings.theme"))
    block(left, right - left, { { false, I18n.t("settings.themeLight") }, { true, I18n.t("settings.themeDark") } },
        Theme.dark(), function(value)
            if value ~= Theme.dark() then
                Settings.set("dark_ui", value)
                -- Every screen of the app under this one turns too.
                UIManager:setDirty("all", "full")
            end
        end)
    y = y + S(CHIPS)

    -- The text one reads in the app: its size and its weight side by side, each choice drawn as it would be.
    local gap = S(24)
    local half = math.floor((right - left - gap) / 2)
    local second = left + half + gap
    Theme.label(bb, left, y + S(30), I18n.t("settings.textSize"), half)
    Theme.label(bb, second, y + S(30), I18n.t("settings.textWeight"), half)
    y = y + S(SECTION)
    local text_y = y
    local sizes = {}
    for _, size in ipairs(Theme.TEXT_SIZES) do
        local px = 15 * size[2]
        sizes[#sizes + 1] = { size[1], "Aa", face = Theme.face(Theme.SANS, px), px = px }
    end
    block(left, half, sizes, Settings.get("text_size") or "normal", function(key)
        if key == (Settings.get("text_size") or "normal") then
            return
        end
        Settings.set("text_size", key)
        UIManager:broadcastEvent(Event:new("FolioreTextChanged"))
        self:refresh("ui", Geom:new{ x = left, y = text_y, w = half, h = S(CHIPS) })
    end)
    local weights = {
        { "normal", "Aa", face = Theme.face(Theme.SANS, 17), px = 17 },
        { "medium", "Aa", face = Theme.face(Theme.SANS_MEDIUM, 17), px = 17 },
        { "strong", "Aa", face = Theme.face(Theme.SANS_SEMIBOLD, 17), px = 17 },
    }
    block(second, half, weights, Theme.textWeight(), function(key)
        if key == Theme.textWeight() then
            return
        end
        Settings.set("text_weight", key)
        UIManager:broadcastEvent(Event:new("FolioreTextChanged"))
        self:refresh("ui", Geom:new{ x = second, y = text_y, w = half, h = S(CHIPS) })
    end)
    y = y + S(CHIPS)

    section(I18n.t("settings.about"))
    -- Battery  82% ›
    local battery = require("device"):hasBattery() and Chrome.batteryLevel()
    if battery then
        local by_ = y
        local chevron = S(22)
        local value = I18n.t("reader.percent", { percent = battery })
        Theme.text(bb, left, by_ + S(26), I18n.t("battery.title"), face, p.ink)
        Theme.text(bb, right - chevron - S(4) - Theme.textWidth(value, face), by_ + S(26), value, face, p.ink)
        Theme.paintIcon(bb, "chevron-right", right - chevron, by_ + math.floor((S(ROW) - chevron) / 2), chevron, p.hex.muted)
        self:tap(left, by_, right - left, S(ROW), function()
            self:showBattery()
        end)
        y = y + S(ROW)
    end
    -- The version; while an update has news, "Version 0.2.0" with the news on the right
    -- ("0.3.0 ready · Update"). A tap asks GitHub now (foliore/updater.lua).
    local news, action, act = Updater.row()
    if news then
        local ny = y + S(26)
        local label = I18n.t("settings.version") .. " " .. Version
        Theme.text(bb, left, ny, label, face, p.ink)
        local bold = Theme.face(Theme.SANS_BOLD, 16)
        local sep = action and "  ·  " or ""
        local aw = action and Theme.textWidth(action, bold) or 0
        local sw = Theme.textWidth(sep, face)
        local room = right - left - Theme.textWidth(label, face) - S(24) - aw - sw
        local x = right - aw - sw - math.min(Theme.textWidth(news, face), room)
        x = x + Theme.text(bb, x, ny, news, face, p.ink, room)
        if action then
            x = x + Theme.text(bb, x, ny, sep, face, p.muted)
            Theme.text(bb, x, ny, action, bold, p.brass_ink)
        end
        y = y + S(ROW)
    else
        row(I18n.t("settings.version"), Version)
    end
    if Updater.base() then
        -- The row, for what opens over it (an update's notes: ui/changes.lua).
        local row_box = { y = y - S(ROW), h = S(ROW) }
        self:tap(left, y - S(ROW), right - left, S(ROW), function()
            if act then act(row_box) else Updater.check(true) end
        end)
    end
    -- Licenses and acknowledgements ›
    local ly = y
    Theme.text(bb, left, ly + S(26), I18n.t("licenses.title"), face, p.ink, right - left - S(32))
    local chevron = S(22)
    Theme.paintIcon(bb, "chevron-right", right - chevron, ly + math.floor((S(ROW) - chevron) / 2), chevron, p.hex.muted)
    self:tap(left, ly, right - left, S(ROW), function()
        self:showLicenses()
    end)
    y = y + S(ROW)

    -- Back to the Kindle
    local bh = S(50)
    local by = h - S(28) - bh
    Theme.roundRect(bb, left, by, right - left, bh, p.bg, S(8))
    Theme.border(bb, left, by, right - left, bh, math.max(1, S(1.5)), p.ink, S(8))
    local bface = Theme.face(Theme.SANS_BOLD, 16)
    local label = I18n.t("settings.leave")
    local lw = Theme.textWidth(label, bface)
    local isz = S(24)
    local lx = left + math.floor((right - left - lw - isz - S(10)) / 2)
    Theme.paintIcon(bb, "exit", lx, by + math.floor((bh - isz) / 2), isz, p.hex.ink)
    Theme.text(bb, lx + isz + S(10), by + math.floor(bh / 2) + S(6), label, bface, p.ink)
    self:tap(left, by, right - left, bh, function()
        self:leave()
    end)
end

--- Licenses and acknowledgements, over Settings.
function SettingsScreen:showLicenses()
    if self.licenses then
        return
    end
    self.licenses = require("foliore/ui/licenses"):new{
        onBack = function()
            if self.licenses then
                UIManager:close(self.licenses, Refresh.SCREEN)
                self.licenses = nil
            end
        end,
    }
    self.licenses:show(Refresh.SCREEN)
end

--- The battery's page, over Settings.
function SettingsScreen:showBattery()
    if self.battery then
        return
    end
    self.battery = require("foliore/ui/battery"):new{
        onBack = function()
            if self.battery then
                UIManager:close(self.battery, Refresh.SCREEN)
                self.battery = nil
            end
        end,
    }
    self.battery:show(Refresh.SCREEN)
end

--- Settings closed from elsewhere (a sign-out, the library called back): the pages over it go too.
function SettingsScreen:onCloseWidget()
    for _, key in ipairs({ "battery", "licenses" }) do
        local page = self[key]
        if page then
            self[key] = nil
            UIManager:close(page)
        end
    end
end

--- Leaves Foliore (and KOReader) for the Kindle's home, everything kept.
function SettingsScreen:leave()
    require("foliore/app").leave()
end

return SettingsScreen
