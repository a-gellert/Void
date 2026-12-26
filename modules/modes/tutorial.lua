-- First Flight: scripted 3-step tutorial.
--  Intro: 3 s of free flight, then target drones appear ahead.
--  1 shoot 4 target drones   2 lock + missile 2 targets   3 evade/modules vs 3 live pirate drones
local math3d = require("modules.math3d")
local audio = require("modules.audio")

local M = {}

local INTRO_TIME = 3.0
local INTRO_PATH = { { 0, 8, 175 }, { 0, 8, 115 }, { 0, 8, 55 } }

local STAGES = {
    { key = "tut_fire" },
    { key = "tut_missile" },
    { key = "tut_evade" },
}

local function spawn_targets(match, api, n, kind, center)
    match.targets_left = 0
    for i = 1, n do
        local a = (i / n) * math.pi * 2
        local pos = center + vmath.vector3(math.cos(a) * 30, math.sin(a * 2) * 10, math.sin(a) * 30)
        local d = api.spawn_drone(kind == "dummy" and "drone" or kind, pos, 2)
        if d then
            if kind == "dummy" then
                d.ai = "dummy"
                d.anchor = center
                d.has_weapon = false
                d.max_hull, d.hull = 30, 30
            else
                d.dmg_mult = 0.35
            end
            match.targets_left = match.targets_left + 1
        end
    end
end

local function enter_stage(match, api, n)
    match.stage = n
    local st = STAGES[n]
    if not st then
        api.banner("tut_complete", "gold", nil, 2.5)
        api.finish(true)
        return
    end
    api.hint(st.key, 999)
    audio.play("objective", 0.6)
    local p = match.player
    local ahead = p and (p.pos + p.forward * 120) or vmath.vector3(0, 0, 0)
    ahead.y = math3d.clamp(ahead.y, -40, 40)
    if n == 1 then
        spawn_targets(match, api, 4, "dummy", ahead)
    elseif n == 2 then
        spawn_targets(match, api, 2, "dummy", ahead)
        p.missiles = p.missiles_max
    elseif n == 3 then
        spawn_targets(match, api, 3, "drone", ahead)
    end
end

function M.setup(match, api)
    match.stage = 0
    match.intro_timer = INTRO_TIME
    api.build_environment({ keepout = INTRO_PATH, keep_r = 30, no_hollow = true, no_scatter = true })
    match.cfg.player_pos = vmath.vector3(0, 8, 175)
    match.cfg.player_fwd = vmath.vector3(0, 0, -1)
    api.spawn_player()
    match.score_kind = "none"
end

function M.update(match, api, dt)
    local s = match.stage
    if s == 0 then
        -- Let the player fly straight for a moment before the first targets show up.
        match.waypoints[1] = nil
        match.intro_timer = (match.intro_timer or 0) - dt
        if match.intro_timer <= 0 then enter_stage(match, api, 1) end
        return
    end
    match.waypoints[1] = nil
    if (match.targets_left or 0) <= 0 then enter_stage(match, api, s + 1) end
    api.set_objective("obj_tutorial", math.min(#STAGES, match.stage or 1), #STAGES, ((match.stage or 1) - 1) / #STAGES)
end

function M.on_kill(match, api, victim)
    if victim.team == 2 then
        match.targets_left = (match.targets_left or 1) - 1
    end
end

function M.on_timeout()
    return false
end

return M
