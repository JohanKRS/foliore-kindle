--[[--
What a GitHub release of Foliore for the Kindle offers a Kindle: its version,
and the two files an update can take, each with the SHA-256 GitHub gives for it.

  app       foliore-kindle-<version>-app.tar.gz: the plugin and the patches, and
            the KOReader version they were built with (koreader.version)
  package   foliore-kindle-<version>.zip: everything, KOReader too, for a
            release built on another KOReader

and its notes: the CHANGELOG.md section of that version and of the ones
before it, for the window that asks before updating (ui/changes.lua).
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

-- The most versions of notes kept, and the longest notes of one version.
local MAX_NOTES, MAX_TEXT = 30, 64 * 1024

--- Notes as release.json lists them: { { version, text } }, newest first. Anything else is left out.
local function notes(list)
    local out = {}
    if type(list) ~= "table" then return out end
    for _, entry in ipairs(list) do
        if #out >= MAX_NOTES then break end
        if type(entry) == "table" and type(entry.text) == "string" and #entry.text <= MAX_TEXT
            and type(entry.version) == "string" and entry.version:sub(1, 1) ~= "v" then
            local parsed = Release.parse(entry.version)
            if parsed and not parsed.pre then
                out[#out + 1] = { version = entry.version, text = entry.text }
            end
        end
    end
    return out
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
Its notes are the release's (the CHANGELOG.md section of that version). Nil
for a draft, a pre-release, a version with a suffix, or a release without the
app's file.
]]
function Release.read(answer)
    if type(answer) ~= "table" or answer.draft or answer.prerelease or type(answer.tag_name) ~= "string" then
        return nil
    end
    local version = answer.tag_name:gsub("^v", "")
    local parsed = Release.parse(version)
    if not parsed or parsed.pre then return nil end
    local release = { version = version, notes = notes({ { version = version, text = answer.body } }) }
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
the same as Release.read, the files' addresses made from the version, and the
notes of that version and the ones before it. Nil for anything else.
]]
function Release.manifest(answer)
    if type(answer) ~= "table" or type(answer.version) ~= "string" then
        return nil
    end
    local version = answer.version
    local parsed = Release.parse(version)
    if not parsed or parsed.pre or version:sub(1, 1) == "v" then return nil end
    local release = { version = version, notes = notes(answer.notes) }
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

--[[--
The notes a Kindle on version `from` has not seen, up to version `to`: those
of the versions after `from`, `to` included, newest first.
]]
function Release.since(list, from, to)
    local out = {}
    for _, entry in ipairs(notes(list)) do
        if Release.newer(entry.version, from) and not Release.newer(entry.version, to) then
            out[#out + 1] = entry
        end
    end
    table.sort(out, function(a, b) return Release.newer(a.version, b.version) end)
    return out
end

-- Markdown's links and code as their text, and its spaces as one.
local function plain(text)
    text = text:gsub("%[([^%]]+)%]%b()", "%1"):gsub("`([^`]+)`", "%1")
    return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

--[[--
A version's notes (its CHANGELOG.md section) in parts: { intro = { paragraph },
sections = { { heading, items = { { lead, rest } } } } }. An item is a line of
the list: lead is its bold beginning ("Links as plain text, in Tт."), rest
what follows; a line of the list without one has only rest. A paragraph
inside a section is an item with paragraph = true.
]]
function Release.changes(text)
    local intro, sections = {}, {}
    local section, item
    for raw in (tostring(text or ""):gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
        local line = raw:gsub("%s+$", "")
        local heading = line:match("^###%s+(.+)$")
        local bullet = line:match("^%s*[-*]%s+(.+)$")
        if heading then
            section = { heading = plain(heading), items = {} }
            sections[#sections + 1] = section
            item = nil
        elseif line:match("^%s*$") or line:match("^#") or line:match("^%s*<!%-%-") then
            item = nil
        elseif bullet then
            if not section then
                section = { heading = "", items = {} }
                sections[#sections + 1] = section
            end
            local lead, rest = bullet:match("^%*%*(.-)%*%*(.*)$")
            item = { lead = lead and plain(lead) or "", rest = plain(rest or bullet) }
            section.items[#section.items + 1] = item
        elseif item and raw:match("^%s") then
            -- A list line that goes on, indented, on the next.
            item.rest = plain(item.rest .. " " .. line)
        elseif section then
            item = { lead = "", rest = plain(line), paragraph = true }
            section.items[#section.items + 1] = item
        else
            intro[#intro + 1] = plain(line)
        end
    end
    -- Bold further on in a line reads as the words around it.
    for _, s in ipairs(sections) do
        for _, it in ipairs(s.items) do
            it.rest = it.rest:gsub("%*%*", "")
        end
    end
    return { intro = intro, sections = sections }
end

--- An item's title, for a list of what changed: its bold beginning without the full stop, or its text.
function Release.title(item)
    local text = item.lead ~= "" and item.lead or item.rest
    return (text:gsub("%.$", ""))
end

return Release
