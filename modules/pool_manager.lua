local ships_db = require("data.ships_db")
local math3d = require("modules.math3d")

local M = {}

local HIDE_POS = vmath.vector3(0, -5000, 0)
local ZERO_VEC4 = vmath.vector4(0, 0, 0, 0)
local ONE_VEC4 = vmath.vector4(1, 1, 1, 1)
local TRAIL_NORMAL_STRETCH = vmath.vector4(1, 1, 1, 0)
local stretch_vec = vmath.vector4(1, 1, 1, 0)
local trail_tint_vec = vmath.vector4(1, 1, 1, 0.85)
local dust_scale = vmath.vector3(0.24, 0.24, 0.16)
local dust_tint = vmath.vector4(0.72, 0.88, 1.0, 0.42)
local dust_rot = vmath.quat()
local pickup_scale = vmath.vector3(1, 1, 1)
local pickup_tint = vmath.vector4(1, 1, 1, 1)
local last_dust_alpha = -1
local CRATE_TILT = vmath.quat_rotation_z(0.32) * vmath.quat_rotation_x(0.26)

local pools = {
    ships = {},
    lasers = { plasma = {}, kinetic = {}, railgun = {} },
    missiles = {},
    vfx = {},
    asteroids = {},
    landmarks = {},
    beacons = {},
    dreadnought = {},
    dust = {},
    pickups = {},
    rings = {},
    debris = {},
}

M.SHIP_POOL = 20
M.LASER_POOL = 168
M.LASER_POOLS = { plasma = 96, kinetic = 48, railgun = 24 }
M.MISSILE_POOL = 40
M.VFX_POOL = 72
M.ASTEROID_POOL = 40
M.LANDMARK_POOL = 26
M.RING_POOL = 16
M.DEBRIS_POOL = 28
M.PICKUP_POOL = 14 -- 2-4 fixed crates, 6 scattered, the rest fall out of wrecks

local PILOT_MESHES = {
    wasp = true, phantom = true, falcon = true, raptor = true, bastion = true, aegis = true,
}
local SHIP_MESH_KEYS = {
    "wasp", "phantom", "falcon", "raptor", "bastion", "aegis", "drone", "kamikaze", "freighter",
}
local TRAIL_SCALE = { wasp = 0.9, phantom = 0.9, falcon = 1.0, raptor = 1.05, bastion = 1.15, aegis = 1.2,
    drone = 0.6, kamikaze = 0.65, freighter = 1.4 }
local ring_tint = vmath.vector4(1, 1, 1, 1)
local ring_scale = vmath.vector3(1, 1, 1)
local vfx_scale = vmath.vector3(1, 1, 1)
local vfx_tint = vmath.vector4(1, 1, 1, 1)
local debris_scale = vmath.vector3(1, 1, 1)
local debris_tint = vmath.vector4(1, 0.7, 0.25, 1)
local debris_axis = vmath.vector3(1, 0, 0)
local debris_rot = vmath.quat()

local function set_comp_enabled(id, comp, enabled)
    msg.post(msg.url(nil, id, comp), enabled and "enable" or "disable")
end

