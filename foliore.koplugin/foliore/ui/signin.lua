--[[--
The first screen: the server's address and the 6-digit code the web shows in
Settings › Devices (or the user name and password instead). The password is
sent once and never kept; the device keeps only its own token.
]]
local Api = require("foliore/api")
local Base = require("foliore/ui/base")
local I18n = require("foliore/i18n")
local InputDialog = require("ui/widget/inputdialog")
local Settings = require("foliore/settings")
local Store = require("foliore/store")
local Sync = require("foliore/sync")
local Theme = require("foliore/theme")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local S = Theme.S

local SignIn = Base:extend{
    name = "foliore_signin",
}

function SignIn:setup()
    self.address = self.address or Settings.get("address") or ""
    self.code = ""
    self.username = ""
    self.password = ""
    self.mode = "code"
end

function SignIn:onCloseWidget()
    self.closed = true
end

--- A field: its label above, its box, and what was typed (or the hint, quieter).
function SignIn:field(bb, y, label, value, hint, onTap)
    local p = Theme.palette()
    local x, w, h = S(76), S(480), S(52)
    Theme.text(bb, x, y, label, Theme.face(Theme.SANS, 13.5), p.muted)
    local by = y + S(10)
    Theme.border(bb, x, by, w, h, math.max(1, S(1)), p.field, S(8))
    local face = Theme.face(Theme.SANS, 17)
    if value ~= "" then
        Theme.text(bb, x + S(16), by + S(33), value, face, p.ink, w - S(32))
    else
        Theme.text(bb, x + S(16), by + S(33), hint, face, p.muted, w - S(32))
    end
    self:tap(x, y - S(18), w, h + S(30), onTap)
    return by + h
end

--- The code: six boxes, a digit in each.
function SignIn:codeBoxes(bb, y)
    local p = Theme.palette()
    local x0, size, gap = S(76), S(64), S(19.2)
    Theme.text(bb, x0, y, I18n.t("signin.code"), Theme.face(Theme.SANS, 13.5), p.muted)
    local by = y + S(10)
    local face = Theme.face(Theme.SANS, 30)
    local line = math.max(1, S(1))
    for i = 1, 6 do
        local x = x0 + math.floor((i - 1) * (size + gap))
        local digit = self.code:sub(i, i)
        local next_one = i == #self.code + 1
        Theme.border(bb, x, by, size, S(72), next_one and math.max(1, S(1.5)) or line, next_one and p.ink or p.field, S(8))
        if digit ~= "" then
            local dw = Theme.textWidth(digit, face)
            Theme.text(bb, x + math.floor((size - dw) / 2), by + S(47), digit, face, p.ink)
        end
    end
    self:tap(x0, y - S(18), S(480), S(100), function() self:ask("code") end)
    return by + S(72)
end

function SignIn:paint(bb)
    local p = Theme.palette()
    local w, h = bb:getWidth(), bb:getHeight()
    Theme.rect(bb, 0, 0, w, h, p.bg)

    local leave = I18n.t("settings.leave")
    local back_face = Theme.face(Theme.SANS, 15)
    local left = S(24)
    Theme.text(bb, left, S(36), leave, back_face, p.ink)
    self:tap(0, 0, left * 2 + Theme.textWidth(leave, back_face), S(60), function()
        require("foliore/app").leave()
    end)
    local name = Theme.face(Theme.SERIF, 64)
    local nw = Theme.textWidth("Foliore", name)
    Theme.text(bb, math.floor((w - nw) / 2), S(196), "Foliore", name, p.ink)
    Theme.ornament(bb, math.floor(w / 2), S(236), S(70))

    local y = S(318)
    y = self:field(bb, y, I18n.t("signin.address"), self.address, I18n.t("signin.addressHint"), function() self:ask("address") end)
    y = y + S(40)
    if self.mode == "code" then
        y = self:codeBoxes(bb, y)
        local face = Theme.face(Theme.SANS, 13.5)
        Theme.text(bb, S(76), y + S(26), I18n.t("signin.codeWhere"), face, p.muted, S(480))
        y = y + S(26)
    else
        y = self:field(bb, y, I18n.t("signin.username"), self.username, "", function() self:ask("username") end)
        y = y + S(40)
        y = self:field(bb, y, I18n.t("signin.password"), self.password:gsub(".", "•"), "", function() self:ask("password") end)
    end

    if self.error then
        local face = Theme.face(Theme.SANS, 15)
        local lines = Theme.wrap(self.error, face, S(480))
        local ey = y + S(36)
        for _, text in ipairs(lines) do
            Theme.text(bb, S(76), ey, text, face, p.abandoned)
            ey = ey + S(21)
        end
    end

    -- Connect
    local bx, bw, bh = S(76), S(480), S(56)
    local by = h - S(196)
    local ready = self:ready()
    Theme.roundRect(bb, bx, by, bw, bh, ready and p.brass or p.soft, S(8))
    local face = Theme.face(Theme.SANS_BOLD, 18)
    local label = I18n.t(self.busy and "signin.connecting" or "signin.connect")
    local lw = Theme.textWidth(label, face)
    Theme.text(bb, bx + math.floor((bw - lw) / 2), by + S(36), label, face, ready and p.bg or p.muted)
    self:tap(bx, by, bw, bh, function() self:connect() end)

    -- The other way in
    local other = I18n.t(self.mode == "code" and "signin.withPassword" or "signin.withCode")
    local of = Theme.face(Theme.SANS, 15)
    local ow = Theme.textWidth(other, of)
    local ox, oy = math.floor((w - ow) / 2), h - S(64)
    Theme.text(bb, ox, oy, other, of, p.ink)
    Theme.rect(bb, ox, oy + S(5), ow, math.max(1, S(1)), p.field)
    self:tap(ox - S(20), oy - S(30), ow + S(40), S(50), function()
        self.mode = self.mode == "code" and "password" or "code"
        self.error = nil
        self:refresh("ui")
    end)
