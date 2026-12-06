--[[--
Requests to the Foliore server (docs/devices.md in foliore-web).

Every request carries X-Foliore-Request; a signed-in one carries the device's
token in the Authorization header, and in X-Foliore-Device too, for hosts that
drop Authorization. Network I/O runs outside the UI process.
]]
local Device = require("device")
local Json = require("foliore/json")
local Settings = require("foliore/settings")
local http = require("socket.http")
local Network = require("foliore/network")
local Paths = require("foliore/paths")
local Tls = require("foliore/tls")
local url = require("socket.url")
local ffiUtil = require("ffi/util")
local util = require("util")
local ltn12 = require("ltn12")
local socketutil = require("socketutil")

local Api = { defer = Network.defer, cancel = Network.cancel }

--- The server's address as typed ("books.example.org/library") as a URL ending in "/".
function Api.normalize(address)
    if type(address) ~= "string" then return nil end
    local text = address:match("^%s*(.-)%s*$")
    if text == "" or text:find("[%s%c\\]") then return nil end
    if not text:find("://", 1, true) then text = "https://" .. text end
    local parsed = url.parse(text)
    if not parsed or not parsed.scheme or parsed.scheme:lower() ~= "https" or not parsed.host
        or parsed.userinfo or parsed.fragment or parsed.host == "" then return nil end
    if parsed.port and (not parsed.port:match("^%d+$") or tonumber(parsed.port) < 1 or tonumber(parsed.port) > 65535) then
        return nil
    end
    if parsed.authority:find("@", 1, true) or not parsed.host:match("^[%w.:%-]+$") then return nil end
    if parsed.query and not (parsed.path or ""):match("/index%.php$") then return nil end
    parsed.scheme, parsed.host, parsed.authority = "https", parsed.host:lower(), nil
    if parsed.port == "443" then parsed.port = nil end
    parsed.path = (parsed.path or ""):gsub("/index%.php$", ""):gsub("/*$", "/")
    parsed.query = nil
    return url.build(parsed)
end

local function encode(value)
    return (tostring(value):gsub("[^%w%-_%.~]", function(c)
        return string.format("%%%02X", string.byte(c))
    end))
end

function Api.url(server, route, query)
    local url = server .. "index.php?api=" .. route
    if query then
        local keys = {}
        for key in pairs(query) do
            table.insert(keys, key)
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            url = url .. "&" .. encode(key) .. "=" .. encode(query[key])
        end
    end
    return url
end

local function deviceName()
    local model = Device.model or "Kindle"
    if Device:isKindle() then
        return model:gsub("^Kindle", "Kindle "):gsub("%s+", " ")
    end
    return "KOReader (" .. model .. ")"
end

Api.deviceName = deviceName

-- Leave room for KOReader settings and the offline queue even with an unknown Content-Length.
local RESERVE = 16 * 1024 * 1024

--[[--
Whether a downloaded file is a whole EPUB: a ZIP that reads to its end, says
it is an EPUB and has its container. Some books end the mimetype with a line
break ("application/epub+zip\r\n"); readers open them, so this does too.
]]
local function validEpub(path)
    local archive = require("ffi/archiver").Reader:new()
    if not archive:open(path) then return false end
    local mime, container
    for entry in archive:iterate() do
        if entry.path == "mimetype" and entry.mode == "file" and entry.size >= 20 and entry.size <= 64 then
            local text = archive:extractToMemory(entry.index)
            mime = text ~= nil and text:match("^%s*(.-)%s*$") == "application/epub+zip"
        elseif entry.path == "META-INF/container.xml" and entry.mode == "file" and entry.size > 0 then
            container = true
        end
    end
    local valid = mime and container and not archive.err
    archive:close()
    return valid
end

Api.validEpub = validEpub

local function sameOrigin(a, b)
    local x, y = url.parse(a), url.parse(b)
    return x and y and y.scheme == "https" and y.host and not y.userinfo
        and not b:find("[%s%c\\]") and y.host:lower() == x.host:lower()
        and tonumber(y.port or 443) == tonumber(x.port or 443)
end