function M.init()
    -- Ships (pilots, drones, freighter)
    for i = 1, M.SHIP_POOL do
        local id = factory.create("/factories#ship", HIDE_POS)
        local entry = {
            id = id,
            in_use = false,
            active_mesh = nil,
            urls = {
                wasp = msg.url(nil, id, "mesh_wasp"),
                phantom = msg.url(nil, id, "mesh_phantom"),
                falcon = msg.url(nil, id, "mesh_falcon"),
                raptor = msg.url(nil, id, "mesh_raptor"),
                bastion = msg.url(nil, id, "mesh_bastion"),
                aegis = msg.url(nil, id, "mesh_aegis"),
                drone = msg.url(nil, id, "mesh_drone"),
                kamikaze = msg.url(nil, id, "mesh_kamikaze"),
                freighter = msg.url(nil, id, "mesh_freighter"),
                t2 = msg.url(nil, id, "tier_t2"),
                t3 = msg.url(nil, id, "tier_t3"),
                t4 = msg.url(nil, id, "tier_t4"),
                t5 = msg.url(nil, id, "tier_t5"),
                trail = msg.url(nil, id, "trail"),
                dome = msg.url(nil, id, "dome"),
            },
        }
        for _, u in pairs(entry.urls) do
            msg.post(u, "disable")
        end
        pools.ships[i] = entry
    end

    -- Laser pulses: one lightweight prototype per visual family. This keeps the
    -- total model-instance count low instead of attaching three meshes to every
    -- pooled bullet.
    for style, count in pairs(M.LASER_POOLS) do
        local list = pools.lasers[style]
        for i = 1, count do
            local id = factory.create("/factories#laser_" .. style, HIDE_POS)
            local url = msg.url(nil, id, "laser")
            msg.post(url, "disable")
            list[i] = {
                id = id,
                url = url,
                style = style,
                active = false,
            }
        end
    end

    -- Missiles
    for i = 1, M.MISSILE_POOL do
        local id = factory.create("/factories#projectile", HIDE_POS)
        set_comp_enabled(id, "missile", false)
        pools.missiles[i] = {
            id = id,
            url = msg.url(nil, id, "missile"),
            active = false,
        }
    end

    -- VFX spheres and shockwave rings
    for i = 1, M.VFX_POOL do
        local id = factory.create("/factories#vfx", HIDE_POS)
        local urls = {
            sphere = msg.url(nil, id, "sphere"),
            ring = msg.url(nil, id, "ring"),
        }
        for _, u in pairs(urls) do msg.post(u, "disable") end
        pools.vfx[i] = {
            id = id,
            urls = urls,
            url = nil,
            mesh = nil,
            active = false,
            kind = "burst",
            timer = 0,
            duration = 0.4,
            max_scale = 5,
            start_scale = 0.5,
            r = 1, g = 0.7, b = 0.2,
            pos = vmath.vector3(0, -5000, 0),
            vx = 0, vy = 0, vz = 0,
            drag = 3.0,
        }
    end

    -- Glowing low-poly explosion debris
    for i = 1, M.DEBRIS_POOL do
        local id = factory.create("/factories#debris", HIDE_POS)
        local url = msg.url(nil, id, "chunk")
        msg.post(url, "disable")
        pools.debris[i] = {
            id = id,
            url = url,
            active = false,
            age = 0,
            life = 1.0,
            pos = vmath.vector3(0, -5000, 0),
            vx = 0, vy = 0, vz = 0,
            drag = 1.6,
            size = 0.5,
            ax = 1, ay = 0, az = 0,
            spin = 3,
            r = 1, g = 0.62, b = 0.22,
        }
    end

    -- Asteroid / Station slots
    for i = 1, M.ASTEROID_POOL do
        local id = factory.create("/factories#asteroid", HIDE_POS)
        local entry = {
            id = id,
            urls = {
                mesh1 = msg.url(nil, id, "mesh1"),
                mesh2 = msg.url(nil, id, "mesh2"),
                mesh3 = msg.url(nil, id, "mesh3"),
                mesh4 = msg.url(nil, id, "mesh4"),
                mesh5 = msg.url(nil, id, "mesh5"),
                hollow = msg.url(nil, id, "mesh_hollow"),
                station = msg.url(nil, id, "mesh_station"),
                crystal = msg.url(nil, id, "mesh_crystal"),
                rig = msg.url(nil, id, "mesh_rig"),
                derelict = msg.url(nil, id, "mesh_derelict"),
                gate = msg.url(nil, id, "mesh_gate"),
                monolith = msg.url(nil, id, "mesh_monolith"),
                comet = msg.url(nil, id, "mesh_comet"),
            },
        }
        for _, u in pairs(entry.urls) do
            msg.post(u, "disable")
        end
        pools.asteroids[i] = entry
    end

    -- Arena landmarks: solar sails, towers, barges, ring pieces, hive pods, black hole.
    for i = 1, M.LANDMARK_POOL do
        local id = factory.create("/factories#landmark", HIDE_POS)
        local entry = { id = id, urls = {} }
        for _, name in ipairs({ "solar", "tower", "cargo", "arc", "arc_broken", "pod", "spore", "hole", "disc" }) do
            entry.urls[name] = msg.url(nil, id, "mesh_" .. name)
            msg.post(entry.urls[name], "disable")
        end
        pools.landmarks[i] = entry
    end

    -- 3 Beacons
    for i = 1, 3 do
        local id = factory.create("/factories#beacon", HIDE_POS)
        local entry = {
            id = id,
            mesh = msg.url(nil, id, "mesh"),
            zone = msg.url(nil, id, "zone"),
        }
        msg.post(entry.mesh, "disable")
        msg.post(entry.zone, "disable")
        pools.beacons[i] = entry
    end

    -- 9 Dreadnought pieces (1 hull, 3 generators, 4 turrets, 1 reactor)
    for i = 1, 9 do
        local id = factory.create("/factories#dreadnought", HIDE_POS)
        local entry = {
            id = id,
            urls = {
                hull = msg.url(nil, id, "hull"),
                gen = msg.url(nil, id, "gen"),
                turret = msg.url(nil, id, "turret"),
                reactor = msg.url(nil, id, "reactor"),
                dome = msg.url(nil, id, "dome"),
            },
        }
        for _, u in pairs(entry.urls) do
            msg.post(u, "disable")
        end
        pools.dreadnought[i] = entry
    end

    -- 32 3D Speed Dust particles around camera
    for i = 1, 32 do
        local id = factory.create("/factories#dust", HIDE_POS)
        local url = msg.url(nil, id, "speck")
        msg.post(url, "disable")
        pools.dust[i] = {
            id = id,
            url = url,
            pos = vmath.vector3(0, -5000, 0),
        }
    end

    -- Arena Pickup Spheres
    for i = 1, M.PICKUP_POOL do
        local id = factory.create("/factories#pickup", HIDE_POS)
        local entry = {
            id = id,
            urls = {
                repair = msg.url(nil, id, "repair"),
                charge = msg.url(nil, id, "charge"),
                overcharge = msg.url(nil, id, "power"),
            },
            aura = msg.url(nil, id, "aura"),
            r = 0.28, g = 0.95, b = 0.55, shown = false,
        }
        for _, u in pairs(entry.urls) do msg.post(u, "disable") end
        msg.post(entry.aura, "disable")
        pools.pickups[i] = entry
    end

    -- Ring gates (race)
    for i = 1, M.RING_POOL do
        local id = factory.create("/factories#ring", HIDE_POS)
        local url = msg.url(nil, id, "mesh")
        msg.post(url, "disable")
        pools.rings[i] = { id = id, url = url, visible = false }
    end
end

function M.get_ring_slot(i) return pools.rings[i] end

