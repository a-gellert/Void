-- Shop: animated paints and trails for real money, tried on the ship before buying.
-- The screen exists only where the portal sells something (modules/shop.lua).
local ui = require("gui.ui_helper")
local i18n = require("modules.i18n")
local progress = require("modules.progress")
local audio = require("modules.audio")
local shop = require("modules.shop")
local shop_db = require("data.shop_db")
local ships_db = require("data.ships_db")

local M = {}

local CLEAR = vmath.vector4(0, 0, 0, 0)

local function fmt(key, a)
    local ok, s = pcall(string.format, i18n.t(key), a)
    return ok and s or i18n.t(key)
end

local function name(id) return i18n.t("pr_" .. id) end
local function color(c) return vmath.vector4(c[1], c[2], c[3], 1) end

local function wearing(p)
    local s = progress.get()
    if p.skin then return s.equipped_skin == p.skin end
    if p.trail then return s.equipped_trail == p.trail end
    return false
end

function M.build(self, api)
    local h = { api = api, cards = {}, pick = "skin_prism" }
    h.root = ui.box(self.root, 0, 0, 0, 0, CLEAR)
    _, _, h.lbl_back = ui.button(self.druid, h.root, 150, 925, 240, 84, "", ui.C_ELEV, "panel_rounded", function() api.back(self) end, 0.56)
    h.title = ui.text(h.root, 640, 948, "", 0.92, ui.C_GOLD)
    h.hint = ui.text(h.root, 640, 902, "", 0.46, ui.C_DIM)
    local n = #shop_db.PRODUCTS
    for i, p in ipairs(shop_db.PRODUCTS) do
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        local c = { p = p }
        local _, node = ui.button(self.druid, h.root, 1330 + col * 372, 820 - row * 196, 356, 180, "", ui.C_CARD, "panel_rounded", function()
            h.pick = p.id
            M.refresh(self)
        end, 0.1)
        c.node = node
        c.glow = ui.box(node, 0, 0, 362, 186, ui.C_GOLD, "hud_plate_line")
        gui.set_slice9(c.glow, vmath.vector4(40, 40, 40, 40))
        local sw = p.skin and ships_db.SKINS[p.skin] or (p.trail and ships_db.TRAILS[p.trail])
        if sw then
            local a, b = sw.preview or sw.color, sw.accent or sw.color2 or { 0.4, 1.0, 0.9 }
            ui.box(node, -120, 34, 84, 84, color(a), p.skin and "btn_mid" or "icon_streak")
            ui.box(node, -96, 14, 40, 40, color(b), p.skin and "btn_mid" or "icon_streak")
        else
            ui.box(node, -114, 32, 84, 84, ui.C_GOLD, "icon_gift")
        end
        c.name = ui.text(node, -62, 34, "", 0.52, ui.C_WHITE, gui.PIVOT_W)
        c.price = ui.text(node, 0, -52, "", 0.54, ui.C_GOLD)
        h.cards[i] = c
    end
    _, h.btn, h.lbl = ui.button(self.druid, h.root, 640, 150, 620, 130, "", ui.C_GOLD, "panel_rounded", function() M.act(self) end, 0.80)
    h.what = ui.text(h.root, 640, 250, "", 0.72, ui.C_WHITE)
    self.sh = h
end

--- The next visit starts from this product.
function M.open(self, id) self.sh.pick = id end

--- Paint shown on the ship while the shop is open.
function M.preview(self)
    local p = shop_db.get(self.sh.pick)
    local s = progress.get()
    return p.skin or (p.skins and p.skins[1]) or s.equipped_skin, p.trail or (p.trails and p.trails[1]) or s.equipped_trail
end

function M.refresh(self)
    local h = self.sh
    gui.set_text(h.lbl_back, i18n.t("back"))
    gui.set_text(h.title, i18n.t("shop"))
    ui.fit(h.hint, i18n.t("shop_hint"), 0.46, 700)
    for _, c in ipairs(h.cards) do
        local own, price = progress.owns_product(c.p.id), shop.price(c.p.id)
        gui.set_enabled(c.node, own or price ~= nil)
        gui.set_enabled(c.glow, c.p.id == h.pick)
        gui.set_color(c.node, c.p.id == h.pick and ui.C_ELEV or ui.C_CARD)
        ui.fit(c.name, name(c.p.id), 0.52, 226)
        ui.fit(c.price, own and i18n.t(wearing(c.p) and "worn" or "owned_mark") or price or "", 0.54, 320)
        gui.set_color(c.price, own and ui.C_GREEN or ui.C_GOLD)
    end
    local p = shop_db.get(h.pick)
    local own, price = progress.owns_product(p.id), shop.price(p.id)
    gui.set_text(h.what, name(p.id))
    if own then
        local on = wearing(p) or p.skins ~= nil
        ui.fit(h.lbl, i18n.t(p.skins and "owned_mark" or (on and "worn" or "wear")), 0.80, 560)
        ui.paint(h.btn, h.lbl, on and ui.C_CARD or ui.C_GREEN)
    else
        ui.fit(h.lbl, price and fmt("buy_price", price) or i18n.t("locked_mission"), 0.80, 560)
        ui.paint(h.btn, h.lbl, price and ui.C_GOLD or ui.C_CARD)
    end
    local skin, trail = M.preview(self)
    msg.post("/controller#main", "refresh_hangar_preview", { skin_id = skin, trail_id = trail, show_trail = true })
end

function M.act(self)
    local h = self.sh
    local p = shop_db.get(h.pick)
    if progress.owns_product(p.id) then
        local s = progress.get()
        if p.skin then s.equipped_skin = p.skin end
        if p.trail then s.equipped_trail = p.trail end
        progress.save()
        h.api.refresh(self)
        return
    end
    -- The answer comes from the portal in another script: update() shows it.
    shop.buy(p.id, function(status) h.answer = { id = p.id, status = status } end)
end

function M.update(self)
    local h = self.sh
    local a = h.answer
    if not a then return end
    h.answer = nil
    if a.status == "ok" then
        audio.play("fanfare", 0.6)
        h.api.toast(self, fmt("buy_ok", name(a.id)), ui.C_GREEN)
    else
        audio.play("error", 0.4)
        h.api.toast(self, i18n.t("buy_fail"), ui.C_CORAL)
    end
    h.api.refresh(self)
end

return M
