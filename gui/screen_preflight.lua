-- Before a sortie: pick a ship by its way of fighting, upgrade it, fly.
-- A ship the pilot does not own can be flown once for a video; the second ship is a gift.
local ui = require("gui.ui_helper")
local panel = require("gui.hud_panel")
local i18n = require("modules.i18n")
local progress = require("modules.progress")
local platform = require("modules.platform")
local audio = require("modules.audio")
local ships_db = require("data.ships_db")
local campaign_db = require("data.campaign_db")

local M = {}

-- Pairs of one class stand together: interceptors, fighters, frigates.
local ORDER = { "wasp", "phantom", "falcon", "raptor", "bastion", "aegis" }
local CLASS_COLOR = { interceptor = ui.C_AQUA, fighter = ui.C_AMBER, frigate = ui.C_GREEN }
local UPGRADES = {
    { key = "weapon", icon = "icon_guns", color = ui.C_AMBER },
    { key = "hull", icon = "icon_repair", color = ui.C_GREEN },
    { key = "shield", icon = "icon_dome", color = ui.C_SHIELD },
    { key = "engine", icon = "icon_bolt", color = ui.C_ENERGY },
}
local BARS = {
    { field = "dps", icon = "icon_guns", color = ui.C_AMBER },
    { field = "max_hull", icon = "icon_repair", color = ui.C_GREEN },
    { field = "max_shield", icon = "icon_dome", color = ui.C_SHIELD },
    { field = "speed", icon = "icon_bolt", color = ui.C_ENERGY },
}
local CLEAR = vmath.vector4(0, 0, 0, 0)

local function fmt(key, a, b, c)
    local ok, s = pcall(string.format, i18n.t(key), a, b, c)
    return ok and s or i18n.t(key)
end

-- Bars compare ships with each other, so they are relative to the best one of the same tier.
local best
local function best_of(field)
    if not best then
        best = {}
        for _, b in ipairs(BARS) do
            local top = 0
            for _, id in ipairs(ORDER) do top = math.max(top, ships_db.get_effective_stats(id, ships_db.uniform_upgrades(1))[b.field]) end
            best[b.field] = top
        end
    end
    return best[field]
end

--- What the pilot can do with a ship: "own", "gift", "rent" or "locked".
local function access(id)
    if progress.get().owned[id] then return "own" end
    if progress.can_take_gift(id) then return "gift" end
    return platform.rewarded_supported() and "rent" or "locked"
end

