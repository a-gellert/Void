-- The arena around the fight: places the plan of modules/arena_layout.lua into the pools and
-- keeps it alive — spinning rocks, orbits, barges, gravity, lava heat, bursting spores, jump gates, sky.
local arenas_db = require("data.arenas_db")
local layout = require("modules.arena_layout")
local pool_manager = require("modules.pool_manager")
local flight_physics = require("modules.flight_physics")
local combat_manager = require("modules.combat_manager")
local camera_rig = require("modules.camera_rig")
local crates = require("modules.crates")
local audio = require("modules.audio")

local M = {}

local SPORE_HULL = 34
local SPORE_BLAST_R = 34
local SPORE_BLAST = 78
local SPORE_RESPAWN = 24
local BURN_STEP = 0.25
-- Modes with a fixed route: rocks and barges stand still there, spores are removed.
local CALM_MODES = { race = true, tutorial = true, escort = true, intercept = true }

local tmp_pos, tmp_scale = vmath.vector3(), vmath.vector3(1, 1, 1)
local spin_axis = vmath.vector3(0, 1, 0)

-- ========================================================================= SKY
local SKY_PARTS = { "planets", "planet_giant", "planet_rings", "sun", "shards", "galaxy", "star" }
local SKY_DEFAULT = { planets = true, planet_giant = true, planet_rings = true, sun = true }

local function color4(c, w) return vmath.vector4(c[1], c[2], c[3], w or 1) end

--- Paints the sky of a theme. Shared by battles and the hangar.
function M.apply_sky(th)
    msg.post("@render:", "clear_color", { color = color4(th.clear) })
    go.set("/star_dome#mesh", "tint", color4(th.stars, th.stars[4]))
    go.set("/star_dome#nebula", "tint", color4(th.nebula, th.nebula_alpha or 0.55))
    local n2 = th.nebula2 or th.nebula
    go.set("/star_dome#nebula", "tint2", color4(n2, th.nebula2 and (th.nebula2[4] or 0.8) or 0))
    local sh = th.clouds or { 1, 1, 0, 1 }
    go.set("/star_dome#nebula", "shape", vmath.vector4(sh[1], sh[2], sh[3], sh[4]))
    local sky = th.sky or SKY_DEFAULT
    for _, part in ipairs(SKY_PARTS) do
        msg.post("/star_dome#" .. part, sky[part] and "enable" or "disable")
    end
    local pl = th.planet
    go.set("/star_dome#planets", "tint", color4(pl))
    go.set("/star_dome#planet_giant", "tint", color4(pl))
    go.set("/star_dome#planet_giant", "body", color4(pl, 0.78))
    go.set("/star_dome#planets", "body", color4(n2, 0.62))
    go.set("/star_dome#planet_rings", "tint", vmath.vector4(
        math.min(1.0, pl[1] * 1.08), math.min(1.0, pl[2] * 1.08), math.min(1.0, pl[3] * 1.08), 0.9))
    go.set("/star_dome#sun", "tint", color4(th.sun or { 1.40, 1.25, 0.95 }))
    if sky.shards then
        go.set("/star_dome#shards", "rock", vmath.vector4(th.rock[1] * 0.62, th.rock[2] * 0.62, th.rock[3] * 0.70, 0.9))
        go.set("/star_dome#shards", "rock2", vmath.vector4(th.rock2[1] * 0.62, th.rock2[2] * 0.62, th.rock2[3] * 0.70, 1.3))
        go.set("/star_dome#shards", "glow", color4(th.glow, 0.022))
    end
    if sky.galaxy then
        go.set("/star_dome#galaxy", "tint", color4(sky.galaxy, 0.95))
        go.set("/star_dome#galaxy", "glow", color4(n2, 0))
        go.set("/star_dome#galaxy", "shape", vmath.vector4(0.0, 3.4, 0, 2))
    end
    if sky.star then
        go.set("/star_dome#star", "tint", color4(sky.star, 1))
        go.set("/star_dome#star", "glow", color4(sky.star_edge or th.nebula, 2))
        go.set("/star_dome#star", "shape", vmath.vector4(0.46, 0, 0, 0))
    end
end

