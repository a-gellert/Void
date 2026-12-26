-- Visible area in GUI units. The layout is authored for 1920 x 1080; on wider or taller
-- screens the engine keeps that box centred and `ext_x` / `ext_y` units appear on each side.
-- Corner widgets use x0..x1 / y0..y1, so phones of any shape are filled edge to edge.
local M = { ext_x = 0, ext_y = 0, x0 = 0, x1 = 1920, y0 = 0, y1 = 1080, w = 1920, h = 1080, scale = 1, rev = 0 }

--- Extents for a window size. Pure function, covered by tools/test_gameplay.lua.
function M.extents(win_w, win_h)
    if win_w <= 0 or win_h <= 0 then return 0, 0, 1 end
    local s = math.min(win_w / 1920, win_h / 1080)
    return (win_w / s - 1920) * 0.5, (win_h / s - 1080) * 0.5, s
end

function M.update(win_w, win_h)
    if win_w == M.win_w and win_h == M.win_h then return false end
    M.win_w, M.win_h = win_w, win_h
    M.ext_x, M.ext_y, M.scale = M.extents(win_w, win_h)
    M.x0, M.x1 = -M.ext_x, 1920 + M.ext_x
    M.y0, M.y1 = -M.ext_y, 1080 + M.ext_y
    M.w, M.h = M.x1 - M.x0, M.y1 - M.y0
    M.rev = M.rev + 1 -- screens compare it to know when to lay out again
    return true
end

--- Input position (stretched to 1920 x 1080 by the engine) -> GUI units.
function M.from_action(ax, ay)
    return ax / 1920 * M.w + M.x0, ay / 1080 * M.h + M.y0
end

return M
