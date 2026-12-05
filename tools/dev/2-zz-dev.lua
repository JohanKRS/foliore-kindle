-- Development only (tools/dev/run.sh): drives KOReader from a command file (taps, swipes, screenshots, Lua).
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local Device = require("device")
local logger = require("logger")
local CMD = os.getenv("KODEV_CMD") or "/tmp/kodev.cmd"
local function gesture(ges)
    ges.time = require("ui/time").now()
    UIManager:sendEvent(Event:new("Gesture", ges))
end
local function poll()
    local f = io.open(CMD, "r")
    if f then
        local text = f:read("*a")
        f:close()
        os.remove(CMD)
        for line in text:gmatch("[^\n]+") do
            local cmd, rest = line:match("^(%S+)%s*(.*)$")
            local ok, err = pcall(function()
                if cmd == "tap" or cmd == "hold" then
                    local x, y = rest:match("(%d+)%s+(%d+)")
                    gesture({ ges = cmd, pos = Geom:new{ x = tonumber(x), y = tonumber(y), w = 0, h = 0 } })
                elseif cmd == "swipe" then
                    local dir, dist, x, y = rest:match("(%a+)%s+(%d+)%s+(%d+)%s+(%d+)")
                    local d, sx, sy = tonumber(dist), tonumber(x), tonumber(y)
                    local ex = sx + (dir:find("east") and d or dir:find("west") and -d or 0)
                    local ey = sy + (dir:find("south") and d or dir:find("north") and -d or 0)
                    gesture({ ges = "swipe", direction = dir, distance = d, pos = Geom:new{ x = sx, y = sy, w = 0, h = 0 },
                        end_pos = Geom:new{ x = ex, y = ey, w = 0, h = 0 } })
                elseif cmd == "shot" then
                    UIManager:forceRePaint()
                    Device.screen:shot(rest)
                    logger.info("KODEV shot", rest)
                elseif cmd == "lua" then
                    local fn = assert(loadstring(rest))
                    logger.info("KODEV lua", fn())
                elseif cmd == "quit" then
                    UIManager:quit()
                end
            end)
            if not ok then logger.warn("KODEV failed", line, err) end
        end
    end
    UIManager:scheduleIn(0.3, poll)
end
UIManager:scheduleIn(1, poll)
