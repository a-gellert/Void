local audio = require("modules.audio")

local M = {}

M.TEX = "ui"
M.FONT = "main"

-- Arcade cel-shaded sci-fi HUD palette (see the art bible, section 2/5).
M.C_BG      = vmath.vector4(0.047, 0.078, 0.157, 0.86) -- #0C1428 @ 86%
M.C_BG2     = vmath.vector4(0.024, 0.039, 0.086, 0.94)
M.C_CARD    = vmath.vector4(0.075, 0.110, 0.200, 0.92)
M.C_ELEV    = vmath.vector4(0.120, 0.170, 0.300, 0.96)
M.C_AQUA    = vmath.vector4(0.114, 0.949, 1.000, 1.0) -- #1DF2FF
M.C_CORAL   = vmath.vector4(1.000, 0.165, 0.294, 1.0) -- #FF2A4B
M.C_AMBER   = vmath.vector4(1.000, 0.550, 0.100, 1.0) -- #FF8C1A
M.C_GREEN   = vmath.vector4(0.200, 0.960, 0.650, 1.0)
M.C_GOLD    = vmath.vector4(1.000, 0.722, 0.110, 1.0) -- #FFB81C
M.C_INK     = vmath.vector4(0.055, 0.075, 0.150, 1.0)
M.C_WHITE   = vmath.vector4(1.0, 1.0, 1.0, 1.0)
M.C_DIM     = vmath.vector4(0.62, 0.72, 0.86, 1.0)
M.C_DARK    = vmath.vector4(0.26, 0.31, 0.43, 1.0)
M.C_SHIELD  = vmath.vector4(0.25, 0.90, 1.00, 1.0)
M.C_ENERGY  = vmath.vector4(1.00, 0.72, 0.18, 1.0)
M.C_PURPLE  = vmath.vector4(0.78, 0.42, 1.00, 1.0)
M.C_HOT     = vmath.vector4(1.00, 0.949, 0.600, 1.0)

M.NAMED = {
    gold = M.C_GOLD, aqua = M.C_AQUA, coral = M.C_CORAL, green = M.C_GREEN,
    amber = M.C_AMBER, white = M.C_WHITE, purple = M.C_PURPLE,
}

local frame_col = vmath.vector4(0.114, 0.949, 1.0, 0.36)
function M.box(parent, x, y, w, h, color, sprite)
    local n = gui.new_box_node(vmath.vector3(x, y, 0), vmath.vector3(w, h, 0))
    gui.set_texture(n, M.TEX)
    gui.play_flipbook(n, sprite or "white")
    gui.set_color(n, color or M.C_WHITE)
    if sprite == "panel_rounded" then
        gui.set_slice9(n, vmath.vector4(14, 14, 14, 14))
        -- Give larger panels a thin sci-fi bezel: cyan on dark surfaces,
        -- brightened fill on colored buttons (gold PLAY, green claim, ...).
        if w >= 80 and h >= 34 then
            local c = color or M.C_WHITE
            if c.x + c.y + c.z < 1.15 then
                frame_col.x, frame_col.y, frame_col.z, frame_col.w = M.C_AQUA.x, M.C_AQUA.y, M.C_AQUA.z, 0.36
            else
                frame_col.x = math.min(1.0, c.x * 1.15 + 0.08)
                frame_col.y = math.min(1.0, c.y * 1.15 + 0.08)
                frame_col.z = math.min(1.0, c.z * 1.15 + 0.08)
                frame_col.w = 0.62
            end
            local frame = gui.new_box_node(vmath.vector3(0, 0, 0.01), vmath.vector3(w, h, 0))
            gui.set_texture(frame, M.TEX)
            gui.play_flipbook(frame, "panel_frame")
            gui.set_slice9(frame, vmath.vector4(12, 12, 12, 12))
            gui.set_color(frame, frame_col)
            gui.set_parent(frame, n, false)
        end
    end
    if parent then gui.set_parent(n, parent, false) end
    return n
end

function M.text(parent, x, y, str, scale, color, pivot)
    local n = gui.new_text_node(vmath.vector3(x, y, 0), str or "")
    gui.set_font(n, M.FONT)
    gui.set_color(n, color or M.C_WHITE)
    local s = scale or 0.65
    gui.set_scale(n, vmath.vector3(s, s, 1))
    gui.set_pivot(n, pivot or gui.PIVOT_CENTER)
    gui.set_outline(n, vmath.vector4(0.03, 0.05, 0.09, 0.9))
    if parent then gui.set_parent(n, parent, false) end
    return n
end

