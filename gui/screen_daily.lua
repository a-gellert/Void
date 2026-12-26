-- Daily reward: a seven-day calendar over the main menu. Rules live in modules/daily.lua.
local ui = require("gui.ui_helper")
local i18n = require("modules.i18n")
local progress = require("modules.progress")
local platform = require("modules.platform")
local audio = require("modules.audio")
local daily = require("modules.daily")

local M = {}

local function fmt(key, a, b)
    local ok, s = pcall(string.format, i18n.t(key), a, b)
    return ok and s or i18n.t(key)
end

function M.build(self, api)
    local d = { api = api, cells = {} }
    d.root = ui.box(self.root, 960, 540, 3200, 2000, vmath.vector4(0.01, 0.02, 0.05, 0.78))
    d.blocker = self.druid:new_blocker(d.root)
    local p = ui.box(d.root, 0, 0, 1620, 800, ui.C_BG2, "panel_rounded")
    d.title = ui.text(p, 0, 330, "", 1.05, ui.C_GOLD)
    d.hint = ui.text(p, 0, 262, "", 0.52, ui.C_DIM)
    for i = 1, 7 do
        local big = i == 7
        local c = {}
        c.node = ui.box(p, -684 + (i - 1) * 222 + (big and 18 or 0), 20, big and 236 or 208, big and 400 or 350, ui.C_CARD, "panel_rounded")
        c.glow = ui.box(c.node, 0, 0, big and 242 or 214, big and 406 or 356, ui.C_GOLD, "hud_plate_line")
        gui.set_slice9(c.glow, vmath.vector4(40, 40, 40, 40))
        c.day = ui.text(c.node, 0, big and 158 or 138, "", 0.50, ui.C_DIM)
        c.icon = ui.box(c.node, 0, 48, big and 120 or 92, big and 120 or 92, ui.C_GOLD, big and "icon_gift" or "dot")
        c.credits = ui.text(c.node, 0, -52, "", big and 0.84 or 0.70, ui.C_GOLD)
        c.parts = ui.text(c.node, 0, -104, "", 0.48, ui.C_PURPLE)
        c.done = ui.box(c.node, 0, 48, 84, 84, ui.C_GREEN, "icon_check")
        d.cells[i] = c
    end
    d.bonus = ui.text(p, 0, -206, "", 0.50, ui.C_GREEN)
    local function take(double)
        local r = progress.claim_daily(double)
        if not r then return end
        audio.play("coin", 0.9)
        audio.play("levelup", 0.5)
        api.toast(self, r.parts > 0 and fmt("got_reward", r.credits, r.parts) or fmt("got_credits", r.credits), ui.C_GOLD)
        self.daily_open = false
        api.refresh(self)
    end
    _, d.btn_x2, d.lbl_x2 = ui.button(self.druid, p, -300, -300, 560, 120, "", ui.C_AMBER, "panel_rounded", function()
        platform.rewarded("daily_x2", function(ok)
            if ok then take(true) else api.toast(self, i18n.t("ad_failed"), ui.C_CORAL) end
        end)
    end, 0.72)
    ui.ad_icon(d.btn_x2, -218, 0, 62)
    _, d.btn_take, d.lbl_take = ui.button(self.druid, p, 300, -300, 560, 120, "", ui.C_GREEN, "panel_rounded", function()
        if progress.daily_status().ready then take(false) else
            self.daily_open = false
            api.refresh(self)
        end
    end, 0.72)
    gui.set_enabled(d.root, false)
    self.day = d
end

function M.refresh(self)
    local d = self.day
    gui.set_enabled(d.root, self.daily_open)
    d.blocker:set_enabled(self.daily_open)
    if not self.daily_open then return end
    local st = progress.daily_status()
    gui.set_text(d.title, i18n.t("daily_title"))
    ui.fit(d.hint, i18n.t(st.missed and "daily_missed" or (st.ready and "daily_hint" or "daily_done")), 0.52, 1540)
    for i, c in ipairs(d.cells) do
        local r = daily.reward(i, st.weeks)
        local taken = i < st.slot or (i == st.slot and not st.ready)
        local today = i == st.slot and st.ready
        gui.set_text(c.day, fmt("day_n", i))
        gui.set_text(c.credits, "+" .. r.credits)
        gui.set_text(c.parts, r.parts > 0 and string.format("%s +%d", i18n.t("parts_n"), r.parts) or "")
        gui.set_enabled(c.glow, today)
        gui.set_enabled(c.done, taken)
        gui.set_enabled(c.icon, not taken)
        gui.set_color(c.node, today and ui.C_ELEV or ui.C_CARD)
        local a = taken and 0.45 or 1
        ui.set_alpha_color(c.credits, ui.C_GOLD, a)
        ui.set_alpha_color(c.parts, ui.C_PURPLE, a)
        gui.set_color(c.day, today and ui.C_WHITE or ui.C_DIM)
    end
    gui.set_text(d.bonus, st.weeks > 0 and fmt("daily_bonus", st.weeks, math.floor(daily.WEEK_BONUS * math.min(daily.MAX_WEEKS, st.weeks) * 100 + 0.5)) or "")
    local x2 = st.ready and platform.rewarded_supported()
    gui.set_enabled(d.btn_x2, x2)
    gui.set_position(d.btn_take, vmath.vector3(x2 and 300 or 0, -300, 0))
    ui.fit(d.lbl_x2, i18n.t("claim_double"), 0.72, 400)
    gui.set_position(d.lbl_x2, vmath.vector3(34, 0, 0))
    ui.fit(d.lbl_take, i18n.t(st.ready and "claim" or "close"), 0.72, 500)
end

return M