-- ===================================================================== BUILD
function M.build(self, api)
    local p = { api = api, cards = {}, upg = {} }
    p.root = ui.box(self.root, 0, 0, 0, 0, CLEAR)
    _, _, p.lbl_back = ui.button(self.druid, p.root, 150, 925, 240, 84, "", ui.C_ELEV, "panel_rounded", function() api.back(self) end, 0.56)
    p.title = ui.text(p.root, 960, 948, "", 0.92, ui.C_WHITE)
    p.sub = ui.text(p.root, 960, 902, "", 0.52, ui.C_DIM)
    -- Skirmish: the arena is the pilot's choice, "in turn" by default.
    p.arena_box = ui.box(p.root, 1620, 925, 540, 84, ui.C_BG2, "panel_rounded")
    p.arena_lbl = ui.text(p.arena_box, 0, 17, "", 0.40, ui.C_DIM)
    p.arena_name = ui.text(p.arena_box, 0, -13, "", 0.56, ui.C_AQUA)
    for _, d in ipairs({ -1, 1 }) do
        local _, n = ui.button(self.druid, p.arena_box, d * 226, 0, 88, 84, "", ui.C_ELEV, "panel_rounded", function() M.turn_arena(self, d) end, 0.1)
        ui.text(n, 0, 2, d < 0 and "<" or ">", 0.9, ui.C_WHITE)
    end

    for i, id in ipairs(ORDER) do
        local def = ships_db.get(id)
        local c = { id = id }
        local _, n = ui.button(self.druid, p.root, 960 + (i - 3.5) * 312, 588, 298, 540, "", ui.C_CARD, "panel_rounded", function()
            p.ship = id
            M.refresh(self)
        end, 0.1)
        c.node = n
        c.glow = ui.box(n, 0, 0, 304, 546, ui.C_AQUA, "hud_plate_line")
        gui.set_slice9(c.glow, vmath.vector4(40, 40, 40, 40))
        c.art = ui.box(n, 0, 168, 268, 184, ui.C_WHITE, "ship_" .. id)
        c.name = ui.text(n, 0, 56, "", 0.72, ui.C_WHITE)
        c.class = ui.text(n, 0, 20, "", 0.44, CLASS_COLOR[def.role])
        c.style = ui.para(n, 0, -4, "", 0.44, ui.C_DIM, 266, gui.PIVOT_N)
        c.bars = {}
        for k, b in ipairs(BARS) do
            local y = -96 - (k - 1) * 27
            ui.box(n, -122, y, 24, 24, b.color, b.icon)
            c.bars[k] = panel.gauge(n, -92, y, 10, 22, 17, b.color)
        end
        c.tag_bg = ui.box(n, 0, -232, 262, 52, ui.C_BG2, "panel_rounded")
        c.tag_ad = ui.box(c.tag_bg, -102, 0, 36, 36, ui.C_WHITE, "icon_ad")
        c.tag = ui.text(c.tag_bg, 0, 0, "", 0.48, ui.C_WHITE)
        p.cards[i] = c
    end

    -- Bottom: upgrades of the chosen ship, or how to get it.
    p.strip = ui.box(p.root, 655, 165, 1250, 236, ui.C_BG, "panel_rounded")
    p.strip_title = ui.text(p.strip, -600, 90, "", 0.50, ui.C_GOLD, gui.PIVOT_W)
    p.purse = ui.text(p.strip, 600, 90, "", 0.50, ui.C_WHITE, gui.PIVOT_E)
    p.upg_root = ui.box(p.strip, 0, 0, 0, 0, CLEAR)
    for i, u in ipairs(UPGRADES) do
        local r = {}
        local _, n = ui.button(self.druid, p.upg_root, -462 + (i - 1) * 308, -26, 294, 150, "", ui.C_ELEV, "panel_rounded", function()
            if progress.upgrade_node(p.ship, u.key) then
                audio.play("levelup", 0.5)
                r.pop = 0.3
            else
                audio.play("error", 0.35)
            end
            api.refresh(self)
        end, 0.1)
        r.node = n
        r.icon = ui.box(n, -108, 28, 58, 58, u.color, u.icon)
        r.name = ui.text(n, -66, 44, "", 0.48, ui.C_WHITE, gui.PIVOT_W)
        r.tier = ui.text(n, -66, 12, "", 0.44, u.color, gui.PIVOT_W)
        r.cost = ui.text(n, 0, -40, "", 0.52, ui.C_GOLD)
        p.upg[i] = r
    end
    p.info = ui.para(p.strip, -600, 50, "", 0.52, ui.C_WHITE, 820)
    _, p.btn_buy, p.lbl_buy = ui.button(self.druid, p.strip, 430, -20, 330, 120, "", ui.C_GOLD, "panel_rounded", function()
        if progress.buy_ship(p.ship) then
            audio.play("levelup", 0.6)
            api.toast(self, fmt("ship_bought", i18n.t("ship_" .. p.ship)), ui.C_GREEN)
        else
            audio.play("error", 0.4)
        end
        api.refresh(self)
    end, 0.56)

    _, p.btn_go, p.lbl_go = ui.button(self.druid, p.root, 1600, 165, 580, 170, "", ui.C_GOLD, "panel_rounded", function() M.launch(self) end, 0.92)
    p.go_ad = ui.ad_icon(p.btn_go, -230, 0, 74)
    self.pre = p
end

-- ===================================================================== ARENA
local function arena_list(target)
    if target.kind ~= "skirmish" then return {} end
    for _, s in ipairs(campaign_db.SKIRMISH) do
        if s.id == target.id then return s.layout_cycle end
    end
    return {}
