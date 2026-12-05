--[[--
The conversation about the library (the web's LibraryChat, LibraryWork on the
server), from the ✦: questions about the books and the reader's taste. The
AI's work goes on on the server; the screen asks how it goes every few
seconds while it answers. What the AI would change in the books is applied
on the web, not here: the Kindle only talks.
]]
local Ai = require("foliore/ai")
local Chat = require("foliore/ui/chat")
local I18n = require("foliore/i18n")
local Store = require("foliore/store")
local UIManager = require("ui/uimanager")

local LibraryChat = {}

--[[--
Opens it: the conversation named (id), or the newest about the library (a
new one when there is none). opts: id, onOpen(book), onClose.
]]
function LibraryChat.open(opts)
    local state = { conversation = nil, loading = true, error = nil, pending = nil, returned = nil }
    local screen

    local function view()
        return state.conversation and state.conversation.view or {}
    end

    local function working()
        return state.pending ~= nil or (state.conversation ~= nil and state.conversation.status == "working")
    end

    local function message(result)
        if result.error == "network" then
            return I18n.t("chat.offline")
        end
        return I18n.t("chat.failed")
    end

    local follow

    --- What the server answered about the conversation: shown, and followed while the AI works.
    local function take(conversation)
        state.conversation = conversation
        local returned = conversation and conversation.view and conversation.view.returned
        if type(returned) == "table" and returned.key and returned.key ~= state.returned then
            state.returned = returned.key
            screen:restore(returned.text)
        end
        screen:changed()
        if conversation and conversation.status == "working" then
            UIManager:unschedule(follow)
            UIManager:scheduleIn(Ai.FOLLOW, follow)
        end
    end

    follow = function()
        if screen.closed or not state.conversation then
            return
        end
        local id = state.conversation.id
        Ai.call("ai/conversations/get", { id = id, seen = true }, function(result)
            if screen.closed or not state.conversation or state.conversation.id ~= id then
                return
            end
            if result.status == 200 and result.json and result.json.conversation then
                take(result.json.conversation)
            else
                -- No answer this time: asked again a little later.
                UIManager:scheduleIn(Ai.FOLLOW * 2, follow)
            end
        end)
    end

    local function act(action, body, done)
        body = body or {}
        body.action = action
        body.uiLanguage = I18n.language()
        if state.conversation then
            body.id = state.conversation.id
        else
            body.kind, body.bookIds = "library", {}
        end
        Ai.call("ai/conversations/act", body, done)
    end

    local function send(text)
        state.error = nil
        state.pending = text
        screen:changed()
        act("ask", { text = text }, function(result)
            state.pending = nil
            if result.status == 200 and result.json and result.json.conversation then
                take(result.json.conversation)
            else
                state.error = message(result)
                screen:restore(text)
                screen:changed()
            end
        end)
    end

    local function parts()
        local list = {}
        for _, entry in ipairs(view().log or {}) do
            if entry.kind == "user" then
                list[#list + 1] = { kind = "me", text = entry.text }
            elseif entry.kind == "look" then
                list[#list + 1] = { kind = "step", icon = "library",
                    parts = { { text = I18n.t("chat.looked", { count = #(entry.bookIds or {}) }) } } }
            elseif entry.kind == "assistant" then
                list[#list + 1] = { kind = "reply", text = entry.text or "" }
                local books = {}
                for _, id in ipairs(entry.bookIds or {}) do
                    local book = Store.book(id)
                    if book then
                        books[#books + 1] = book
                    end
                end
                if #books > 0 then
                    list[#list + 1] = { kind = "books", books = books }
                end
                local changes = type(entry.changes) == "table" and #entry.changes or 0
                if changes > 0 and not entry.applied then
                    list[#list + 1] = { kind = "note", text = I18n.t("chat.changes", { count = changes }) }
                end
            end
        end
        if state.pending then
            list[#list + 1] = { kind = "me", text = state.pending }
        end
        if working() then
            list[#list + 1] = { kind = "thinking" }
        end
        local failure = state.error or (view().chatError and I18n.t("chat.failed"))
        if failure and not working() then
            list[#list + 1] = { kind = "error", text = failure }
        end
        if #list == 0 and not state.loading then
            list[#list + 1] = { kind = "starters", list = {
                { icon = "star", text = I18n.t("chat.startTaste") },
                { icon = "read", text = I18n.t("chat.startNext") },
            } }
        end
        return list
    end

    screen = Chat:new{
        title = I18n.t("chat.libraryTitle"),
        placeholder = I18n.t("chat.libraryPlaceholder"),
        parts = parts,
        busy = working,
        hasMessages = function()
            return state.conversation ~= nil
        end,
        onSend = send,
        onStop = function()
            if state.conversation and state.conversation.status == "working" then
                act("stop", nil, function(result)
                    if result.status == 200 and result.json and result.json.conversation then
                        take(result.json.conversation)
                    end
                end)
            end
        end,
        onNew = function()
            UIManager:unschedule(follow)
            state.conversation, state.error, state.returned = nil, nil, nil
            screen:changed()
            screen.input:onShowKeyboard()
        end,
        onOpen = opts.onOpen,
        onClose = function()
            UIManager:unschedule(follow)
            if opts.onClose then
                opts.onClose()
            end
        end,
    }
    screen:show()

    local route, body = "ai/conversations/find", { kind = "library", bookIds = {} }
    if opts.id then
        route, body = "ai/conversations/get", { id = opts.id, seen = true }
    end
    Ai.call(route, body, function(result)
        state.loading = false
        if result.status == 200 and result.json then
            take(result.json.conversation)
        else
            state.error = result.error and result.status ~= 404 and message(result) or nil
            screen:changed()
        end
        if not state.conversation then
            screen.input:onShowKeyboard()
        end
    end)
    return screen
end

return LibraryChat
