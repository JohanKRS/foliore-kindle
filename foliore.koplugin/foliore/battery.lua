--[[--
The battery's log, and what it tells.

A line in /mnt/us/foliore/battery.csv (read over USB, or in a spreadsheet)
for each thing that changes how fast the battery drains: Foliore starting and
leaving, the Kindle going to sleep and waking (by a person, or by its alarm
for a sync), really suspending and coming out of it, a charger plugged in and
out, the light and the Wi-Fi changing, and while awake, a line every half
hour. Each line says the level, the light, the Wi-Fi, and, where the Kindle
tells them, the battery's voltage, current and charge.

It costs next to nothing: the lines wait in memory and are written all at once
when the Kindle goes to sleep, when a charger comes or goes, at the half
hour's line and on leaving. Nothing ever wakes the Kindle for it; while it
sleeps, only the moments it suspends and wakes are noted, in memory.

Battery.summary reads it back for the Battery screen: per day and per week,
how much of the battery went, and to what (the light, the Kindle in use, the
Wi-Fi, the sleep), the time each took, and whether that is normal.
]]
local Device = require("device")
local Paths = require("foliore/paths")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local Battery = {
    NAME = "battery.csv",
    -- While awake, a line every half hour.
    SAMPLE = 1800,
    -- A change of light is written once it has stayed for a few seconds.
    SETTLE = 8,
    -- Past this size, the oldest half goes (when Foliore starts).
    MAX_BYTES = 1024 * 1024,
    -- At most this many lines wait in memory.
    MAX_WAITING = 200,
    HEADER = "time,epoch,event,battery,charging,light,warmth,wifi,mv,ma,mah,temp,info",

    --[[--
    What each part costs, in % of the battery an hour (a Kindle Colorsoft,
    2310 mAh). They split what was measured between the light, the Wi-Fi and
    the rest, and say what is normal. Amazon's rating (eight weeks of half an
    hour a day, light at 13, Wi-Fi off) comes out of them: (1 + 0.76) / 2 +
    23.5 * 0.04 = 1.8% a day.
    ]]
    COST = {
        sleep = 0.04,   -- asleep (about 1% a day)
        use = 1.0,      -- awake: the screen, the processor
        light = 2.6,    -- the light at its highest (it costs as the square of its level)
        wifi = 1.5,     -- the Wi-Fi on
    },
    LIGHT_MAX = 24,
    -- Above these, it is not normal (Battery.flags): asleep, 2.5 times what the sleep costs; awake,
    -- 1.6 times what the use, the light and the Wi-Fi cost; each with room for the level's whole percents.
    SLEEP_FACTOR = 2.5,
    USE_FACTOR = 1.6,
    -- The causes, in the bars' order from the bottom.
    CAUSES = { "sleep", "use", "light", "wifi" },
}

local waiting = {}
local last -- the last line's values (and its event and time)
local asleep, suspended = false, false
local supply -- the battery's folder in /sys (voltage, current, charge), or false
local started = false

local function now()
    return os.time()
end

local function powerd()
    return Device.getPowerDevice and Device:getPowerDevice() or Device.powerd
end

function Battery.path()
    return Paths.root() .. "/" .. Battery.NAME
end

local function readFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local value = f:read("*l")
    f:close()
    return value
end

local function readNumber(path)
    local value = readFile(path)
    return value and tonumber(value:match("^%s*(-?%d+)"))
end

--- The battery's folder under /sys/class/power_supply (the one whose type is Battery), or false.
local function findSupply()
    local base = "/sys/class/power_supply"
    if not (Device.isKindle and Device:isKindle()) or lfs.attributes(base, "mode") ~= "directory" then
        return false
    end
    local found
    for name in lfs.dir(base) do
        if name ~= "." and name ~= ".." then
            local kind = readFile(base .. "/" .. name .. "/type")
            if kind == "Battery" or (not found and name:find("bat", 1, true)) then
                found = base .. "/" .. name
            end
        end
    end
    return found or false
end

