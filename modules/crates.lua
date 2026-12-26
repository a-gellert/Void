-- Supply crates: where they drift, what falls out of a wreck, what a crate gives.
-- Pure Lua, no engine calls: tools/test_gameplay.lua runs it as is.
local M = {}

M.SCATTER = 6          -- extra crates per arena on top of the 2-4 fixed ones
M.DROP_LIFE = 16.0     -- seconds before a dropped crate fades out
M.BLINK = 4.0          -- the last seconds are shown by blinking
M.REPAIR_PCT = 0.40
M.OVERCHARGE_TIME = 10.0
M.OVERCHARGE_RATE = 1.35

-- Chance that a wreck leaves a crate, by victim kind.
M.DROP_CHANCE = { drone = 0.16, kamikaze = 0.16, pilot = 0.42, ace = 1.0 }

local function lcg(seed)
    local s = math.floor(math.abs(seed or 1)) % 2147483646 + 1
    return function()
        s = (s * 16807) % 2147483647
        return s / 2147483647
    end
end
M.lcg = lcg

local function clear_of(x, y, z, r, obstacles, taken)
    for i = 1, #obstacles do
        local o = obstacles[i]
        -- Tori are treated as a solid ball: a crate never hides inside a ring.
        local reach = (o.kind == "torus") and (o.major_r + o.minor_r) or o.r -- boxes carry a bounding ball
        local dx, dy, dz = x - o.x, y - o.y, z - o.z
        local lim = reach + r
        if dx * dx + dy * dy + dz * dz < lim * lim then return false end
    end
    for i = 1, #taken do
        local t = taken[i]
        local dx, dy, dz = x - t.x, y - t.y, z - t.z
        if dx * dx + dy * dy + dz * dz < 70 * 70 then return false end
    end
    return true
end

--- Seeded crate positions in the flyable shell: { x, y, z, kind }. The same arena
--- always gets the same crates; `taken` are points to keep 70 m away from.
function M.scatter(seed, count, obstacles, taken)
    local rnd = lcg(seed)
    local out, used = {}, {}
    for i = 1, #taken do used[i] = taken[i] end
    local guard = 0
    while #out < count and guard < 600 do
        guard = guard + 1
        local d = 70 + rnd() * 210
        local a = rnd() * math.pi * 2
        local h = (rnd() * 2 - 1) * 0.34
        local flat = math.sqrt(1 - h * h)
        local x, y, z = math.cos(a) * flat * d, h * d, math.sin(a) * flat * d
        if clear_of(x, y, z, 11, obstacles, used) then
            local n = #out
            local kind = (n % 6 == 5) and "overcharge" or ((n % 2 == 0) and "repair" or "charge")
            local c = { x = x, y = y, z = z, kind = kind, radius = 7.0, respawn = 26.0 }
            out[n + 1] = c
            used[#used + 1] = c
        end
    end
    return out
end

--- What a wreck leaves behind, or nil. `roll` and `pick` are 0..1 numbers,
--- hull_pct is the player's hull: a battered ship is offered repairs first.
function M.drop_kind(victim, hull_pct, roll, pick)
    local chance = M.DROP_CHANCE[victim] or 0
    if roll >= chance then return nil end
    if victim == "ace" then return (hull_pct < 0.5) and "repair" or "overcharge" end
    if pick > 0.90 then return "overcharge" end
    local repair = (hull_pct < 0.35) and 0.80 or ((hull_pct < 0.75) and 0.55 or 0.25)
    return (pick < repair) and "repair" or "charge"
end

--- Can this ship use the crate right now? A full ship flies past and leaves it for later.
function M.can_use(kind, s)
    if kind == "repair" then return s.hull < s.max_hull * 0.99 end
    if kind == "overcharge" then return true end
    return s.shield < s.max_shield * 0.99 or s.energy < s.max_energy or s.missiles < s.missiles_max
        or s.dash_cd > 0 or s.mod1_cd > 0 or s.mod2_cd > 0
end

function M.apply(kind, s)
    if kind == "repair" then
        s.hull = math.min(s.max_hull, s.hull + s.max_hull * M.REPAIR_PCT)
    elseif kind == "overcharge" then
        s.overcharge_timer = M.OVERCHARGE_TIME
        s.energy = s.max_energy
    else
        s.shield = s.max_shield
        s.shield_regen_delay = 0
        s.dash_cd, s.mod1_cd, s.mod2_cd = 0, 0, 0
        s.energy = s.max_energy
        s.missiles = s.missiles_max
    end
end

return M