function M.show_ring(slot, pos, dir, r, g, b, a, scale)
    if not slot then return end
    if not slot.visible then
        msg.post(slot.url, "enable")
        slot.visible = true
    end
    go.set_position(pos, slot.id)
    go.set_rotation(vmath.quat_from_to(vmath.vector3(0, 1, 0), dir), slot.id)
    local s = scale or 1
    ring_scale.x, ring_scale.y, ring_scale.z = s, s, s
    go.set_scale(ring_scale, slot.id)
    ring_tint.x, ring_tint.y, ring_tint.z, ring_tint.w = r, g, b, a
    go.set(slot.url, "tint", ring_tint)
end

function M.hide_ring(slot)
    if not slot or not slot.visible then return end
    msg.post(slot.url, "disable")
    slot.visible = false
    go.set_position(HIDE_POS, slot.id)
end

function M.set_dust_color(r, g, b)
    dust_tint.x, dust_tint.y, dust_tint.z = r, g, b
    last_dust_alpha = -1
end

function M.get_ship_slot(index)
    return pools.ships[index]
end

-- mesh: "wasp" | "phantom" | "falcon" | "raptor" | "bastion" | "aegis" | "drone" | "kamikaze" | "freighter"
local TRAIL_FX = { rainbow = 1, flame = 2, pulse = 3 } -- see space_trail.fp

function M.configure_ship_visual(slot, mesh, tier, skin_id, trail_id, visible)
    if not slot then return end
    local u = slot.urls
    for _, key in ipairs(SHIP_MESH_KEYS) do
        msg.post(u[key], (visible and mesh == key) and "enable" or "disable")
    end
    local pilot = PILOT_MESHES[mesh] and visible
    msg.post(u.t2, (pilot and tier >= 2) and "enable" or "disable")
    msg.post(u.t3, (pilot and tier >= 3) and "enable" or "disable")
    msg.post(u.t4, (pilot and tier >= 4) and "enable" or "disable")
    msg.post(u.t5, (pilot and tier >= 5) and "enable" or "disable")
    msg.post(u.trail, (visible and mesh ~= "freighter") and "enable" or "disable")
    msg.post(u.dome, "disable")
    slot.cloak = 0
    slot.trail_scale = TRAIL_SCALE[mesh] or 1.0

    slot.active_mesh = u[mesh]
    if visible and slot.active_mesh then
        if PILOT_MESHES[mesh] then
            local skin = ships_db.SKINS[skin_id] or ships_db.SKINS[1]
            go.set(slot.active_mesh, "skin_offset", vmath.vector4(skin.u_offset, skin.v_offset, skin.fx or 0, 0))
        else
            go.set(slot.active_mesh, "skin_offset", ZERO_VEC4)
        end
        go.set(slot.active_mesh, "tint", ONE_VEC4)
        for _, k in ipairs({ "t2", "t3", "t4" }) do
            go.set(u[k], "skin_offset", ZERO_VEC4)
            go.set(u[k], "tint", ONE_VEC4)
        end
        local trail = ships_db.TRAILS[trail_id] or ships_db.TRAILS[1]
        slot.trail_color = { trail.color[1], trail.color[2], trail.color[3] }
        slot.last_dash_factor = 0
        go.set(u.trail, "tint", vmath.vector4(trail.color[1], trail.color[2], trail.color[3], 0.85))
        local c2 = trail.color2 or trail.color
        go.set(u.trail, "fx", vmath.vector4(TRAIL_FX[trail.fx] or 0, c2[1], c2[2], c2[3]))
        if trail.fx then slot.trail_scale = slot.trail_scale * 1.18 end
        go.set(u.trail, "stretch", TRAIL_NORMAL_STRETCH)
    end
end

function M.set_ship_trail_dash(slot, dash_factor)
    if not slot then return end
    local df = math3d.clamp(dash_factor or 0, 0, 1)
    if math.abs(df - (slot.last_dash_factor or 0)) < 0.005 then return end
    slot.last_dash_factor = df
    local base = slot.trail_scale or 1.0
    -- Boost/dash stretches the plume 2.5x (the release-plan juice target).
    local z_scale = (1.0 + 1.5 * df) * base
    local xy_scale = (1.0 + 0.45 * df) * base
    local z_offset = 3.0 * (z_scale - 1.0)
    stretch_vec.x, stretch_vec.y, stretch_vec.z, stretch_vec.w = xy_scale, xy_scale, z_scale, z_offset
    go.set(slot.urls.trail, "stretch", stretch_vec)
    local c = slot.trail_color or { 1, 1, 1 }
    local boost = 1.0 + 0.45 * df
    trail_tint_vec.x = c[1] * boost
    trail_tint_vec.y = c[2] * boost
    trail_tint_vec.z = c[3] * boost
    trail_tint_vec.w = (0.85 + 0.15 * df) * (1.0 - 0.9 * (slot.cloak or 0))
    go.set(slot.urls.trail, "tint", trail_tint_vec)
end

local flash_vec = vmath.vector4(1, 1, 1, 1)
function M.set_ship_hit_flash(slot, flash_amount)
    if not slot or not slot.active_mesh then return end
    local f = 1.0 + flash_amount * 1.15
    local c = 1.0 - 0.82 * (slot.cloak or 0)
    flash_vec.x, flash_vec.y, flash_vec.z, flash_vec.w = f * c, f * c, f * c * (1 + 0.3 * (slot.cloak or 0)), 1.0
    go.set(slot.active_mesh, "tint", flash_vec)
