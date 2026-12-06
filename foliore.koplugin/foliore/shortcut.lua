--[[--
The shortcut that shows Foliore in the Kindle's library (documents/Foliore.sh,
its cover inside it) comes with the app too, as shortcut.sh in the plugin's
folder (tools/build.sh), so an update can bring a new one: when Foliore starts,
a shortcut of Foliore's that differs from it takes its place. The Kindle lists
it again, with its new cover, once Foliore has left.

Only Foliore's own shortcut is replaced, and only when it differs: writing the
same one again made the Kindle list it again for nothing. None is made where
there is none (a person who took it away). Plain Lua, for the tests.
]]
local Shortcut = {
    PATH = "/mnt/us/documents/Foliore.sh",
    -- Next to it, hidden, so the new one takes its place in one step (the Kindle's scanner is stopped meanwhile).
    TEMP = "/mnt/us/documents/.Foliore.sh.part",
}

local function read(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    return text
end

-- Returns true, or nil and why not.
local function write(path, text)
    local file, err = io.open(path, "wb")
    if not file then return nil, err end
    local ok, why = file:write(text)
    if ok then ok, why = file:flush() end
    local closed, close_err = file:close()
    if not ok then return nil, why end
    if not closed then return nil, close_err end
    return true
end

--- Whether a scriptlet is Foliore's: its name in the header, and it starts Foliore's KOReader.
function Shortcut.ours(text)
    return type(text) == "string" and text:sub(1, 26) == "#!/bin/sh\n# Name: Foliore\n"
        and text:find("\nexec /mnt/us/foliore/koreader/koreader.sh", 1, true) ~= nil
end

--[[--
Puts the shortcut that came with the app (bundled) in place of the one at path:
written to temp and renamed over it, or, where the Kindle's storage refuses
that, written over it. sync, if given, runs after each write. Returns "updated"
(renamed), "written" (written over), "same", "absent" (none at path), "other"
(not Foliore's), "missing" (none with the app) or "disk", and why the rename
or the writing failed, when one did.
]]
function Shortcut.update(bundled, path, temp, sync)
    local new = read(bundled)
    if not Shortcut.ours(new) then return "missing" end
    local old = read(path)
    if old == nil then return "absent" end
    if old == new then return "same" end
    if not Shortcut.ours(old) then return "other" end
    local renamed, why = write(temp, new)
    if renamed then
        if sync then sync() end
        renamed, why = os.rename(temp, path)
    end
    if renamed and read(path) == new then
        if sync then sync() end
        return "updated"
    end
    os.remove(temp)
    local written, err = write(path, new)
    if sync then sync() end
    if written and read(path) == new then return "written", why end
    -- A shortcut written halfway would no longer open Foliore: the old one goes back.
    if not Shortcut.ours(read(path)) then write(path, old) end
    return "disk", tostring(why) .. "; " .. tostring(err)
end

return Shortcut
