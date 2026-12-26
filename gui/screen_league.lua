-- Weekly league: own goals on the left, the table of the division on the right.
-- Rules and leaderboards live in modules/league.lua.
local ui = require("gui.ui_helper")
local panel = require("gui.hud_panel")
local i18n = require("modules.i18n")
local progress = require("modules.progress")
local platform = require("modules.platform")
local audio = require("modules.audio")
local league = require("modules.league")

local M = {}

local ROWS = 8
local REFETCH = 30 -- seconds before the table is asked again
local CLEAR = vmath.vector4(0, 0, 0, 0)

local function fmt(key, a, b, c)
    local ok, s = pcall(string.format, i18n.t(key), a, b, c)
    return ok and s or i18n.t(key)
end

function M.build(self, api)
    local g = { api = api, goals = {}, rows = {} }
    g.root = ui.box(self.root, 0, 0, 0, 0, CLEAR)
    _, _, g.lbl_back = ui.button(self.druid, g.root, 150, 925, 240, 84, "", ui.C_ELEV, "panel_rounded", function() api.back(self) end, 0.56)
    g.title = ui.text(g.root, 960, 948, "", 0.92, ui.C_GOLD)
    g.sub = ui.text(g.root, 960, 902, "", 0.52, ui.C_DIM)

    local l = ui.box(g.root, 480, 455, 880, 810, ui.C_BG, "panel_rounded")
    ui.box(l, -330, 300, 110, 110, ui.C_GOLD, "icon_trophy")
    g.kills_lbl = ui.text(l, -250, 340, "", 0.50, ui.C_DIM, gui.PIVOT_W)
    g.kills = ui.text(l, -250, 282, "", 1.35, ui.C_WHITE, gui.PIVOT_W)
    for i, goal in ipairs(league.GOALS) do
        local r = {}
        r.node = ui.box(l, 0, 150 - (i - 1) * 140, 820, 126, ui.C_CARD, "panel_rounded")
        r.name = ui.text(r.node, -385, 32, "", 0.56, ui.C_WHITE, gui.PIVOT_W)
        r.reward = ui.text(r.node, -385, -34, "", 0.46, ui.C_GOLD, gui.PIVOT_W)
        r.gauge = panel.gauge(r.node, -376, 0, 18, 23, 16, ui.C_AQUA)
        r.done = ui.box(r.node, 290, 0, 72, 72, ui.C_GREEN, "icon_check")
        r.count = ui.text(r.node, 290, 0, "", 0.60, ui.C_DIM)
        _, r.btn, r.lbl = ui.button(self.druid, r.node, 270, 0, 240, 96, "", ui.C_GREEN, "panel_rounded", function()
            local got = progress.claim_league()
            if got then
                audio.play("coin", 0.9)
                api.toast(self, fmt("got_reward", got.credits, got.parts), ui.C_GOLD)
            end
            api.refresh(self)
        end, 0.54)
        r.goal = goal
        g.goals[i] = r
    end

    local t = ui.box(g.root, 1420, 455, 920, 810, ui.C_BG, "panel_rounded")
    g.div = ui.text(t, 0, 355, "", 0.52, ui.C_AQUA)
    for i = 1, ROWS do
        local r = {}
        r.node = ui.box(t, 0, 285 - (i - 1) * 72, 860, 64, ui.C_CARD, "panel_rounded")
        r.rank = ui.text(r.node, -385, 0, "", 0.56, ui.C_DIM)
        r.name = ui.text(r.node, -330, 0, "", 0.54, ui.C_WHITE, gui.PIVOT_W)
        r.kills = ui.text(r.node, 395, 0, "", 0.60, ui.C_WHITE, gui.PIVOT_E)
        g.rows[i] = r
    end
    g.note = ui.para(t, 0, 60, "", 0.56, ui.C_DIM, 760, gui.PIVOT_CENTER)
    g.login_txt = ui.text(t, -120, -344, "", 0.48, ui.C_WHITE)
    _, g.btn_login, g.lbl_login = ui.button(self.druid, t, 310, -344, 250, 88, "", ui.C_GOLD, "panel_rounded", function()
        if g.state == "error" then
            g.fetched = nil
            M.open(self)
            api.refresh(self)
            return
        end
        platform.authorize(function(ok)
            g.login_done = ok and "ok" or "no"
        end)
    end, 0.54)
    self.lg = g
