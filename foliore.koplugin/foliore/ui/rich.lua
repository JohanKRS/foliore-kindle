--[[--
The AI's words as the web shows them (library-chat.js, Reply): paragraphs,
lists where its lines start with "-" or a number, and **bold**; broken into
lines at spaces, with no hyphenation and no word alone on a paragraph's last
line.
]]
local Theme = require("foliore/theme")

local S = Theme.S

local Rich = {}

--- A line's words and their bold, from **bold** marks.
local function runs(line)
    local list = {}
    local rest = line
    while rest ~= "" do
        local a, b, inner = rest:find("%*%*([^*]+)%*%*")
        if not a then
            list[#list + 1] = { text = rest }
            break
        end
        if a > 1 then
            list[#list + 1] = { text = rest:sub(1, a - 1) }
        end
        list[#list + 1] = { text = inner, bold = true }
        rest = rest:sub(b + 1)
    end
    return list
end

--[[--
The blocks of a text: { kind = "p" | "ul" | "ol", lines = { runs } }, a
paragraph's lines kept as the AI broke them.
]]
function Rich.blocks(text)
    local parts = {}
    text = tostring(text or ""):gsub("\r", "")
    for block in (text .. "\n\n"):gmatch("(.-)\n%s*\n") do
        local run
        for raw in (block .. "\n"):gmatch("(.-)\n") do
            local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
            if line ~= "" then
                local kind, words = "p", line
                local bullet = line:match("^[-*]%s+(.*)$") or line:match("^\226\128\162%s+(.*)$")
                local number, after = line:match("^(%d+)[.)]%s+(.*)$")
                if bullet then
                    kind, words = "ul", bullet
                elseif number then
                    kind, words = "ol", after
                end
                if not run or run.kind ~= kind then
                    run = { kind = kind, lines = {} }
                    parts[#parts + 1] = run
                end
                run.lines[#run.lines + 1] = { runs = runs(words), number = number }
            end
        end
    end
    return parts
end

--[[--
Words with their bold broken into lines no wider than width: each line a list
of { text, bold, x }. A last line of one word takes the word before it.
]]
function Rich.wrap(list, face, bold_face, width)
    local words = {}
    for _, run in ipairs(list) do
        local text = run.text
        local lead = text:match("^%s") ~= nil
        local first = true
        for word in text:gmatch("%S+") do
            words[#words + 1] = { text = word, bold = run.bold, space = (not first) or lead }
            first = false
        end
        if text:match("%s$") and #words > 0 then
            words[#words].trail = true
        end
    end
    -- A word touching the one before (no space between runs) stays with it.
    for i = 2, #words do
        if not words[i].space and not words[i - 1].trail then
            words[i].glued = true
        end
    end
    local space = Theme.textWidth(" ", face)
    local lines, line, x = {}, nil, 0
    for _, word in ipairs(words) do
        local f = word.bold and bold_face or face
        word.w = Theme.textWidth(word.text, f)
        local gap = (line and not word.glued) and space or 0
        if line and not word.glued and x + gap + word.w > width then
            lines[#lines + 1] = line
            line, x, gap = nil, 0, 0
        end
        line = line or {}
        line[#line + 1] = { text = word.text, bold = word.bold, x = x + gap }
        x = x + gap + word.w
    end
    if line then
        lines[#lines + 1] = line
    end
    local n = #lines
    if n >= 2 and #lines[n] == 1 and #lines[n - 1] > 1 then
        local moved = table.remove(lines[n - 1])
        local last = lines[n][1]
        local f = moved.bold and bold_face or face
        local w = Theme.textWidth(moved.text, f) + space + Theme.textWidth(last.text, last.bold and bold_face or face)
        if w <= width then
            moved.x = 0
            last.x = Theme.textWidth(moved.text, f) + space
            table.insert(lines[n], 1, moved)
        else
            table.insert(lines[n - 1], moved)
        end
    end
    return lines
end

--[[--
The text laid out at width: { height, paint(bb, x, y, color) }. opts: face,
bold (its bold face), line (the line's height), gap (between paragraphs).
]]
function Rich.layout(text, width, opts)
    local face, bold = opts.face, opts.bold
    local line_h = opts.line or Theme.lineHeight(face, 1.45)
    local gap = opts.gap or S(10)
    local indent = S(22)
    local placed = {}
    local y = 0
    for b, block in ipairs(Rich.blocks(text)) do
        if b > 1 then
            y = y + gap
        end
        for i, line in ipairs(block.lines) do
            local left = block.kind == "p" and 0 or indent
            local mark = block.kind == "ul" and "•" or block.kind == "ol" and ((line.number or tostring(i)) .. ".") or nil
            for j, words in ipairs(Rich.wrap(line.runs, face, bold, width - left)) do
                placed[#placed + 1] = { y = y, left = left, words = words, mark = j == 1 and mark or nil }
                y = y + line_h
            end
            if block.kind ~= "p" and i < #block.lines then
                y = y + math.floor(gap / 3)
            end
        end
    end
    local ascent = Theme.ascent(face)
    local lead = math.floor((line_h - face.size * 1.3) / 2)
    return {
        height = y,
        paint = function(bb, x, top, color)
            for _, line in ipairs(placed) do
                local base = top + line.y + lead + ascent
                if line.mark then
                    Theme.text(bb, x + S(4), base, line.mark, face, color)
                end
                for _, word in ipairs(line.words) do
                    Theme.text(bb, x + line.left + word.x, base, word.text, word.bold and bold or face, color)
                end
            end
        end,
    }
end

return Rich