--- What the battery's folder holds, as "name=value" (short values only), for the log's first lines.
local function describeSupply()
    if not supply then return nil end
    local parts = {}
    for name in lfs.dir(supply) do
        local path = supply .. "/" .. name
        if name ~= "." and name ~= ".." and name ~= "uevent" and lfs.attributes(path, "mode") == "file" then
            local value = readFile(path)
            if value and #value <= 32 and not value:find(",", 1, true) then
                parts[#parts + 1] = name .. "=" .. value
            end
        end
    end
    table.sort(parts)
    return table.concat(parts, " ")
end

local function lipcInt(property)
    local pd = powerd()
    local handle = pd and pd.lipc_handle
    if not handle then return nil end
    local ok, value = pcall(handle.get_int_property, handle, "com.lab126.powerd", property)
    return ok and type(value) == "number" and value or nil
end

local function lipcString(property)
    local pd = powerd()
    local handle = pd and pd.lipc_handle
    if not handle then return nil end
    local ok, value = pcall(handle.get_string_property, handle, "com.lab126.powerd", property)
    return ok and type(value) == "string" and value or nil
end

--- The Wi-Fi: 0 off, 1 on, 2 connected.
local function wifiState()
    local ok, state = pcall(function()
        local Wifi = require("foliore/wifi")
        if not Wifi.available() then return 0 end
        if Wifi.isConnected() then return 2 end
        return Wifi.isOn() and 1 or 0
    end)
    return ok and state or nil
end

--- The battery, the light and the Wi-Fi now.
function Battery.read()
    local pd = powerd()
    local v = {}
    if pd then
        local ok, level = pcall(pd.getCapacityHW, pd)
        v.level = ok and type(level) == "number" and level or nil
        local charging
        ok, charging = pcall(pd.isChargingHW, pd)
        v.charging = ok and charging == true
        if Device:hasFrontlight() then
            local on
            ok, on = pcall(pd.isFrontlightOnHW, pd)
            local intensity
            if ok and on then
                ok, intensity = pcall(pd.frontlightIntensityHW, pd)
            end
            v.light = ok and on and type(intensity) == "number" and intensity or 0
            if Device:hasNaturalLight() then
                local warmth
                ok, warmth = pcall(pd.frontlightWarmthHW, pd)
                v.warmth = ok and type(warmth) == "number" and math.floor(warmth + 0.5) or nil
            end
        end
    end
    v.wifi = wifiState()
    if supply then
        local uv, ua = readNumber(supply .. "/voltage_now"), readNumber(supply .. "/current_now")
        local uah = readNumber(supply .. "/charge_now") or readNumber(supply .. "/charge_counter")
        v.mv = uv and math.floor(uv / 1000 + 0.5)
        v.ma = ua and math.floor(ua / 1000 + 0.5)
        v.mah = uah and math.floor(uah / 1000 + 0.5)
        local temp = readNumber(supply .. "/temp")
        v.temp = temp and math.floor(temp / 10 + 0.5)
    end
    if not v.temp then
        -- powerd's is in Fahrenheit.
        local f = lipcInt("battTemperature")
        v.temp = f and math.floor((f - 32) * 5 / 9 + 0.5)
    end
    return v
end

local function field(value)
    if value == nil then return "" end
    if value == true then return "1" end
    if value == false then return "0" end
    return (tostring(value):gsub("[,\r\n]", " "))
end

--- Writes what waits, at the end of the file (with the header, in a new one).
function Battery.flush()
    if #waiting == 0 then return true end
    local ok, err = pcall(function()
        local path = Battery.path()
        assert(Paths.confined(Paths.root(), path), "battery log outside the library")
        local fresh = lfs.attributes(path, "mode") ~= "file"
        local f = assert(io.open(path, "a"))
        if fresh then
            f:write(Battery.HEADER, "\n")
        end
        f:write(table.concat(waiting, "\n"), "\n")
        f:close()
    end)
    if not ok then
        logger.warn("Foliore: the battery log could not be written", err)
        if #waiting > Battery.MAX_WAITING then
            -- Not written: the oldest go, so that memory stays small.
            local keep = {}
            for i = #waiting - Battery.MAX_WAITING + 1, #waiting do keep[#keep + 1] = waiting[i] end
            waiting = keep
        end
        return false
    end
    waiting = {}
    return true
end

--- A line: event, with the values now (or v); info, a few words more.
local function line(event, info, v)
    v = v or Battery.read()
    local t = now()
    waiting[#waiting + 1] = table.concat({
        os.date("%Y-%m-%d %H:%M:%S", t), t, event, field(v.level), field(v.charging),
        field(v.light), field(v.warmth), field(v.wifi), field(v.mv), field(v.ma), field(v.mah),
        field(v.temp), field(info),
    }, ",")
    v.event, v.time = event, t
    last = v
    if #waiting >= Battery.MAX_WAITING then
        Battery.flush()
    end
    return v