local function transfer(options, address, headers, tmp)
    local handle, bytes, remaining, disk_error
    local chunks = {}
    if tmp then
        remaining = util.diskUsage(tmp:match("^(.*)/")).available
        if not remaining or remaining < RESERVE + (options.size or 0) then return { error = "space" } end
        handle = io.open(tmp, "wb")
        if not handle then return { error = "disk" } end
    end
    bytes = 0
    local function sink(chunk, err)
        if not chunk then return err == nil and 1 or nil, err end
        bytes = bytes + #chunk
        if handle then
            if bytes > remaining - RESERVE then disk_error = "space"
            elseif not handle:write(chunk) then disk_error = "disk" end
            if disk_error then return nil, disk_error end
        else
            chunks[#chunks + 1] = chunk
        end
        return 1
    end
    local method = options.method or "GET"
    local body = method == "POST" and Json.encodeWhole(options.body or Json.object())
    if body then
        headers["Content-Type"], headers["Content-Length"] = "application/json", tostring(#body)
    end
    local ok, _, status, response_headers = pcall(http.request, {
        url = address, method = method, headers = headers, redirect = false, create = Tls.socket,
        source = body and ltn12.source.string(body) or nil, sink = sink,
    })
    if handle then
        local flushed = handle:flush()
        local synced = flushed and (status ~= 200 or ffiUtil.fsyncOpenedFile(handle))
        if not handle:close() or not synced then disk_error = disk_error or "disk" end
    end
    if disk_error then return { error = disk_error } end
    if not ok or type(status) ~= "number" or type(response_headers) ~= "table" then return { error = "network" } end
    local result = { status = status, headers = response_headers }
    if tmp and status == 200 then
        local length = tonumber(Api.header(result, "Content-Length"))
        if bytes == 0 and options.size ~= 0 or length and length ~= bytes or options.size and options.size ~= bytes
            or options.route == "device/file" and not validEpub(tmp) then
            result.error = "invalid_file"
        end
    elseif not tmp or status >= 400 then
        local content
        if tmp then
            local error_file = io.open(tmp, "rb")
            if error_file then content = error_file:read(65536); error_file:close() end
        else
            content = table.concat(chunks)
        end
        local manifest = options.route == "device/library" or options.route == "device/dictionaries"
        local receipt_map
        if options.route == "books/rating" then receipt_map = "ratings"
        elseif options.route == "reading/status" or options.route == "reading/finished" then receipt_map = "reading" end
        result.json = content and Json.decode(content, manifest, receipt_map ~= nil)
        if receipt_map and status == 200 then
            -- A null value confirms clearing a rating or status. A missing key does not.
            local values = type(result.json) == "table" and result.json[receipt_map]
            for _, id in ipairs(options.body.ids) do
                if type(values) ~= "table" or values[id] == nil then result.error = "invalid_receipt"; break end
            end
        end
        if manifest and status == 200 and not result.json then result.error = "invalid_manifest" end
        if status >= 400 then
            result.details = type(result.json) == "table" and type(result.json.error) == "table" and result.json.error or nil
            result.error = result.details and result.details.code or ("http_" .. status)
        end
    end
    return result
end

local writing = {}

function Api.request(options)
    if http.PROXY then return { error = "proxy" } end
    local server = Api.normalize(options.server or Settings.get("server"))
    if not server then return { error = "invalid_address" } end
    local token = options.token
    if token == nil then token = Settings.get("token") end
    if options.token ~= false and not token then return { error = "cancelled" } end
    local headers = { ["X-Foliore-Request"] = "1", Accept = "application/json" }
    if token then headers.Authorization, headers["X-Foliore-Device"] = "Bearer " .. token, token end
    if options.etag then headers["If-None-Match"] = options.etag end
    for name, value in pairs(options.headers or {}) do headers[name] = value end
    local tmp = options.file and options.file .. ".part"
    local directory = options.directory or (tmp and Paths.root())
    if tmp and (not Paths.confined(directory, tmp) or not Paths.confined(directory, options.file)) then
        return { error = "disk" }
    end
    if tmp and writing[tmp] then return { error = "busy" } end
    if tmp then writing[tmp] = true end
    local timeout = options.timeout or (tmp and { 20, 600 } or { 15, 60 })
    local result = Network.run(function()
        socketutil:set_timeout(timeout[1], timeout[2])
        local address = Api.url(server, options.route, options.query)
        for _ = 1, 4 do
            local response = transfer(options, address, headers, tmp)
            local status = response.status or 0
            if status < 300 or status >= 400 or status == 304 then return response end
            local location = Api.header(response, "Location")
            local next_url = location and url.absolute(address, location)
            if not next_url or options.method == "POST" or not sameOrigin(server, next_url) then break end
            address = next_url
        end
        return { error = "redirect" }
    end, timeout[2], options.cancelled)
    if token and (Settings.get("token") ~= token or Api.normalize(Settings.get("server")) ~= server) then
        result = { error = "cancelled" }
    end
    if tmp then
        writing[tmp] = nil
        if result.status == 200 and not result.error then
            if Paths.confined(directory, tmp) and Paths.confined(directory, options.file)
                and os.rename(tmp, options.file) and ffiUtil.fsyncDirectory(options.file) then return result end
            result.error = "disk"
        end
        os.remove(tmp)
    end
    if result.status == 401 and token and Api.onUnauthorized then Api.onUnauthorized(result) end
    return result
end

--- A header of an answer, whatever its case.
function Api.header(result, name)
    if not result or not result.headers then
        return nil
    end
    local wanted = name:lower()
    for key, value in pairs(result.headers) do
        if key:lower() == wanted then
            return value
        end
    end
    return nil
end

return Api
