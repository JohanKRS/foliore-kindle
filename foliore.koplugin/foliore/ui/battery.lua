--[[--
The battery (Settings › About › Battery), as Johan chose it (mockup A): the
level, the days it lasts at the last days' pace and the time in use today;
whether the drain is normal; the use per day (or per week) in bars, each
split between the sleep, the use, the light and the Wi-Fi; and, for the bar
touched (today's at first), what went to each, with the time each took.

All of it from the battery's log (foliore/battery.lua), read when the screen
opens.
]]
local Base = require("foliore/ui/base")
local Battery = require("foliore/battery")
local Blitbuffer = require("ffi/blitbuffer")
local Chrome = require("foliore/ui/chrome")
local Geom = require("ui/geometry")
local I18n = require("foliore/i18n")
local Theme = require("foliore/theme")

local S = Theme.S

local PAD = 32
local NUMBERS = 24      -- from the header to the numbers
local VERDICT = 200     -- the verdict's baseline
local ORNAMENT = 232
local TITLE = 284       -- "Usage" and Days · Weeks
local BARS_TOP, BARS_H = 312, 220
local DETAIL = 626      -- the detail's title
local ROW = 42
local BAR_W = 46

local BatteryScreen = Base:extend{
    name = "foliore_battery",
    dithered = true,
    view = "days",
}

-- The causes' colours: on the colour screen, light and dark; in greys elsewhere.
local COLORS = {
    color = { sleep = "#d3c9b8", use = "#405a4a", light = "#c08a45", wifi = "#4f6f8f" },
    color_dark = { sleep = "#5a5247", use = "#7f9c88", light = "#d39b57", wifi = "#7d9cbc" },
    grey = { sleep = "#d2d2d2", use = "#3a3a3a", light = "#8c8c8c", wifi = "#5f5f5f" },
    grey_dark = { sleep = "#444444", use = "#d0d0d0", light = "#8c8c8c", wifi = "#aaaaaa" },
}

local function rgb(hex)
    local r, g, b = tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
    if Theme.color() then
        return Blitbuffer.ColorRGB32(r, g, b, 0xFF)
    end
    return Blitbuffer.Color8(math.floor(0.299 * r + 0.587 * g + 0.114 * b + 0.5))
end

local function causeColors()
    local key = (Theme.color() and "color" or "grey") .. (Theme.dark() and "_dark" or "")
    local colors = {}
    for cause, hex in pairs(COLORS[key]) do
        colors[cause] = rgb(hex)
    end
    return colors
end

local LABELS = {
    sleep = "battery.sleep",
    use = "battery.use",
    light = "account.light",
    wifi = "account.wifi",
}

function BatteryScreen:setup()
    local ok, summary = pcall(function()
        return Battery.summary(Battery.rows(), nil, I18n.formats().week_start or 0)
    end)
    self.summary = ok and summary or { days = {}, weeks = {} }
    local read_ok, now = pcall(Battery.read)
    self.now = read_ok and now or {}
    self.selected = nil
end

--- The bars shown: the days (the last 7 with anything) or the weeks (the last 8).
function BatteryScreen:list()
    return self.view == "weeks" and self.summary.weeks or self.summary.days
end

--- A share of the battery as a whole percent ("<1%" for a little).
local function percent(value)
    if value > 0 and value < 0.5 then
        return "<" .. I18n.t("reader.percent", { percent = 1 })
    end
    return I18n.t("reader.percent", { percent = math.floor(value + 0.5) })
end

--- A long time asleep: hours, or days past two.
local function long(seconds)
    if seconds >= 2 * 86400 then
        local n = math.floor(seconds / 86400 + 0.5)
        return I18n.t("battery.days", { count = n, n = I18n.number(n) })
    end
    local hours = math.floor(seconds / 3600 + 0.5)
    if hours < 1 then
        return I18n.duration(seconds)
    end
    return (string.format(I18n.formats().hour, hours):gsub("%d+", I18n.number(hours), 1))
end

--- A bucket's name, short (under its bar) and as the detail's title.
function BatteryScreen:names(bucket)
    local f = I18n.formats()
    local t = os.date("*t", bucket.start)
    local today = os.date("*t")
    local now = os.time()
    if self.view == "weeks" then
        if now - bucket.start < 7 * 86400 then
            return I18n.t("battery.thisWeekShort"), I18n.t("battery.thisWeek")
        end
        local name = t.day .. " " .. (f.months_short[t.month] or "")
        return name, name
    end
    if t.year == today.year and t.yday == today.yday then
        return I18n.t("battery.todayShort"), I18n.t("battery.today")
    end
    local weekday = f.weekdays[t.wday] or ""
    local yesterday = os.date("*t", now - 86400)
    if t.year == yesterday.year and t.yday == yesterday.yday then
        return weekday, I18n.t("battery.yesterday")
    end
    return weekday, t.day .. " " .. (f.months_short[t.month] or "")
end

--- The big numbers' row: each a number in Cormorant and its name under it.
function BatteryScreen:numbers(bb, y)
    local p = Theme.palette()
    local left, right = S(PAD), bb:getWidth() - S(PAD)
    local cw = math.floor((right - left) / 3)
    local level = self.now.level or self.summary.level
    local days_left = self.summary.days_left
    local cols = {
        { level and I18n.t("reader.percent", { percent = level }) or "—",
            I18n.t(self.now.charging and "battery.charging" or "battery.level") },
        { days_left and I18n.number(days_left) or "—", I18n.t("battery.daysLeft", { count = days_left or 2 }) },
        { I18n.duration(self.summary.awake_today or 0), I18n.t("battery.inUseToday") },
    }
    local label = Theme.face(Theme.SANS, 14.5)
    for i, col in ipairs(cols) do
        local x = left + (i - 1) * cw + (i > 1 and S(22) or 0)
        local room = left + i * cw - x - S(12)
        if i > 1 then
            Theme.rect(bb, left + (i - 1) * cw, y, math.max(1, S(1)), S(70), p.line)
        end
        -- The number as large as it fits (a long time in some languages).
        local size = 44
        local face = Theme.face(Theme.SERIF, size, true)
        while size > 26 and Theme.textWidth(col[1], face) > room do
            size = size - 2
            face = Theme.face(Theme.SERIF, size, true)
        end
        Theme.text(bb, x, y + S(40), col[1], face, p.ink)
        Theme.text(bb, x, y + S(66), col[2], label, p.muted, room)
    end
end

function BatteryScreen:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    Theme.rect(bb, 0, 0, w, h, p.bg)
    local left, right = S(PAD), w - S(PAD)

    -- ← Battery
    local icon = S(26)
    Theme.paintIcon(bb, "back", S(36), S(19), icon, p.hex.ink)
    Theme.text(bb, S(36) + icon + S(14), S(43), I18n.t("battery.title"), Theme.face(Theme.SERIF, 30), p.ink)
    self:tap(0, 0, S(240), S(Chrome.HEADER), self.onBack)
    Theme.rect(bb, 0, S(Chrome.HEADER) - math.max(1, S(1)), w, math.max(1, S(1)), p.rule)

    self:numbers(bb, S(Chrome.HEADER + NUMBERS))

    -- Normal, or what is not (once there is enough to tell).
    local problem = self.summary.problem
    if problem or self.summary.judged then
        local vy = S(VERDICT)
        local size = S(24)
        if problem then
            Theme.paintIcon(bb, "abandoned", left, vy - S(19), size, p.hex.abandoned)
        else
            Theme.paintIcon(bb, "check-circle", left, vy - S(19), size, p.hex.moss)
        end
        local text = problem and I18n.t(problem.cause == "sleep" and "battery.sleepHigh" or "battery.useHigh")
            or I18n.t("battery.normal")
        Theme.text(bb, left + size + S(10), vy, text, Theme.face(Theme.SANS, 16), p.ink, right - left - size - S(10))
    end
    Theme.rule(bb, S(ORNAMENT))

    -- Usage, and Days · Weeks at its right.
    Theme.text(bb, left, S(TITLE), I18n.t("battery.usage"), Theme.face(Theme.SERIF, 31, true), p.ink)
    local small, bold = Theme.face(Theme.SANS, 15.5), Theme.face(Theme.SANS_BOLD, 15.5)
    local x = right
    local views = { { "days", I18n.t("battery.byDay") }, { "weeks", I18n.t("battery.byWeek") } }
    for i = #views, 1, -1 do
        local key, label = views[i][1], views[i][2]
        local cw = Theme.textWidth(label, bold) + S(16)
        x = x - cw
        Theme.choice(bb, x + S(8), S(TITLE) - S(26), cw, S(ROW), label, self.view == key, small, bold)
        self:tap(x, S(TITLE) - S(34), cw + S(8), S(ROW + 8), function()
            if self.view ~= key then
                self.view, self.selected = key, nil
                self:refresh("ui", Geom:new{ x = 0, y = S(TITLE) - S(40), w = w, h = h - S(TITLE) + S(40) })
            end
        end)
        x = x - S(6)
    end

    local list = self:list()
    if #list == 0 then
        return
    end
    local selected = self.selected and list[self.selected] and self.selected or #list
    self:bars(bb, list, selected)
    self:detail(bb, list[selected])
end

--- The bars, each split from the bottom into the causes, its % over it and its name under it.
function BatteryScreen:bars(bb, list, selected)
    local p = Theme.palette()
    local colors = causeColors()
    local w = bb:getWidth()
    local left, right = S(PAD), w - S(PAD)
    local top, height = S(BARS_TOP), S(BARS_H)
    local base = top + height
    local slot = math.floor((right - left) / math.max(#list, 1))
    local max = 0
    for _, bucket in ipairs(list) do
        max = math.max(max, bucket.total)
    end
    max = math.max(max, 1)
    local t = math.max(1, S(1))
    Theme.rect(bb, left, base, right - left, t, p.rule)
    local small, small_bold = Theme.face(Theme.SANS, 13), Theme.face(Theme.SANS_BOLD, 13)
    local name_face, name_bold = Theme.face(Theme.SANS, 13.5), Theme.face(Theme.SANS_BOLD, 13.5)
    -- With few bars, they stay together in the middle.
    local used = slot * #list
    local x0 = left + math.floor((right - left - used) / 2)
    for i, bucket in ipairs(list) do
        local cx = x0 + (i - 1) * slot + math.floor(slot / 2)
        local bw = math.min(S(BAR_W), slot - S(14))
        local y = base
        local gap = math.max(1, S(1.5))
        for _, cause in ipairs(Battery.CAUSES) do
            local value = bucket.parts[cause] or 0
            if value > 0 then
                local bh = math.max(S(2), math.floor(value / max * (height - S(22)) + 0.5))
                y = y - bh
                Theme.rect(bb, cx - math.floor(bw / 2), y, bw, bh, colors[cause])
                y = y - gap
            end
        end
        local on = i == selected
        if bucket.total > 0 then
            local label = percent(bucket.total)
            local f = on and small_bold or small
            Theme.text(bb, cx - math.floor(Theme.textWidth(label, f) / 2), y - S(7), label, f, on and p.ink or p.muted)
        end
        local short = self:names(bucket)
        local f = on and name_bold or name_face
        local nw = math.min(Theme.textWidth(short, f), slot - S(4))
        Theme.text(bb, cx - math.floor(nw / 2), base + S(24), short, f, on and p.brass_ink or p.muted, slot - S(4))
        if on then
            Theme.rect(bb, cx - S(16), base + S(32), S(32), math.max(2, S(3)), p.brass)
        end
        self:tap(cx - math.floor(slot / 2), top, slot, height + S(44), function()
            if self.selected ~= i then
                self.selected = i
                self:refresh("ui", Geom:new{ x = 0, y = top - S(20), w = w, h = bb:getHeight() - top + S(20) })
            end
        end)
    end
end

--- What went to each cause in a bucket, largest first, with the time each took.
function BatteryScreen:detail(bb, bucket)
    local p = Theme.palette()
    local colors = causeColors()
    local left, right = S(PAD), bb:getWidth() - S(PAD)
    local title_face = Theme.face(Theme.SERIF, 24, true)
    local y = S(DETAIL)
    local _, title = self:names(bucket)
    Theme.text(bb, left, y, title, title_face, p.ink, S(400))
    local total = percent(bucket.total)
    Theme.text(bb, right - Theme.textWidth(total, title_face), y, total, title_face, p.ink)
    y = y + S(14)
    local alerts = Battery.flags(bucket)
    local details = {
        light = bucket.light_level > 0 and I18n.t("battery.lightLevel", { n = I18n.number(bucket.light_level) })
            or I18n.t("battery.lightOff"),
        use = I18n.duration(bucket.awake),
        sleep = long(bucket.asleep),
        wifi = bucket.wifi > 0 and I18n.duration(bucket.wifi) or "",
    }
    if alerts.sleep then
        details.sleep = details.sleep .. " · " .. I18n.t("battery.normalUpTo",
            { n = I18n.number(Battery.COST.sleep * 24) })
    end
    local order = {}
    for _, cause in ipairs(Battery.CAUSES) do
        order[#order + 1] = cause
    end
    table.sort(order, function(a, b)
        if alerts[a] ~= alerts[b] then return alerts[a] == true end
        local va, vb = bucket.parts[a] or 0, bucket.parts[b] or 0
        if va ~= vb then return va > vb end
        return a < b
    end)
    local face, bold = Theme.face(Theme.SANS, 16), Theme.face(Theme.SANS_BOLD, 16)
    local detail_face = Theme.face(Theme.SANS, 14.5)
    local square = S(14)
    local value_w = S(70)
    for _, cause in ipairs(order) do
        local alert = alerts[cause]
        Theme.roundRect(bb, left, y + S(14), square, square, colors[cause], S(3))
        local label = I18n.t(LABELS[cause])
        local lx = left + square + S(12)
        Theme.text(bb, lx, y + S(27), label, face, p.ink)
        local value = percent(bucket.parts[cause] or 0)
        local vf = alert and bold or face
        Theme.text(bb, right - Theme.textWidth(value, vf), y + S(27), value, vf, alert and p.abandoned or p.ink)
        local detail = details[cause]
        if detail ~= "" then
            local room = right - value_w - lx - Theme.textWidth(label, face) - S(16)
            local dw = math.min(Theme.textWidth(detail, detail_face), room)
            Theme.text(bb, right - value_w - dw, y + S(27), detail, detail_face, alert and p.abandoned or p.muted, room)
        end
        Theme.rect(bb, left, y + S(ROW) - math.max(1, S(1)), right - left, math.max(1, S(1)), p.line)
        y = y + S(ROW)
    end
end

return BatteryScreen
