-- luajit tests/shortcut.lua: an update puts the shortcut it came with in the Kindle's library.
package.path = "foliore.koplugin/?.lua;" .. package.path
local Shortcut = require("foliore/shortcut")

local dir = os.tmpname()
os.remove(dir)
os.execute("mkdir -p " .. dir)
local bundled, path, temp = dir .. "/shortcut.sh", dir .. "/Foliore.sh", dir .. "/Foliore.sh.part"
local function write(file, text)
    local handle = assert(io.open(file, "wb"))
    handle:write(text)
    handle:close()
end
local function read(file)
    local handle = io.open(file, "rb")
    if not handle then return nil end
    local text = handle:read("*a")
    handle:close()
    return text
end
local function scriptlet(icon)
    return "#!/bin/sh\n# Name: Foliore\n# Author: Foliore\n# Icon: data:image/png;base64," .. icon
        .. "\n# DontUseFBInk\nexec /mnt/us/foliore/koreader/koreader.sh >/dev/null 2>&1\n"
end
-- The shortcut the build makes is one Foliore recognizes.
local template = assert(read("launcher/Foliore.sh"))
assert(Shortcut.ours((template:gsub("@ICON@", "data:image/png;base64,AAAA"))))
local syncs = 0
local function sync() syncs = syncs + 1 end

assert(Shortcut.update(bundled, path, temp, sync) == "missing")
write(bundled, scriptlet("NEW"))
assert(Shortcut.update(bundled, path, temp, sync) == "absent" and read(path) == nil)
write(path, "#!/bin/sh\n# Name: Something else\nexec /mnt/us/other.sh\n")
assert(Shortcut.update(bundled, path, temp, sync) == "other" and read(path):find("Something else"))
write(path, scriptlet("OLD"))
assert(Shortcut.update(bundled, path, temp, sync) == "updated" and read(path) == scriptlet("NEW"))
assert(read(temp) == nil and syncs == 2)
-- The same one is never written again.
assert(Shortcut.update(bundled, path, temp, sync) == "same" and syncs == 2)
-- A file that is not a scriptlet of Foliore's is never put in place.
write(bundled, "#!/bin/sh\necho\n")
write(path, scriptlet("OLD"))
assert(Shortcut.update(bundled, path, temp, sync) == "missing" and read(path) == scriptlet("OLD"))
-- Where the new one cannot be written, the old one stays.
write(bundled, scriptlet("NEW"))
assert(Shortcut.update(bundled, path, dir .. "/missing/Foliore.sh.part", sync) == "disk" and read(path) == scriptlet("OLD"))

os.execute("rm -rf " .. dir)
print("Shortcut updates passed.")
