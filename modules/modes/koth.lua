-- Anomaly Hold (King of the Hill): contest a shifting high-energy Rift Anomaly.
-- Pilots inside the Anomaly gain Overcharge (+25% fire rate, +60% energy regen).
local math3d = require("modules.math3d")
local pool_manager = require("modules.pool_manager")
local audio = require("modules.audio")

local M = {}

local C_NEUTRAL = vmath.vector4(1.0, 0.85, 0.25, 1.0)
local C_T1 = vmath.vector4(0.0, 0.9, 1.0, 1.0)
local C_T2 = vmath.vector4(1.0, 0.25, 0.2, 1.0)
local tmp = vmath.vector4()
local SCORE_RATE = 3.2
local SHIFT_INTERVAL = 38.0
local ZONE_RADIUS = 32.0

local function tint(b, c, a)
    go.set(b.slot.mesh, "tint", c)
    tmp.x, tmp.y, tmp.z, tmp.w = c.x, c.y, c.z, a
    go.set(b.slot.zone, "tint", tmp)
end

local function move_anomaly(match, idx)
    local pt = match.anomaly_pts[idx]
    local b = match.beacons[1]
    b.pos.x, b.pos.y, b.pos.z = pt[1], pt[2], pt[3]
    b.owner = 0
    b.capture = 0
    b.contested = false
    go.set_position(b.pos, b.slot.id)
    pool_manager.show_ring(pool_manager.get_ring_slot(1), b.pos, vmath.vector3(0, 1, 0), 0.35, 0.95, 1.0, 0.65, 2.2)
    pool_manager.spawn_shockwave(b.pos, 0.35, 0.95, 1.0, ZONE_RADIUS * 1.4, 0.65)
end

function M.setup(match, api)
    api.build_environment()
    local pts = {}
    for _, b in ipairs(match.layout.beacons or {}) do
        pts[#pts + 1] = { b.x, b.y, b.z }
    end
    if #pts < 3 then
        pts = { { 0, 25, 0 }, { -120, 15, 65 }, { 120, -15, -65 } }
    end
    match.anomaly_pts = pts
    match.anomaly_idx = 1
    match.shift_timer = SHIFT_INTERVAL

    local bs = pool_manager.get_beacon_slot(1)
    msg.post(bs.mesh, "enable")
    msg.post(bs.zone, "enable")
    go.set_scale(vmath.vector3(1.35, 1.35, 1.35), bs.id)
    local b = {
        id = "RIFT", pos = vmath.vector3(pts[1][1], pts[1][2], pts[1][3]),
        radius = ZONE_RADIUS, owner = 0, capture = 0, slot = bs, contested = false,
    }
    match.beacons = { b }
    move_anomaly(match, 1)
    tint(b, C_NEUTRAL, 0.18)

    api.spawn_player()
    api.spawn_pilots(1, match.cfg.allies or 3)
    api.spawn_pilots(2, match.cfg.enemies or 4)
    match.score_kind = "percent"
    match.score_target = (match.cfg.params and match.cfg.params.target_score) or 100
    api.hint("hint_koth", 6.0)
end

function M.update(match, api, dt)
    local b = match.beacons[1]
    if not b then return end

    match.shift_timer = match.shift_timer - dt
    if match.shift_timer <= 0 then
        match.shift_timer = SHIFT_INTERVAL
        match.anomaly_idx = (match.anomaly_idx % #match.anomaly_pts) + 1
        move_anomaly(match, match.anomaly_idx)
        api.banner("anomaly_shifted", "aqua", nil, 2.0)
        audio.play("objective", 0.6)
    end

    local t1, t2 = 0, 0
    local r_sq = b.radius * b.radius
    local p = match.player
    for i = 1, #match.ships do
        local s = match.ships[i]
        if s.alive then
            local inside = math3d.vec_dist_sq(s.pos, b.pos) <= r_sq
            s.zone_rate_mult = inside and 1.25 or 1.0
            s.zone_energy_mult = inside and 1.60 or 1.0
            if inside and (s.ai == "pilot" or s.is_player) then
                if s.team == 1 then t1 = t1 + (s.is_player and 1.5 or 1.0) else t2 = t2 + 1.0 end
            end
        end
    end

    b.contested = t1 > 0 and t2 > 0
    b.player_inside = p and p.alive and math3d.vec_dist_sq(p.pos, b.pos) <= r_sq
    local diff = t1 - t2
    local prev_owner = b.owner
    if diff ~= 0 then
        b.capture = math3d.clamp(b.capture + diff * 32.0 * dt, -100, 100)
        if b.capture >= 60 then b.owner = 1
        elseif b.capture <= -60 then b.owner = 2
        elseif math.abs(b.capture) < 20 then b.owner = 0 end
    end
    if b.owner ~= prev_owner then
        if b.owner == 1 then
            api.banner("anomaly_captured", "aqua", nil, 1.6)
            audio.play("objective", 0.55)
            if b.player_inside then api.track("beacons", 1) end
        elseif b.owner == 2 then
            api.banner("anomaly_lost", "coral", nil, 1.6)
            audio.play("alarm", 0.4)
        end
    end

    local pulse = 0.14 + (b.contested and 0.12 * math.abs(math.sin(match.time_elapsed * 9)) or 0)
    if b.owner == 1 then
        match.score[1] = match.score[1] + SCORE_RATE * dt
        tint(b, C_T1, pulse + 0.05)
        pool_manager.show_ring(pool_manager.get_ring_slot(1), b.pos, vmath.vector3(0, 1, 0), 0.1, 0.9, 1.0, 0.75, 2.2)
    elseif b.owner == 2 then
        match.score[2] = match.score[2] + SCORE_RATE * dt
        tint(b, C_T2, pulse + 0.05)
        pool_manager.show_ring(pool_manager.get_ring_slot(1), b.pos, vmath.vector3(0, 1, 0), 1.0, 0.25, 0.25, 0.75, 2.2)
    else
        tint(b, C_NEUTRAL, pulse + 0.04)
    end

    match.waypoints[1] = b.pos
    api.set_objective("obj_koth", math.floor(match.score[1]), math.ceil(match.shift_timer), match.score[1] / 100)
    if match.score[1] >= 100 then
        match.score[1] = 100; api.finish(true)
    elseif match.score[2] >= 100 then
        match.score[2] = 100; api.finish(false)
    end
end

function M.on_timeout(match)
    return match.score[1] >= match.score[2]
end

function M.on_finish(match)
    pool_manager.hide_ring(pool_manager.get_ring_slot(1))
    for i = 1, #match.ships do
        match.ships[i].zone_rate_mult = 1.0
        match.ships[i].zone_energy_mult = 1.0
    end
end

return M
