--[[--
What a GitHub release of Foliore for the Kindle offers a Kindle: its version,
and the two files an update can take, each with the SHA-256 GitHub gives for it.

  app       foliore-kindle-<version>-app.tar.gz: the plugin and the patches, and
            the KOReader version they were built with (koreader.version)
  package   foliore-kindle-<version>.zip: everything, KOReader too, for a
            release built on another KOReader
]]
local Release = {
    -- Where the releases are; releases/latest/download/<file> is the latest one's file.
    REPO = "https://github.com/JohanKRS/foliore-kindle",
}

--- "0.2.0", "v0.2.0" or "0.2.0-dev" as { 0, 2, 0, pre = "dev" }; nil when it is none of those.
function Release.parse(text)
    if type(text) ~= "string" then return nil end
    local major, minor, patch, rest = text:match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
    if not major or #major > 6 or #minor > 6 or #patch > 6 then return nil end
    local pre
    if rest ~= "" then
        pre = rest:match("^%-([%w%.]+)$")
        if not pre then return nil end
    end
    return { tonumber(major), tonumber(minor), tonumber(patch), pre = pre }
end

--- Whether version a comes after version b. A test build comes before its release (0.2.0-dev, 0.2.0).
function Release.newer(a, b)
    local x, y = Release.parse(a), Release.parse(b)
    if not x or not y then return false end
    for i = 1, 3 do
        if x[i] ~= y[i] then return x[i] > y[i] end
    end
    if x.pre == y.pre then return false end
    if not x.pre then return true end
    if not y.pre then return false end
    return x.pre > y.pre
end

local function asset(entry)
    local sha = type(entry.digest) == "string" and entry.digest:match("^sha256:(%x+)$")
    local address = entry.browser_download_url
    if not sha or #sha ~= 64 or type(entry.size) ~= "number" or entry.size <= 0
        or type(address) ~= "string" or not address:match("^https://[^/]+/") then
        return nil
    end
    return { name = entry.name, url = address, size = entry.size, sha256 = sha:lower() }
end

--[[--
GitHub's answer for the latest release (releases/latest) as an update:
{ version, app = file, package = file }, a file being { name, url, size, sha256 }.
Nil for a draft, a pre-release, a version with a suffix, or a release without
the app's file.
]]
function Release.read(answer)
    if type(answer) ~= "table" or answer.draft or answer.prerelease or type(answer.tag_name) ~= "string" then
        return nil
    end
    local version = answer.tag_name:gsub("^v", "")
    local parsed = Release.parse(version)
    if not parsed or parsed.pre then return nil end
    local release = { version = version }
    local names = {
        ["foliore-kindle-" .. version .. "-app.tar.gz"] = "app",
        ["foliore-kindle-" .. version .. ".zip"] = "package",
    }
    for _, entry in ipairs(type(answer.assets) == "table" and answer.assets or {}) do
        local kind = type(entry) == "table" and names[entry.name]
        if kind then release[kind] = asset(entry) end
    end
    return release.app and release or nil
end

--[[--
The latest release's release.json (tools/build.sh writes it), as an update:
the same as Release.read, the files' addresses made from the version. Nil
for anything else.
]]
function Release.manifest(answer)
    if type(answer) ~= "table" or type(answer.version) ~= "string" then
        return nil
    end
    local version = answer.version
    local parsed = Release.parse(version)
    if not parsed or parsed.pre or version:sub(1, 1) == "v" then return nil end
    local release = { version = version }
    local names = {
        app = "foliore-kindle-" .. version .. "-app.tar.gz",
        package = "foliore-kindle-" .. version .. ".zip",
    }
    for kind, name in pairs(names) do
        local entry = answer[kind]
        if type(entry) == "table" and entry.name == name then
            release[kind] = asset({
                name = name, size = entry.size,
                digest = type(entry.sha256) == "string" and "sha256:" .. entry.sha256 or nil,
                browser_download_url = Release.REPO .. "/releases/download/v" .. version .. "/" .. name,
            })
        end
    end
    return release.app and release or nil
end

return Release
