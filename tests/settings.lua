-- Pairing and revocation must survive a restart, including profiles from older versions.
package.path = "foliore.koplugin/?.lua;" .. package.path
local files = {
    ["settings/foliore.lua.old"] = '-- settings/foliore.lua\nreturn { ["server"] = "https://old.test/", ["token"] = "old", ["dark_ui"] = false, }',
}
local writable = true
local Disk = require("foliore/diskstate")
package.loaded.datastorage = { getSettingsDir = function() return "settings" end }
package.loaded["libs/libkoreader-lfs"] = { symlinkattributes = function(file) return files[file] and "file" end }
package.loaded["foliore/paths"] = { confined = function() return true end }
package.loaded["foliore/json"] = { decode = function(value) return value end }
Disk.read = function(file, decode) return files[file] and decode(files[file]) end
Disk.write = function(file, data)
    if writable then files[file] = data end
    return writable
end
os.remove = function(file) files[file] = nil; return true end
local function restart()
    package.loaded["foliore/settings"] = nil
    return require("foliore/settings")
end
local settings = restart()
assert(settings.signedIn() and settings.get("token") == "old" and settings.get("dark_ui", true) == false)
settings.lock()
assert(not settings.signedIn() and settings.get("token") == nil)
writable = false
assert(not settings.signOut(true) and files["settings/foliore.lua.old"])
local answer = {token="new",device={id="reader"}}
assert(not settings.signIn(answer, "https://new.test/", "new.test") and not settings.signedIn())
writable = true
assert(settings.signOut(true) and not files["settings/foliore.lua.old"])
settings = restart()
assert(not settings.signedIn() and settings.get("server") == "https://old.test/")
assert(settings.signIn(answer, "https://new.test/", "new.test"))
settings = restart()
assert(settings.signedIn() and settings.get("token") == "new" and settings.get("address") == "new.test")
writable = false
assert(not settings.signIn({token="other"}, "https://other.test/", "other.test"))
assert(settings.get("token") == "new" and settings.get("server") == "https://new.test/")
print("Settings migration, interrupted pairing and durable sign-out passed.")
