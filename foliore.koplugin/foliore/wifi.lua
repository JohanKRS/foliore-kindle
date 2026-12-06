--[[--
The Wi-Fi as Foliore runs it, for a person who reads with it off.

Three ways, chosen in the account's window:
- "off": off, until it is turned on again;
- "on": on (the Kindle's own, kept as it is);
- "auto": off, but turned on by itself, briefly, to sync: when the Kindle goes
  to sleep with reading not yet sent, and once in the interval chosen in
  Settings (6, 12 or 24 hours since the last sync, or never), waking the Kindle
  for it while it sleeps; one missed (the Kindle hibernated and lost its alarm)
  goes as soon as it wakes. It goes off again once the sync is over, unless the
  person turned it on in the meantime.

The interval also counts with the Wi-Fi "on": the Kindle wakes, syncs and
sleeps again. With "off", nothing wakes it.

While the Kindle sleeps, nothing shows: the sleep screen stays as it is, and
the Wi-Fi is turned on without KOReader's messages. The wake is KOReader's own
(Device.wakeup_mgr: powerd's rtcWakeup, set while it gets ready to suspend);
until the sync is over, the Kindle is kept from suspending again.
]]
local Device = require("device")
local Settings = require("foliore/settings")
local Store = require("foliore/store")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local Wifi = {
    -- The hours one may choose between syncs (0: never).
    EVERY = { 0, 6, 12, 24 },
    -- How long a sync of its own may keep the Wi-Fi on, at most.
    LIMIT = 180,
    -- How long the Wi-Fi may take to connect.
    CONNECT = 45,
    -- After a sync of its own that did not get through (no network in reach), how long until the next.
    REST = 3600,
    -- How long the Wi-Fi may stay on for an update being checked or downloaded after the sync.
    UPDATE_LIMIT = 600,
    -- The name looked up before a check for updates (the releases' server).
    UPDATE_HOST = "api.github.com",
}

-- The job running now: { reason, ours (the Wi-Fi was turned on for it), started }.
local job
-- When the last sync of its own that did not get through ended (nil: it did).
local failed_at
local unlisten

local function network()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    return ok and NetworkMgr or nil
end

local function now()
    return os.time()
end

--- Whether this device has a Wi-Fi Foliore can turn on and off.
function Wifi.available()
    return Device:hasWifiToggle()
end

--[[--
On a Kindle, wifid's own word (lipc): whether its Wi-Fi is enabled, and its
connection manager's state ("CONNECTED", "READY", "PENDING", "NA"...).
KOReader looks at the network interface instead, which on the Colorsoft can
be there, with an address, while the Wi-Fi is off. Nil where lipc does not
answer (not a Kindle, or wifid busy while the Kindle suspends).
]]
function Wifi.wifid()
    if not (Device.isKindle and Device:isKindle()) then
        return nil
    end
    local ok, lipc = pcall(require, "liblipclua")
    if not ok or type(lipc) ~= "table" then
        return nil
    end
    local handle = lipc.init("com.github.koreader.foliore")
    if not handle then
        return nil
    end
    local got_enable, enable = pcall(handle.get_int_property, handle, "com.lab126.wifid", "enable")
    local got_state, state = pcall(handle.get_string_property, handle, "com.lab126.wifid", "cmState")
    handle:close()
    if not got_enable and not got_state then
        return nil
    end
    return {
        enabled = got_enable and type(enable) == "number" and enable == 1 or nil,
        known = got_enable and type(enable) == "number",
        state = got_state and type(state) == "string" and state or nil,
    }
end

function Wifi.isOn()
    local wifid = Wifi.wifid()
    if wifid and wifid.known then
        return wifid.enabled == true
    end
    local NetworkMgr = network()
    return NetworkMgr ~= nil and NetworkMgr:isWifiOn() == true
end

--- Connected: wifid says so (on a Kindle), and the interface has an address.
function Wifi.isConnected()
    local wifid = Wifi.wifid()
    if wifid and ((wifid.known and not wifid.enabled) or (wifid.state and wifid.state ~= "CONNECTED")) then
        return false
    end
    local NetworkMgr = network()
    return NetworkMgr ~= nil and NetworkMgr:isWifiOn() == true and NetworkMgr:isConnected() == true
end

--- The Wi-Fi's state as each side tells it, for the log.
function Wifi.describe()
    local wifid = Wifi.wifid()
    local NetworkMgr = network()
    return string.format("wifid enable %s, %s; interface on %s, address %s",
        wifid and wifid.known and (wifid.enabled and 1 or 0) or "?", wifid and wifid.state or "?",
        tostring(NetworkMgr and NetworkMgr:isWifiOn()), tostring(NetworkMgr and NetworkMgr:isWifiOn() and NetworkMgr:isConnected()))
end

--- The way chosen: "auto", or the Wi-Fi as it is now ("on", "off").
function Wifi.mode()
    if Settings.get("wifi_mode") == "auto" then
        return "auto"
    end
    if job and job.ours then
        return "off"
    end
    return Wifi.isOn() and "on" or "off"
end

--- The hours between syncs (0: never).
function Wifi.every()
    local hours = Settings.get("sync_every")
    for _, h in ipairs(Wifi.EVERY) do
        if hours == h then
            return h
        end
    end
    return 0
end

function Wifi.setEvery(hours)
    Settings.set("sync_every", hours)
    Wifi.plan()
end

--- When the next sync of its own is due (nil: none).
function Wifi.due()
    local hours = Wifi.every()
    if hours == 0 or not Settings.signedIn() or Wifi.mode() == "off" then
        return nil
    end
    local last = Store.get("synced_at") or 0
    return math.max(last + hours * 3600, failed_at and failed_at + Wifi.REST or 0)
end

--- Whether a sync of its own failed a short while ago: none of its own until REST has passed.
local function resting()
    return failed_at ~= nil and now() < failed_at + Wifi.REST
end

--- Whether an update is being checked or downloaded (updater.lua), which needs the Wi-Fi.
local function updating()
    local ok, Updater = pcall(require, "foliore/updater")
    return ok and Updater.busy() or false
end

--[[--
Turns the Wi-Fi off now, quietly, when it was turned on for a sync of its own.
A check for updates asked meanwhile goes first, and the Wi-Fi waits for the
one under way (the check after each sync, and its download).
]]
local function finish(why)
    local current = job
    if not current then
        return
    end
    if current.update then
        current.update = nil
        local Updater = require("foliore/updater")
        if why == "done" then
            Updater.check(true)
        else
            Updater.set({ kind = "offline" }, 10)
        end
    end
    if current.ours and updating() and now() - current.started < Wifi.UPDATE_LIMIT then
        UIManager:scheduleIn(2, function()
            if job == current then finish(why) end
        end)
        return
    end
    job = nil
    UIManager:unschedule(Wifi.timeout)
    UIManager:unschedule(Wifi.poll)
    if unlisten then
        unlisten()
        unlisten = nil
    end
    logger.info("Foliore: sync of its own over", current.reason, why, "-", Wifi.describe())
    failed_at = why ~= "done" and now() or nil
    -- Asked for (Sync now, pulling the library): the library's line goes, and says when there was no network.
    if current.reason == "now" and why == "no network" then
        require("foliore/sync").announce({ phase = "offline" })
    end
    if current.ours and Settings.get("wifi_mode") == "auto" then
        local NetworkMgr = network()
        if NetworkMgr then
            NetworkMgr:turnOffWifi()
            NetworkMgr.wifi_was_on = false
            G_reader_settings:makeFalse("wifi_was_on")
            NetworkMgr:setWifiState(false)
            NetworkMgr:setConnectionState(false)
        end
    end
    if Device.wakeup_mgr then
        Device.wakeup_mgr:removeTasks(nil, Wifi.retry)
    end
    -- Awake with a book open: a place read elsewhere that came with this sync (asleep, it waits for the wake).
    if not Device.screen_saver_mode then
        local ui = require("apps/reader/readerui").instance
        local reading = ui and ui.foliore and ui.foliore.reading
        if reading and reading.ready and not reading.dirty then
            UIManager:nextTick(function() reading:catchUp(true) end)
        end
    end
    Wifi.plan()
end

function Wifi.timeout()
    finish("timeout")
end

--- Syncs now (the Wi-Fi being connected), and finishes when the sync does; for "update", only the check.
local function sync()
    local Sync = require("foliore/sync")
    if not job or job.syncing then
        return
    end
    job.syncing = true
    if job.reason == "update" then
        UIManager:nextTick(function() finish("done") end)
        return
    end
    local logged
    unlisten = Sync.listen(function(event)
        local phase = event.phase
        -- Each step once in the log, to tell where one that does not end stays.
        if phase ~= logged then
            logged = phase
            logger.info("Foliore: sync of its own at", phase, event.done, event.total, event.error)
        end
        if phase == "done" or phase == "offline" or phase == "error" or phase == "cancelled"
            or phase == "signed_out" then
            -- On the next tick: the listeners are being called.
            UIManager:nextTick(function() finish(phase) end)
        end
    end)
    -- Asked for: its messages show, as with the Wi-Fi on.
    if not Sync.start({ quiet = job.reason ~= "now" }) then
        -- One is running already: it is the one to wait for.
        if not Sync.running then
            UIManager:nextTick(function() finish("not started") end)
        end
    end
end

--[[--
Turns the Wi-Fi on for a sync, syncs and turns it off again. reason:
"read" (the Kindle went to sleep with reading to send), "due" (the interval
passed), "chosen" (Automatic was just chosen), "now" (asked for), "update"
(a check for updates asked for, without a sync).
]]
function Wifi.run(reason)
    if job or not Settings.signedIn() or not Wifi.available() then
        return false
    end
    local mode = Settings.get("wifi_mode")
    if mode ~= "auto" and not (reason == "due" and Wifi.isOn()) then
        return false
    end
    job = { reason = reason, started = now(), update = reason == "update" or nil }
    logger.info("Foliore: a sync of its own,", reason, "-", Wifi.describe())
    UIManager:scheduleIn(Wifi.LIMIT, Wifi.timeout)
    -- Should the Kindle suspend before it is over, it wakes again for it.
    if Device.wakeup_mgr then
        Device.wakeup_mgr:removeTasks(nil, Wifi.retry)
        Device.wakeup_mgr:addTask(90, Wifi.retry)
    end
    if Wifi.isConnected() then
        sync()
        return true
    end
    if not Wifi.isOn() then
        local NetworkMgr = network()
        job.ours = true
        logger.info("Foliore: turning the Wi-Fi on to sync", reason)
        if reason == "now" then
            -- The library shows a sync under way while the Wi-Fi connects.
            require("foliore/sync").announce({ phase = "connecting" })
        end
        -- Without KOReader's messages (they would paint over the sleep screen); the Kindle
        -- connects to the networks it knows, and the check announces NetworkConnected.
        NetworkMgr:restoreWifiAsync()
        NetworkMgr:scheduleConnectivityCheck()
    end
    -- Connected, it syncs (NetworkConnected may not come when the Kindle reconnects by itself).
    job.waiting = 0
    UIManager:scheduleIn(1, Wifi.poll)
    return true
end

--- The Foliore server's name, to look up (nil for an address given as numbers).
local function serverHost()
    local server = Settings.get("server")
    local host = type(server) == "string" and server:match("^%a+://([^/:%[%]]+)")
    if host and not host:match("^[%d%.]+$") then
        return host
    end
end

--[[--
Whether the network answers: a route out, and host's name found. The Kindle
says it is connected as soon as the Wi-Fi has an address, before its route
and its name server are there, and a sync started then fails at once. Runs
in a child (the lookup may block).
]]
function Wifi.reachable(host)
    local NetworkMgr = network()
    if NetworkMgr and NetworkMgr.hasDefaultRoute and not NetworkMgr:hasDefaultRoute() then
        return false
    end
    return not host or require("socket").dns.toip(host) ~= nil
end

--- Asks Wifi.reachable in a child, and calls back with its answer.
local function probe(host, callback)
    local Network = require("foliore/network")
    Network.defer(function()
        local answer = Network.run(function()
            return { ok = Wifi.reachable(host) }
        end, 15)
        callback(answer.ok == true)
    end)
end

--[[--
Waits for the connection, a second at a time, up to CONNECT; connected, for
the network to answer (Wifi.reachable), and then syncs.
]]
function Wifi.poll()
    if not job or job.syncing or job.probing then
        return
    end
    local current = job
    local function again()
        current.waiting = (current.waiting or 0) + 1
        if current.waiting >= Wifi.CONNECT then
            finish("no network")
        else
            UIManager:scheduleIn(1, Wifi.poll)
        end
    end
    if not Wifi.isConnected() then
        again()
        return
    end
    current.probing = true
    probe(current.reason == "update" and Wifi.UPDATE_HOST or serverHost(), function(ok)
        if job ~= current then
            return
        end
        current.probing = nil
        if ok then
            sync()
        else
            logger.info("Foliore: connected, the network not answering yet -", Wifi.describe())
            again()
        end
    end)
end

--[[--
Sync now, as asked (Sync now, pulling the library, Try again): with the Wi-Fi
off and Automatic chosen, it is turned on for it and off after.
]]
function Wifi.syncNow()
    local Sync = require("foliore/sync")
    logger.info("Foliore: Sync now,", Settings.get("wifi_mode") or "manual", "-", Wifi.describe())
    if Settings.get("wifi_mode") == "auto" and Wifi.available() and not Wifi.isConnected() then
        if job then
            return true
        end
        if Wifi.run("now") then
            return true
        end
    end
    return Sync.start()
end

--[[--
A check for updates asked for (the version in Settings, Try again) with the
Wi-Fi off and Automatic chosen: it is turned on for it, and off once the
check (and a download it starts) is over. Returns whether it took it.
]]
function Wifi.forUpdate()
    logger.info("Foliore: a check for updates,", Settings.get("wifi_mode") or "manual", "-", Wifi.describe())
    if Settings.get("wifi_mode") ~= "auto" or not Wifi.available() or Wifi.isConnected() then
        return false
    end
    if job then
        job.update = true
    elseif not Wifi.run("update") then
        return false
    end
    require("foliore/updater").set({ kind = "checking" })
    return true
end

--- The Kindle woke for a sync that had not ended: it goes on.
function Wifi.retry()
    if job then
        if job.syncing then return end
        job.waiting = 0
        job.probing = nil
        UIManager:unschedule(Wifi.poll)
        Wifi.poll()
        return
    end
    if #Store.queue() > 0 and not resting() then
        Wifi.run("read")
    end
end

--- The Kindle woke for the sync due.
function Wifi.wake()
    local due = Wifi.due()
    logger.info("Foliore: woke for a sync of its own, asleep:", Device.screen_saver_mode == true, "due in", due and due - now())
    if due and due <= now() + 90 then
        Wifi.run("due")
    else
        Wifi.plan()
    end
end

--[[--
Sets the next wake for a sync: the Kindle's alarm while it sleeps, a timer
while it is awake.
]]
function Wifi.plan()
    UIManager:unschedule(Wifi.wake)
    if Device.wakeup_mgr then
        Device.wakeup_mgr:removeTasks(nil, Wifi.wake)
    end
    local due = Wifi.due()
    if not due then
        return
    end
    local seconds = math.max(60, due - now())
    local asleep = Device.screen_saver_mode and Device.wakeup_mgr ~= nil
    logger.info("Foliore: next sync of its own in", seconds, "s,", asleep and "with the Kindle's alarm" or "with a timer")
    if asleep then
        Device.wakeup_mgr:addTask(seconds, Wifi.wake)
    else
        UIManager:scheduleIn(seconds, Wifi.wake)
    end
end

--[[--
Chooses a way ("off", "on", "auto"). On and off take effect at once, with
KOReader's own messages (as the switch did); Automatic syncs now.
]]
function Wifi.choose(mode, done)
    local NetworkMgr = network()
    if not NetworkMgr then
        return
    end
    if mode == "auto" then
        Settings.set("wifi_mode", "auto")
        if job then
            job.ours = job.ours or Wifi.isOn()
        elseif Wifi.isOn() then
            -- The Wi-Fi the person had on goes off after this sync.
            job = { reason = "chosen", started = now(), ours = true, waiting = 0 }
            UIManager:scheduleIn(Wifi.LIMIT, Wifi.timeout)
            Wifi.poll()
        else
            Wifi.run("chosen")
        end
        if done then done() end
        return
    end
    Settings.set("wifi_mode", "manual")
    -- The person's choice: a sync running keeps the Wi-Fi as chosen when it ends.
    if job then
        job.ours = false
    end
    if mode == "on" then
        if Wifi.isOn() then
            if done then done() end
        else
            NetworkMgr:toggleWifiOn(done, nil, true)
        end
    else
        if Wifi.isOn() then
            NetworkMgr:toggleWifiOff(done, true)
        elseif done then
            done()
        end
    end
    Wifi.plan()
end

--- KOReader's events, as broadcast (see patches/2-foliore.lua).
function Wifi.event(name)
    if name == "Suspend" then
        -- Reading not sent yet goes now (reading.lua queued it on this same Suspend).
        UIManager:nextTick(function()
            if Settings.get("wifi_mode") == "auto" and #Store.queue() > 0 and not resting() then
                Wifi.run("read")
            end
            Wifi.plan()
        end)
    elseif name == "Resume" then
        -- A sync missed while it slept (the alarm lost, as when the Kindle hibernates) goes at once.
        local due = Wifi.due()
        if due and due <= now() then
            Wifi.run("due")
        end
        Wifi.plan()
    elseif name == "NetworkConnected" then
        if job then
            -- Its sync, once the network answers.
            UIManager:unschedule(Wifi.poll)
            Wifi.poll()
            return
        end
        -- The Wi-Fi connected (turned on here, or the Kindle reconnected): a sync, on any screen.
        -- With a book open, the reader asks for its place itself (reading.lua) and the rest waits.
        local ui = require("apps/reader/readerui").instance
        if not (ui and ui.document) and Settings.signedIn() then
            local tries = Wifi.CONNECT
            local function attempt()
                -- Not when the Wi-Fi went off again meanwhile (a sync of its own just over).
                if not Wifi.isConnected() or job then
                    return
                end
                probe(serverHost(), function(ok)
                    if not Wifi.isConnected() or job then
                        return
                    elseif ok then
                        require("foliore/sync").start({ quiet = true })
                    elseif tries > 1 then
                        tries = tries - 1
                        UIManager:scheduleIn(1, attempt)
                    end
                end)
            end
            UIManager:scheduleIn(1, attempt)
        end
    end
end

--[[--
Keeps the Kindle from suspending while a sync of its own runs (powerd asks,
in its last state before suspending; abortSuspend starts that state's count
again). Up to LIMIT: then the job is over anyway.
]]
function Wifi.setup()
    local powerd = Device.powerd
    if not Device:isKindle() or not powerd or not powerd.readyToSuspend then
        return
    end
    local ready = powerd.readyToSuspend
    powerd.readyToSuspend = function(self, delay)
        if job and powerd.lipc_handle then
            local ok, err = pcall(powerd.lipc_handle.set_int_property, powerd.lipc_handle,
                "com.lab126.powerd", "abortSuspend", 1)
            logger.info("Foliore: kept awake for the sync", ok, err)
        end
        return ready(self, delay)
    end
end

--- Whether a sync of its own is running (for tests and the account's window).
function Wifi.busy()
    return job ~= nil
end

return Wifi
