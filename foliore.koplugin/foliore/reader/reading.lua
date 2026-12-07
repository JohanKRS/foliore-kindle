--[[--
In the reader, a book of Foliore's: the place read and the time spent
reading, kept in step with the server, both ways.

A page turned is a place: sent five seconds after the last turn, or when the
book closes, or kept (with the device asleep, without a network) for the
next sync. The time counts from turn to turn, up to five minutes a page, as
the web counts it. A place read elsewhere since (newer than the last this
device knows) is where the book opens, and where it goes when the device
wakes, with the web's note "Picked up where you left off · Undo". When that
place is behind the page open here (read further here, before it came), the
reader asks instead (ask.lua): "On your phone you stopped at 42%", "Stay at
58%" or "Go to 42%".
]]
local Ask = require("foliore/reader/ask")
local Device = require("device")
local Event = require("ui/event")
local I18n = require("foliore/i18n")
local Locator = require("foliore/reader/locator")
local Paths = require("foliore/paths")
local Snackbar = require("foliore/reader/snackbar")
local Store = require("foliore/store")
local Sync = require("foliore/sync")
local UIManager = require("ui/uimanager")
local logger = require("logger")

-- After a page turn, the place waits this long for the next one.
local SAVE_DELAY = 5
-- The longest a page counts as read (the web's READ_IDLE_MS).
local IDLE = 300
-- From here on, a book is read (the server's Reading::FINISHED).
local FINISHED = 0.995

local Reading = {}
Reading.__index = Reading

--- The book's id, when the file is one of Foliore's books.
function Reading.idOf(file)
    local root = Paths.root() .. "/books/"
    if type(file) == "string" and file:sub(1, #root) == root then
        local id = file:sub(#root + 1):match("^([^/]+)%.epub$")
        return Paths.validId(id) and id or nil
    end
end

--- Starts for the book open in the reader (its ReaderUI), or nil when it is not Foliore's.
function Reading.open(ui)
    local id = Reading.idOf(ui.document and ui.document.file)
    if not id or not ui.rolling then
        return nil
    end
    local o = setmetatable({
        ui = ui,
        id = id,
        seconds = 0,
        last = os.time(),
        dirty = false,
        locator = Locator:new(ui.document),
    }, Reading)
    o.save_later = function() o:report(true) end
    o.check_later = function() o:check() end
    if Store.have(id).start then
        o:fromStart()
    else
        o:catchUp(true)
    end
    o.ready = true
    return o
end

--[[--
Read again: the book opens at its first page, not where it was left at its
end. That place, the server's, counts as known, so that it is not gone to
when the device wakes; the first page turned is the new reading's place.
]]
function Reading:fromStart()
    local have = Store.have(self.id)
    local book = Store.book(self.id)
    local position = book and book.position
    if position and type(position.clock) == "number" then
        have.clock = math.max(have.clock or 0, position.clock)
    end
    have.start, have.restart = nil, nil
    Store.save()
    self:jump(1)
end

--- Goes to a page as the reader's own move would not: no place to send for it.
function Reading:jump(page)
    local from = self.ui.document:getCurrentPage()
    if not page or page == from then
        return nil
    end
    self.applying = true
    self.ui.link:addCurrentLocationToStack()
    self.ui:handleEvent(Event:new("GotoPage", page))
    self.applying = false
    return from
end

--- How far into the book a page is, as the line under it says it ("42%").
function Reading:percentAt(page)
    local ok, section = pcall(self.locator.at, self.locator, page)
    local fraction = ok and section and section.fraction
    if not fraction then
        local pages = self.ui.document:getPageCount()
        fraction = pages > 1 and (page - 1) / (pages - 1) or 1
    end
    return math.max(0, math.min(100, math.floor(fraction * 100))) .. "%"
end

-- Where the place came from, for the question: the server names the kind of device.
local FROM = { phone = true, tablet = true, computer = true, kindle = true }

--[[--
Goes to the place read elsewhere, when the server's is newer than the last
this device knew and this device has no newer place waiting to be sent.
A book marked unread elsewhere starts again from its first page. A place
behind the page open here is asked about instead, and the question stays
until it is answered.
]]
function Reading:catchUp(announce)
    local book = Store.book(self.id)
    if not book or Store.pending("position:" .. self.id) then
        return
    end
    local have = Store.have(self.id)
    local position = book.position
    if position and type(position.clock) == "number" and position.clock > (have.clock or 0) then
        if self.asked == position.clock then
            return
        end
        local ok, page = pcall(self.locator.page, self.locator, position.locator)
        if not ok then
            logger.warn("Foliore: the place read elsewhere could not be found", page)
            return
        end
        if not page then return end
        local here = self.ui.document:getCurrentPage()
        if page < here and have.clock then
            if self:percentAt(page) ~= self:percentAt(here) then
                self:ask(position, page)
                return
            end
            -- The same place, as the line under it says: this page stays, and is sent as the newest.
            have.clock, have.restart = position.clock, nil
            Store.save()
            self.dirty = true
            self:report(true)
            return
        end
        local from = self:jump(page)
        if self.ui.document:getCurrentPage() ~= page then return end
        have.clock, have.restart = position.clock, nil
        Store.save()
        if from and announce then
            Snackbar.show(self.ui, I18n.t("reader.movedHere"), I18n.t("reader.moveBack"), function()
                self:jump(from)
                self:moved()
            end)
        end
    elseif have.restart or (not position and not book.reading and have.clock) then
        -- Marked unread (here, or elsewhere since): from the first page.
        have.clock, have.restart = nil, nil
        Store.save()
        self:jump(1)
    end
end

--[[--
The place read elsewhere is behind this page: stay (and this page becomes
the newest place, sent now or at the next sync) or go there.
]]
function Reading:ask(position, page)
    self.asked = position.clock
    Snackbar.hide()
    local from = FROM[position.from] and position.from or "other"
    local there = self:percentAt(page)
    local function settle()
        self.asked = nil
        local have = Store.have(self.id)
        have.clock, have.restart = math.max(have.clock or 0, position.clock), nil
        Store.save()
    end
    Ask.show(self.ui, I18n.t("reader.elsewhere." .. from, { percent = there }),
        { function()
            -- The page open now: it may have turned since the question came.
            return I18n.t("reader.stayAt", { percent = self:percentAt(self.ui.document:getCurrentPage()) })
        end, function()
            settle()
            -- This page is the place to keep: reported again, as new.
            self.dirty = true
            self:report(true)
        end },
        { I18n.t("reader.goTo", { percent = there }), function()
            settle()
            self:jump(page)
        end })
end

--- A page turned (or the text laid out again): the time to it counts, the place is sent soon.
function Reading:moved()
    if not self.ready or self.applying then
        return
    end
    self:tick()
    self.dirty = true
    Snackbar.hide()
    UIManager:unschedule(self.save_later)
    UIManager:scheduleIn(SAVE_DELAY, self.save_later)
end

--- Counts the time since the last turn, up to IDLE.
function Reading:tick()
    local now = os.time()
    self.seconds = self.seconds + math.min(math.max(0, now - self.last), IDLE)
    self.last = now
end

--[[--
Reports the place (if it moved) and the time since the last report: sent
now when send and the network is there, otherwise kept for the next sync.
]]
function Reading:report(send)
    UIManager:unschedule(self.save_later)
    if not require("foliore/settings").signedIn() then return end
    self:tick()
    local now = os.time()
    local body = { id = self.id, at = now * 1000 }
    if self.dirty then
        local ok, locator, fraction = pcall(self.locator.here, self.locator)
        if ok and locator then
            body.locator, body.fraction = locator, fraction
            -- The text it is a place in: one the book no longer has (replaced on the web) is not kept.
            body.contentHash = Store.have(self.id).text
        elseif not ok then
            logger.warn("Foliore: the place read could not be named", locator)
        end
        self.dirty = false
    end
    local seconds = math.min(math.floor(self.seconds), 3600)
    if seconds >= 1 then
        body.seconds = seconds
        self.seconds = self.seconds - seconds
    end
    if not body.locator and not body.seconds then
        return
    end
    self:remember(body, true)
    Store.enqueueReading(body)
    if send then
        Sync.flush()
    end
end

--- What the server will make of the report, on the device's copy at once (the library shows it).
function Reading:remember(body, no_save)
    local book = Store.book(self.id)
    if not book then
        return
    end
    local reading = book.reading or {}
    reading.lastReadAt = body.at
    if body.fraction then
        if body.fraction >= FINISHED then
            if not reading.finishedAt then
                reading.finishedAt = body.at
            elseif (reading.fraction or 0) < FINISHED then
                reading.readOn = body.at
            end
            reading.abandonedAt = nil
        end
        reading.fraction = body.fraction
    end
    if body.locator and reading.abandonedAt and reading.abandonedAt < body.at then
        reading.abandonedAt = nil
    end
    book.reading = reading
    if not no_save then
        Store.save()
    end
end

--- Asks the server for a newer place (the device woke, the Wi-Fi came back).
function Reading:check()
    if not self.ready then
        return
    end
    local started = Sync.check(function()
        if self.ready and not self.dirty then
            self:catchUp(true)
        end
    end)
    -- Without the network: the list the last sync kept (it may have come while the Kindle slept).
    if not started and not Sync.running and not self.dirty then
        self:catchUp(true)
    end
end

function Reading:close()
    if not self.ready then
        return
    end
    self:report(false)
    self.ready = false
    UIManager:unschedule(self.save_later)
    UIManager:unschedule(self.check_later)
    Snackbar.hide()
    Ask.hide()
end

function Reading:suspend()
    if self.ready then
        self:report(false)
        UIManager:unschedule(self.check_later)
    end
end

function Reading:resume()
    if not self.ready then
        return
    end
    -- The time asleep is not read.
    self.last = os.time()
    UIManager:unschedule(self.check_later)
    -- Without Wi-Fi to restore, the network is already there; otherwise it comes with NetworkConnected.
    UIManager:scheduleIn(Device:hasWifiToggle() and 6 or 1, self.check_later)
end

function Reading:online()
    if self.ready then
        UIManager:unschedule(self.check_later)
        UIManager:scheduleIn(1, self.check_later)
    end
end

return Reading