end

-- Cloak amount 0..1 darkens the hull and fades the trail (enemies cannot lock it).
function M.set_ship_cloak(slot, amount)
    if not slot then return end
    local a = math3d.clamp(amount or 0, 0, 1)
    if math.abs(a - (slot.cloak or 0)) < 0.01 then return end
    slot.cloak = a
    slot.last_dash_factor = -1
    M.set_ship_hit_flash(slot, 0)
    M.set_ship_trail_dash(slot, 0)
end

function M.set_ship_dome(slot, enabled, r, g, b, a)
    if not slot then return end
    msg.post(slot.urls.dome, enabled and "enable" or "disable")
    if enabled then
        go.set(slot.urls.dome, "tint", vmath.vector4(r or 0.25, g or 0.72, b or 1.0, a or 0.35))
    end
end

function M.acquire_laser(style)
    local list = pools.lasers[style] or pools.lasers.plasma
    for i = 1, #list do
        local p = list[i]
        if not p.active then
            p.active = true
            return p
        end
    end
    return nil
end

--- The slot already owns the correct mesh; configure only reveals it.
function M.configure_laser(p, style)
    if not p then return end
    msg.post(p.url, "enable")
end

function M.release_laser(p)
    if not p then return end
    p.active = false
    msg.post(p.url, "disable")
    go.set_position(HIDE_POS, p.id)
end

function M.acquire_missile()
    for i = 1, #pools.missiles do
        local p = pools.missiles[i]
        if not p.active then
            p.active = true
            msg.post(p.url, "enable")
            return p
        end
    end
    return nil
end

function M.release_missile(p)
    p.active = false
    msg.post(p.url, "disable")
    go.set_position(HIDE_POS, p.id)
end

local function use_vfx_mesh(v, key)
    if v.mesh == key then return end
    for k, u in pairs(v.urls) do
        msg.post(u, (k == key) and "enable" or "disable")
    end
    v.mesh = key
    v.url = v.urls[key]
end

function M.spawn_vfx(pos, r, g, b, max_scale, duration, vx, vy, vz, drag)
    for i = 1, #pools.vfx do
        local v = pools.vfx[i]
        if not v.active then
            v.active = true
            v.kind = "burst"
            v.timer = 0
            v.duration = duration or 0.45
            v.max_scale = max_scale or 6.5
            v.start_scale = 0.5
            v.r, v.g, v.b = r or 1.0, g or 0.65, b or 0.2
            v.pos.x, v.pos.y, v.pos.z = pos.x, pos.y, pos.z
            v.vx = vx or 0
            v.vy = vy or 0
            v.vz = vz or 0
            v.drag = drag or 3.0
            use_vfx_mesh(v, "sphere")
            go.set_position(v.pos, v.id)
            vfx_scale.x, vfx_scale.y, vfx_scale.z = 0.5, 0.5, 0.5
            go.set_scale(vfx_scale, v.id)
            vfx_tint.x, vfx_tint.y, vfx_tint.z, vfx_tint.w = v.r, v.g, v.b, 0.78
            go.set(v.url, "tint", vfx_tint)
            msg.post(v.url, "enable")
            return v
        end
    end
    return nil
end

-- Expanding triple-ring shockwave used by big explosions and railgun impacts.
function M.spawn_shockwave(pos, r, g, b, max_scale, duration, vx, vy, vz)
    for i = 1, #pools.vfx do
        local v = pools.vfx[i]
        if not v.active then
            v.active = true
            v.kind = "ring"
            v.timer = 0
            v.duration = duration or 0.55
            v.max_scale = max_scale or 10.0
            v.start_scale = 1.0
            v.r, v.g, v.b = r or 0.65, g or 0.9, b or 1.0
            v.pos.x, v.pos.y, v.pos.z = pos.x, pos.y, pos.z
            v.vx = vx or 0
            v.vy = vy or 0
            v.vz = vz or 0
            v.drag = 1.2
            use_vfx_mesh(v, "ring")
            go.set_position(v.pos, v.id)
            vfx_scale.x, vfx_scale.y, vfx_scale.z = v.start_scale, v.start_scale, v.start_scale
            go.set_scale(vfx_scale, v.id)
            vfx_tint.x, vfx_tint.y, vfx_tint.z, vfx_tint.w = v.r, v.g, v.b, 0.75
            go.set(v.url, "tint", vfx_tint)
            msg.post(v.url, "enable")
            return v
        end
    end
    return nil
end

function M.spawn_explosion(pos, radius, is_big)
    local r = radius or 4.0
    local dur = is_big and 0.85 or 0.55
    -- 1. Core white-hot blast sphere
    M.spawn_vfx(pos, 1.0, 0.95, 0.75, r * 1.5, dur * 0.5)
    -- 2. Expanding fiery blast sphere
    M.spawn_vfx(pos, 1.0, 0.50, 0.12, r * (is_big and 2.8 or 3.2), dur)
    -- 3. Outer shockwave
    M.spawn_vfx(pos, 0.95, 0.35, 0.15, r * (is_big and 4.0 or 4.5), dur * 0.75)
    -- 3b. Triple-axis energy shockwave ring for readability at distance.
    M.spawn_shockwave(pos, is_big and 0.55 or 1.0, is_big and 0.88 or 0.55, is_big and 1.0 or 0.18,
        r * (is_big and 7.5 or 5.0), dur * (is_big and 1.15 or 0.9))
    -- 4. High-velocity fiery sparks / debris scattering outward in 3D
    local spark_count = is_big and 8 or 5
    for k = 1, spark_count do
        local th = math.random() * math.pi * 2
        local phi = (math.random() - 0.5) * math.pi
        local spd = (16 + math.random() * 30) * (is_big and 1.4 or 1.0)
        local vx = math.cos(th) * math.cos(phi) * spd
        local vy = math.sin(phi) * spd
        local vz = math.sin(th) * math.cos(phi) * spd
        local spark_sz = 1.0 + math.random() * 1.5
        local spark_dur = 0.32 + math.random() * 0.35
        M.spawn_vfx(pos, 1.0, 0.65 + math.random() * 0.3, 0.2, spark_sz, spark_dur, vx, vy, vz, 2.8)
    end
