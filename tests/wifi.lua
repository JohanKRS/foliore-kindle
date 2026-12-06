-- The Wi-Fi's state on a Kindle: wifid's word first, then KOReader's interface.
package.path = "foliore.koplugin/?.lua;" .. package.path
local function noop() end
local kindle = true
package.loaded.device = { isKindle = function() return kindle end, hasWifiToggle = function() return true end }
package.loaded["foliore/settings"] = { get = noop, set = noop }
package.loaded["foliore/store"] = {}
package.loaded["ui/uimanager"] = { scheduleIn = noop, unschedule = noop, nextTick = noop }
package.loaded.logger = { info = noop, warn = noop }
-- KOReader on the Colorsoft: the interface there, with an address, whatever wifid says.
local iface = { on = true, address = true }
package.loaded["ui/network/manager"] = {
    isWifiOn = function() return iface.on end,
    isConnected = function() return iface.address end,
}
local wifid = { enable = 0, state = "NA" }
local fails = false
package.loaded.liblipclua = {
    init = function()
        return {
            get_int_property = function(_, service, name)
                assert(service == "com.lab126.wifid" and name == "enable")
                if fails then error("busy") end
                return wifid.enable
            end,
            get_string_property = function(_, service, name)
                assert(service == "com.lab126.wifid" and name == "cmState")
                if fails then error("busy") end
                return wifid.state
            end,
            close = noop,
        }
    end,
}
local Wifi = require("foliore/wifi")

local function check(name, on, connected)
    assert(Wifi.isOn() == on, name .. ": on")
    assert(Wifi.isConnected() == connected, name .. ": connected")
    print("ok   " .. name)
end

check("off by wifid, though the interface has an address", false, false)
wifid.enable, wifid.state = 1, "PENDING"
check("on and connecting", true, false)
wifid.state = "CONNECTED"
check("connected", true, true)
iface.address = false
check("connected by wifid, no address yet", true, false)
iface.address = true
fails = true
check("wifid not answering: KOReader's word", true, true)
fails = false
kindle = false
wifid.enable, wifid.state = 0, "NA"
check("not a Kindle: KOReader's word", true, true)
assert(Wifi.describe():find("wifid enable ?", 1, true))
kindle = true
assert(Wifi.describe():find("wifid enable 0, NA", 1, true))
print("all passed")
