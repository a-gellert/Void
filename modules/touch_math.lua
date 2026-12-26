-- Touch control rules without the engine: stick, button fan, turn helpers.
-- Units are GUI units (1080 per screen height). tools/test_gameplay.lua covers it.
local M = {}

M.STICK_R = 120.0
M.STICK_DEAD = 0.07
M.SWIPE_RAD = 0.0026       -- aim rotation per unit of finger travel (x sensitivity)
M.TAP_TIME = 0.22          -- a shorter press is a tap
M.TAP_MOVE = 26.0
M.LOCK_RADIUS = 300.0
M.BRAKE_ANGLE = math.rad(34)

--- Stick deflection for a finger at (x, y). The base is dragged along when the finger
--- leaves the ring, so the thumb never runs out of travel.
--- Returns steer_x, steer_y (-1..1), base_x, base_y.
function M.stick(base_x, base_y, x, y)
    local dx, dy = x - base_x, y - base_y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > M.STICK_R then
        local over = (d - M.STICK_R) / d
        base_x, base_y = base_x + dx * over, base_y + dy * over
        dx, dy = x - base_x, y - base_y
        d = M.STICK_R
    end
    local n = d / M.STICK_R
    if n <= M.STICK_DEAD then return 0, 0, base_x, base_y end
    -- The response curve (soft centre) is applied later, in match_controller.update_aim.
    local s = (n - M.STICK_DEAD) / (1 - M.STICK_DEAD)
    return dx / d * s, dy / d * s, base_x, base_y
end

--- Where the idle stick waits: above the resting thumb, mirrored for left-handed players.
function M.stick_rest(x0, x1, y0, lefty)
    return lefty and (x1 - 270) or (x0 + 270), y0 + 250
end

function M.is_tap(time, dx, dy)
    return time <= M.TAP_TIME and dx * dx + dy * dy <= M.TAP_MOVE * M.TAP_MOVE
end

-- Thumb fan around the fire button. Offsets from the screen corner.
local FAN = {
    fire    = { x = 205, y = 215, size = 226 },
    missile = { x = 432, y = 178, size = 158 },
    boost   = { x = 388, y = 366, size = 164 },
    dash    = { x = 206, y = 446, size = 158 },
    mod1    = { x = 592, y = 330, size = 146 },
    mod2    = { x = 520, y = 512, size = 146 },
}
M.FAN = FAN

--- Button centres for a screen whose visible range is x0..x1. `scale` is the size
--- setting, `lefty` mirrors the fan to the left thumb.
function M.fan(x0, x1, y0, scale, lefty)
    local out = {}
    for id, b in pairs(FAN) do
        out[id] = {
            x = lefty and (x0 + b.x * scale) or (x1 - b.x * scale),
            y = y0 + b.y * scale,
            size = b.size * scale,
        }
    end
    return out
end

--- Slows the stick near the target: 1 far away, `floor` when dead on.
function M.friction(angle, floor)
    local lim = math.rad(9)
    if angle >= lim then return 1 end
    return floor + (1 - floor) * (angle / lim)
end

--- Brake for the player in a hard turn: the hull turns faster at low speed.
function M.auto_brake(angle, stick_mag, boosting)
    return not boosting and stick_mag > 0.75 and angle > M.BRAKE_ANGLE
end

return M