end

--- The next or the previous arena; one step before the first is "in turn".
function M.turn_arena(self, step)
    local p = self.pre
    local list = arena_list(p.target)
    local at = 0
    for i, id in ipairs(list) do if id == p.target.arena then at = i end end
    p.target.arena = list[(at + step) % (#list + 1)]
    M.refresh(self)
end

-- =================================================================== REFRESH
local function describe(target)
    if target.kind == "campaign" then
        local m = campaign_db.get(target.id)
        return string.format("%d-%d  ", m.sector, m.index) .. i18n.t("m_" .. m.id .. "_name"),
            i18n.t("mode_" .. m.mode) .. "  •  " .. fmt("threat", m.difficulty)
    end
    for _, s in ipairs(campaign_db.SKIRMISH) do
        if s.id == target.id then return i18n.t("mode_" .. s.mode), i18n.t("choose_ship") end
    end
    return i18n.t("choose_ship"), ""
end

function M.refresh(self)
    local p = self.pre
    local s = progress.get()
    if not p.target then return end
    p.ship = p.ship or s.selected
    local title, sub = describe(p.target)
    local choice = #arena_list(p.target) > 1
    gui.set_enabled(p.arena_box, choice)
    if choice then
        gui.set_text(p.arena_lbl, i18n.t("arena"))
        ui.fit(p.arena_name, i18n.t("arena_" .. (p.target.arena or "any")), 0.56, 340)
    end
    ui.fit(p.title, title, 0.92, choice and 720 or 1240)
    ui.fit(p.sub, sub, 0.52, 1240)
    gui.set_text(p.lbl_back, i18n.t("back"))
    local my_tier = progress.get_player_tier(s.selected)

    for _, c in ipairs(p.cards) do
        local id, chosen, how = c.id, c.id == p.ship, access(c.id)
        local up = how == "own" and progress.get_combat_upgrades(id) or ships_db.uniform_upgrades(how == "rent" and my_tier or 1)
        local st = ships_db.get_effective_stats(id, up)
        gui.set_color(c.node, chosen and ui.C_ELEV or ui.C_CARD)
        gui.set_enabled(c.glow, chosen)
        ui.set_alpha_color(c.art, ui.C_WHITE, (how == "own" or how == "gift" or chosen) and 1 or 0.55)
        ui.fit(c.name, i18n.t("ship_" .. id), 0.72, 270)
        ui.fit(c.class, i18n.t("class_" .. ships_db.get(id).role), 0.44, 270)
        gui.set_text(c.style, i18n.t("style_" .. id))
        for k, b in ipairs(BARS) do panel.set_gauge(c.bars[k], st[b.field] / best_of(b.field) * 0.72, b.color) end
        gui.set_enabled(c.tag_ad, how == "rent")
        local text, color = "", ui.C_WHITE
        if how == "own" then text, color = "T" .. st.tier, chosen and ui.C_AQUA or ui.C_GREEN
        elseif how == "gift" then text, color = i18n.t("gift_badge"), ui.C_GREEN
        elseif how == "rent" then text, color = i18n.t("rent_badge"), ui.C_AMBER
        else text, color = fmt("unlock_level", ships_db.get(id).unlock_level), ui.C_DIM end
        ui.fit(c.tag, text, 0.48, how == "rent" and 180 or 240)
        gui.set_position(c.tag, vmath.vector3(how == "rent" and 18 or 0, 0, 0))
        gui.set_color(c.tag, color)
    end

    local how = access(p.ship)
    local own = how == "own"
    local st, price, lvl = progress.ship_status(p.ship)
    gui.set_text(p.purse, string.format("%d %s    %s: %d", s.credits, i18n.t("cr"), i18n.t("parts_n"), s.parts))
    ui.fit(p.strip_title, own and (i18n.t("tab_upgrades") .. ": " .. i18n.t("ship_" .. p.ship)) or i18n.t("ship_" .. p.ship), 0.50, 620)
    gui.set_enabled(p.upg_root, own)
    gui.set_enabled(p.info, not own)
    gui.set_enabled(p.btn_buy, st == "buy" and how ~= "gift")
    if own then
        local up = progress.get_upgrades(p.ship)
        for i, u in ipairs(UPGRADES) do
            local r = p.upg[i]
            local lv = up[u.key]
            local can, cc, pc = progress.can_upgrade(p.ship, u.key)
            ui.fit(r.name, i18n.t(u.key), 0.48, 195)
            gui.set_text(r.tier, lv < 5 and string.format("T%d → T%d", lv, lv + 1) or "T5")
            local cost = lv >= 5 and i18n.t("max_lv") or (pc > 0 and string.format("%d %s, %s: %d", cc, i18n.t("cr"), i18n.t("parts_n"), pc) or string.format("%d %s", cc, i18n.t("cr")))
            ui.fit(r.cost, cost, 0.52, 270)
            gui.set_color(r.cost, can and ui.C_GOLD or ui.C_DIM)
            gui.set_color(r.node, can and ui.C_ELEV or ui.C_CARD)
        end
    else
        local text = how == "gift" and i18n.t("gift_hint") or (how == "rent" and fmt("rent_hint", my_tier, lvl, price) or fmt("locked_hint", lvl, price))
        gui.set_text(p.info, text)
        ui.fit(p.lbl_buy, fmt("buy_for", price), 0.56, 300)
        ui.paint(p.btn_buy, p.lbl_buy, s.credits >= price and ui.C_GOLD or ui.C_CARD)
    end

    gui.set_enabled(p.go_ad, how == "rent")
    gui.set_position(p.lbl_go, vmath.vector3(how == "rent" and 42 or 0, 0, 0))
    if own then
        ui.fit(p.lbl_go, i18n.t("to_battle"), 0.98, 520)
        ui.paint(p.btn_go, p.lbl_go, ui.C_GOLD)
    elseif how == "gift" then
        ui.fit(p.lbl_go, i18n.t("take_free"), 0.80, 540)
        ui.paint(p.btn_go, p.lbl_go, ui.C_GREEN)
    elseif how == "rent" then
        ui.fit(p.lbl_go, i18n.t("rent_ad"), 0.80, 440)
        ui.paint(p.btn_go, p.lbl_go, ui.C_AMBER)
    else
        ui.fit(p.lbl_go, i18n.t("locked_mission"), 0.80, 520)
        ui.paint(p.btn_go, p.lbl_go, ui.C_CARD)
    end
end

-- ==================================================================== ACTIONS
--- target: { kind = "campaign", id } or { kind = "skirmish", id, mutator, arena }.
function M.open(self, target)
    local p = self.pre
    p.target = target
    p.ship = progress.get().selected
    -- A pilot with a free ship to choose sees it chosen at once.
    if progress.can_take_gift("falcon") then p.ship = "falcon" end
end

local function start(target, ship, rented)
    if target.kind == "campaign" then
        msg.post("/controller#main", "start_mission", { id = target.id, ship = ship, rented = rented })
    else
        msg.post("/controller#main", "start_skirmish", { id = target.id, mutator = target.mutator, arena = target.arena, ship = ship, rented = rented })
    end
end

function M.launch(self)
    local p = self.pre
    local how = access(p.ship)
    if how == "own" then
        progress.select_ship(p.ship)
        start(p.target, p.ship, false)
    elseif how == "gift" then
        progress.take_gift(p.ship)
        audio.play("levelup", 0.7)
        p.api.toast(self, fmt("ship_bought", i18n.t("ship_" .. p.ship)), ui.C_GREEN)
        p.api.refresh(self)
    elseif how == "rent" then
        local ship, target = p.ship, p.target
        platform.rewarded("rent_ship", function(ok)
            if ok then start(target, ship, true) else p.api.toast(self, i18n.t("ad_failed"), ui.C_CORAL) end
        end)
    else
        audio.play("error", 0.4)
    end
end

return M
