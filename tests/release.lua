-- Which GitHub release a Kindle takes, and which of its files.
package.path = "foliore.koplugin/?.lua;" .. package.path
local Release = require("foliore/release")

assert(Release.newer("0.2.0", "0.1.0"))
assert(Release.newer("0.1.0", "0.1.0-dev"))
assert(Release.newer("1.0.0", "0.10.9"))
assert(Release.newer("0.10.0", "0.9.0"))
assert(not Release.newer("0.1.0", "0.1.0"))
assert(not Release.newer("0.1.0-dev", "0.1.0"))
assert(not Release.newer("0.1.0", "0.2.0-dev"))
assert(not Release.newer("0.2.0", "nonsense"))
assert(not Release.parse("0.2") and not Release.parse("0.2.0-") and not Release.parse("0.2.0 dev"))
assert(Release.parse("v0.2.0-dev").pre == "dev")

local sha = string.rep("ab", 32)
local function asset(name, extra)
    local entry = {
        name = name, size = 2048, digest = "sha256:" .. sha,
        browser_download_url = "https://github.com/JohanKRS/foliore-kindle/releases/download/v0.2.0/" .. name,
    }
    for key, value in pairs(extra or {}) do entry[key] = value end
    return entry
end
local answer = {
    tag_name = "v0.2.0", draft = false, prerelease = false,
    assets = {
        asset("foliore-kindle-0.2.0.zip"),
        asset("foliore-kindle-0.2.0.zip.sha256"),
        asset("foliore-kindle-0.2.0-app.tar.gz"),
        asset("foliore-kindle-0.2.0-app.tar.gz.sha256"),
    },
}
local release = Release.read(answer)
assert(release and release.version == "0.2.0")
assert(release.app.name == "foliore-kindle-0.2.0-app.tar.gz" and release.app.sha256 == sha and release.app.size == 2048)
assert(release.package.name == "foliore-kindle-0.2.0.zip")
assert(release.app.url:match("^https://github%.com/"))

-- Not to take: a pre-release, a draft, a test version, a release without the app's file or its SHA-256.
answer.prerelease = true
assert(not Release.read(answer))
answer.prerelease, answer.draft = false, true
assert(not Release.read(answer))
answer.draft, answer.tag_name = false, "v0.2.0-dev"
assert(not Release.read(answer))
answer.tag_name = "v0.2.0"
answer.assets[3] = asset("foliore-kindle-0.2.0-app.tar.gz", { digest = "md5:00" })
assert(not Release.read(answer))
answer.assets[3] = asset("foliore-kindle-0.2.0-app.tar.gz", { browser_download_url = "http://github.com/x" })
assert(not Release.read(answer))
answer.assets[3] = asset("foliore-kindle-0.1.9-app.tar.gz")
assert(not Release.read(answer))
assert(not Release.read(nil) and not Release.read({ tag_name = "v0.2.0" }))
print("Releases: versions, files and checksums passed.")
