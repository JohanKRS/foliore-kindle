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
local deleted = false
Paths.removeBook = function() deleted = true end
Paths.clearDownloads = function() deleted = true; return true end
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
local signed = true
package.loaded["foliore/settings"] = { signedIn = function() return signed end,
    signOut = function() signed = false end, get = noop, set = noop }
local dictionaries = require("foliore/dictionaries")
local dict = {id="pt-en", version="v1", files={{name="pt-en.ifo",size=123}}}
assert(#dictionaries.parse({ dictionaries = {dict} }) == 1)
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
list = {status=200,json={account={id="user"},books={{id="bad/id"}}}}
assert(Sync.start() and Sync.progress.phase == "error" and not deleted and Store.book("book"))
Store.enqueueReading({id="book", at=9000000, seconds=37})
assert(not Sync.sendQueued() and #Store.queue() == 1 and #attempts[1] == 32)
Store.enqueueReading({id="book", at=9010000, seconds=5})
assert(#Store.queue() == 2)
post = {status=200,json={saved=false}}
assert(Sync.sendQueued() and #Store.queue() == 0 and attempts[1] == attempts[2] and attempts[2] ~= attempts[3])
Store.enqueue({route="reading/bookmark",body={id="book",locator={href="c",textOffset=1}}})
post = {status=200,json={bookmarks={{id="mark",locator={href="c",textOffset=1}}}}}
assert(Sync.sendQueued() and Store.have("book").bookmarks[1].id == "mark")
Store.enqueue({route="reading/bookmark-delete",body={id="book",bookmark="mark"}})
post = {status=200,json={bookmarks={}}}
assert(Sync.sendQueued() and #Store.have("book").bookmarks == 0)
Store.enqueueReading({id="book",at=9020000,seconds=3})
post = {status=401,error="http_401"}
assert(not Sync.sendQueued() and not signed and not deleted and #Store.queue()==1)
signed = true
post = {status=401,error="device_revoked",details={code="device_revoked"}}
Paths.exists = function() return false end
assert(not Sync.sendQueued() and not signed and deleted and #Store.queue()==0 and #Store.books()==0)
print("Offline storage, dictionary manifest, retry, authentication and bookmark regressions passed.")
