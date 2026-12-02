-- Convoy Intercept: destroy enemy Syndicate freighters and their escorts
-- before the cargo reaches the extraction jump gate at the end of the route.
local math3d = require("modules.math3d")
local flight_physics = require("modules.flight_physics")
local pool_manager = require("modules.pool_manager")
local audio = require("modules.audio")

local M = {}

local function spawn_freighter(match, api)
    local start = match.path[1]
    local fwd = math3d.normalize_or_default(match.path[2] - start)
    local diff = match.cfg.difficulty or 3
    local speed = (match.cfg.params and match.cfg.params.speed) or 5.2
    local hp_mult = 0.72 + 0.08 * diff
    local f = api.spawn_ship({
        team = 2, ship_id = "freighter", tier = 1, ai = "freighter", is_vip = true, respawn = false,
        pos = vmath.vector3(start.x, start.y, start.z), forward = fwd, speed = speed,
        hp_mult = hp_mult, name = "CARGO", display_name = "SYNDICATE CARGO",
    })
    match.vip = f
    match.wp = 2
    if f then
        pool_manager.spawn_shockwave(f.pos, 1.0, 0.45, 0.20, 28.0, 0.65)
        -- Spawn fresh drone escort around the newly arrived freighter
        for i = 1, 3 do
            if api.free_slots() > 2 then
                local a = i * 2.1
                local off = vmath.vector3(math.cos(a) * 26, 8, math.sin(a) * 26)
                api.spawn_drone("drone", f.pos + off, 2)
            end
        end
    end
end

function M.setup(match, api)
    local path = match.layout.escort_path
    if not path or #path < 2 then
        path = { { -190, 10, 160 }, { -70, 25, 40 }, { 70, -10, -70 }, { 195, 10, -165 } }
    end
    local keep = {}
    for _, p in ipairs(path) do keep[#keep + 1] = p end
    for i = 1, #path - 1 do
        local a, b = path[i], path[i + 1]
        for k = 1, 6 do
            local t = k / 7
            keep[#keep + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
        end
    end
    api.build_environment({ keepout = keep, keep_r = 30 })

    match.path = {}
    local total = 0
    for i, p in ipairs(path) do
        match.path[i] = vmath.vector3(p[1], p[2], p[3])
        if i > 1 then total = total + vmath.length(match.path[i] - match.path[i - 1]) end
    end
    match.path_len = total
    match.convoys_total = (match.cfg.params and match.cfg.params.convoys) or 2
    match.convoys_destroyed = 0
    match.next_convoy_timer = 0

    local exit_pos = match.path[#match.path]
    local exit_dir = math3d.normalize_or_default(exit_pos - match.path[#match.path - 1])
    pool_manager.show_ring(pool_manager.get_ring_slot(1), exit_pos, exit_dir, 1.0, 0.36, 0.24, 0.95, 1.8)

    local start = match.path[1]
    local fwd = math3d.normalize_or_default(match.path[2] - start)
    match.cfg.player_pos = match.path[math.min(#match.path, 3)] + vmath.vector3(0, 18, 55)
    match.cfg.player_fwd = math3d.normalize_or_default(start - match.cfg.player_pos, -fwd)
    api.spawn_player()
    api.spawn_pilots(1, match.cfg.allies or 2)
    api.spawn_pilots(2, (match.cfg.params and match.cfg.params.escorts) or 2)
    spawn_freighter(match, api)

    match.score_kind = "kills"
    match.score = { 0, 0 }
    api.hint("hint_intercept", 6.0)
end

function M.update(match, api, dt)
    if match.next_convoy_timer > 0 then
        match.next_convoy_timer = match.next_convoy_timer - dt
        if match.next_convoy_timer <= 0 then
            spawn_freighter(match, api)
            api.banner("convoy_next", "coral", match.convoys_destroyed + 1, 2.2)
            audio.play("wave", 0.65)
        end
    end

    local v = match.vip
    if v and v.alive then
        local wp = match.path[match.wp]
        if math3d.vec_dist_sq(v.pos, wp) < 16 * 16 then
            match.wp = match.wp + 1
            if match.wp > #match.path then
                api.banner("convoy_escaped", "coral", nil, 2.5)
                api.finish(false)
                return
            end
            wp = match.path[match.wp]
        end
        flight_physics.update_scripted(v, wp - v.pos, dt)
        go.set_position(v.pos, v.pool_slot.id)
        go.set_rotation(v.rot, v.pool_slot.id)

        local pct = (v.hull + v.shield) / math.max(1, v.max_hull + v.max_shield)
        match.boss_bar = { key = "intercept_bar", pct = pct }
        match.waypoints[1] = v.pos
    else
        match.boss_bar = nil
        match.waypoints[1] = nil
    end

    api.set_objective("obj_intercept", match.convoys_destroyed, match.convoys_total,
        match.convoys_destroyed / math.max(1, match.convoys_total))
end

function M.on_kill(match, api, victim)
    if victim == match.vip then
        match.convoys_destroyed = match.convoys_destroyed + 1
        match.score[1] = match.convoys_destroyed
        audio.play("objective", 0.7)
        if match.convoys_destroyed >= match.convoys_total then
            api.banner("intercept_done", "gold", nil, 2.4)
            api.finish(true)
        else
            match.next_convoy_timer = 3.0
        end
    end
end

function M.on_finish()
    pool_manager.hide_ring(pool_manager.get_ring_slot(1))
end

return M
