-- Ship-style combat widgets: the status plate with segmented gauges and the ability
-- buttons. Shape follows the ship class, paint follows the equipped skin.
local ui = require("gui.ui_helper")
local i18n = require("modules.i18n")
local ships_db = require("data.ships_db")

local M = {}

local CLASS = { interceptor = "light", fighter = "mid", frigate = "heavy" }
local NAVY = { 0.17, 0.22, 0.36 }
local C_SOCKET = vmath.vector4(0.55, 0.64, 0.86, 0.60)
local C_COOL = vmath.vector4(0.012, 0.020, 0.050, 0.74)
local C_CLEAR = vmath.vector4(0, 0, 0, 0)

local tmp = vmath.vector4()
local tmp_scale = vmath.vector3(1, 1, 1)

local function mixed(c, k, gain)
    return vmath.vector4(
        math.min(1, (NAVY[1] + (c[1] - NAVY[1]) * k) * gain),
        math.min(1, (NAVY[2] + (c[2] - NAVY[2]) * k) * gain),
        math.min(1, (NAVY[3] + (c[3] - NAVY[3]) * k) * gain), 0.94)
end

--- Paint for a ship: plate, bright metal and accent colours.
function M.palette(skin_id)
    local skin = ships_db.SKINS[skin_id] or ships_db.SKINS[1]
    local a = skin.accent or skin.preview
    return {
        plate = mixed(skin.preview, 0.22, 0.78),
        metal = mixed(skin.preview, 0.42, 1.55),
        accent = vmath.vector4(a[1], a[2], a[3], 1),
    }
end

-- ===================================================================== GAUGE
--- Slanted cells. cells x cw wide; returns a gauge for set_gauge().
function M.gauge(parent, x, y, cells, cw, ch, color)
    local g = { cells = {}, n = cells, color = color, lit = -1 }
    for i = 1, cells do
        local cx = x + (i - 1) * cw
        ui.box(parent, cx, y, cw * 1.40, ch * 1.2, C_SOCKET, "hud_seg_bg")
        g.cells[i] = ui.box(parent, cx, y, cw * 1.40, ch * 1.2, color, "hud_seg")
    end
    return g
end

--- pct 0..1. The last cell fades with the remainder, so small hits are visible.
function M.set_gauge(g, pct, color, alpha)
    local v = math.max(0, math.min(1, pct)) * g.n
    local key = math.floor(v * 8 + 0.5) * 100 + math.floor((alpha or 1) * 20)
    if g.lit == key and g.last_color == color then return end
    g.lit, g.last_color = key, color
    for i = 1, g.n do
        local a = math.max(0, math.min(1, v - (i - 1)))
        gui.set_enabled(g.cells[i], a > 0.04)
        if a > 0.04 then ui.set_alpha_color(g.cells[i], color, (0.25 + 0.75 * a) * (alpha or 1)) end
    end
end

-- ===================================================================== STATUS PLATE
function M.build_status(parent)
    local s = { root = ui.box(parent, 0, 0, 1, 1, C_CLEAR) }
    s.plate = ui.box(s.root, 0, 0, 456, 200, ui.C_WHITE, "hud_plate")
    gui.set_slice9(s.plate, vmath.vector4(38, 38, 38, 38))
    s.line = ui.box(s.root, 0, 0, 462, 206, ui.C_AQUA, "hud_plate_line")
    gui.set_slice9(s.line, vmath.vector4(40, 40, 40, 40))
    -- Dark glass under the gauges.
    ui.box(s.root, 0, -14, 424, 140, vmath.vector4(0.020, 0.034, 0.080, 0.72))
    s.portrait = ui.box(s.root, -150, 92, 150, 103, ui.C_WHITE, "ship_wasp")
    s.name = ui.text(s.root, -66, 78, "", 0.42, ui.C_WHITE, gui.PIVOT_W)
    s.speed = ui.text(s.root, 212, 78, "", 0.38, ui.C_WHITE, gui.PIVOT_E)
    local function row(y, key, color, h)
        local lbl = ui.text(s.root, -206, y, i18n.t(key), 0.32, color, gui.PIVOT_W)
        local g = M.gauge(s.root, -84, y, 14, 17.2, h, color)
        local val = ui.text(s.root, 206, y, "", 0.34, ui.C_WHITE, gui.PIVOT_E)
        return g, val, lbl
    end
    s.shield, s.shield_val, s.shield_lbl = row(34, "shield", ui.C_SHIELD, 24)
    s.hull, s.hull_val, s.hull_lbl = row(2, "hull", ui.C_GREEN, 26)
    s.energy, s.energy_val, s.energy_lbl = row(-29, "energy", ui.C_ENERGY, 18)
    s.msl_lbl = ui.text(s.root, -206, -62, i18n.t("missiles"), 0.32, ui.C_AMBER, gui.PIVOT_W)
    s.missiles = {}
    for i = 1, 4 do
        s.missiles[i] = ui.box(s.root, -80 + (i - 1) * 38, -62, 34, 34, ui.C_AMBER, "icon_rocket")
    end
    s.msl_cd = ui.text(s.root, 82, -62, "", 0.32, ui.C_DIM, gui.PIVOT_W)
    s.kills = ui.text(s.root, 206, -62, "", 0.34, ui.C_WHITE, gui.PIVOT_E)
    s.hint = ui.text(s.root, 0, -122, "", 0.34, ui.C_DIM)
    return s