end

function M.spawn_hit_sparks(pos, normal, is_shield, count, color)
    local n = count or (is_shield and 3 or 2)
    local col = color or (is_shield and { 0.30, 0.85, 1.0 } or { 1.0, 0.75, 0.25 })
    for _ = 1, n do
        local vx = (math.random() * 2 - 1) * 14 + (normal and normal.x * 10 or 0)
        local vy = (math.random() * 2 - 1) * 14 + (normal and normal.y * 10 or 0)
        local vz = (math.random() * 2 - 1) * 14 + (normal and normal.z * 10 or 0)
        M.spawn_vfx(pos, col[1], col[2], col[3], is_shield and 1.8 or 1.4, 0.22, vx, vy, vz, 4.5)
    end
end

-- 0.2 s translucent Fresnel sphere around a ship whose shields absorbed a hit.
function M.spawn_shield_bubble(pos, radius, r, g, b)
    local v = M.spawn_vfx(pos, r, g, b, radius or 4, 0.2)
    if not v then return nil end
    v.kind = "bubble"
    v.start_scale = (radius or 4) * 1.02
    v.max_scale = (radius or 4) * 1.16
    vfx_scale.x, vfx_scale.y, vfx_scale.z = v.start_scale, v.start_scale, v.start_scale
    go.set_scale(vfx_scale, v.id)
    vfx_tint.x, vfx_tint.y, vfx_tint.z, vfx_tint.w = r, g, b, 0.52
    go.set(v.url, "tint", vfx_tint)
    return v
end

-- Tumbling low-poly embers thrown out by critical explosions.
function M.spawn_debris(pos, count, radius, big)
    local n = math.max(0, math.min(count or 4, M.DEBRIS_POOL))
    local total = 0
    for i = 1, #pools.debris do
        if total >= n then break end
        local d = pools.debris[i]
        if not d.active then
            total = total + 1
            local th = math.random() * math.pi * 2
            local phi = (math.random() - 0.5) * math.pi
            local spd = (big and 22 or 12) + math.random() * (big and 26 or 16)
            d.active = true
            d.age = 0
            d.life = 0.7 + math.random() * (big and 0.9 or 0.55)
            d.pos.x = pos.x + (math.random() - 0.5) * (radius or 4) * 0.5
            d.pos.y = pos.y + (math.random() - 0.5) * (radius or 4) * 0.5
            d.pos.z = pos.z + (math.random() - 0.5) * (radius or 4) * 0.5
            d.vx = math.cos(th) * math.cos(phi) * spd
            d.vy = math.sin(phi) * spd + (big and 6 or 3)
            d.vz = math.sin(th) * math.cos(phi) * spd
            d.drag = 1.3 + math.random() * 0.8
            d.size = ((big and 0.55 or 0.22) + math.random() * (big and 0.85 or 0.32))
            d.ax, d.ay, d.az = math.random() * 2 - 1, math.random() * 2 - 1, math.random() * 2 - 1
            d.spin = 2.0 + math.random() * 6.0
            d.r = 1.0
            d.g = 0.52 + math.random() * 0.3
            d.b = 0.12 + math.random() * 0.12
            go.set_position(d.pos, d.id)
            debris_scale.x, debris_scale.y, debris_scale.z = d.size, d.size, d.size
            go.set_scale(debris_scale, d.id)
            debris_tint.x, debris_tint.y, debris_tint.z, debris_tint.w = d.r, d.g, d.b, 0.95
            go.set(d.url, "tint", debris_tint)
            msg.post(d.url, "enable")
        end
    end
end