-- Whole-sky tilt: the same planets hang in another place of every arena.
local function sky_rotation(match, t)
    local rot = vmath.quat_rotation_y((match.base_sky_rot or 0) + t * 0.004)
    if match.sky_tilt then rot = match.sky_tilt * rot end
    return rot
end

function M.apply_theme(match, theme_id)
    local th = arenas_db.THEMES[theme_id] or arenas_db.THEMES.ion
    match.theme = th
    M.apply_sky(th)
    match.base_sky_rot = th.sky_rot or 0
    match.sky_tilt = th.sky_tilt and (vmath.quat_rotation_z(th.sky_tilt[2] or 0) * vmath.quat_rotation_x(th.sky_tilt[1] or 0)) or nil
    go.set_rotation(sky_rotation(match, 0), "/star_dome")
    pool_manager.set_dust_color(th.dust[1], th.dust[2], th.dust[3])
end

-- ======================================================================= BUILD
local function place(match, it, rock_i, mark_i)
    local mark = layout.LANDMARKS[it.model]
    local slot = mark and pool_manager.get_landmark_slot(mark_i) or pool_manager.get_asteroid_slot(rock_i)
    if not slot or not slot.urls[it.model] then return nil end
    it.slot, it.id = slot, slot.id
    msg.post(slot.urls[it.model], "enable")
    pool_manager.paint_environment(slot, it.model, match.theme, it.seed, it.look)
    go.set_position(vmath.vector3(it.x, it.y, it.z), slot.id)
    go.set_rotation(vmath.quat(it.qx, it.qy, it.qz, it.qw), slot.id)
    go.set_scale(vmath.vector3(it.scale, it.scale, it.scale), slot.id)
    return slot
end

local function add_spore(match, api, it)
    it.burst_cd = nil
    it.target = api.add_structure({
        kind = "spore", team = 0, hazard = true, targetable = false, item = it,
        pos = vmath.vector3(it.x, it.y, it.z), radius = it.scale * 1.25, hull = SPORE_HULL, max_hull = SPORE_HULL, name = "SPORE",
    })
end

