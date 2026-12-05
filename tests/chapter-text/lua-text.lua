-- luajit lua-text.lua <plugin dir> <in file> <out file>: the chapter's text as foliore/reader/locator.lua counts it.
package.path = arg[1] .. "/?.lua;" .. package.path
package.loaded["logger"] = { warn = print, info = print }
local Locator = require("foliore/reader/locator")
local f = assert(io.open(arg[2], "rb"))
local source = f:read("*a")
f:close()
local out = assert(io.open(arg[3], "wb"))
out:write(Locator.chapterText(source))
out:close()
