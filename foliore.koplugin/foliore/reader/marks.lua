--[[--
The book's bookmarks, the same as the web's (kept by the server, under the
book): the list, "Bookmark this point", and a tap to go to one or to take it
away. Made without a network, a bookmark waits to be sent with the next sync
and shows in the list meanwhile.
]]
local Api = require("foliore/api")
local Event = require("ui/event")
local Footer = require("foliore/reader/footer")
local I18n = require("foliore/i18n")
local Panel = require("foliore/reader/panel")
local Store = require("foliore/store")
local Sync = require("foliore/sync")
local Theme = require("foliore/theme")
local logger = require("logger")

local S = Theme.S

local ADD = "reading/bookmark"
local DELETE = "reading/bookmark-delete"

local function online()
    local ok, NetworkMgr = pcall(require, "ui/network/manager")
    return not ok or NetworkMgr:isConnected() ~= false
end

--- The bookmarks this device knows of a book, and those made here waiting to be sent (pending).
local function list(id)
    local have = Store.have(id)
    local deleted = {}
    local out = {}
    for _, entry in ipairs(Store.queue()) do
        if entry.route == DELETE and entry.body.id == id then
            deleted[entry.body.bookmark] = true
        end
    end
    for _, bookmark in ipairs(have.bookmarks or {}) do
        if not deleted[bookmark.id] then
            out[#out + 1] = bookmark
        end
    end
    for _, entry in ipairs(Store.queue()) do
        if entry.route == ADD and not entry.undo and entry.body.id == id then
            out[#out + 1] = { title = entry.body.title, locator = entry.body.locator, pending = entry }
        end
    end
    return out
end

--- A bookmark's quote is the first 100 letters from its place: cut inside a word, it ends at the last whole one.
local function clip(quote)
    local _, letters = quote:gsub("[^\128-\191]", "")
    if letters >= 95 and not quote:match("[%.!?;:]$") then
        local cut = quote:match("^(.*%S)%s+%S+$")
        if cut then
            return cut .. "…"
        end
    end
    return quote
end

local Marks = Panel:extend{
    name = "foliore_bookmarks",
    anchor = "bottom-right",
    max_h = 560,
    fit = true,
}

--- Marks:new{ ui (the ReaderUI), id (the book's), locator (reader/locator.lua), onClose }.
function Marks:prepare()
    self:build()
    self:fetch()
end

--- Asks the server for the list (sending first what waits), when the network is there.
function Marks:fetch(after)
    if not online() then
        return
    end
    Api.defer(function()
        if self.closed then
            return
        end
        if not Sync.sendQueued() and #Store.queue() > 0 then return end
        local result = Api.request({ route = "reading", query = { id = self.id }, timeout = { 8, 15 } })
        if result.status == 200 and result.json and type(result.json.bookmarks) == "table" then
            Store.have(self.id).bookmarks = result.json.bookmarks
            Store.save()
            if not self.closed then
                self:build()
                self:refresh()
            end
        end
        if after then
            after()
        end
    end)
end

function Marks:build()
    local title_face = Theme.face(Theme.SANS_BOLD, 15)
    local face = Theme.face(Theme.SANS, 14)
    local width = self.box.w - S(40) - S(44)
    self.list = {}
    local bookmarks = list(self.id)
    for _, bookmark in ipairs(bookmarks) do
        local quote = (bookmark.locator and bookmark.locator.quote or ""):gsub("%s+", " "):gsub("^ ", "")
        local lines
        if quote ~= "" then
            lines = Theme.wrap(clip(quote), face, width, 2)
        else
            local fraction = bookmark.locator and bookmark.locator.progression or 0
            lines = { I18n.t("reader.percent", { percent = math.floor(fraction * 100) }) }
        end
        local title = bookmark.title ~= "" and bookmark.title or "—"
        self.list[#self.list + 1] = {
            height = S(20) + S(22) + #lines * S(20) + S(6),
            paint = function(bb, p, x, y, w)
                Theme.text(bb, x + S(20), y + S(16) + S(14), title, title_face, p.ink, width)
                local ty = y + S(16) + S(14) + S(22)
                for _, text in ipairs(lines) do
                    Theme.text(bb, x + S(20), ty, text, face, p.muted)
                    ty = ty + S(20)
                end
                Theme.paintIcon(bb, "close", x + w - S(42), y + S(16), S(22), p.hex.muted)
            end,
            action = function()
                self:go(bookmark)
            end,
            side = function()
                self:remove(bookmark)
            end,
        }
    end
    self.empty = #self.list == 0 and I18n.t("reader.noBookmarks") or nil
end

function Marks:header(bb, p, box)
    local height = self:title(bb, p, box, I18n.t("reader.bookmarks"))
    local face = Theme.face(Theme.SANS_BOLD, 14.5)
    local label = I18n.t("reader.addBookmark")
    local lw = Theme.textWidth(label, face)
    local icon = S(22)
    local x = box.x + box.w - S(20) - lw
    Theme.text(bb, x, box.y + S(33), label, face, p.brass_ink)
    Theme.paintIcon(bb, "bookmark", x - S(6) - icon, box.y + S(15), icon, p.hex.brass_ink)
    self:tap(x - S(16) - icon, box.y, box.x + box.w - (x - S(16) - icon), height, function()
        self:add()
    end)
    return height
end

function Marks:rows()
    return self.list
end

--- Bookmarks the page shown: sent now when it can be, otherwise with the next sync.
function Marks:add()
    local ok, locator = pcall(self.locator.here, self.locator)
    if not ok or not locator then
        logger.warn("Foliore: the place to bookmark could not be named", locator)
        return
    end
    local title = Footer.where(self.ui, self.locator).title
    Store.enqueue({ route = ADD, body = { id = self.id, locator = locator, title = title } })
    self:build()
    self.offset = math.huge
    self:refresh()
    self:fetch()
end

function Marks:remove(bookmark)
    if bookmark.pending then
        local queue = Store.queue()
        for i = #queue, 1, -1 do
            if queue[i] == bookmark.pending then
                if queue[i].sealed then queue[i].undo = true else table.remove(queue, i) end
            end
        end
        Store.save()
    elseif bookmark.id then
        Store.enqueue({ route = DELETE, body = { id = self.id, bookmark = bookmark.id } })
    end
    self:build()
    self:refresh()
    self:fetch()
end

function Marks:go(bookmark)
    local ok, page = pcall(self.locator.page, self.locator, bookmark.locator)
    self:close()
    if not ok then
        logger.warn("Foliore: the bookmark's place could not be found", page)
        return
    end
    if page and page ~= self.ui.document:getCurrentPage() then
        self.ui.link:addCurrentLocationToStack()
        self.ui:handleEvent(Event:new("GotoPage", page))
    end
    if self.onGo then
        self.onGo()
    end
end

return Marks