end

--- Asks the portal for the table. The answer arrives in another script, so the screen
--- picks it up in update().
function M.open(self)
    local g = self.lg
    local l = progress.league()
    league.submit(l)
    local t = platform.time()
    if g.fetched and t - g.fetched < REFETCH and g.week == l.week and g.seen == l.kills then return end
    g.fetched, g.week, g.seen = t, l.week, l.kills
    g.table, g.state = nil, league.has_tables() and "loading" or "none"
    if g.state == "none" then return end
    league.fetch(l, function(rows) g.answer = { rows = rows } end)
end

function M.update(self)
    local g = self.lg
    if g.answer then
        g.table, g.state = g.answer.rows, g.answer.rows and "ok" or "error"
        g.answer = nil
        if self.screen == "league" then g.api.refresh(self) end
    end
    if g.login_done then
        local ok = g.login_done == "ok"
        g.login_done = nil
        if ok then
            g.fetched = nil
            progress.sync_cloud(progress.on_profile_changed)
            M.open(self)
        end
        if self.screen == "league" then g.api.refresh(self) end
    end
end

function M.refresh(self)
    local g = self.lg
    local l = progress.league()
    local left = league.seconds_left(platform.time())
    local div = league.DIVISIONS[l.division]
    gui.set_text(g.lbl_back, i18n.t("back"))
    gui.set_text(g.title, i18n.t("league_title"))
    gui.set_text(g.sub, fmt("league_left", math.floor(left / 86400), math.floor(left % 86400 / 3600)))
    ui.fit(g.kills_lbl, i18n.t("league_kills"), 0.50, 640)
    gui.set_text(g.kills, tostring(l.kills))
    ui.fit(g.div, fmt("league_div", l.division, div.from, div.to), 0.52, 860)

    local ready = league.ready_goal(l)
    for i, r in ipairs(g.goals) do
        local taken = i <= l.claimed
        gui.set_text(r.name, fmt("league_goal", r.goal.kills))
        gui.set_text(r.reward, fmt("got_reward", r.goal.credits, r.goal.parts))
        panel.set_gauge(r.gauge, l.kills / r.goal.kills, taken and ui.C_GREEN or ui.C_AQUA)
        gui.set_enabled(r.done, taken)
        gui.set_enabled(r.btn, i == ready)
        ui.fit(r.lbl, i18n.t("claim"), 0.54, 210)
        gui.set_enabled(r.count, not taken and i ~= ready)
        gui.set_text(r.count, math.min(l.kills, r.goal.kills) .. " / " .. r.goal.kills)
        gui.set_color(r.node, i == ready and ui.C_ELEV or ui.C_CARD)
    end

    -- Top of the table; the pilot's own row is always on screen.
    local rows = g.table or {}
    local mine
    for _, r in ipairs(rows) do if r.me then mine = r end end
    for i, r in ipairs(g.rows) do
        local e = rows[i]
        if i == ROWS and mine and mine.rank > ROWS then e = mine end
        gui.set_enabled(r.node, e ~= nil)
        if e then
            gui.set_text(r.rank, tostring(e.rank))
            gui.set_color(r.rank, e.rank <= 3 and ui.C_GOLD or ui.C_DIM)
            local name = e.me and i18n.t("you") or ((e.name and e.name ~= "") and e.name or i18n.t("pilot_anon"))
            ui.fit(r.name, name, 0.54, 520)
            gui.set_color(r.name, e.me and ui.C_GOLD or ui.C_WHITE)
            gui.set_text(r.kills, tostring(e.kills))
            gui.set_color(r.node, e.me and ui.C_ELEV or ui.C_CARD)
        end
    end
    local note = ({ loading = "loading", error = "league_error", none = "league_no_table" })[g.state]
    if g.state == "ok" and #rows == 0 then note = "league_empty" end
    gui.set_text(g.note, note and i18n.t(note) or "")
    local login = g.state ~= "none" and g.state ~= "error" and platform.can_authorize()
    gui.set_enabled(g.btn_login, login or g.state == "error")
    gui.set_enabled(g.login_txt, login)
    ui.fit(g.login_txt, i18n.t("league_login"), 0.48, 560)
    ui.fit(g.lbl_login, i18n.t(login and "sign_in" or "retry"), 0.54, 220)
end

return M