end

function M.refresh_labels(s)
    gui.set_text(s.shield_lbl, i18n.t("shield"))
    gui.set_text(s.hull_lbl, i18n.t("hull"))
    gui.set_text(s.energy_lbl, i18n.t("energy"))
    gui.set_text(s.msl_lbl, i18n.t("missiles"))
end

--- Number next to a gauge, rewritten only when it changes.
function M.set_value(s, name, v)
    local key = name .. "_v"
    if s[key] ~= v then
        s[key] = v
        gui.set_text(s[name], tostring(v))
    end
end

-- ===================================================================== BUTTONS
-- Buttons are authored at 200 units and scaled by the layout.
M.BTN = 200

function M.build_button(parent, id, color, icon, key)
    local node = ui.box(parent, 0, 0, M.BTN, M.BTN, ui.C_WHITE, "btn_light")
    local rim = ui.box(node, 0, 0, M.BTN, M.BTN, color, "rim_light")
    local ic = ui.box(node, 0, 0, 92, 92, ui.C_WHITE, icon)
    -- Cooldown: a dark sector that opens clockwise from the top.
    local pie = gui.new_pie_node(vmath.vector3(0, 0, 0), vmath.vector3(146, 146, 0))
    gui.set_texture(pie, ui.TEX)
    gui.play_flipbook(pie, "white")
    gui.set_perimeter_vertices(pie, 40)
    gui.set_rotation(pie, vmath.vector3(0, 0, 90))
    gui.set_color(pie, C_COOL)
    gui.set_parent(pie, node, false)
    gui.set_enabled(pie, false)
    local cd = ui.text(node, 0, 0, "", 1.05, ui.C_WHITE)
    local badge = ui.box(node, 58, 58, 56, 50, vmath.vector4(0.03, 0.05, 0.11, 0.95), "btn_mid")
    local count = ui.text(badge, 0, 0, "", 0.72, ui.C_WHITE)
    gui.set_enabled(badge, false)
    local keycap = ui.box(node, 0, -86, 30 + 24 * #key, 44, vmath.vector4(0.05, 0.08, 0.17, 0.96), "panel_rounded")
    ui.text(keycap, 0, 0, key, 0.62, ui.C_DIM)
    gui.set_enabled(keycap, key ~= "")
    return { id = id, node = node, rim = rim, icon = ic, pie = pie, cd = cd, badge = badge, count = count,
        keycap = (key ~= "") and keycap or nil, color = color, sprite = icon }
end

--- cd 0..1 of the recharge left; text over the icon; alpha of the whole button.
function M.set_button(b, cd, text, icon, color, alpha, metal)
    if b.sprite ~= icon then
        b.sprite = icon
        gui.play_flipbook(b.icon, icon)
    end
    local cooling = cd > 0.004
    if cooling ~= b.cooling then
        b.cooling = cooling
        gui.set_enabled(b.pie, cooling)
    end
    if cooling then
        gui.set_fill_angle(b.pie, 360 * math.min(1, cd))
        ui.set_alpha_color(b.pie, C_COOL, C_COOL.w * alpha)
    end
    ui.set_alpha_color(b.node, metal, alpha)
    ui.set_alpha_color(b.rim, color, alpha * (cooling and 0.40 or 1.0))
    ui.set_alpha_color(b.icon, cooling and ui.C_DIM or color, alpha * (cooling and 0.35 or 1.0))
    if b.text ~= text then
        b.text = text
        gui.set_text(b.cd, text)
    end
end

-- ===================================================================== STYLE
--- Applies the ship class shape and the skin paint to every widget.
function M.restyle(status, buttons, ship_id, skin_id)
    local ship = ships_db.get(ship_id)
    local class = CLASS[ship.role] or "light"
    local pal = M.palette(skin_id)
    gui.set_color(status.plate, pal.plate)
    ui.set_alpha_color(status.line, pal.accent, 0.92)
    gui.play_flipbook(status.portrait, "ship_" .. ship.id)
    for _, b in ipairs(buttons) do
        gui.play_flipbook(b.node, "btn_" .. class)
        gui.play_flipbook(b.rim, "rim_" .. class)
    end
    return pal
end

return M