local function build_pickups(match, L, opts)
    match.pickups = {}
    if opts.no_pickups then return end
    local obstacles = match.arena.obstacles
    local function add(pk)
        local slot = pool_manager.get_pickup_slot(#match.pickups + 1)
        if not slot then return end
        local pos = vmath.vector3(pk.x, pk.y, pk.z)
        go.set_position(pos, slot.id)
        pool_manager.configure_pickup_visual(slot, pk.kind, true)
        match.pickups[#match.pickups + 1] = {
            kind = pk.kind, pos = pos, home_pos = vmath.vector3(pk.x, pk.y, pk.z),
            radius = pk.radius, respawn = pk.respawn or 18.0,
            active = true, respawn_timer = 0, slot = slot,
        }
    end
    local taken = {}
    for _, pk in ipairs(L.pickups or {}) do
        add(pk)
        taken[#taken + 1] = pk
    end
    if not opts.no_scatter then
        for _, b in ipairs(L.beacons or {}) do taken[#taken + 1] = b end
        for _, f in ipairs(L.fields or {}) do if f.core then taken[#taken + 1] = f end end
        for _, c in ipairs(crates.scatter(#obstacles * 131 + #taken, crates.SCATTER, obstacles, taken)) do add(c) end
    end
    -- Slots for crates that fall out of wrecks.
    for i = #match.pickups + 1, pool_manager.PICKUP_POOL do
        match.pickups[i] = {
            kind = "charge", pos = vmath.vector3(0, -5000, 0), radius = 7.0, is_drop = true, life = 0,
            active = false, respawn_timer = 0, slot = pool_manager.get_pickup_slot(i),
        }
    end
end

--- Places the arena. opts: see arena_layout.plan, plus no_pickups and no_scatter.
function M.build(match, api, opts)
    opts = opts or {}
    opts.calm = CALM_MODES[match.mode]
    local L = match.layout
    local plan = layout.plan(L, opts)
    match.arena = plan
    plan.burns = {}
    local rock_i, mark_i = 1, 1
    plan.spins, plan.orbits = {}, {}
    for _, it in ipairs(plan.items) do
        if place(match, it, rock_i, mark_i) then
            if layout.LANDMARKS[it.model] then mark_i = mark_i + 1 else rock_i = rock_i + 1 end
            if it.spin then plan.spins[#plan.spins + 1] = it end
            if it.orbit then plan.orbits[#plan.orbits + 1] = it end
            if it.model == "spore" then add_spore(match, api, it) end
        end
    end
    build_pickups(match, L, opts)
    flight_physics.set_obstacles(plan.obstacles)
    return plan.obstacles
end

-- ====================================================================== SPORES
local function burst(match, it, killer)
    local pos = it.target.pos
    local g = match.theme.glow
    msg.post(it.slot.urls.spore, "disable")
    pool_manager.spawn_explosion(pos, 9.0, true)
    pool_manager.spawn_vfx(pos, g[1], g[2], g[3], 26.0, 0.45)
    pool_manager.spawn_shockwave(pos, g[1], g[2], g[3], SPORE_BLAST_R, 0.5)
    audio.play("explosion", 0.7, 0.85)
    it.respawn = SPORE_RESPAWN
    for i = 1, #match.ships do
        local s = match.ships[i]
        if s.alive then
            local dx, dy, dz = s.pos.x - pos.x, s.pos.y - pos.y, s.pos.z - pos.z
            local d = math.sqrt(dx * dx + dy * dy + dz * dz) - s.radius
            if d < SPORE_BLAST_R then
                local k = 1 - math.max(0, d) / SPORE_BLAST_R
                -- Your own spore hurts less: a mistake should sting, not kill.
                local mine = killer and killer.team == s.team
                combat_manager.apply_damage(s, SPORE_BLAST * (0.35 + 0.65 * k) * (mine and 0.35 or 1), "explosion", (killer and not mine) and killer or nil)
                if s.is_player then camera_rig.add_shake(0.55 * k) end
            end
        end
    end
    -- Neighbours catch fire a moment later: a chain runs through the cluster.
    for _, o in ipairs(match.arena.spores) do
        if o ~= it and o.target and o.target.alive and not o.burst_cd then
            local dx, dy, dz = o.x - it.x, o.y - it.y, o.z - it.z
            local reach = SPORE_BLAST_R + 6
            if dx * dx + dy * dy + dz * dz < reach * reach then
                o.burst_cd, o.burst_by = 0.22, killer
            end
        end
    end
end

--- Called when a hazard structure is shot down.
function M.on_hazard_killed(match, s, killer)
    if s.item then burst(match, s.item, killer) end
end

local function update_spores(match, dt)
    local spores = match.arena.spores
    for i = 1, #spores do
        local it = spores[i]
        local t = it.target
        if t and t.alive then
            if it.burst_cd then
                it.burst_cd = it.burst_cd - dt
                if it.burst_cd <= 0 then
                    it.burst_cd = nil
                    t.alive = false
                    burst(match, it, it.burst_by)
                end
            end
            local k = it.scale * (1 + 0.06 * math.sin(match.time_elapsed * 2.2 + it.seed) + 0.16 * (t.hit_flash or 0))
            tmp_scale.x, tmp_scale.y, tmp_scale.z = k, k, k
            go.set_scale(tmp_scale, it.id)
        elseif t and it.respawn then
            it.respawn = it.respawn - dt
            if it.respawn <= 0 then
                it.respawn = nil
                t.alive, t.hull, t.hit_flash = true, t.max_hull, 0
                msg.post(it.slot.urls.spore, "enable")
            end
        end
    end
end

-- ====================================================================== FIELDS
local function update_fields(match, dt)
    local fields = match.arena.fields
    if #fields == 0 then return end
    for s = 1, #match.ships do
        local ship = match.ships[s]
        ship.field_kind, ship.field_danger = nil, 0
        if ship.alive and not ship.is_vip then
            for i = 1, #fields do
                local f = fields[i]
                local vx, vy, vz, danger = layout.field_push(f, ship.pos.x, ship.pos.y, ship.pos.z)
                if vx ~= 0 or vy ~= 0 or vz ~= 0 or danger > 0 then
                    ship.pos.x = ship.pos.x + vx * dt
                    ship.pos.y = ship.pos.y + vy * dt
                    ship.pos.z = ship.pos.z + vz * dt
                    if vx * vx + vy * vy + vz * vz > 9 or danger > 0 then ship.field_kind = f.kind end
                    if danger > 0 and f.dps then
                        ship.field_danger = danger
                        ship.burn_timer = (ship.burn_timer or 0) - dt
                        if ship.burn_timer <= 0 then
                            ship.burn_timer = BURN_STEP
                            -- The last attacker gets the credit: driving someone into the hole is a kill.
                            local by = (ship.attacker_timer or 0) > 0 and ship.last_attacker or nil
                            combat_manager.apply_damage(ship, f.dps * danger * BURN_STEP, "plasma", by)
                            if not ship.is_player then match.probe.burn = match.probe.burn + 1 end
                        end
                    end
                end
            end
        end
    end
end

-- ================================================================== JUMP GATES
local function update_gates(match, api)
    local gates = match.arena.gates
    for i = 1, #gates do
        local g = gates[i]
        for s = 1, #match.ships do
            local ship = match.ships[s]
            if ship.alive and (ship.gate_cd or 0) <= 0 and not ship.is_vip then
                local dx, dy, dz = ship.pos.x - g.x, ship.pos.y - g.y, ship.pos.z - g.z
                local axial = dx * g.ax + dy * g.ay + dz * g.az
                if math.abs(axial) <= 7.5 then
                    local rx, ry, rz = dx - axial * g.ax, dy - axial * g.ay, dz - axial * g.az
                    if rx * rx + ry * ry + rz * rz <= g.r * g.r then
                        ship.gate_cd = 4.0
                        ship.slipstream_timer = 2.6
                        ship.energy = math.min(ship.max_energy, ship.energy + 40)
                        pool_manager.spawn_shockwave(ship.pos, 0.25, 0.92, 1.0, 14.0, 0.48)
                        if ship.is_player then
                            audio.play("ring", 0.72, 1.12)
                            camera_rig.add_shake(0.24)
                            api.banner("slipstream_boost", "aqua", nil, 1.5)
                        end
                    end
                end
            end
        end
    end
end

-- ====================================================================== UPDATE
local function move_colliders(it, x, y, z)
    local dx, dy, dz = x - it.x, y - it.y, z - it.z
    for i = 1, #it.colliders do
        local o = it.colliders[i]
        o.x, o.y, o.z = o.x + dx, o.y + dy, o.z + dz
    end
    it.x, it.y, it.z = x, y, z
end

function M.update(match, api, dt)
    local plan = match.arena
    if not plan then return end
    local t = match.time_elapsed
    for i = 1, #plan.orbits do
        local it = plan.orbits[i]
        local a = it.orbit.a + t * it.orbit.speed
        move_colliders(it, math.cos(a) * it.orbit.r, it.y, math.sin(a) * it.orbit.r)
        tmp_pos.x, tmp_pos.y, tmp_pos.z = it.x, it.y, it.z
        go.set_position(tmp_pos, it.id)
    end
    for i = 1, #plan.spins do
        local it = plan.spins[i]
        local s = it.spin
        spin_axis.x, spin_axis.y, spin_axis.z = s[1], s[2], s[3]
        go.set_rotation(vmath.quat_axis_angle(vmath.normalize(spin_axis), s[5] + t * s[4]), it.id)
    end
    for i = 1, #plan.lanes do
        local lane = plan.lanes[i]
        for k = 1, #lane.items do
            local it = lane.items[k]
            local x, y, z, grow = layout.lane_point(lane, k, t)
            move_colliders(it, x, y, z)
            tmp_pos.x, tmp_pos.y, tmp_pos.z = x, y, z
            go.set_position(tmp_pos, it.id)
            local sc = math.max(0.02, it.scale * grow)
            tmp_scale.x, tmp_scale.y, tmp_scale.z = sc, sc, sc
            go.set_scale(tmp_scale, it.id)
        end
    end
    update_spores(match, dt)
    update_fields(match, dt)
    update_gates(match, api)
    go.set_rotation(sky_rotation(match, t), "/star_dome")
end

return M
