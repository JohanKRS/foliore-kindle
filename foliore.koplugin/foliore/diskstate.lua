-- The old index used KOReader's dump format. Accept only the literals emitted
-- by dump, so migration never runs Lua from a writable data file.
local Disk = {}

function Disk.legacy(source)
    local pos = 1
    local function space()
        pos = source:match("^%s*()", pos)
    end
    local function take(s)
        space()
        assert(source:sub(pos, pos + #s - 1) == s)
        pos = pos + #s
    end
    local escapes = { a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", v = "\v",
        ['"'] = '"', ["\\"] = "\\", ["\n"] = "\n" }
    local function str()
        local out = {}
        pos = pos + 1
        while true do
            local next_char = assert(source:find('[\\"]', pos))
            out[#out + 1] = source:sub(pos, next_char - 1)
            pos = next_char + 1
            if source:sub(next_char, next_char) == '"' then return table.concat(out) end
            local digits = source:match("^%d%d?%d?", pos)
            if digits then
                out[#out + 1] = string.char(tonumber(digits))
                pos = pos + #digits
            else
                out[#out + 1] = assert(escapes[source:sub(pos, pos)])
                pos = pos + 1
            end
        end
    end
    local function value(depth)
        assert(depth <= 64)
        space()
        local c = source:sub(pos, pos)
        if c == '"' then return str() end
        if c == "{" then
            local result = {}
            take("{")
            space()
            while source:sub(pos, pos) ~= "}" do
                take("[")
                local key = value(depth + 1)
                assert(type(key) == "string" or type(key) == "number")
                take("]")
                take("=")
                result[key] = value(depth + 1)
                take(",")
                space()
            end
            take("}")
            return result
        end
        if c == "t" then take("true"); return true end
        if c == "f" then take("false"); return false end
        local number, stop = source:match("^([%d.eE+%-]+)()", pos)
        assert(number and tonumber(number))
        pos = stop
        return tonumber(number)
    end
    local ok, data = pcall(function()
        take("return")
        local result = value(0)
        space()
        assert(pos > #source and type(result) == "table")
        return result
    end)
    return ok and data or nil
end

function Disk.read(path, decode)
    local file = io.open(path, "rb")
    if not file then return nil end
    local bytes = file:read("*a")
    file:close()
    return bytes and decode(bytes)
end

-- Rename on the same filesystem. A crash between the two renames leaves a
-- complete backup. A known-bad primary must never replace a good backup.
function Disk.write(path, data, backup_primary)
    local ok, encoded = pcall(require("foliore/json").encode, data)
    if not ok then return false end
    return Disk.writeBytes(path, encoded, backup_primary)
end

function Disk.writeBytes(path, encoded, backup_primary)
    local tmp = path .. ".tmp"
    local file = io.open(tmp, "wb")
    if not file then return false end
    local ffiUtil = require("ffi/util")
    local written = file:write(encoded) and file:flush() and ffiUtil.fsyncOpenedFile(file)
    if not file:close() or not written then
        os.remove(tmp)
        return false
    end
    if backup_primary and not os.rename(path, path .. ".bak") then
        os.remove(tmp)
        return false
    end
    if not os.rename(tmp, path) then
        os.remove(tmp)
        return false
    end
    return ffiUtil.fsyncDirectory(path)
end

return Disk
