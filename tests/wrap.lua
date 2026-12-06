-- luajit tests/wrap.lua: lines broken at spaces, and between the characters of Chinese and Japanese
-- (Theme.wrap), with every character as wide as the next.
package.path = "foliore.koplugin/?.lua;" .. package.path
local screen = { getWidth = function() return 1264 end, getHeight = function() return 1680 end, isColorEnabled = function() return false end, scaleBySize = function(_, x) return x end }
package.loaded["device"] = { screen = screen, isTouchDevice = function() return true end }
package.loaded["ffi/blitbuffer"] = { colorFromString = function() return 0 end, Color8 = function() return 0 end, ColorRGB32 = function() return 0 end, COLOR_BLACK = 0, COLOR_WHITE = 0 }
package.loaded["ui/font"] = { getFace = function() return { size = 10 } end, fontmap = {} }
package.loaded["ui/renderimage"] = {}
package.loaded["ui/rendertext"] = {}
package.loaded["foliore/paths"] = { plugin = function() return "" end }
package.loaded["foliore/settings"] = { get = function() return nil end }
package.loaded["libs/libkoreader-lfs"] = { attributes = function() return nil end, currentdir = function() return "." end }
package.loaded["util"] = {}
local Theme = require("foliore/theme")

-- Every character (and the space) is 10 wide; "…" too.
local function chars(text)
    local n = 0
    for _ in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
    end
    return n
end
Theme.textWidth = function(text) return chars(text or "") * 10 end
Theme.fit = function(text, _, width)
    local out, w = {}, 0
    for c in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if w + 20 > width then
            return table.concat(out) .. "…"
        end
        out[#out + 1] = c
        w = w + 10
    end
    return text
end

local failed = 0
local function check(name, got, want)
    local a, b = table.concat(got, " | "), table.concat(want, " | ")
    if a ~= b then
        failed = failed + 1
        print("FAIL " .. name .. "\n  got:  " .. a .. "\n  want: " .. b)
    end
end

check("words at spaces", Theme.wrap("a good story deserves a place", {}, 120),
    { "a good story", "deserves a", "place" })
check("no word alone on the last line", Theme.wrap("one two three four five six", {}, 140),
    { "one two three", "four five six" })
check("the last word goes down with the one before", Theme.wrap("aaa bbb ccc ddd", {}, 110),
    { "aaa bbb", "ccc ddd" })
check("a line above of two keeps them", Theme.wrap("aaaa bbbb cccc", {}, 90),
    { "aaaa bbbb", "cccc" })
check("one word", Theme.wrap("Foliore", {}, 20), { "Foliore" })
check("Japanese between characters", Theme.wrap("私はその人を常に先生と呼んでいた", {}, 60),
    { "私はその人を", "常に先生と呼", "んでいた" })
check("no closing mark at a line's start, nor a mark alone at the end", Theme.wrap("下人が雨やみを待っていた。", {}, 60),
    { "下人が雨やみ", "を待って", "いた。" })
check("no small kana at a line's start", Theme.wrap("ありがとうございまっす", {}, 80),
    { "ありがとうござい", "まっす" })
check("no opening mark at a line's end", Theme.wrap("彼はこう言った「先生」と", {}, 70),
    { "彼はこう言った", "「先生」と" })
check("Chinese", Theme.wrap("混沌未分天地乱，茫茫渺渺无人见。", {}, 80),
    { "混沌未分天地乱，", "茫茫渺渺无人见。" })
check("Latin inside Japanese", Theme.wrap("EPUBの本を読む", {}, 60), { "EPUBの本", "を読む" })
check("spaces kept between Latin words in a mixed text", Theme.wrap("Kindle で 読む", {}, 200), { "Kindle で 読む" })
check("max lines", Theme.wrap("aaa bbb ccc ddd eee fff", {}, 70, 2), { "aaa bbb", "ccc dd…" })
check("max lines in Japanese", Theme.wrap("私はその人を常に先生と呼んでいた", {}, 60, 2), { "私はその人を", "常に先生と…" })

if failed > 0 then
    print(failed .. " wrap check(s) failed")
    os.exit(1)
end
print("wrap: ok")
