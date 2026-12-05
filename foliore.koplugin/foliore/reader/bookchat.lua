--[[--
The conversation about the book in the reader (the web's ReaderChat), from the
✦ on the reader's bars or "Ask the AI" on a passage selected. The AI looks in
the book through BookTools, here on the Kindle, only up to where the reader
has read unless they open it to the whole book (the chip "Up to where I am" /
"Whole book"), and answers with the passages it means ("Go to the passage").
The server keeps the conversation (act save), to go on with it next time, here
or on the web. Written only: the Kindle has no voice.

Its state lives while the book is open (the plugin keeps it), so the
conversation goes on when the screen closes to go to a passage, and an answer
still comes when the screen was closed while the AI worked.
]]
local Ai = require("foliore/ai")
local BookTools = require("foliore/reader/booktools")
local Chat = require("foliore/ui/chat")
local Footer = require("foliore/reader/footer")
local I18n = require("foliore/i18n")
local Json = require("foliore/json")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local BookChat = {}

-- Rounds of tools for one message before giving up; the server makes the AI answer after 16 calls.
local MAX_ROUNDS = 12
-- The conversation goes whole with every message (for OpenAI's prompt cache), under the server's limit on a request.
local MAX_SENT = 700000
local MAX_ITEMS = 600
-- What is kept on the server, at most, in bytes (under its limit on a request, both together).
local MAX_KEPT_ENTRIES = 360000
local MAX_KEPT_ITEMS = 560000

local function bytes(value)
    local ok, text = pcall(Json.encode, value)
    return ok and #text or 0
end

--- A list without its oldest exchanges past max bytes or max_count: it then starts where the reader spoke (starts).
local function fitted(list, max, starts, max_count)
    local kept = list
    while #kept > 0 and ((max_count and #kept > max_count) or bytes(kept) > max) do
        local from
        for i = 2, #kept do
            if starts(kept[i]) then
                from = i
                break
            end
        end
        local rest = {}
        for i = from or (#kept + 1), #kept do
            rest[#rest + 1] = kept[i]
        end
        kept = rest
    end
    return kept
end

local function isUser(item)
    return type(item) == "table" and item.role == "user"
end

local function isMine(entry)
    return type(entry) == "table" and entry.who == "me"
end

--- The conversation's oldest exchanges left out, when it grows past what one request takes.
local function trimmed(items)
    return fitted(items, MAX_SENT, isUser, MAX_ITEMS)
end

--- The conversation as the server keeps it.
local function kept(entries, items)
    return {
        entries = Json.array(fitted(entries, MAX_KEPT_ENTRIES, isMine)),
        items = Json.array(fitted(items, MAX_KEPT_ITEMS, isUser, MAX_ITEMS)),
    }
end

local function joined(a, b)
    local list = {}
    for _, item in ipairs(a or {}) do
        list[#list + 1] = item
    end
    for _, item in ipairs(b or {}) do
        list[#list + 1] = item
    end
    return list
end

--- A translated line with one of its values in bold, wherever the language puts it: { { text, bold } }.
local function withBold(key, name, value, extra)
    local vars = { [name] = "\1" }
    for k, v in pairs(extra or {}) do
        vars[k] = v
    end
    local line = I18n.t(key, vars)
    local at = line:find("\1", 1, true)
    if not at then
        return { { text = line } }
    end
    local parts = {}
    if at > 1 then
        parts[#parts + 1] = { text = line:sub(1, at - 1) }
    end
    parts[#parts + 1] = { text = value, bold = true }
    if at < #line then
        parts[#parts + 1] = { text = line:sub(at + 1) }
    end
    return parts
end

--- The grey line of a look in the book: done, or under way.
local function stepPart(step, running)
    local icon = step.kind == "search" and "search" or step.kind == "read" and "read" or "contents"
    local where = step.scope == "read" and "Read" or "All"
    local parts
    if step.kind == "search" then
        parts = withBold((running and "chat.searching" or "chat.searched") .. where, "query", "“" .. tostring(step.query or "") .. "”")
        if not running then
            parts[#parts + 1] = { text = " · " .. I18n.t("chat.matches", { count = tonumber(step.count) or 0 }) }
        end
    elseif step.kind == "read" then
        parts = withBold(running and "chat.reading" or "chat.read", "title", tostring(step.title or ""))
    else
        parts = { { text = I18n.t(running and "chat.contentsRunning" or "chat.contents") } }
    end
    return { kind = "step", icon = icon, parts = parts, running = running }
end

--- The step a call will show while it runs.
local function upcoming(tools, call, limit)
    local scope = limit and "read" or "all"
    local args = type(call.arguments) == "table" and call.arguments or {}
    if call.name == "search_book" then
        return { kind = "search", query = tostring(args.query or ""):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 200), scope = scope }
    elseif call.name == "read_section" then
        local index = math.floor(tonumber(args.section) or 0) - 1
        return { kind = "read", title = (index >= 0 and index < tools:count()) and tools:title(index) or tostring(args.section), scope = scope }
    end
    return { kind = "contents", scope = scope }
end

--[[--
How far the AI may look: in the section being read, up to the end of the page
or of the passage asked about; nil for the whole book.
]]
local function limitFor(here, quote, whole)
    if whole then
        return nil
    end
    local limit = { section = here.limit.section, offset = here.limit.offset, fraction = here.limit.fraction }
    if quote and quote.section >= limit.section then
        if quote.section > limit.section then
            limit.offset, limit.fraction = quote.offset, 0
        end
        limit.section = quote.section
        limit.through = quote.offset + (quote.units or 0)
    end
    return limit
end

--- Where the reader is, as the server takes it (sections from 1).
local function atFor(here, limit)
    return {
        section = here.section + 1, title = here.title, percent = here.percent,
        readTo = math.max(limit and limit.section or here.readTo, here.section) + 1,
    }
end

--[[--
Opens it over the page. opts: ui, locator, book (Store's), state (the
plugin's, kept while the book is open; a passage asked about is state.quote),
onGo(passage), onClose.
]]
function BookChat.open(opts)
    local ui, locator, book = opts.ui, opts.locator, opts.book
    local state = opts.state
    state.entries = state.entries or {}
    state.items = state.items or {}
    state.tools = state.tools or BookTools.new(ui, locator)
    local tools = state.tools
    local screen

    local function show(keep_place)
        local s = state.screen
        if s and not s.closed then
            s:changed(keep_place)
        end
    end

    local function hint()
        return I18n.t(state.quote and "chat.passagePlaceholder" or "chat.bookPlaceholder")
    end

    --- Where the reader is now, and up to where the AI may look: the furthest place reached while the book is open.
    local function where()
        local here, fraction = locator:here()
        local index = here and locator.index[here.href]
        if not index then
            return nil
        end
        index = index - 1
        local shown = Footer.where(ui, locator)
        local reached = {
            section = index, offset = here.textOffset or 0,
            fraction = (shown.chapter_pages or 1) > 1 and shown.chapter_page / shown.chapter_pages or 0,
        }
        local far = state.furthest
        if not far or reached.section > far.section or (reached.section == far.section and reached.offset > far.offset) then
            state.furthest = reached
            far = reached
        end
        return { section = index, title = tools:title(index), percent = math.floor((fraction or 0) * 100), readTo = far.section, limit = far }
    end

    local function save()
        if state.loading or state.busy or #state.entries == 0 then
            return
        end
        local body = kept(state.entries, state.items)
        local text = Json.encode(body)
        if text == state.saved then
            return
        end
        state.saved = text
        body.action = "save"
        if state.conversation then
            body.id = state.conversation
        else
            body.kind, body.bookIds = "reader", { book.id }
        end
        local asked = state.conversation
        Ai.call("ai/conversations/act", body, function(result)
            if result.status == 200 and result.json and type(result.json.conversation) == "table" then
                state.conversation = result.json.conversation.id
            else
                state.saved = nil
                if result.status == 404 and state.conversation == asked then
                    -- Deleted on the web meanwhile: the next answer starts a new one.
                    state.conversation = nil
                end
                logger.warn("Foliore: the conversation about the book was not saved", result.status, result.error)
            end
        end)
    end

    local function message(result)
        if result and result.error == "network" then
            return I18n.t("chat.offline")
        end
        return I18n.t("chat.failed")
    end

    local function send(text)
        if state.busy or state.loading then
            return
        end
        local here = where()
        if not here then
            return
        end
        local quote = state.quote
        local before = trimmed(state.items)
        local mine = { who = "me", text = text }
        if quote then
            mine.quote = { text = quote.text, section = quote.section, offset = quote.offset, title = quote.title }
        end
        local limit = limitFor(here, quote, state.wholeBook)
        state.entries[#state.entries + 1] = mine
        state.quote = nil
        if screen and not screen.closed then
            screen:setHint(hint())
        end
        state.busy, state.running, state.error = true, { steps = {} }, nil
        show()

        local steps, turn, rounds = {}, {}, 0

        local function fail(result)
            -- Nothing of this message stays: it comes back to the box, with its passage.
            for i = #state.entries, 1, -1 do
                if state.entries[i] == mine then
                    table.remove(state.entries, i)
                end
            end
            state.quote = state.quote or quote
            state.busy, state.running, state.cancel = false, nil, nil
            state.error = message(result)
            local s = state.screen
            if s and not s.closed then
                s:setHint(hint())
                s:restore(text)
            else
                state.draft = text
            end
            show()
        end

        local answered

        local function ask(body)
            body.id = book.id
            body.sections = tools:count()
            body.items = Json.array(joined(before, turn))
            state.cancel = Ai.background("ai/book-chat", body, function(result)
                state.cancel = nil
                if result.status == 200 and result.json and type(result.json.answer) == "table" then
                    local ok, err = pcall(answered, result.json.answer)
                    if not ok then
                        logger.warn("Foliore: the AI's answer about the book failed", err)
                        fail()
                    end
                else
                    logger.warn("Foliore: the AI did not answer about the book", result.status, result.error)
                    fail(result)
                end
            end)
        end

        answered = function(answer)
            local calls = type(answer.calls) == "table" and answer.calls or {}
            turn = joined(turn, answer.items)
            if #calls == 0 then
                state.items = joined(before, turn)
                local passages = {}
                for _, passage in ipairs(type(answer.passages) == "table" and answer.passages or {}) do
                    local found = type(passage.section) == "number" and type(passage.quote) == "string"
                        and tools:find(passage.section - 1, passage.quote, limit)
                    if found then
                        local twice = false
                        for _, other in ipairs(passages) do
                            twice = twice or (other.section == found.section and other.offset == found.offset)
                        end
                        if not twice then
                            local label = type(passage.label) == "string" and passage.label or ""
                            found.label = label ~= "" and label or I18n.t("chat.goTo")
                            passages[#passages + 1] = found
                        end
                    end
                end
                state.entries[#state.entries + 1] = {
                    who = "ai", steps = Json.array(steps), reply = type(answer.reply) == "string" and answer.reply or "",
                    passages = Json.array(passages),
                }
                state.busy, state.running = false, nil
                show()
                save()
                return
            end
            rounds = rounds + 1
            if rounds > MAX_ROUNDS then
                fail()
                return
            end
            local outputs = {}
            local i = 0
            local function nextCall()
                i = i + 1
                local call = calls[i]
                if not call then
                    state.running = { steps = joined(steps) }
                    show()
                    ask({ outputs = Json.array(outputs) })
                    return
                end
                state.running = { steps = joined(steps), step = upcoming(tools, call, limit) }
                show()
                -- The step shows before the book is looked at.
                UIManager:forceRePaint()
                local ok, output, step = pcall(tools.run, tools, call.name, call.arguments, limit)
                if not ok then
                    logger.warn("Foliore: looking in the book failed", output)
                    output, step = Json.encode({ error = "The book could not be read there." }), nil
                end
                if step then
                    steps[#steps + 1] = step
                end
                outputs[#outputs + 1] = { callId = call.callId, output = output }
                UIManager:nextTick(nextCall)
            end
            nextCall()
        end

        local body = {
            message = {
                text = text,
                at = atFor(here, limit),
                wholeBook = state.wholeBook == true,
            },
        }
        if quote then
            body.message.quote = quote.text
            body.message.quoteSection = quote.section + 1
        end
        ask(body)
    end

    local function parts()
        local list = {}
        for _, entry in ipairs(state.entries) do
            if entry.who == "me" then
                local quote = type(entry.quote) == "table" and type(entry.quote.text) == "string" and entry.quote or nil
                list[#list + 1] = { kind = "me", text = entry.text or "", quote = quote and { text = quote.text, where = quote.title } }
            elseif entry.who == "ai" then
                for _, step in ipairs(type(entry.steps) == "table" and entry.steps or {}) do
                    list[#list + 1] = stepPart(step)
                end
                if type(entry.reply) == "string" and entry.reply ~= "" then
                    list[#list + 1] = { kind = "reply", text = entry.reply }
                end
                for _, passage in ipairs(type(entry.passages) == "table" and entry.passages or {}) do
                    if type(passage.section) == "number" and type(passage.quote) == "string" then
                        list[#list + 1] = { kind = "link", label = passage.label or I18n.t("chat.goTo"), action = function()
                            opts.onGo(passage)
                        end }
                    end
                end
            end
        end
        if state.running then
            for _, step in ipairs(state.running.steps or {}) do
                list[#list + 1] = stepPart(step)
            end
            if state.running.step then
                list[#list + 1] = stepPart(state.running.step, true)
            else
                list[#list + 1] = { kind = "thinking" }
            end
        end
        if state.error and not state.busy then
            list[#list + 1] = { kind = "error", text = state.error }
        end
        return list
    end

    screen = Chat:new{
        title = I18n.t("chat.bookTitle"),
        placeholder = hint(),
        parts = parts,
        busy = function()
            return state.busy == true
        end,
        hasMessages = function()
            return #state.entries > 0
        end,
        chip = function()
            return {
                icon = state.wholeBook and "read" or "visibility-off",
                label = I18n.t(state.wholeBook and "chat.limitAll" or "chat.limitRead"),
                action = function()
                    state.wholeBook = not state.wholeBook
                    screen:refresh()
                end,
            }
        end,
        attachment = function()
            local quote = state.quote
            return quote and { text = quote.text, where = quote.title } or nil
        end,
        onDetach = function()
            state.quote = nil
            screen:setHint(hint())
        end,
        onSend = send,
        onNew = function()
            -- A new conversation: the one before stays in Conversations.
            state.conversation, state.entries, state.items, state.saved, state.error = nil, {}, {}, nil, nil
            screen:changed()
            screen.input:onShowKeyboard()
        end,
        onClose = function()
            if state.screen == screen then
                state.screen = nil
            end
            if opts.onClose then
                opts.onClose()
            end
        end,
    }
    state.screen = screen
    if state.draft then
        screen:restore(state.draft)
        state.draft = nil
    end
    screen:show()

    if not state.loaded and not state.loading then
        -- The conversation kept on the server, taken up once.
        state.loading = true
        local route = opts.conversation_id and "ai/conversations/get" or "ai/conversations/find"
        local query = opts.conversation_id and { id = opts.conversation_id, seen = true } or { kind = "reader", bookIds = { book.id } }
        Ai.call(route, query, function(result)
            state.loading = false
            local conversation = result.status == 200 and result.json and result.json.conversation
            if type(conversation) == "table" then
                state.loaded = true
                local view = type(conversation.view) == "table" and conversation.view or {}
                local entries = type(view.entries) == "table" and view.entries or {}
                local items = type(view.items) == "table" and view.items or {}
                if not state.conversation and #state.entries == 0 then
                    state.conversation = conversation.id
                    state.entries = joined(entries, state.entries)
                    state.items = joined(items, state.items)
                    state.saved = Json.encode(kept(state.entries, state.items))
                end
            elseif result.status == 200 then
                state.loaded = true
            end
            show()
            local s = state.screen
            if s and not s.closed and (#state.entries == 0 or state.quote) then
                s.input:onShowKeyboard()
            end
        end)
    elseif state.quote or #state.entries == 0 then
        UIManager:nextTick(function()
            if not screen.closed then
                screen.input:onShowKeyboard()
            end
        end)
    end
    return screen
end

--- The passage asked about, from a selection in the book: its text, section and place, as the web keeps them.
function BookChat.quote(state, ui, locator, selected)
    local util = require("util")
    local text = util.cleanupSelectedText(selected.text or ""):gsub("%s+", " ")
    if text == "" then
        return nil
    end
    local start = selected.pos0
    if type(selected.pos1) == "string" and ui.document:compareXPointers(selected.pos0, selected.pos1) == -1 then
        start = selected.pos1
    end
    local point = type(start) == "string" and locator:point(start, text)
    if not point then
        return nil
    end
    local Locator = require("foliore/reader/locator")
    text = Locator.cut(text, 1000)
    state.tools = state.tools or BookTools.new(ui, locator)
    local units = BookTools.units(text)
    -- Named by the chapter the reader sees there, or by its section.
    local title
    pcall(function()
        title = ui.toc:getTocTitleByPage(ui.document:getPageFromXPointer(start))
        title = title and title:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    end)
    if not title or title == "" then
        title = state.tools:title(point.section)
    end
    return { text = text, section = point.section, offset = point.offset, units = units, title = title }
end

return BookChat
