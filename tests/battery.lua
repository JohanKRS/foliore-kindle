-- The battery's log read back: what went to what, per day and per week, and whether it is normal.
package.path = "foliore.koplugin/?.lua;" .. package.path
local function noop() end
local dir = os.tmpname()
os.remove(dir)
os.execute("mkdir -p " .. dir)
local level, charging, light = 90, false, 13
package.loaded.device = {
    isKindle = function() return false end,
    hasBattery = function() return true end,
    hasFrontlight = function() return true end,
    hasNaturalLight = function() return false end,
    getPowerDevice = function(self) return self.powerd end,
    powerd = {
        getCapacityHW = function() return level end,
        isChargingHW = function() return charging end,
        isFrontlightOnHW = function() return light > 0 end,
        frontlightIntensityHW = function() return light end,
        setIntensityHW = function(_, value) light = value end,
    },
}
package.loaded["foliore/paths"] = {
    root = function() return dir end,
    confined = function(root, path) return path:sub(1, #root + 1) == root .. "/" end,
}
package.loaded["foliore/version"] = "0.0.0-test"
package.loaded["foliore/wifi"] = { available = function() return false end }
local scheduled = {}
package.loaded["ui/uimanager"] = {
    scheduleIn = function(_, _, fn) scheduled[fn] = true end,
    unschedule = function(_, fn) scheduled[fn] = nil end,
}
package.loaded.logger = { info = noop, warn = function(...) print("warn", ...) end }
package.loaded["libs/libkoreader-lfs"] = {
    attributes = function(path, what)
        local f = io.open(path, "r")
        if not f then return nil end
        local size = f:seek("end")
        f:close()
        local attrs = { mode = "file", size = size }
        return what and attrs[what] or attrs
    end,
    dir = function() return function() end end,
}
local Battery = require("foliore/battery")

local function near(a, b, name)
    assert(math.abs(a - b) < 0.01, name .. ": " .. tostring(a) .. " ~= " .. tostring(b))
end

-- A day, at noon on 2 December, then on.
local base = os.time({ year = 2026, month = 12, day = 2, hour = 0 })
local function at(day, hour, min) return base + (day * 24 + hour) * 3600 + (min or 0) * 60 end
local lines = {}
local function row(t, event, lvl, opts)
    opts = opts or {}
    lines[#lines + 1] = table.concat({ os.date("%Y-%m-%d %H:%M:%S", t), t, event, lvl, opts.charging and 1 or 0,
        opts.light or 0, "", opts.wifi or 0, "", "", "", "", "" }, ",")
end