--- Sets the text and shrinks it when it is wider than `max_w` (GUI units).
function M.fit(node, str, scale, max_w)
    gui.set_text(node, str)
    local w = resource.get_text_metrics(gui.get_font_resource(M.FONT), str).width * scale
    local s = w > max_w and scale * max_w / w or scale
    gui.set_scale(node, vmath.vector3(s, s, 1))
end

--- Video badge of a button that shows a rewarded ad.
function M.ad_icon(button, x, y, size)
    return M.box(button, x, y or 0, size or 46, size or 46, M.C_WHITE, "icon_ad")
end

-- Multi-line text that wraps inside `width` (virtual px at scale 1).
function M.para(parent, x, y, str, scale, color, width, pivot)
    local n = M.text(parent, x, y, str, scale, color, pivot or gui.PIVOT_NW)
    gui.set_line_break(n, true)
    gui.set_size(n, vmath.vector3(width / (scale or 0.65), 400, 0))
    return n
end

local OUTLINE = vmath.vector4(0.03, 0.05, 0.09, 0.9)
local NO_OUTLINE = vmath.vector4(0, 0, 0, 0)

--- Colour of a button and its label: dark ink on bright fills, white with an outline on dark ones.
--- A white label on gold needs a thick outline and turns to mud at small sizes.
function M.paint(node, lbl, color)
    gui.set_color(node, color)
    if not lbl then return end
    local bright = color.x * 0.30 + color.y * 0.59 + color.z * 0.11 > 0.5
    gui.set_color(lbl, bright and M.C_INK or M.C_WHITE)
    gui.set_outline(lbl, bright and NO_OUTLINE or OUTLINE)
    gui.set_shadow(lbl, NO_OUTLINE)
end

function M.button(druid_inst, parent, x, y, w, h, label_str, bg_color, sprite, on_click, text_scale)
    local node = M.box(parent, x, y, w, h, bg_color or M.C_ELEV, sprite or "panel_rounded")
    local lbl = M.text(node, 0, 0, label_str, text_scale or 0.58, M.C_WHITE, gui.PIVOT_CENTER)
    M.paint(node, lbl, bg_color or M.C_ELEV)
    local btn = druid_inst:new_button(node, function()
        audio.play("ui_click", 0.5)
        if on_click then on_click() end
    end)
    return btn, node, lbl
end

-- Horizontal bar: returns holder, fill (fill scales on X from the left edge).
-- Background and fill are siblings under a transparent holder: a fill parented to
-- its background rendered underneath it (dim bars), siblings draw in order.
function M.bar(parent, x, y, w, h, color, bg_color)
    local holder = M.box(parent, x, y, 1, 1, vmath.vector4(0, 0, 0, 0))
    M.box(holder, 0, 0, w, h, bg_color or M.C_CARD)
    local fill = M.box(holder, -w * 0.5, 0, w, h, color or M.C_AQUA)
    gui.set_pivot(fill, gui.PIVOT_W)
    return holder, fill
end

local tmp_scale = vmath.vector3(1, 1, 1)
function M.set_bar(fill, pct)
    tmp_scale.x = math.max(0.001, math.min(1, pct or 0))
    tmp_scale.y = 1
    gui.set_scale(fill, tmp_scale)
end

local tmp_col = vmath.vector4()
function M.set_alpha_color(node, c, a)
    tmp_col.x, tmp_col.y, tmp_col.z, tmp_col.w = c.x, c.y, c.z, a
    gui.set_color(node, tmp_col)
end

-- Stylish portrait-orientation gate. Returns nodes; the owner toggles root.
function M.orientation_overlay(parent)
    local root = M.box(parent, 960, 540, 1920, 1080, vmath.vector4(0.010, 0.018, 0.040, 0.97))
    -- Subtle horizon glow bands so the gate still feels like the game.
    M.box(root, 0, 300, 1200, 3, vmath.vector4(0.15, 0.78, 0.85, 0.35))
    M.box(root, 0, -300, 1200, 3, vmath.vector4(0.15, 0.78, 0.85, 0.22))
    local icon = M.box(root, 0, 115, 150, 150, M.C_AQUA, "icon_rotate")
    local title = M.text(root, 0, -45, "", 0.72, M.C_WHITE)
    local hint = M.text(root, 0, -115, "", 0.40, M.C_DIM)
    gui.set_enabled(root, false)
    return { root = root, icon = icon, title = title, hint = hint }
end

function M.set_orientation_text(o, title, hint)
    gui.set_text(o.title, title or "")
    gui.set_text(o.hint, hint or "")
end

return M
