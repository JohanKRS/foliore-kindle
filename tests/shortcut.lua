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
-- Where the swap is refused, the new one is written over the old.
write(bundled, scriptlet("NEW"))
local result, why = Shortcut.update(bundled, path, dir .. "/missing/Foliore.sh.part", sync)
assert(result == "written" and why and read(path) == scriptlet("NEW"))
-- Where it cannot be written at all, the old one stays and why is told.
write(path, scriptlet("OLD"))
local open, failing = io.open, true
io.open = function(file, mode)
    if mode == "wb" and file ~= path then return nil, file .. ": Permission denied" end
    if mode == "wb" and failing then
        failing = false
        local handle = open(file, mode)
        return { write = function() handle:write("#!/bin/sh\n# Name: Fol"); return nil, "No space left on device" end,
            flush = function() return true end, close = function() return handle:close() end }
    end
    return open(file, mode)
end
result, why = Shortcut.update(bundled, path, temp, sync)
io.open = open
assert(result == "disk" and why:find("Permission denied", 1, true) and why:find("No space", 1, true))
assert(read(path) == scriptlet("OLD") and read(temp) == nil)

os.execute("rm -rf " .. dir)
print("Shortcut updates passed.")