-- Day 0: reading an hour at light 24 (3%), asleep the night (1%).
row(at(0, 20), "start", 80, { light = 24 })
row(at(0, 21), "sleep", 77, { light = 24 })
row(at(0, 21, 1), "suspend", 77, { light = 24 })
-- Day 1: woke at 7 (1% gone asleep), read an hour with the Wi-Fi on and light 12 (2%), slept.
row(at(1, 7), "wakeup", 76, { light = 24 })
row(at(1, 7, 0), "wake", 76, { light = 12 })
row(at(1, 7, 30), "wifi", 75, { light = 12, wifi = 2 })
row(at(1, 8), "sleep", 74, { light = 12, wifi = 2 })
row(at(1, 8, 1), "wifi", 74, { light = 12, wifi = 0 })
row(at(1, 8, 2), "suspend", 74)
-- Day 2: a charge (nothing counts), then 2 hours awake with the light off.
row(at(2, 9), "wakeup", 73)
row(at(2, 9, 0), "wake", 73)
row(at(2, 9, 5), "plug", 73, { charging = true })
row(at(2, 10), "unplug", 100)
row(at(2, 12), "sleep", 98)
local rows = Battery.rows(table.concat(lines, "\n"))
assert(#rows == #lines, "every line read")

local s = Battery.summary(rows, at(2, 12))
assert(#s.days == 3, "three days: " .. #s.days)
local d0, d1, d2 = s.days[1], s.days[2], s.days[3]
-- Day 0: 3% awake, all to the use and the light; the night's 1% is shared between the days by time.
near(d0.awake, 3600, "day 0 awake")
near(d0.parts.use + d0.parts.light, 3, "day 0 awake drop")
assert(d0.parts.light > d0.parts.use, "light at 24 costs more than the rest")
near(d0.light_level, 24, "day 0 light")
near(d0.parts.sleep, 1 * 3 / 10, "day 0's share of the night")
-- Day 1: the night's rest, an hour awake (30 min with the Wi-Fi), the sleep after (the next
-- night's 1% shared by time, a little of it to the minute the Wi-Fi stayed on going to sleep).
assert(d1.parts.sleep > 0.7 + 0.55 and d1.parts.sleep < 0.7 + 0.64, "day 1's sleep: " .. d1.parts.sleep)
near(d1.drop_awake, 2, "day 1 awake drop")
near(d1.total, 0.7 + 2 + 958 / 1498, "day 1 in all")
assert(d1.parts.wifi > 0, "the Wi-Fi took its part")
near(d1.wifi, 1800 + 60, "Wi-Fi time, awake and while going to sleep")
near(d1.light_level, 12, "day 1 light")
-- Day 2: the charge and what came after it, light off: all to the use.
near(d2.parts.light, 0, "no light")
near(d2.parts.use, 2, "two hours with the light off")
near(d2.awake, 5 * 60 + 2 * 3600, "awake, but for the charge")
assert(s.problem == nil, "all normal")
assert(s.weeks[1] and #s.weeks >= 1, "weeks")
local total_days = d0.total + d1.total + d2.total
local total_weeks = 0
for _, w in ipairs(s.weeks) do total_weeks = total_weeks + w.total end
near(total_weeks, total_days, "the weeks hold the days")
print("ok   days, causes, charge")

-- Asleep draining too fast: 6% in a day of sleep.
lines = {}
row(at(0, 8), "start", 90)
row(at(0, 9), "sleep", 89)
row(at(1, 9), "wake", 83)
row(at(1, 10), "sleep", 82)
s = Battery.summary(Battery.rows(table.concat(lines, "\n")), at(1, 10))
assert(s.problem and s.problem.cause == "sleep", "sleep drain found")
assert(Battery.flags(s.days[#s.days]).sleep or Battery.flags(s.days[#s.days - 1]).sleep, "the day shows it")

-- One night that drained (4% in 10 hours), after normal days: seen the next morning.
lines = {}
row(at(0, 8), "start", 95)
row(at(0, 22), "sleep", 92)
row(at(1, 7), "wake", 91)
row(at(1, 22), "sleep", 88)
row(at(2, 8), "wake", 84)
s = Battery.summary(Battery.rows(table.concat(lines, "\n")), at(2, 8))
assert(s.problem and s.problem.cause == "sleep", "one bad night found")
-- And a normal night (1% in 10 hours) is not.
lines[#lines] = nil
row(at(2, 8), "wake", 87)
s = Battery.summary(Battery.rows(table.concat(lines, "\n")), at(2, 8))
assert(s.problem == nil and s.judged, "a normal night")
print("ok   sleep drain")

-- Awake draining too fast: 12% in 3 hours, light off, Wi-Fi off.
lines = {}
row(at(0, 8), "start", 90)
row(at(0, 11), "sleep", 78)
s = Battery.summary(Battery.rows(table.concat(lines, "\n")), at(0, 11))
assert(s.problem and s.problem.cause == "use", "use drain found")
print("ok   use drain")

-- Days left at the last days' pace.
lines = {}
row(at(0, 0), "start", 60)
row(at(0, 23), "sleep", 54)
row(at(1, 23), "wake", 52)
s = Battery.summary(Battery.rows(table.concat(lines, "\n")), at(2, 0))
-- 8% in two days: 4% a day, 52% left.
assert(s.days_left == 13, "days left: " .. tostring(s.days_left))
print("ok   days left")

-- Weeks start on the language's day: Sunday 6 December 2026 starts a week, or ends one.
lines = {}
local sat = os.time({ year = 2026, month = 12, day = 5, hour = 12 })
row(sat, "start", 80)
row(sat + 86400, "sleep", 70)
assert(#Battery.summary(Battery.rows(table.concat(lines, "\n")), sat + 86400, 0).weeks == 2, "Sunday starts a week")
assert(#Battery.summary(Battery.rows(table.concat(lines, "\n")), sat + 86400, 1).weeks == 1, "Monday starts it")
print("ok   weeks")

-- Writing: the header once, lines waiting until a flush, the light settling first.
Battery.setup()
local path = dir .. "/battery.csv"
local text = io.open(path):read("*a")
assert(text:match("^time,epoch,event"), "the header")
assert(text:find(",start,90,0,13,", 1, true), "the start, with the level and the light")
Battery.event("Resume")
assert(not io.open(path):read("*a"):find(",wake,", 1, true), "waits in memory")
Battery.event("Suspend")
text = io.open(path):read("*a")
assert(text:find(",wake,", 1, true) and text:find(",sleep,", 1, true), "written when it sleeps")
local _, headers = text:gsub("time,epoch", "")
assert(headers == 1, "one header")
Battery.event("Resume")
package.loaded.device.powerd:setIntensityHW(13)
Battery.lightChanged()
assert(not Battery.rows()[#Battery.rows()].event:find("light"), "the same light: no line")
package.loaded.device.powerd:setIntensityHW(20)
Battery.lightChanged()
local all = Battery.rows()
assert(all[#all].event == "light" and all[#all].light == 20, "a new light")
Battery.leave()
assert(io.open(path):read("*a"):find(",exit,", 1, true), "written on leaving")
os.execute("rm -rf " .. dir)
print("ok   writing")
print("all passed")
