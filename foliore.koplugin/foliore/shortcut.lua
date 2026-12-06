--[[--
The shortcut that shows Foliore in the Kindle's library (documents/Foliore.sh,
its cover inside it) comes with the app too, as shortcut.sh in the plugin's
folder (tools/build.sh), so an update can bring a new one: when Foliore starts,
a shortcut of Foliore's that differs from it takes its place. The Kindle lists
it again, with its new cover, once its library comes back.

Only Foliore's own shortcut is replaced, and only when it differs: writing the
same one again made the Kindle list it again for nothing. None is made where
there is none (a person who took it away). Plain Lua, for the tests.
]]
local Shortcut = {
    PATH = "/mnt/us/documents/Foliore.sh",
    -- Next to the books, on the same storage as documents/, so the new one takes its place in one step.
    TEMP = "/mnt/us/foliore/Foliore.sh.part",
}

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    return text
end

--- Whether a scriptlet is Foliore's: its name in the header, and it starts Foliore's KOReader.
function Shortcut.ours(text)
    return type(text) == "string" and text:sub(1, 26) == "#!/bin/sh\n# Name: Foliore\n"
        and text:find("\nexec /mnt/us/foliore/koreader/koreader.sh", 1, true) ~= nil
end

--[[--
Puts the shortcut that came with the app (bundled) in place of the one at path,
through temp. sync, if given, runs before and after the swap. Returns
"updated", "same", "absent" (none at path), "other" (not Foliore's), "missing"
(none with the app) or "disk".
]]
function Shortcut.update(bundled, path, temp, sync)
    local new = read(bundled)
    if not Shortcut.ours(new) then return "missing" end
    local old = read(path)
    if old == nil then return "absent" end
    if old == new then return "same" end
    if not Shortcut.ours(old) then return "other" end
    local file = io.open(temp, "wb")
    if not file then return "disk" end
    local ok = file:write(new) and file:flush()
    if not file:close() or not ok then
        os.remove(temp)
        return "disk"
    end
    if sync then sync() end
    if not os.rename(temp, path) then
        os.remove(temp)
        return "disk"
    end
    if sync then sync() end
    return "updated"
end

return Shortcut
