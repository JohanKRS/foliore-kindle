-- luajit tests/reading.lua: where a book opens in the reader (reader/reading.lua): Read again at its first
-- page, a place read elsewhere where it was left there.
package.path = "foliore.koplugin/?.lua;" .. package.path
package.loaded["foliore/paths"] = {
    root = function() return "memory" end, state = function() return "memory/library.json" end,
    validId = function(id) return type(id) == "string" and id:match("^[%w-]+$") ~= nil end,
    confined = function() return true end, exists = function() return false end,
}
package.loaded["foliore/diskstate"] = { read = function() end, write = function() return true end }
package.loaded["foliore/json"] = { array = function(list) return list end }
package.loaded["logger"] = { warn = print }
package.loaded["device"] = { hasWifiToggle = function() return false end }
package.loaded["ui/event"] = { new = function(_, name, arg) return { name = name, arg = arg } end }
package.loaded["ui/uimanager"] = { scheduleIn = function() end, unschedule = function() end }
package.loaded["foliore/i18n"] = { t = function(key) return key end }
package.loaded["foliore/reader/ask"] = { show = function() end, hide = function() end }
package.loaded["foliore/reader/snackbar"] = { show = function() end, hide = function() end }
package.loaded["foliore/sync"] = { flush = function() end, check = function() return false end }
local signedIn = false
package.loaded["foliore/settings"] = { signedIn = function() return signedIn end }
-- A locator's page is its href, as a number: { href = "40" } is page 40.
package.loaded["foliore/reader/locator"] = {
    new = function() return {
        page = function(_, locator) return tonumber(locator.href) end,
        at = function() return nil end,
        here = function() return { href = "41" }, 0.41 end,
    } end,
}
local Reading = require("foliore/reader/reading")
local Store = require("foliore/store")
local failed = 0

local function check(label, got, want)
    if got ~= want then
        failed = failed + 1
        print("FAIL " .. label .. "\n  got:  " .. tostring(got) .. "\n  want: " .. tostring(want))
    else
        print("ok   " .. label)
    end
end

--- Opens the book in a reader that KOReader left at page (its own last page).
local function open(id, page)
    local ui = {
        rolling = true,
        link = { addCurrentLocationToStack = function() end },
        document = {
            file = "memory/books/" .. id .. ".epub",
            page = page,
            getCurrentPage = function(self) return self.page end,
            getPageCount = function() return 100 end,
        },
    }
    ui.handleEvent = function(_, event)
        if event.name == "GotoPage" then ui.document.page = event.arg end
    end
    local reading = Reading.open(ui)
    return ui.document.page, reading
end

local H = 3600000
Store.setBooks({
    { id = "read", title = "Read", reading = { fraction = 1, finishedAt = 2 * H, lastReadAt = 2 * H },
      position = { locator = { href = "100" }, clock = 7 } },
    { id = "elsewhere", title = "Elsewhere", reading = { fraction = 0.4, lastReadAt = 2 * H },
      position = { locator = { href = "40" }, clock = 9 } },
}, "etag")
Store.have("read").clock = 5
Store.have("elsewhere").clock = 5

-- Without Read again, a book read to its end opens at the place read last (here, elsewhere).
check("read, opened as before: the place read last", (open("read", 100)), 100)
Store.have("read").clock = 5

Store.have("read").start = true
local page = open("read", 100)
check("Read again: the first page", page, 1)
check("Read again: asked once", Store.have("read").start, nil)
check("Read again: the place at its end counts as known", Store.have("read").clock, 7)
local _, reading = open("read", 1)
check("opened again: no place to go to", reading.ui.document.page, 1)
reading:catchUp(true)
check("waking: the place at its end is not gone to", reading.ui.document.page, 1)

check("a place read elsewhere, newer: gone to", (open("elsewhere", 10)), 40)

-- Its EPUB replaced on the web: the sync took KOReader's notes of the old text (it opens at the first
-- page) and the clock away, so the place the server found in the new text is gone to.
Store.have("elsewhere").clock = nil
local _, replaced = open("elsewhere", 1)
check("a new text of the book: the place found in it", replaced.ui.document.page, 40)
-- A place read here names its text, so that the server keeps none of a text it no longer has.
Store.have("elsewhere").text = "t2"
signedIn = true
replaced.dirty = true
replaced:report(false)
local sent = Store.queue()[#Store.queue()]
check("a place sent with its text", sent and sent.body.contentHash, "t2")
check("a place sent with its locator", sent and sent.body.locator.href, "41")
signedIn = false

if failed > 0 then
    print(failed .. " failed")
    os.exit(1)
end
print("all passed")