function M.update_vfx(dt)
    for i = 1, #pools.vfx do
        local v = pools.vfx[i]
        if v.active then
            v.timer = v.timer + dt
            local p = v.timer / v.duration
            if p >= 1.0 then
                v.active = false
                if v.url then msg.post(v.url, "disable") end
                v.mesh = nil
                v.url = nil
                go.set_position(HIDE_POS, v.id)
            elseif v.kind == "ring" then
                local s = v.start_scale + (v.max_scale - v.start_scale) * p
                vfx_scale.x, vfx_scale.y, vfx_scale.z = s, s, s
                go.set_scale(vfx_scale, v.id)
                local alpha = 0.72 * math.pow(1.0 - p, 1.45)
                vfx_tint.x, vfx_tint.y, vfx_tint.z, vfx_tint.w = v.r, v.g, v.b, alpha
                go.set(v.url, "tint", vfx_tint)
            elseif v.kind == "bubble" then
                -- Shield bubble: nearly constant radius, quick Fresnel fade.
                local s = v.start_scale + (v.max_scale - v.start_scale) * p
                vfx_scale.x, vfx_scale.y, vfx_scale.z = s, s, s
                go.set_scale(vfx_scale, v.id)
                local alpha = 0.52 * math.pow(1.0 - p, 1.35)
                vfx_tint.x, vfx_tint.y, vfx_tint.z, vfx_tint.w = v.r, v.g, v.b, alpha
                go.set(v.url, "tint", vfx_tint)
            else
                if v.vx ~= 0 or v.vy ~= 0 or v.vz ~= 0 then
                    v.pos.x = v.pos.x + v.vx * dt
                    v.pos.y = v.pos.y + v.vy * dt
                    v.pos.z = v.pos.z + v.vz * dt
                    local d = math.max(0.0, 1.0 - v.drag * dt)
                    v.vx, v.vy, v.vz = v.vx * d, v.vy * d, v.vz * d
                    go.set_position(v.pos, v.id)
                end
                local s = 0.6 + v.max_scale * p
                vfx_scale.x, vfx_scale.y, vfx_scale.z = s, s, s
                go.set_scale(vfx_scale, v.id)
                local alpha = (1.0 - p) * (1.0 - p * 0.4) * 0.74
                vfx_tint.x, vfx_tint.y, vfx_tint.z, vfx_tint.w = v.r, v.g, v.b, alpha
                go.set(v.url, "tint", vfx_tint)
            end
        end
    end
end

function M.update_debris(dt)
    for i = 1, #pools.debris do
        local d = pools.debris[i]
        if d.active then
            d.age = d.age + dt
            local p = d.age / d.life
            if p >= 1.0 then
                d.active = false
                msg.post(d.url, "disable")
                go.set_position(HIDE_POS, d.id)
            else
                d.pos.x = d.pos.x + d.vx * dt
                d.pos.y = d.pos.y + d.vy * dt
                d.pos.z = d.pos.z + d.vz * dt
                local drag = math.max(0.0, 1.0 - d.drag * dt)
                d.vx, d.vy, d.vz = d.vx * drag, d.vy * drag, d.vz * drag
                go.set_position(d.pos, d.id)
                debris_axis.x, debris_axis.y, debris_axis.z = d.ax, d.ay, d.az
                debris_rot = vmath.quat_axis_angle(debris_axis, d.spin * d.age)
                go.set_rotation(debris_rot, d.id)
                local s = d.size * (1.0 - p * p * 0.72)
                debris_scale.x, debris_scale.y, debris_scale.z = s, s, s
                go.set_scale(debris_scale, d.id)
                local alpha = (1.0 - p) * (1.0 - p * 0.35) * 0.95
                debris_tint.x, debris_tint.y, debris_tint.z, debris_tint.w = d.r, d.g, d.b, alpha
                go.set(d.url, "tint", debris_tint)
            end
        end
    end
end

local STATION_KEYS = {
    station = true, rig = true, derelict = true, gate = true,
    solar = true, tower = true, cargo = true, arc = true, arc_broken = true,
}
local PANEL_SCALE = { station = 0.42, rig = 2.4, derelict = 1.5, gate = 1.1, solar = 0.46, tower = 0.42, cargo = 0.55, arc = 1.3, arc_broken = 1.3 }
local WINDOW_SHARE = { station = 0.16, rig = 0.10, derelict = 0.03, gate = 0.0, solar = 0.0, tower = 0.46, cargo = 0.0, arc = 0.22, arc_broken = 0.07 }
local ROCK_SCALE = { hollow = 1.0, crystal = 0.9, monolith = 0.8, comet = 0.9, pod = 0.9, spore = 1.4 }
local env_a, env_b, env_c = vmath.vector4(), vmath.vector4(), vmath.vector4()

local function set4(v, c, w)
    v.x, v.y, v.z, v.w = c[1], c[2], c[3], w
    return v
end

--- Paints one environment slot with the arena theme. `seed` shifts strata, veins
--- and panels so neighbouring rocks never look like copies.
--- `look` is only for discs: { style, inner radius, twist, speed, arms, alpha }.
function M.paint_environment(slot, key, theme, seed, look)
    local url = slot and slot.urls[key]
    if not url or not theme.rock then return end
    if key == "hole" then
        go.set(url, "tint", set4(env_a, theme.glow, 1))
    elseif key == "disc" then
        look = look or {}
        go.set(url, "tint", set4(env_a, look.inner or theme.glow, look.alpha or 0.95))
        go.set(url, "glow", set4(env_b, look.outer or theme.nebula, look.style or 0))
        env_c.x, env_c.y, env_c.z, env_c.w = look.radius or 0.2, look.twist or 2.4, look.speed or 0.2, look.arms or 0
        go.set(url, "shape", env_c)
    elseif STATION_KEYS[key] then
        go.set(url, "hull", set4(env_a, theme.hull, PANEL_SCALE[key]))
        go.set(url, "accent", set4(env_b, theme.accent, WINDOW_SHARE[key]))
        go.set(url, "glow", set4(env_c, theme.glow, seed % 7))
    else
        -- Every other rock swaps the strata, so a field mixes two rock kinds.
        local a, b = theme.rock, theme.rock2
        if math.floor(seed * 10) % 2 == 1 then a, b = b, a end
        go.set(url, "rock", set4(env_a, a, (key == "monolith") and 0.6 or 1.0))
        go.set(url, "rock2", set4(env_b, b, seed % 6.28))
        go.set(url, "glow", set4(env_c, theme.glow, ROCK_SCALE[key] or 1.0))
    end