end

function SignIn:ready()
    if self.busy or Api.normalize(self.address) == nil then
        return false
    end
    if self.mode == "code" then
        return #self.code == 6
    end
    return self.username ~= "" and self.password ~= ""
end

--- Opens the Kindle's keyboard for a field.
function SignIn:ask(which)
    local titles = {
        address = I18n.t("signin.address"),
        code = I18n.t("signin.code"),
        username = I18n.t("signin.username"),
        password = I18n.t("signin.password"),
    }
    local dialog
    dialog = InputDialog:new{
        title = titles[which],
        input = self[which],
        input_hint = which == "address" and I18n.t("signin.addressHint") or nil,
        input_type = which == "code" and "number" or nil,
        text_type = which == "password" and "password" or nil,
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = _("OK"),
                    is_enter_default = true,
                    callback = function()
                        local value = dialog:getInputText()
                        UIManager:close(dialog)
                        self:typed(which, value)
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function SignIn:typed(which, value)
    value = value or ""
    if which == "code" then
        value = value:gsub("%D", ""):sub(1, 6)
    elseif which ~= "password" then
        value = value:gsub("^%s+", ""):gsub("%s+$", "")
    end
    self[which] = value
    self.error = which == "address" and value ~= "" and not Api.normalize(value) and I18n.error("invalid_address") or nil
    self:refresh("ui")
    -- The code is the last thing typed: with the address there, it connects at once.
    if which == "code" and self:ready() then
        UIManager:scheduleIn(0.2, function() self:connect() end)
    end
end

function SignIn:connect()
    if self.closed or not self:ready() then
        return
    end
    if Sync.needsRemoval() and not Sync.clearAccount() then
        self.error = I18n.error("storage")
        self:refresh("ui")
        return
    end
    self.busy = true
    self.error = nil
    self:refresh("ui")
    Api.defer(function()
        if self.closed then return end
        local server = Api.normalize(self.address)
        local body = { name = Api.deviceName() }
        if self.mode == "code" then
            body.code = self.code
        else
            body.username = self.username
            body.password = self.password
        end
        local result = Api.request({ method = "POST", route = "auth/device", server = server, token = false, body = body })
        self.busy = false
        self.password = ""
        if self.closed then return end
        local answer = result.json
        if result.status == 200 and type(answer) == "table" and type(answer.token) == "string" and answer.token ~= ""
            and type(answer.account) == "table" and type(answer.account.id) == "string" then
            local function accept()
                if self.closed then return end
                self.onSignedIn(answer, server, self.address)
            end
            local owner = Store.get("account")
            local previous = Store.get("server") or Api.normalize(Settings.get("server"))
            if (owner or #Store.queue() > 0 or #Store.books() > 0) and
                (not owner or owner.id ~= answer.account.id or previous ~= server) then
                UIManager:show(require("ui/widget/confirmbox"):new{
                    text = I18n.t("signin.switchAccount"),
                    ok_text = _("Continue"),
                    ok_callback = function()
                        if Sync.clearAccount() then accept()
                        else self.error = I18n.error("storage"); self:refresh("ui") end
                    end,
                })
            elseif Store.healthy() then
                accept()
            else
                self.error = I18n.error("storage")
                self:refresh("ui")
            end
            return
        end
        if result.error == "network" or result.error == "proxy" or result.error == "invalid_address" then
            self.error = I18n.error(result.error)
        elseif not result.json or (result.status == 404 and not (result.details and result.details.code)) then
            self.error = I18n.error("not_foliore")
        else
            self.error = I18n.error(result.error)
        end
        if self.mode == "code" then
            self.code = ""
        end
        self:refresh("ui")
    end, 0.1)
end

return SignIn