end

local function safely(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        logger.warn("Foliore: the battery log failed", err)
    end
end

--- The half hour's line, while awake.
function Battery.sample()
    UIManager:unschedule(Battery.sample)
    if not started or asleep then return end
    safely(function()
        line("sample")
        Battery.flush()
    end)
    UIManager:scheduleIn(Battery.SAMPLE, Battery.sample)
end

--- A change of light, once it has settled; nothing when it ends where it was.
function Battery.lightChanged()
    UIManager:unschedule(Battery.lightChanged)
    if not started then return end
    safely(function()
        local v = Battery.read()
        if last and v.light == last.light and v.warmth == last.warmth then return end
        line("light", nil, v)
    end)
end

local function lightTouched()
    if started then
        UIManager:unschedule(Battery.lightChanged)
        UIManager:scheduleIn(Battery.SETTLE, Battery.lightChanged)
    end
end

--- KOReader's events, as broadcast (see patches/2-foliore.lua).
function Battery.event(name)
    if not started then return end
    if name == "Suspend" then
        UIManager:unschedule(Battery.sample)
        UIManager:unschedule(Battery.lightChanged)
        asleep = true
        line("sleep")
        Battery.flush()
    elseif name == "Resume" then
        asleep, suspended = false, false
        line("wake")
        UIManager:scheduleIn(Battery.SAMPLE, Battery.sample)
        -- The Kindle lights the screen again after waking: its level, once it has.
        lightTouched()
    elseif name == "Charging" then
        line("plug")
        Battery.flush()
    elseif name == "NotCharging" then
        line("unplug")
        Battery.flush()
    elseif name == "NetworkConnected" or name == "NetworkDisconnected" then
        local v = Battery.read()
        if not last or v.wifi ~= last.wifi then
            line("wifi", nil, v)
        end
    end
end

--[[--
The Kindle suspending for real (powerd's readyToSuspend) and waking from it,
by a person or by an alarm: noted in memory only, never written there.
]]
local function watchSuspend()
    if not (Device.isKindle and Device:isKindle()) then return end
    local ready, woke = Device.readyToSuspend, Device.wakeupFromSuspend
    if ready then
        Device.readyToSuspend = function(self, delay)
            if not suspended then
                suspended = true
                safely(line, "suspend")
            end
            return ready(self, delay)
        end
    end
    if woke then
        Device.wakeupFromSuspend = function(self, ts)
            local result = woke(self, ts)
            suspended = false
            safely(function()
                local seconds
                local ok, time = pcall(require, "ui/time")
                if ok and self.last_suspend_time then
                    seconds = math.floor(time.to_s(self.last_suspend_time) + 0.5)
                end
                line("wakeup", seconds and (seconds .. "s"))
            end)
            return result
        end
    end
end

--- Every change of light and warmth, however made (Foliore's sliders, KOReader, waking).
local function watchLight()
    local pd = powerd()
    if not pd or not Device:hasFrontlight() then return end
    for _, method in ipairs({ "setIntensityHW", "setWarmthHW" }) do
        local original = pd[method]
        if original then
            pd[method] = function(...)
                local result = original(...)
                lightTouched()
                return result
            end
        end
    end
end

--- Keeps the newest half of a log grown past MAX_BYTES.
local function trim()
    local path = Battery.path()
    local size = lfs.attributes(path, "size")
    if not size or size <= Battery.MAX_BYTES then return end
    local f = io.open(path, "r")
    if not f then return end
    f:seek("set", size - math.floor(Battery.MAX_BYTES / 2))
    f:read("*l") -- the rest of a line cut in two
    local rest = f:read("*a")
    f:close()
    local tmp = path .. ".tmp"
    local out = io.open(tmp, "w")
    if not out then return end
    out:write(Battery.HEADER, "\n", rest)
    out:close()
    os.rename(tmp, path)
end

--- Starts the log: at Foliore's start, once.
function Battery.setup()
    if started or not Device:hasBattery() then return end
    safely(function()
        supply = findSupply()
        trim()
        started = true
        watchSuspend()
        watchLight()
        local Version = require("foliore/version")
        local model = Device.model or "?"
        local info = "Foliore " .. Version .. " " .. model
        local about = describeSupply()
        if about then
            -- What the Kindle tells of its battery, once, so that one learns what it can measure.
            waiting[#waiting + 1] = "# " .. supply:match("[^/]+$") .. ": " .. about
        end
        line("start", info)
        Battery.flush()
        UIManager:scheduleIn(Battery.SAMPLE, Battery.sample)
    end)
end

--- Leaving Foliore: the last line, and everything written.
function Battery.leave()
    if not started then return end
    safely(function()
        line("exit")
        Battery.flush()
    end)
end

--- powerd's state now ("active", "screenSaver", "suspended"), for the log.
function Battery.powerdState()
    return lipcString("state")
end

-- Reading it back ------------------------------------------------------------------------------

--- The log's lines (the file's, then those waiting), as tables, oldest first.
function Battery.rows(text)
    if not text then
        local f = io.open(Battery.path(), "r")
        text = f and f:read("*a") or ""
        if f then f:close() end
        if #waiting > 0 then
            text = text .. "\n" .. table.concat(waiting, "\n")
        end
    end
    local rows = {}
    for l in text:gmatch("[^\n]+") do
        if l:sub(1, 1) ~= "#" and l:sub(1, 5) ~= "time," then
            local c = {}
            for value in (l .. ","):gmatch("([^,]*),") do
                c[#c + 1] = value
            end
            local t = tonumber(c[2])
            if t and c[3] and c[3] ~= "" then
                rows[#rows + 1] = {
                    t = t, event = c[3], level = tonumber(c[4]), charging = c[5] == "1",
                    light = tonumber(c[6]) or 0, wifi = tonumber(c[8]) or 0,
                }
            end
        end
    end
    table.sort(rows, function(a, b) return a.t < b.t end)
    return rows
end

local function midnight(t)
    local d = os.date("*t", t)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

local function nextMidnight(t)
    local d = os.date("*t", t)
    d.day, d.hour, d.min, d.sec = d.day + 1, 0, 0, 0
    return os.time(d)
end

--- The day that starts t's week (first: 0 Sunday, 1 Monday...).
local function weekStart(t, first)
    local d = os.date("*t", t)
    d.day = d.day - ((d.wday - 1 - first) % 7)
    d.hour, d.min, d.sec = 0, 0, 0
    return os.time(d)
end

local function newBucket(start)
    return {
        start = start,
        awake = 0, asleep = 0, wifi = 0, lit = 0, light_time = 0, outside = 0,
        drop_awake = 0, drop_asleep = 0, drop_outside = 0,
        cost = { sleep = 0, use = 0, light = 0, wifi = 0 }, -- what the model gives, in %
        sleep_cost = 0, -- what sleep alone (no Wi-Fi) explains
        asleep_clean = 0, drop_asleep_clean = 0, -- sleep with the Wi-Fi off all along
    }
end

--[[--
Puts a stretch of time (from a to b, in one state) into the buckets it
spans, cut at midnight; drop, the battery gone in it, shared by time.
]]
local function spread(buckets, keyOf, a, b, state, drop)
    local total = b - a
    if total <= 0 then return end
    local C = Battery.COST
    local t = a
    while t < b do
        local key, start = keyOf(t)
        local stop = math.min(b, nextMidnight(t))
        local part = stop - t
        local bucket = buckets[key]
        if not bucket then
            bucket = newBucket(start)
            buckets[key] = bucket
        end
        local share = drop * part / total
        local hours = part / 3600
        if state.outside then
            bucket.outside = bucket.outside + part
            bucket.drop_outside = bucket.drop_outside + share
        elseif state.asleep then
            bucket.asleep = bucket.asleep + part
            bucket.drop_asleep = bucket.drop_asleep + share
            if state.wifi > 0 then
                -- Awake for a sync: the Wi-Fi and the Kindle in use for it.
                bucket.wifi = bucket.wifi + part
                bucket.cost.wifi = bucket.cost.wifi + hours * (C.wifi + C.use)
            else
                bucket.cost.sleep = bucket.cost.sleep + hours * C.sleep
                bucket.asleep_clean = bucket.asleep_clean + part
                bucket.drop_asleep_clean = bucket.drop_asleep_clean + share
            end
        else
            bucket.awake = bucket.awake + part
            bucket.drop_awake = bucket.drop_awake + share
            bucket.cost.use = bucket.cost.use + hours * C.use
            local level = math.max(0, math.min(Battery.LIGHT_MAX, state.light or 0))
            if level > 0 then
                bucket.lit = bucket.lit + part * level
                bucket.light_time = bucket.light_time + part
                bucket.cost.light = bucket.cost.light + hours * C.light * (level / Battery.LIGHT_MAX) ^ 2
            end
            if state.wifi > 0 then
                bucket.wifi = bucket.wifi + part
                bucket.cost.wifi = bucket.cost.wifi + hours * C.wifi
            end
        end
        t = stop
    end
end

--[[--
What the battery went to in a bucket, in %: the sleep measured as it is (its
syncs to the Wi-Fi), the time awake shared between the use, the light and the
Wi-Fi as their costs are; and whether it is normal.
]]
local function settle(bucket)
    local c = bucket.cost
    local parts = { sleep = 0, use = 0, light = 0, wifi = 0 }
    -- Asleep: the syncs' share by cost, the rest to the sleep.
    local asleep_cost = c.sleep + (bucket.asleep - bucket.asleep_clean) / 3600 * (Battery.COST.wifi + Battery.COST.use)
    if bucket.drop_asleep > 0 then
        local wifi_share = asleep_cost > 0 and ((asleep_cost - c.sleep) / asleep_cost) or 0
        parts.wifi = parts.wifi + bucket.drop_asleep * wifi_share
        parts.sleep = parts.sleep + bucket.drop_asleep * (1 - wifi_share)
    end
    -- Awake: shared by cost.
    local awake_wifi = c.wifi - (asleep_cost - c.sleep)
    local awake_cost = c.use + c.light + awake_wifi
    if bucket.drop_awake > 0 and awake_cost > 0 then
        parts.use = parts.use + bucket.drop_awake * c.use / awake_cost
        parts.light = parts.light + bucket.drop_awake * c.light / awake_cost
        parts.wifi = parts.wifi + bucket.drop_awake * awake_wifi / awake_cost
    end
    -- Outside Foliore (the Kindle's own screens, or Foliore not running) is not known: it is left out.
    bucket.parts = parts
    bucket.total = parts.sleep + parts.use + parts.light + parts.wifi
    bucket.light_level = bucket.light_time > 0 and math.floor(bucket.lit / bucket.light_time + 0.5) or 0
    bucket.awake_cost = awake_cost
    return bucket
end

--[[--
Whether a bucket (a day, a week, or the last days together) drained more
than is normal: asleep, past what the sleep costs (with room for the level's
whole percents); awake, past what the use, the light and the Wi-Fi explain.
With enough of each to tell (8 hours asleep, an hour awake). Returns
{ sleep = true?, use = true? }.
]]
function Battery.flags(bucket)
    local out = {}
    local hours_asleep = bucket.asleep_clean / 3600
    if hours_asleep >= 8 then
        local expected = hours_asleep * Battery.COST.sleep
        if bucket.drop_asleep_clean > expected * Battery.SLEEP_FACTOR + 1.5 then
            out.sleep = true
        end
    end
    if bucket.awake >= 3600 and bucket.awake_cost > 0
            and bucket.drop_awake > bucket.awake_cost * Battery.USE_FACTOR + 2 then
        out.use = true
    end
    return out
end

--[[--
Whether what went in the last days is normal: the days together, and each of
the last two on its own (a night that drained is seen the next morning).
Returns the problem ({ cause = "sleep" | "use" }, nil when normal) and
whether there was enough to judge.
]]
local function judge(buckets)
    local all = { asleep_clean = 0, drop_asleep_clean = 0, awake = 0, drop_awake = 0, awake_cost = 0 }
    for _, b in ipairs(buckets) do
        for key in pairs(all) do
            all[key] = all[key] + (b[key] or 0)
        end
    end
    local judged = all.asleep_clean >= 8 * 3600 or all.awake >= 3600
    local checks = { all }
    for i = #buckets, math.max(1, #buckets - 1), -1 do
        checks[#checks + 1] = buckets[i]
    end
    for _, cause in ipairs({ "sleep", "use" }) do
        for _, b in ipairs(checks) do
            if Battery.flags(b)[cause] then
                return { cause = cause }, judged
            end
        end
    end
    return nil, judged
end

--[[--
The whole picture for the Battery screen, from the log's rows (Battery.rows)
up to now: the level, the days (the last 7, today last) and the weeks (the
last 8 with anything; week_start, the day they start on, 0 for Sunday) with
what went to what, the time awake today, how many days the battery lasts at
the last days' pace, and whether all is normal.
]]
function Battery.summary(rows, t_now, week_start)
    t_now = t_now or now()
    week_start = week_start or 1
    local days, weeks = {}, {}
    local function dayKey(t)
        local start = midnight(t)
        return os.date("%Y-%m-%d", start), start
    end
    local function weekKey(t)
        local start = weekStart(t, week_start)
        return os.date("%Y-%m-%d", start), start
    end
    local state = { asleep = false, wifi = 0, light = 0 }
    local prev
    local curve = {}
    for _, r in ipairs(rows) do
        if prev then
            local drop = 0
            if prev.level and r.level and not prev.charging and r.level < prev.level then
                drop = prev.level - r.level
            end
            local stretch = {
                asleep = state.asleep, wifi = state.wifi, light = state.light,
                -- Between Foliore's leaving (or its last line) and its start again.
                outside = r.event == "start",
            }
            -- While it charges, nothing counts.
            if not prev.charging then
                spread(days, dayKey, prev.t, r.t, stretch, drop)
                spread(weeks, weekKey, prev.t, r.t, stretch, drop)
            end
        end
        if r.event == "sleep" then
            state.asleep = true
        elseif r.event == "wake" or r.event == "start" then
            state.asleep = false
        end
        state.wifi, state.light = r.wifi or 0, r.light or 0
        if r.level then
            curve[#curve + 1] = { t = r.t, level = r.level, charging = r.charging }
        end
        prev = r
    end
    -- Up to now, as the last line left it (only its time: the level is the last one known).
    if prev and t_now > prev.t and not prev.charging then
        local stretch = { asleep = state.asleep, wifi = state.wifi, light = state.light }
        spread(days, dayKey, prev.t, t_now, stretch, 0)
        spread(weeks, weekKey, prev.t, t_now, stretch, 0)
    end

    local function ordered(set, from)
        local list = {}
        for _, bucket in pairs(set) do
            if bucket.start >= from then
                list[#list + 1] = settle(bucket)
            end
        end
        table.sort(list, function(a, b) return a.start < b.start end)
        return list
    end
    local today = midnight(t_now)
    local d = os.date("*t", today)
    d.day = d.day - 6
    local week_ago = os.time(d)
    local day_list = ordered(days, week_ago)
    local week_list = ordered(weeks, 0)
    while #week_list > 8 do table.remove(week_list, 1) end

    local summary = {
        days = day_list,
        weeks = week_list,
        curve = curve,
        level = prev and prev.level,
        charging = prev and prev.charging,
        awake_today = 0,
    }
    summary.problem, summary.judged = judge(day_list)
    local last_day = day_list[#day_list]
    if last_day and last_day.start == today then
        summary.awake_today = last_day.awake
    end
    -- The days left, at the pace of the last days (with a day's worth of them at least).
    local spent, span = 0, 0
    for _, b in ipairs(day_list) do
        spent = spent + b.total
        span = span + b.awake + b.asleep
    end
    if summary.level and not summary.charging and span >= 86400 and spent > 0 then
        summary.days_left = math.floor(summary.level / (spent / (span / 86400)))
    end
    return summary
end

return Battery
