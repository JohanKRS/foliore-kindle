-- luajit tests/queue.lua: how places and reading time wait to be sent (Store.enqueueReading).
package.path = "foliore.koplugin/?.lua;" .. package.path
package.loaded["foliore/paths"] = {
    root = function() return "memory" end, state = function() return "memory/library.json" end,
    validId = function(id) return type(id) == "string" end, confined = function() return true end,
    exists = function() return false end,
}
package.loaded["foliore/diskstate"] = { read = function() end, write = function() return true end }
package.loaded["foliore/json"] = { array = function(list) return list end }
package.loaded["logger"] = { warn = print }
local Store = require("foliore/store")
local HOUR = 3600000
local base = 100 * HOUR
local failed = 0

local function queue()
    local out = {}
    for i, e in ipairs(Store.queue()) do
        out[i] = string.format("[%s %d s=%s %s]", tostring(e.replace), (e.body.at - base) / 1000, tostring(e.body.seconds),
            e.body.locator and e.body.locator.href or "-")
    end
    return table.concat(out, " ")
end

local function check(label, want)
    local got = queue()
    if got ~= want then
        failed = failed + 1
        print("FAIL " .. label .. "\n  got:  " .. got .. "\n  want: " .. want)
    else
        print("ok   " .. label)
    end
end

Store.enqueueReading({ id = "a", at = base, seconds = 60, locator = { href = "c1" } })
check("a place", "[position:a 0 s=60 c1]")
Store.enqueueReading({ id = "a", at = base + 60000, seconds = 30, locator = { href = "c2" } })
check("a newer place in the same hour takes the time along", "[position:a 60 s=90 c2]")
Store.enqueueReading({ id = "a", at = base + 120000, seconds = 20 })
check("time alone goes with the place waiting", "[position:a 60 s=110 c2]")
Store.enqueueReading({ id = "a", at = base + HOUR, seconds = 40, locator = { href = "c3" } })
check("in the next hour, the time waiting stays apart", "[nil 60 s=110 -] [position:a 3600 s=40 c3]")
Store.enqueueReading({ id = "a", at = base + 2 * HOUR, seconds = 15 })
check("time alone in another hour", "[nil 60 s=110 -] [position:a 3600 s=40 c3] [time:a 7200 s=15 -]")
Store.enqueueReading({ id = "a", at = base + 2 * HOUR + 10, seconds = 5 })
check("time alone joins the time of its hour", "[nil 60 s=110 -] [position:a 3600 s=40 c3] [time:a 7200 s=20 -]")
Store.enqueueReading({ id = "a", at = base + 2 * HOUR + 20, locator = { href = "c4" } })
check("a place without time, in another hour", "[nil 60 s=110 -] [nil 3600 s=40 -] [time:a 7200 s=20 -] [position:a 7200 s=nil c4]")
Store.enqueueReading({ id = "a", at = base + 2 * HOUR + 30, locator = { href = "c5" }, seconds = 3590 })
check("more than an hour together is not sent as one", "[nil 60 s=110 -] [nil 3600 s=40 -] [time:a 7200 s=20 -] [position:a 7200 s=3590 c5]")
Store.enqueueReading({ id = "b", at = base, locator = { href = "x" } })
Store.forgetPlace("b")
check("marked unread: the place waiting goes", "[nil 60 s=110 -] [nil 3600 s=40 -] [time:a 7200 s=20 -] [position:a 7200 s=3590 c5]")
if not Store.have("b").restart then
    failed = failed + 1
    print("FAIL marked unread: opens at the start")
end
os.exit(failed == 0 and 0 or 1)
