-- Automated checks (tools/web_smoke.js): publishes the game state to window.__game and,
-- in debug and --bench builds only, runs the commands queued in window.__cmd. Players never reach it:
-- without window.__smoke the module does nothing.
local M = { buttons = {} }

local on, debug_build = false, false
local timer_left = 0

function M.init()
    on = false
    if not (html5 and html5.run) then return end
    local ok, res = pcall(html5.run, "window.__smoke ? '1' : '0'")
    on = ok and res == "1"
    -- tools/build.py --bench: a release engine that still takes commands, never uploaded.
    debug_build = sys.get_engine_info().is_debug or sys.get_config_int("void.bench", 0) == 1
end

function M.enabled() return on end

--- Screens report where their buttons are: { name = { x, y } } in canvas pixels.
function M.set_button(name, x, y)
    if on then M.buttons[name] = { x = x, y = y } end
end

function M.clear_buttons()
    if on then M.buttons = {} end
end

--- `collect` returns the table to publish, `run` executes one command string.
function M.update(dt, collect, run)
    if not on then return end
    timer_left = timer_left - dt
    if timer_left > 0 then return end
    timer_left = 0.15
    local state = collect()
    state.buttons = M.buttons
    pcall(html5.run, "window.__game=" .. json.encode(state))
    if not debug_build then return end
    local ok, cmd = pcall(html5.run, "(window.__cmd && window.__cmd.length) ? window.__cmd.shift() : ''")
    if ok and cmd and cmd ~= "" then run(cmd) end
end

return M