end

function M.get_asteroid_slot(i) return pools.asteroids[i] end
function M.get_landmark_slot(i) return pools.landmarks[i] end
function M.get_beacon_slot(i) return pools.beacons[i] end
function M.get_dreadnought_slot(i) return pools.dreadnought[i] end
function M.get_pickup_slot(i) return pools.pickups[i] end

-- Crate colours: body accent and sign, readable from afar.
local CRATE_COLORS = {
    repair = { 0.26, 0.95, 0.52 },
    charge = { 0.15, 0.86, 1.0 },
    overcharge = { 1.0, 0.74, 0.14 },
}
local CRATE_HULL = { 0.74, 0.79, 0.92 }

function M.configure_pickup_visual(slot, kind, active)
    if not slot then return end
    for k, u in pairs(slot.urls) do msg.post(u, (active and k == kind) and "enable" or "disable") end
    msg.post(slot.aura, active and "enable" or "disable")
    slot.shown, slot.kind = active, kind
    if active then
        local c = CRATE_COLORS[kind] or CRATE_COLORS.charge
        slot.r, slot.g, slot.b = c[1], c[2], c[3]
        local url = slot.urls[kind]
        go.set(url, "hull", set4(env_a, CRATE_HULL, 0.9))
        go.set(url, "accent", set4(env_b, c, 0))
        go.set(url, "glow", set4(env_c, c, 1.0))
        pickup_tint.x, pickup_tint.y, pickup_tint.z, pickup_tint.w = c[1], c[2], c[3], 0.12
        go.set(slot.aura, "tint", pickup_tint)
    else
        go.set_position(HIDE_POS, slot.id)
    end
end

--- `shown` = false hides the crate for a blink without giving up its place.
function M.update_pickup_visual(slot, pulse, angle, shown)
    if not slot then return end
    if shown ~= slot.shown then
        slot.shown = shown
        msg.post(slot.urls[slot.kind], shown and "enable" or "disable")
        msg.post(slot.aura, shown and "enable" or "disable")
    end
    local sc = 1.85 + 0.10 * pulse
    pickup_scale.x, pickup_scale.y, pickup_scale.z = sc, sc, sc
    go.set_scale(pickup_scale, slot.id)
    go.set_rotation(vmath.quat_rotation_y(angle) * CRATE_TILT, slot.id)
    pickup_tint.x, pickup_tint.y, pickup_tint.z, pickup_tint.w = slot.r, slot.g, slot.b, 0.07 + 0.07 * pulse
    go.set(slot.aura, "tint", pickup_tint)
end

local function compute_dust_basis(cam_fwd)
    local fx, fy, fz = cam_fwd.x, cam_fwd.y, cam_fwd.z
    local len_sq = fx * fx + fy * fy + fz * fz
    if len_sq < 1e-8 then
        fx, fy, fz = 0, 0, -1
    else
        local inv = 1.0 / math.sqrt(len_sq)
        fx, fy, fz = fx * inv, fy * inv, fz * inv
    end
    -- Clamp pitch for stable horizon basis
    if fy > 0.94 or fy < -0.94 then
        fy = math3d.clamp(fy, -0.94, 0.94)
        local inv = 1.0 / math.sqrt(fx * fx + fy * fy + fz * fz)
        fx, fy, fz = fx * inv, fy * inv, fz * inv
    end
    local zx, zy, zz = -fx, -fy, -fz
    local xz_sq = fx * fx + fz * fz
    local xx, xy, xz = 1, 0, 0
    if xz_sq > 1e-8 then
        local inv_x = 1.0 / math.sqrt(xz_sq)
        xx, xz = -fz * inv_x, fx * inv_x
    end
    local yx = zy * xz
    local yy = zz * xx - zx * xz
    local yz = -zy * xx

    local trace = xx + yy + zz
    if trace > 0 then
        local s = math.sqrt(trace + 1.0) * 2.0
        dust_rot.w = 0.25 * s
        dust_rot.x = (yz - zy) / s
        dust_rot.y = (zx - xz) / s
        dust_rot.z = (xy - yx) / s
    elseif xx > yy and xx > zz then
        local s = math.sqrt(1.0 + xx - yy - zz) * 2.0
        dust_rot.w = (yz - zy) / s
        dust_rot.x = 0.25 * s
        dust_rot.y = (yx + xy) / s
        dust_rot.z = (zx + xz) / s
    elseif yy > zz then
        local s = math.sqrt(1.0 + yy - xx - zz) * 2.0
        dust_rot.w = (zx - xz) / s
        dust_rot.x = (yx + xy) / s
        dust_rot.y = 0.25 * s
        dust_rot.z = (zy + yz) / s
    else
        local s = math.sqrt(1.0 + zz - xx - yy) * 2.0
        dust_rot.w = (xy - yx) / s
        dust_rot.x = (zx + xz) / s
        dust_rot.y = (zy + yz) / s
        dust_rot.z = 0.25 * s
    end
    -- Right is -x_axis (since fwd = -z_axis), Up is y_axis
    return fx, fy, fz, -xx, -xy, -xz, yx, yy, yz
end

