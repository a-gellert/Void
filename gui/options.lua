-- Settings grid shared by the pause panel and the main menu: two columns of buttons.
local ui = require("gui.ui_helper")
local i18n = require("modules.i18n")
local progress = require("modules.progress")
local audio = require("modules.audio")
local input_state = require("modules.input_state")
local web_overlay = require("modules.web_overlay")

local M = {}

local SENS = { 0.6, 0.8, 1.0, 1.25, 1.5 }
local SIZE_KEY = { "size_s", "size_m", "size_l" }

local function on_off(v) return i18n.t(v and "on" or "off") end

local ITEMS = {
    { text = function(s) return i18n.t("sound") .. ": " .. on_off(not s.muted) end,
        change = function(s) s.muted = not s.muted; audio.set_muted(s.muted) end },
    { text = function(s) return i18n.t("autofire") .. ": " .. on_off(s.autofire) end,
        change = function(s) s.autofire = not s.autofire end },
    { text = function(s) return i18n.t("sensitivity") .. string.format(": %.2fx", s.sensitivity or 1) end,
        change = function(s)
            local idx = 3
            for i, v in ipairs(SENS) do if math.abs(v - (s.sensitivity or 1)) < 0.01 then idx = i end end
            s.sensitivity = SENS[idx % #SENS + 1]
        end },
    { text = function(s) return i18n.t("invert_y") .. ": " .. on_off(s.invert_y) end,
        change = function(s) s.invert_y = not s.invert_y end },
    { text = function() return i18n.t("language") .. ": " .. string.upper(i18n.get_language()) end,
        change = function(s) s.language = i18n.cycle_language() end },
    { text = function() return i18n.t("fullscreen") end, only = "desktop", change = function() web_overlay.toggle_fullscreen() end },
    { text = function(s) return i18n.t("btn_size") .. ": " .. i18n.t(SIZE_KEY[s.btn_size or 2] or "size_m") end, only = "touch",
        change = function(s) s.btn_size = (s.btn_size or 2) % 3 + 1 end },
    { text = function(s) return i18n.t("left_handed") .. ": " .. on_off(s.lefty) end, only = "touch",
        change = function(s) s.lefty = not s.lefty end },
}

--- Buttons 570 x 100 in two columns, the first row at `y`. `changed` runs after every edit.
function M.build(druid, parent, y, changed)
    local list = { y = y }
    for i, item in ipairs(ITEMS) do
        local _, n, l = ui.button(druid, parent, 0, 0, 570, 100, "", ui.C_ELEV, "panel_rounded", function()
            item.change(progress.settings())
            progress.save()
            changed()
        end, 0.56)
        list[i] = { node = n, lbl = l, item = item }
    end
    return list
end

--- Texts and positions. Returns the number of filled cells, so the owner can place its own
--- button in the next one.
function M.refresh(list)
    local touch = input_state.device == "touch"
    local s = progress.settings()
    local cell = 0
    for _, o in ipairs(list) do
        local only = o.item.only
        local on = not only or (only == "touch") == touch
        if only == "desktop" and not html5 then on = false end
        gui.set_enabled(o.node, on)
        if on then
            gui.set_position(o.node, vmath.vector3(cell % 2 == 0 and -295 or 295, list.y - math.floor(cell / 2) * 115, 0))
            ui.fit(o.lbl, o.item.text(s), 0.56, 530)
            cell = cell + 1
        end
    end
    return cell
end

return M
