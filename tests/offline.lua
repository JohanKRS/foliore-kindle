-- Regression tests using only in-memory application data and a fake transport.
package.path = "foliore.koplugin/?.lua;" .. package.path
local function noop() end
package.loaded.datastorage = {}
package.loaded.device = {}
package.loaded["libs/libkoreader-lfs"] = {}
package.loaded.util = {}
package.loaded.logger = { warn = noop }
local Paths = require("foliore/paths")
local Disk = require("foliore/diskstate")
local original = 'A "quote", a newline\n and an accent á'
assert(Disk.legacy('return { ["title"] = ' .. string.format("%q", original) .. ', [1] = false, }').title == original)
assert(not Disk.legacy('return {') and not Disk.legacy('return true'))
assert(Paths.validId("isbn-1.2_3") and not Paths.validId("folder/book"))
Paths.root = function() return "memory" end
Paths.state = function() return "memory/library.json" end
Paths.confined = function() return true end
Paths.exists = function() return true end
local marker, writable = false, true
Paths.removalPending = function() return marker end
Paths.beginRemoval = function() if writable then marker = true end; return writable end
Paths.finishRemoval = function() marker = false; return true end
local deleted = false
Paths.removeBook = function() deleted = true end
Paths.clearDownloads = function() deleted = true; return true end
local history = {hist={{file="memory/books/book.epub",time=2},{file="other/book.epub",time=1}}}
history.removeItem = function(self, item, index) assert(item == self.hist[index]); table.remove(self.hist, index) end
local lastfile = "memory/books/book.epub"
history.ensureLastFile = function(self) lastfile = self.hist[1].file end
package.loaded.readhistory = history
package.loaded["ffi/util"] = { realpath = function(path) return path end }
package.loaded.datastorage.getDataDir = function() return "memory" end
G_reader_settings = {readSetting=function() return lastfile end, flush=noop}
package.loaded.dump = function(keep)
    assert(#keep == 1 and keep[1].file == "other/book.epub")
    return "{}"
end
Disk.writeBytes = function() return false end
assert(not Paths.clearHistory() and #history.hist == 2 and lastfile == "memory/books/book.epub")
Disk.writeBytes = function() return true end
assert(Paths.clearHistory() and #history.hist == 1 and lastfile == "other/book.epub")
local saved, writes
Disk.read = function(path) if path == Paths.state() then return saved end end
Disk.write = function(_, state) writes = writes + 1; return true end
local function reset()
    package.loaded["foliore/store"] = nil
    writes = 0
    saved = { books = { { id="book", file="v2" } }, have = { book = {file="v1"} }, queue = {}, account = {id="user"} }
    return require("foliore/store")
end
package.loaded["foliore/json"] = { array = function(t) return t end }
local Store = reset()
assert(Store.healthy())
assert(not Store.setBooks({{id="safe"}, {id="bad/id"}}, "bad"))
assert(Store.book("book") and not Store.validBooks({[2]={id="bad"}}))
assert(not Store.validBooks({{id="one"},{id="ONE"}}))
local Api = { defer = function(fn) fn() end, cancel = noop, header = function() end }
package.loaded["foliore/api"] = Api
package.loaded["ui/uimanager"] = {}
package.loaded["foliore/ai"] = { refresh = noop }
local signed, token = true, true
package.loaded["foliore/settings"] = { signedIn = function() return signed end,
    lock = function() signed = false end,
    signOut = function() signed, token = false, false; return true end, get = noop, set = noop }
local dictionaries = require("foliore/dictionaries")
local dict = {id="pt-en", version="v1", files={{name="pt-en.ifo",size=123},{name="pt-en.idx",size=15},{name="pt-en.dict.dz",size=99}}}
assert(#dictionaries.parse({ dictionaries = {dict} }) == 1)
assert(not dictionaries.parse({dictionaries={{id="pt-en",version="v2",files={{name="pt-en.ifo",size=123}}}}}))
assert(not dictionaries.parse({}) and not dictionaries.parse({ dictionaries={dict, {}} }))
assert(#dictionaries.parse({ dictionaries={} }) == 0)
package.loaded["foliore/dictionaries"] = { check = noop, download = function() return false end,
    cancel = noop, forget = function() return true end }
package.loaded["foliore/ui/covers"] = { forget = noop }
package.loaded["foliore/ui/chrome"] = { forgetAvatar = noop }
local Sync = require("foliore/sync")
local list = { status=304 }
local file = { status=200, error="disk" }
local post = { error="network" }
local attempts = {}
Api.request = function(opts)
    if opts.method == "POST" then
        attempts[#attempts + 1] = opts.body.reportId or opts.route
        return post
    end
    if opts.route == "device/library" then return list end
    if opts.route == "device/file" then return file end
    return {}
end
assert(Sync.start() and Sync.progress.failures == 1 and Store.have("book").file == "v1")
file = {status=200}
assert(Sync.start() and Sync.progress.failures == 0 and Store.have("book").file == "v2")
-- The book's EPUB replaced on the web: another text. KOReader's notes of the old one and the clock go;
-- only the cover changed: the notes stay. A file already current takes the list's text.
local notes = {}
Paths.removeNotes = function(id) notes[#notes + 1] = id; return true end
list = {status=200,json={account={id="user"},books={{id="book",file="v2",contentHash="t1"}}}}
assert(Sync.start() and Store.have("book").text == "t1" and #notes == 0)
Store.have("book").clock = 50
list = {status=200,json={account={id="user"},books={{id="book",file="v3",contentHash="t2"}}}}
assert(Sync.start() and Store.have("book").file == "v3" and Store.have("book").text == "t2")
assert(#notes == 1 and notes[1] == "book" and Store.have("book").clock == nil)
Store.have("book").clock = 60
list = {status=200,json={account={id="user"},books={{id="book",file="v4",contentHash="t2"}}}}
assert(Sync.start() and Store.have("book").file == "v4" and #notes == 1 and Store.have("book").clock == 60)
-- A place of the old text waiting to be sent goes; its time stays.
Store.enqueueReading({id="book", at=9000500, locator={href="c"}, fraction=0.5, seconds=2, contentHash="t1"})
Store.dropPlace("book")
assert(#Store.queue() == 1 and Store.queue()[1].body.locator == nil and Store.queue()[1].body.seconds == 2)
table.remove(Store.queue(), 1)
list = {status=304}
list = {status=200,json={account={id="user"},books={{id="bad/id"}}}}
assert(Sync.start() and Sync.progress.phase == "error" and not deleted and Store.book("book"))
Store.enqueueReading({id="book", at=9000000, seconds=37})
assert(not Sync.sendQueued() and #Store.queue() == 1 and #attempts[1] == 32)
local report_id = attempts[1]
-- What waits and cannot go (the Wi-Fi just off after an update) is out of reach, not "something went wrong".
assert(Sync.start({ quiet = true }) and Sync.progress.phase == "offline" and Sync.progress.quiet and not Sync.running)
assert(Sync.check() and Sync.progress.phase == "offline" and not Sync.running and #Store.queue() == 1)
post = {status=500,error="http_500"}
assert(Sync.start() and Sync.progress.phase == "error" and Sync.progress.error == "http_500" and not Sync.running)
post = {error="network"}
for _, ambiguous in ipairs({ {status=200}, {status=200,json={}}, {status=200,json={saved=true,clock="yesterday"}},
    {status=502,error="book_not_found"} }) do
    post = ambiguous
    assert(not Sync.sendQueued() and #Store.queue() == 1 and attempts[#attempts] == report_id)
end
Store.enqueueReading({id="book", at=9010000, seconds=5})
assert(#Store.queue() == 2)
post = {status=200,json={saved=false}}
assert(Sync.sendQueued() and #Store.queue() == 0 and attempts[#attempts-1] == report_id and attempts[#attempts] ~= report_id)
-- A proxy's 400 keeps the change; Foliore's own refusal of a field lets it go, so it holds nothing back.
Store.enqueueReading({id="book", at=9015000, seconds=4})
post = {status=400,error="http_400"}
assert(not Sync.sendQueued() and #Store.queue() == 1)
post = {status=400,error="invalid_field",details={code="invalid_field",field="locator"}}
assert(Sync.sendQueued() and #Store.queue() == 0)
for _, change in ipairs({
    {route="books/rating", body={ids={"book"},rating=4}, ack={ratings={book=4}}},
    {route="reading/status", body={ids={"book"},status="abandoned"}, ack={reading={book={status="abandoned"}}}},
    {route="reading/finished", body={ids={"book"},finished=true}, ack={reading={book={status="read"}}}},
}) do
    Store.enqueue({route=change.route, body=change.body})
    post = {status=200,json={}}
    assert(not Sync.sendQueued() and #Store.queue()==1)
    post = {status=200,json=change.ack}
    assert(Sync.sendQueued() and #Store.queue()==0)
end
Store.enqueue({route="reading/bookmark",body={id="book",locator={href="c",textOffset=1}}})
post = {status=200,json={bookmarks={{}}}}
assert(not Sync.sendQueued() and #Store.queue()==1)
post = {status=200,json={bookmarks={{id="mark",locator={href="c",textOffset=1}}}}}
assert(Sync.sendQueued() and Store.have("book").bookmarks[1].id == "mark")
Store.enqueue({route="reading/bookmark-delete",body={id="book",bookmark="mark"}})
post = {status=200,json={bookmarks={}}}
assert(Sync.sendQueued() and #Store.have("book").bookmarks == 0)
Store.enqueueReading({id="book",at=9020000,seconds=3})
post = {status=401,error="http_401"}
assert(not Sync.sendQueued() and not signed and not deleted and #Store.queue()==1 and not Sync.needsRemoval())
signed, token = true, true
post = {status=401,error="device_revoked",details={code="device_revoked"}}
Paths.exists = function() return false end
writable = false
assert(not Sync.sendQueued() and not signed and token and not deleted and not marker and Sync.needsRemoval())
assert(not Sync.start() and not Sync.clearAccount() and #Store.queue()==1)
writable = true
local clear = Paths.clearDownloads
Paths.clearDownloads = function() return false end
assert(not Sync.clearAccount() and marker and token and not deleted)
-- A fresh process finds the marker even with the old token still on disk.
package.loaded["foliore/sync"] = nil
Sync = require("foliore/sync")
signed = true
assert(Sync.needsRemoval() and not Sync.start())
Paths.clearDownloads = clear
local dicts = package.loaded["foliore/dictionaries"]
dicts.forget = function() return false end
assert(not Sync.clearAccount() and marker and not signed and token and deleted and #Store.books()==0)
dicts.forget = function() return true end
assert(Sync.clearAccount() and not Sync.needsRemoval() and not token and #Store.queue()==0)
print("Offline storage, dictionary manifest, retry, authentication and bookmark regressions passed.")