local function respawn_dust_speck(d, cam_pos, fx, fy, fz, rx, ry, rz, ux, uy, uz, min_along, max_along)
    local along = min_along + math.random() * (max_along - min_along)
    local rad = 6.0 + math.random() * 36.0
    local ang = math.random() * math.pi * 2.0
    local ox = math.cos(ang) * rad
    local oy = math.sin(ang) * rad
    d.pos.x = cam_pos.x + fx * along + rx * ox + ux * oy
    d.pos.y = cam_pos.y + fy * along + ry * ox + uy * oy
    d.pos.z = cam_pos.z + fz * along + rz * ox + uz * oy
    go.set_position(d.pos, d.id)
end

function M.init_dust(cam_pos, cam_fwd)
    local fx, fy, fz, rx, ry, rz, ux, uy, uz = compute_dust_basis(cam_fwd)
    dust_tint.w = 0.42
    last_dust_alpha = 0.42
    dust_scale.x, dust_scale.y, dust_scale.z = 0.24, 0.24, 0.16
    for i = 1, #pools.dust do
        local d = pools.dust[i]
        msg.post(d.url, "enable")
        go.set(d.url, "tint", dust_tint)
        go.set_rotation(dust_rot, d.id)
        go.set_scale(dust_scale, d.id)
        respawn_dust_speck(d, cam_pos, fx, fy, fz, rx, ry, rz, ux, uy, uz, 2.0, 72.0)
    end
end

function M.update_dust(cam_pos, cam_fwd, speed_ratio, dash_factor)
    local fx, fy, fz, rx, ry, rz, ux, uy, uz = compute_dust_basis(cam_fwd)
    local df = math3d.clamp(dash_factor or 0, 0, 1)
    local sr = math3d.clamp(speed_ratio or 0, 0, 1)
    dust_scale.x = 0.24 - 0.05 * df
    dust_scale.y = dust_scale.x
    dust_scale.z = 0.14 + 0.16 * sr + 1.15 * df
    local alpha = 0.36 + 0.44 * df
    local update_tint = math.abs(alpha - last_dust_alpha) > 0.02
    if update_tint then
        dust_tint.w = alpha
        last_dust_alpha = alpha
    end
    for i = 1, #pools.dust do
        local d = pools.dust[i]
        local dx = d.pos.x - cam_pos.x
        local dy = d.pos.y - cam_pos.y
        local dz = d.pos.z - cam_pos.z
        local along = dx * fx + dy * fy + dz * fz
        local dist_sq = dx * dx + dy * dy + dz * dz
        local lat_sq = dist_sq - along * along
        if along < -4.0 or along > 74.0 or lat_sq > 52.0 * 52.0 then
            respawn_dust_speck(d, cam_pos, fx, fy, fz, rx, ry, rz, ux, uy, uz, 44.0, 72.0)
        end
        go.set_rotation(dust_rot, d.id)
        go.set_scale(dust_scale, d.id)
        if update_tint then
            go.set(d.url, "tint", dust_tint)
        end
    end
end

function M.hide_environment()
    local id_rot = vmath.quat()
    for _, list in ipairs({ pools.asteroids, pools.landmarks }) do
        for i = 1, #list do
            local a = list[i]
            for _, u in pairs(a.urls) do msg.post(u, "disable") end
            go.set_position(HIDE_POS, a.id)
            go.set_rotation(id_rot, a.id)
        end
    end
    for i = 1, #pools.beacons do
        local b = pools.beacons[i]
        msg.post(b.mesh, "disable")
        msg.post(b.zone, "disable")
        go.set_position(HIDE_POS, b.id)
    end
    for i = 1, #pools.dreadnought do
        local d = pools.dreadnought[i]
        for _, u in pairs(d.urls) do msg.post(u, "disable") end
        go.set_position(HIDE_POS, d.id)
        go.set_rotation(id_rot, d.id)
    end
    for i = 1, #pools.pickups do
        local pk = pools.pickups[i]
        for _, u in pairs(pk.urls) do msg.post(u, "disable") end
        msg.post(pk.aura, "disable")
        pk.shown = false
        go.set_position(HIDE_POS, pk.id)
    end
    for i = 1, #pools.rings do
        local r = pools.rings[i]
        msg.post(r.url, "disable")
        r.visible = false
        go.set_position(HIDE_POS, r.id)
    end
end

function M.hide_ship(slot)
    if not slot then return end
    M.configure_ship_visual(slot, "wasp", 1, 1, 1, false)
    go.set_position(HIDE_POS, slot.id)
end

function M.hide_all()
    for i = 1, #pools.ships do
        M.configure_ship_visual(pools.ships[i], "wasp", 1, 1, 1, false)
        go.set_position(HIDE_POS, pools.ships[i].id)
    end
    for _, list in pairs(pools.lasers) do
        for i = 1, #list do
            if list[i].active then M.release_laser(list[i]) end
        end
    end
    for i = 1, #pools.missiles do
        if pools.missiles[i].active then M.release_missile(pools.missiles[i]) end
    end
    for i = 1, #pools.vfx do
        local v = pools.vfx[i]
        v.active = false
        for _, u in pairs(v.urls) do msg.post(u, "disable") end
        v.mesh = nil
        v.url = nil
        go.set_position(HIDE_POS, v.id)
    end
    for i = 1, #pools.dust do
        msg.post(pools.dust[i].url, "disable")
        go.set_position(HIDE_POS, pools.dust[i].id)
    end
    for i = 1, #pools.debris do
        pools.debris[i].active = false
        msg.post(pools.debris[i].url, "disable")
        go.set_position(HIDE_POS, pools.debris[i].id)
    end
    M.hide_environment()
end

return M
