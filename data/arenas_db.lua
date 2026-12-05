-- Arena layouts. All coordinates are metres, arena is a soft sphere of ARENA_RADIUS.
-- Each layout provides: obstacles, 3 beacons, pickups, team spawns, a race ring loop,
-- an escort path and wave entry points. Missions pick a layout + a sector theme.
local M = {}

M.ARENA_RADIUS = 380.0

-- Deterministic Park-Miller LCG (products stay < 2^53, exact in doubles) so
-- generated fields are identical on every device and Lua VM.
local function lcg(seed)
    local s = seed
    return function()
        s = (s * 16807) % 2147483647
        return s / 2147483647
    end
end

local function dist3(a, b)
    local dx, dy, dz = a[1] - b[1], a[2] - b[2], a[3] - b[3]
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Ring loop: n gates on a wavy ellipse.
local function ring_loop(cx, cy, cz, rx, rz, y_amp, n, phase, weave)
    local list = {}
    for i = 0, n - 1 do
        local a = phase + (i / n) * math.pi * 2
        local w = 1.0 + (weave or 0) * math.sin(a * 3)
        list[#list + 1] = {
            cx + math.cos(a) * rx * w,
            cy + math.sin(a * 2) * y_amp,
            cz + math.sin(a) * rz * w,
        }
    end
    return list
end

local function gen_field(seed, count, rmin, rmax, shell_min, shell_max, keepout, keep_r, models)
    local rnd = lcg(seed)
    local out = {}
    local guard = 0
    local model_set = models or { 1, 2, 3 }
    while #out < count and guard < 4000 do
        guard = guard + 1
        local r = rmin + rnd() * (rmax - rmin)
        local u = rnd() * 2 - 1
        local th = rnd() * math.pi * 2
        local d = shell_min + rnd() * (shell_max - shell_min)
        local h = math.sqrt(1 - u * u)
        local p = { math.cos(th) * h * d, u * d * 0.55, math.sin(th) * h * d }
        local ok = true
        for _, k in ipairs(keepout) do
            if dist3(p, k) < r + (k[4] or keep_r) then ok = false; break end
        end
        if ok then
            for _, o in ipairs(out) do
                if dist3(p, { o.x, o.y, o.z }) < r + o.r + 10 then ok = false; break end
            end
        end
        if ok then
            out[#out + 1] = { x = p[1], y = p[2], z = p[3], r = r, model = model_set[(#out % #model_set) + 1] }
        end
    end
    return out
end

-- Flat planetary ring: a dense, thin annulus of rocks instead of a 3D shell.
-- Used by the Ringworld arena to frame a gas giant with a navigable belt.
local function gen_ring_field(seed, count, r_min, r_max, y_spread, keepout, keep_r, models)
    local rnd = lcg(seed)
    local out = {}
    local guard = 0
    local model_set = models or { 1, 2, 3 }
    while #out < count and guard < 5000 do
        guard = guard + 1
        local a = rnd() * math.pi * 2
        local rad = r_min + rnd() * (r_max - r_min)
        local r = 8 + rnd() * 14
        local p = { math.cos(a) * rad, (rnd() * 2 - 1) * y_spread, math.sin(a) * rad }
        local ok = true
        for _, k in ipairs(keepout) do
            if dist3(p, k) < r + (k[4] or keep_r) then ok = false; break end
        end
        if ok then
            for _, o in ipairs(out) do
                if dist3(p, { o.x, o.y, o.z }) < r + o.r + 8 then ok = false; break end
            end
        end
        if ok then
            out[#out + 1] = { x = p[1], y = p[2], z = p[3], r = r, model = model_set[(#out % #model_set) + 1] }
        end
    end
    return out
end

local STD_SPAWNS = {
    team1 = { { -28, 6, 235 }, { 28, 6, 235 }, { -75, -8, 220 }, { 75, 10, 220 }, { 0, 25, 255 } },
    team2 = { { -28, 6, -235 }, { 28, 6, -235 }, { -75, 10, -220 }, { 75, -8, -220 }, { 0, -20, -255 } },
}

local WAVE_SPAWNS = {
    { 0, 35, -295 }, { 210, 15, -210 }, { -210, -15, -210 },
    { 285, 45, 30 }, { -285, -35, 30 }, { 0, 115, -260 },
}

-- Collect keepout bubbles for procedurally scattered asteroid fields so the
-- generated rocks never sit on lanes, beacons, pickups or team spawns.
local function build_keep(rings, path, beacons, pickups, extra, ring_r, path_r)
    local keep = {}
    for _, p in ipairs(rings or {}) do keep[#keep + 1] = { p[1], p[2], p[3], ring_r or 30 } end
    for _, p in ipairs(path or {}) do keep[#keep + 1] = { p[1], p[2], p[3], path_r or 40 } end
    for _, b in ipairs(beacons or {}) do keep[#keep + 1] = { b.x, b.y, b.z, 38 } end
    for _, pk in ipairs(pickups or {}) do keep[#keep + 1] = { pk.x, pk.y, pk.z, 24 } end
    for _, s in ipairs(STD_SPAWNS.team1) do keep[#keep + 1] = { s[1], s[2], s[3], 36 } end
    for _, s in ipairs(STD_SPAWNS.team2) do keep[#keep + 1] = { s[1], s[2], s[3], 36 } end
    for _, e in ipairs(extra or {}) do keep[#keep + 1] = e end
    return keep
end

-- Same as build_keep, but also reserves bubbles around hand-placed landmarks
-- (rigs, derelicts, crystals) so procedural rocks do not grow through them.
local function layout_keep(rings, path, beacons, pickups, extra, props)
    local keep = build_keep(rings, path, beacons, pickups, extra)
    for _, s in ipairs(WAVE_SPAWNS) do keep[#keep + 1] = { s[1], s[2], s[3], 30 } end
    for _, p in ipairs(props or {}) do
        keep[#keep + 1] = { p.x, p.y, p.z, (p.keep_r or 10) + 18 }
    end
    return keep
end

-- ===================================================================== RIFT
M.LAYOUTS = {}

M.LAYOUTS.rift = {
    id = "rift",
    theme = "kepler",
    station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
    hollow = { x = -130, y = 0, z = 55, scale = 32.0 },
    asteroids = {
        { x = 95, y = 25, z = 80, r = 16, model = 1 },
        { x = -80, y = -35, z = -85, r = 18, model = 2 },
        { x = 155, y = -22, z = 28, r = 15, model = 1 },
        { x = -165, y = 42, z = -45, r = 16, model = 2 },
        { x = 38, y = -58, z = 135, r = 14, model = 1 },
        { x = -48, y = 65, z = -135, r = 15, model = 2 },
        { x = 115, y = 55, z = -98, r = 16, model = 1 },
        { x = -98, y = -48, z = 145, r = 14, model = 2 },
        { x = 195, y = 14, z = -58, r = 16, model = 1 },
        { x = -205, y = -15, z = 20, r = 16, model = 2 },
        { x = 20, y = 92, z = 35, r = 13, model = 1 },
        { x = -24, y = -92, z = -30, r = 13, model = 2 },
    },
    beacons = {
        { id = "A", x = 0, y = 65, z = 0, radius = 22 },
        { id = "B", x = -130, y = 0, z = 55, radius = 22 },
        { id = "C", x = 130, y = -50, z = -60, radius = 22 },
    },
    pickups = {
        { kind = "repair", x = 0, y = -45, z = 0, radius = 9.0, respawn = 18.0 },
        { kind = "charge", x = 80, y = 18, z = -16, radius = 9.0, respawn = 18.0 },
        { kind = "repair", x = -72, y = 22, z = -14, radius = 9.0, respawn = 18.0 },
        { kind = "overcharge", x = 0, y = 92, z = 0, radius = 9.0, respawn = 22.0 },
    },
    spawns = STD_SPAWNS,
    rings = ring_loop(0, 14, 0, 165, 190, 34, 12, math.pi * 0.5, 0.18),
    escort_path = { { -190, 12, 175 }, { -170, 75, 55 }, { -55, 55, -80 }, { 95, 25, -150 }, { 205, 12, -175 } },
    wave_spawns = WAVE_SPAWNS,
}

-- ===================================================================== BELT
do
    local rings = ring_loop(0, 0, 0, 205, 165, 42, 14, math.pi * 0.5, 0.25)
    local path = { { -205, 0, 160 }, { -110, -38, 80 }, { -15, -75, -25 }, { 95, -25, -125 }, { 205, 0, -175 } }
    local beacons = {
        { id = "A", x = 0, y = 0, z = 0, radius = 24 },
        { id = "B", x = -150, y = 25, z = -55, radius = 22 },
        { id = "C", x = 150, y = -25, z = 55, radius = 22 },
    }
    local keep = {}
    for _, r in ipairs(rings) do keep[#keep + 1] = { r[1], r[2], r[3], 28 } end
    for _, p in ipairs(path) do keep[#keep + 1] = { p[1], p[2], p[3], 38 } end
    for _, b in ipairs(beacons) do keep[#keep + 1] = { b.x, b.y, b.z, 38 } end
    for _, s in ipairs(STD_SPAWNS.team1) do keep[#keep + 1] = { s[1], s[2], s[3], 35 } end
    for _, s in ipairs(STD_SPAWNS.team2) do keep[#keep + 1] = { s[1], s[2], s[3], 35 } end
    keep[#keep + 1] = { 0, -50, 80, 20 }
    keep[#keep + 1] = { 55, 38, -65, 20 }
    keep[#keep + 1] = { -80, 38, 40, 20 }
    M.LAYOUTS.belt = {
        id = "belt",
        theme = "ion",
        station = nil,
        hollow = { x = 0, y = 0, z = 0, scale = 34.0 },
        asteroids = gen_field(1337, 26, 8, 20, 60, 310, keep, 24),
        beacons = beacons,
        pickups = {
            { kind = "repair", x = 0, y = -50, z = 80, radius = 9.0, respawn = 18.0 },
            { kind = "charge", x = 55, y = 38, z = -65, radius = 9.0, respawn = 18.0 },
            { kind = "repair", x = -80, y = 38, z = 40, radius = 9.0, respawn = 18.0 },
            { kind = "overcharge", x = 0, y = 48, z = 0, radius = 9.0, respawn = 22.0 },
        },
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- =================================================================== NEBULA
do
    local rings = ring_loop(0, 25, 0, 185, 185, 52, 12, 0.0, 0.3)
    local path = { { -190, -25, 175 }, { -205, 15, 30 }, { -125, 50, -110 }, { 30, 40, -190 }, { 190, 0, -165 } }
    local beacons = {
        { id = "A", x = 0, y = 65, z = 0, radius = 24 },
        { id = "B", x = 145, y = 38, z = 80, radius = 22 },
        { id = "C", x = -135, y = -38, z = -80, radius = 22 },
    }
    local keep = { { 0, -12, 0, 58 }, { 145, 38, 80, 50 } }
    for _, r in ipairs(rings) do keep[#keep + 1] = { r[1], r[2], r[3], 32 } end
    for _, p in ipairs(path) do keep[#keep + 1] = { p[1], p[2], p[3], 40 } end
    for _, b in ipairs(beacons) do keep[#keep + 1] = { b.x, b.y, b.z, 38 } end
    for _, s in ipairs(STD_SPAWNS.team1) do keep[#keep + 1] = { s[1], s[2], s[3], 36 } end
    for _, s in ipairs(STD_SPAWNS.team2) do keep[#keep + 1] = { s[1], s[2], s[3], 36 } end
    keep[#keep + 1] = { 80, -65, 0, 20 }
    keep[#keep + 1] = { -80, 25, 95, 20 }
    M.LAYOUTS.nebula = {
        id = "nebula",
        theme = "crimson",
        station = { x = 0, y = -12, z = 0, core_radius = 18.0 },
        hollow = { x = 145, y = 38, z = 80, scale = 30.0 },
        asteroids = gen_field(4242, 16, 14, 28, 75, 310, keep, 24),
        beacons = beacons,
        pickups = {
            { kind = "repair", x = 80, y = -65, z = 0, radius = 9.0, respawn = 18.0 },
            { kind = "charge", x = -80, y = 25, z = 95, radius = 9.0, respawn = 18.0 },
        },
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ============================================================ DREADNOUGHT WRECKFIELD
M.LAYOUTS.wreck = {
    id = "wreck",
    theme = "void",
    asteroids = {
        { x = 100, y = 24, z = 85, r = 16, model = 1 },
        { x = -100, y = -18, z = 85, r = 17, model = 2 },
        { x = 125, y = -28, z = -20, r = 15, model = 1 },
        { x = -125, y = 30, z = -20, r = 16, model = 2 },
        { x = 65, y = 52, z = 150, r = 14, model = 1 },
        { x = -65, y = -45, z = 150, r = 14, model = 2 },
        { x = 165, y = 16, z = -115, r = 17, model = 1 },
        { x = -165, y = -20, z = -115, r = 17, model = 2 },
    },
    boss = {
        pos = { 0, 12, -75 },
        hull_radius = 28.0,
        generators = {
            { id = "gen_port", offset = { -22, 4, 5 }, radius = 7.0, hp = 320 },
            { id = "gen_stbd", offset = { 22, 4, 5 }, radius = 7.0, hp = 320 },
            { id = "gen_dorsal", offset = { 0, 18, 22 }, radius = 7.0, hp = 360 },
        },
        turrets = {
            { id = "turret_fl", offset = { -14, 8, -32 }, radius = 6.5, hp = 260, fire_rate = 1.1, damage = 16 },
            { id = "turret_fr", offset = { 14, 8, -32 }, radius = 6.5, hp = 260, fire_rate = 1.1, damage = 16 },
            { id = "turret_rl", offset = { -16, 8, 18 }, radius = 6.5, hp = 260, fire_rate = 0.9, damage = 20 },
            { id = "turret_rr", offset = { 16, 8, 18 }, radius = 6.5, hp = 260, fire_rate = 0.9, damage = 20 },
        },
        reactor = { id = "reactor", offset = { 0, 2, -2 }, radius = 10.0, hp = 950 },
    },
    beacons = {},
    pickups = {
        { kind = "repair", x = -75, y = 15, z = 45, radius = 9.0, respawn = 16.0 },
        { kind = "charge", x = 75, y = 15, z = 45, radius = 9.0, respawn = 16.0 },
        { kind = "repair", x = 0, y = -38, z = 80, radius = 9.0, respawn = 16.0 },
    },
    spawns = {
        team1 = { { -32, 5, 235 }, { 32, 5, 235 }, { -85, 16, 215 }, { 85, -10, 215 }, { 0, 25, 255 } },
        team2 = { { -80, 35, -210 }, { 80, 35, -210 }, { 0, 65, -235 }, { -125, 0, -170 }, { 125, 0, -170 } },
    },
    rings = {},
    escort_path = {},
    wave_spawns = WAVE_SPAWNS,
}

-- ================================================================ CRYSTAL REEF
-- Icy splinter fields around a frozen research station. Narrow lanes between
-- giant luminous crystals, a hollow ice ring and a fast weaving race loop.
do
    local rings = ring_loop(0, 20, 0, 172, 164, 46, 14, math.pi * 0.5, 0.22)
    local path = { { -190, 15, 150 }, { -118, -50, 35 }, { -8, -22, -70 }, { 96, 42, -150 }, { 192, 0, -160 } }
    local beacons = {
        { id = "A", x = 0, y = 65, z = 0, radius = 22 },
        { id = "B", x = -152, y = -26, z = 96, radius = 22 },
        { id = "C", x = 150, y = 30, z = -92, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = 72, y = -60, z = 22, radius = 9.0, respawn = 18.0 },
        { kind = "charge", x = -76, y = 44, z = -72, radius = 9.0, respawn = 18.0 },
        { kind = "repair", x = 4, y = 34, z = 150, radius = 9.0, respawn = 18.0 },
    }
    local props = {
        { model = "crystal", x = -118, y = 8, z = -42, scale = 15, rot = 0.4, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = -82, y = -30, z = 72, scale = 12, rot = 1.1, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = 96, y = 22, z = 56, scale = 14, rot = 2.0, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = 132, y = -20, z = -66, scale = 16, rot = 0.7, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = -230, y = 40, z = 150, scale = 18, rot = 1.4, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = 168, y = 44, z = 138, scale = 13, rot = 2.6, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = 42, y = 72, z = -152, scale = 11, rot = 0.2, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = -46, y = -72, z = -132, scale = 12, rot = 1.8, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = 70, y = -45, z = 170, scale = 10, rot = 2.2, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = -195, y = -35, z = -18, scale = 14, rot = 0.9, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = 198, y = 10, z = 22, scale = 12, rot = 1.5, collider = { r = 1.0 }, keep_r = 7 },
        { model = "crystal", x = 58, y = 92, z = 82, scale = 9, rot = 2.9, collider = { r = 1.0 }, keep_r = 7 },
        { model = "comet", x = -40, y = 88, z = 40, scale = 8, rot = 0.6, collider = { r = 1.5 }, keep_r = 10 },
        { model = "comet", x = 150, y = -75, z = -150, scale = 7, rot = 2.4, collider = { r = 1.5 }, keep_r = 10 },
    }
    local keep = build_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 62 }, { -150, 25, 95, 56 },
    })
    M.LAYOUTS.crystal = {
        id = "crystal",
        theme = "cryo",
        station = { x = 0, y = 0, z = 0, core_radius = 17.0 },
        hollow = { x = -150, y = 25, z = 95, scale = 26.0 },
        asteroids = gen_field(2026, 14, 10, 24, 80, 320, keep, 24, { 1, 2, 5 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ================================================================== FOUNDRY
-- Industrial ore refinery: a ring station, drill platforms, slag rocks and a
-- dense metallic belt. Warm furnace light, thick asteroid cover.
do
    local rings = ring_loop(0, 20, 0, 184, 176, 42, 14, math.pi * 0.5, 0.20)
    local path = { { -195, 10, 160 }, { -115, -35, 45 }, { 0, -20, -70 }, { 110, 30, -160 }, { 205, 5, -175 } }
    local beacons = {
        { id = "A", x = 0, y = 55, z = 0, radius = 24 },
        { id = "B", x = -150, y = -32, z = 92, radius = 22 },
        { id = "C", x = 148, y = 30, z = -92, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = 80, y = -55, z = 15, radius = 9.0, respawn = 17.0 },
        { kind = "charge", x = -85, y = 38, z = -65, radius = 9.0, respawn = 17.0 },
        { kind = "repair", x = 0, y = 40, z = 155, radius = 9.0, respawn = 17.0 },
    }
    local props = {
        { model = "rig", x = -118, y = 0, z = 58, scale = 6.0, rot = 0.3, collider = { r = 3.2 }, keep_r = 10 },
        { model = "rig", x = 112, y = 26, z = 88, scale = 5.5, rot = 1.2, collider = { r = 3.2 }, keep_r = 10 },
        { model = "rig", x = -58, y = -40, z = -128, scale = 7.0, rot = 2.0, collider = { r = 3.2 }, keep_r = 10 },
        { model = "rig", x = 142, y = -16, z = -42, scale = 6.0, rot = 0.8, collider = { r = 3.2 }, keep_r = 10 },
        { model = "rig", x = -152, y = 34, z = -82, scale = 5.5, rot = 1.7, collider = { r = 3.2 }, keep_r = 10 },
        { model = "rig", x = 36, y = 62, z = 146, scale = 5.0, rot = 2.5, collider = { r = 3.2 }, keep_r = 10 },
        { model = "rig", x = 72, y = -56, z = -154, scale = 6.0, rot = 0.5, collider = { r = 3.2 }, keep_r = 10 },
    }
    local keep = build_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 62 }, { 140, -30, -110, 52 },
    })
    M.LAYOUTS.foundry = {
        id = "foundry",
        theme = "ember",
        station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
        hollow = { x = 140, y = -30, z = -110, scale = 28.0 },
        asteroids = gen_field(7331, 16, 11, 24, 80, 315, keep, 24, { 1, 3, 4 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ========================================================== DREADNOUGHT GRAVEYARD
-- A silent boneyard of broken capital ships around a failing repair station.
-- Long hulls form cover lanes; ghost-light nebula and drifting debris.
do
    local rings = ring_loop(0, 10, 0, 158, 186, 40, 12, 0.15, 0.28)
    local path = { { -190, 20, 160 }, { -95, 45, 40 }, { 20, -35, -70 }, { 125, 20, -160 }, { 200, -5, -120 } }
    local beacons = {
        { id = "A", x = 0, y = 55, z = 0, radius = 22 },
        { id = "B", x = -148, y = 28, z = 140, radius = 22 },
        { id = "C", x = 140, y = -25, z = -70, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -70, y = -25, z = 45, radius = 9.0, respawn = 16.0 },
        { kind = "charge", x = 72, y = 18, z = -45, radius = 9.0, respawn = 16.0 },
        { kind = "repair", x = 0, y = -40, z = 90, radius = 9.0, respawn = 16.0 },
    }
    local hull_colliders = {
        { -0.2, 0, -3.4, 2.2 }, { 0.1, 0, 0.8, 2.3 },
        { 0, 0, 4.2, 2.0 }, { 0, 0, 6.2, 1.5 },
    }
    local props = {
        { model = "derelict", x = -210, y = 10, z = 70, scale = 5.5, rot = 0.3,
          colliders = hull_colliders, keep_r = 16 },
        { model = "derelict", x = 200, y = -18, z = -140, scale = 6.0, rot = 2.1,
          colliders = hull_colliders, keep_r = 16 },
        { model = "derelict", x = 30, y = 58, z = 150, scale = 4.6, rot = 0.9,
          colliders = hull_colliders, keep_r = 16 },
        { model = "derelict", x = -58, y = -44, z = -168, scale = 5.0, rot = 1.7,
          colliders = hull_colliders, keep_r = 16 },
        { model = "derelict", x = 205, y = 18, z = 30, scale = 4.2, rot = 2.8,
          colliders = hull_colliders, keep_r = 16 },
    }
    local keep = build_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 62 }, { -135, 30, -70, 46 },
    })
    M.LAYOUTS.graveyard = {
        id = "graveyard",
        theme = "miasma",
        station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
        hollow = { x = -135, y = 30, z = -70, scale = 24.0 },
        asteroids = gen_field(5150, 12, 9, 22, 80, 320, keep, 24, { 2, 4, 5 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- =================================================================== NEXUS
-- Precursor jump-gate crossroads: four colossal gates frame the arena, alien
-- monoliths drift between them, and the race loop threads the gate apertures.
do
    local rings = ring_loop(0, 0, 0, 172, 172, 6, 12, 0.0, 0.0)
    local path = { { 0, 0, 172 }, { 172, 0, 0 }, { 0, 0, -172 }, { -172, 0, 0 }, { 0, 0, 172 } }
    local beacons = {
        { id = "A", x = 0, y = 60, z = 0, radius = 22 },
        { id = "B", x = 0, y = 0, z = 172, radius = 22 },
        { id = "C", x = 0, y = 0, z = -172, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -80, y = 0, z = 0, radius = 9.0, respawn = 18.0 },
        { kind = "charge", x = 80, y = 0, z = 0, radius = 9.0, respawn = 18.0 },
        { kind = "repair", x = 0, y = -55, z = 0, radius = 9.0, respawn = 18.0 },
    }
    local gate_collider = { kind = "torus", major_r = 4.6, minor_r = 0.52 }
    local gate_collider_x = { kind = "torus", major_r = 4.6, minor_r = 0.52, ax = 1, az = 0 }
    local props = {
        { model = "gate", x = 0, y = 0, z = 172, scale = 4.2, rot = 0.0,
          collider = gate_collider, keep_always = true },
        { model = "gate", x = 0, y = 0, z = -172, scale = 4.2, rot = 0.0,
          collider = gate_collider, keep_always = true },
        { model = "gate", x = 172, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5,
          collider = gate_collider_x, keep_always = true },
        { model = "gate", x = -172, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5,
          collider = gate_collider_x, keep_always = true },
        { model = "monolith", x = -78, y = 32, z = 62, scale = 7.0, rot = 0.4,
          collider = { r = 1.5 }, keep_r = 10 },
        { model = "monolith", x = 84, y = -28, z = -64, scale = 6.0, rot = 2.2,
          collider = { r = 1.5 }, keep_r = 10 },
        { model = "monolith", x = 0, y = 78, z = 0, scale = 5.0, rot = 1.0,
          collider = { r = 1.5 }, keep_r = 10 },
    }
    local keep = build_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 58 }, { 0, 0, 172, 36 }, { 0, 0, -172, 36 },
        { 172, 0, 0, 36 }, { -172, 0, 0, 36 }, { 0, 78, 0, 28 },
    })
    M.LAYOUTS.nexus = {
        id = "nexus",
        theme = "abyss",
        station = { x = 0, y = 0, z = 0, core_radius = 15.0 },
        hollow = nil,
        asteroids = gen_field(9091, 10, 12, 26, 100, 330, keep, 26, { 2, 3, 5 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ================================================================== CALDERA
-- Volcanic mining caldera: a broken glowing rim, drill rigs, comets and dense
-- low cover around a central refinery. The warm counterpart to Crystal Reef.
do
    local rings = ring_loop(0, 18, 0, 176, 168, 48, 14, math.pi * 0.5, 0.24)
    local path = { { -190, 20, 150 }, { -105, -35, 40 }, { 0, -10, -75 }, { 110, 35, -160 }, { 200, 0, -150 } }
    local beacons = {
        { id = "A", x = 0, y = 62, z = 0, radius = 22 },
        { id = "B", x = -150, y = -30, z = 82, radius = 22 },
        { id = "C", x = 148, y = -30, z = -92, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = 76, y = -54, z = 18, radius = 9.0, respawn = 17.0 },
        { kind = "charge", x = -82, y = 42, z = -68, radius = 9.0, respawn = 17.0 },
        { kind = "repair", x = 0, y = 34, z = 156, radius = 9.0, respawn = 17.0 },
    }
    local props = {
        { model = "rig", x = -112, y = 4, z = -58, scale = 6.0, rot = 0.3, collider = { r = 3.2 }, keep_r = 12 },
        { model = "rig", x = 118, y = 28, z = 92, scale = 5.5, rot = 1.2, collider = { r = 3.2 }, keep_r = 12 },
        { model = "rig", x = -58, y = -42, z = -136, scale = 7.0, rot = 2.0, collider = { r = 3.2 }, keep_r = 12 },
        { model = "rig", x = 158, y = -16, z = -38, scale = 6.0, rot = 0.8, collider = { r = 3.2 }, keep_r = 12 },
        { model = "comet", x = 42, y = 86, z = 48, scale = 8.0, rot = 0.6, collider = { r = 1.5 }, keep_r = 11 },
        { model = "comet", x = -188, y = -42, z = 148, scale = 7.0, rot = 2.4, collider = { r = 1.5 }, keep_r = 11 },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 66 }, { -150, 20, 82, 46 },
    }, props)
    M.LAYOUTS.caldera = {
        id = "caldera",
        theme = "magma",
        station = { x = 0, y = 0, z = 0, core_radius = 17.0 },
        hollow = { x = -150, y = 20, z = 82, scale = 34.0 },
        asteroids = gen_field(3141, 22, 9, 24, 80, 315, keep, 24, { 4, 4, 1, 3 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ================================================================== GLACIER
-- Frozen canyon: dense ice splinters, luminous crystal blades, a hollow ice
-- ring and two comets. Brighter and more claustrophobic than Crystal Reef.
do
    local rings = ring_loop(0, 18, 0, 166, 176, 46, 14, math.pi * 0.5, 0.20)
    local path = { { -190, 15, 150 }, { -120, -46, 44 }, { -4, -18, -70 }, { 100, 40, -154 }, { 196, 0, -160 } }
    local beacons = {
        { id = "A", x = 0, y = 58, z = 0, radius = 22 },
        { id = "B", x = -158, y = -28, z = 108, radius = 22 },
        { id = "C", x = 150, y = -30, z = -110, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = 70, y = -54, z = 18, radius = 9.0, respawn = 18.0 },
        { kind = "charge", x = -76, y = 44, z = -72, radius = 9.0, respawn = 18.0 },
        { kind = "repair", x = 0, y = -32, z = 152, radius = 9.0, respawn = 18.0 },
    }
    local props = {
        { model = "crystal", x = -112, y = 10, z = -44, scale = 15, rot = 0.4, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = -78, y = -32, z = 70, scale = 12, rot = 1.1, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = 98, y = 22, z = 58, scale = 14, rot = 2.0, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = 124, y = -24, z = -58, scale = 16, rot = 0.7, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = -205, y = 40, z = 140, scale = 18, rot = 1.4, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = 170, y = 44, z = 132, scale = 13, rot = 2.6, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = 44, y = 74, z = -150, scale = 11, rot = 0.2, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = -48, y = -74, z = -132, scale = 12, rot = 1.8, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = 72, y = -46, z = 168, scale = 10, rot = 2.2, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = -196, y = -38, z = -18, scale = 14, rot = 0.9, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = 200, y = 10, z = 22, scale = 12, rot = 1.5, collider = { r = 1.0 }, keep_r = 8 },
        { model = "crystal", x = 58, y = 92, z = 82, scale = 9, rot = 2.9, collider = { r = 1.0 }, keep_r = 8 },
        { model = "comet", x = -40, y = 88, z = 40, scale = 8, rot = 0.6, collider = { r = 1.5 }, keep_r = 10 },
        { model = "comet", x = 150, y = -75, z = -150, scale = 7, rot = 2.4, collider = { r = 1.5 }, keep_r = 10 },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 64 }, { -158, 28, 108, 44 },
    }, props)
    M.LAYOUTS.glacier = {
        id = "glacier",
        theme = "glacier",
        station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
        hollow = { x = -158, y = 28, z = 108, scale = 28.0 },
        asteroids = gen_field(2718, 20, 9, 22, 80, 320, keep, 24, { 5, 5, 2, 2 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ================================================================== DRYDOCK
-- Capital-ship drydock: six broken hulls and four ore rigs around a repair
-- station. Long sightlines broken by hull cover; a convoy lane snakes through.
do
    local rings = ring_loop(0, 12, 0, 182, 172, 36, 12, 0.0, 0.22)
    local path = { { -200, 20, 160 }, { -100, 40, 40 }, { 0, -20, -70 }, { 120, 25, -160 }, { 210, -5, -120 } }
    local beacons = {
        { id = "A", x = 0, y = 55, z = 0, radius = 22 },
        { id = "B", x = -150, y = -25, z = 118, radius = 22 },
        { id = "C", x = 150, y = 30, z = -108, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -70, y = -30, z = 40, radius = 9.0, respawn = 16.0 },
        { kind = "charge", x = 80, y = 20, z = -50, radius = 9.0, respawn = 16.0 },
        { kind = "repair", x = 0, y = 45, z = 160, radius = 9.0, respawn = 16.0 },
    }
    local hull_colliders = {
        { -0.2, 0, -3.4, 2.2 }, { 0.1, 0, 0.8, 2.3 },
        { 0, 0, 4.2, 2.0 }, { 0, 0, 6.2, 1.5 },
    }
    local props = {
        { model = "derelict", x = -205, y = 10, z = 80, scale = 6.0, rot = 0.3,
          colliders = hull_colliders, keep_r = 18 },
        { model = "derelict", x = 195, y = -20, z = -150, scale = 6.2, rot = 2.1,
          colliders = hull_colliders, keep_r = 18 },
        { model = "derelict", x = 30, y = 60, z = 170, scale = 4.8, rot = 0.9,
          colliders = hull_colliders, keep_r = 18 },
        { model = "derelict", x = -60, y = -45, z = -180, scale = 5.2, rot = 1.7,
          colliders = hull_colliders, keep_r = 18 },
        { model = "derelict", x = 215, y = 15, z = 40, scale = 4.4, rot = 2.8,
          colliders = hull_colliders, keep_r = 18 },
        { model = "derelict", x = -225, y = -10, z = -40, scale = 4.5, rot = 1.1,
          colliders = hull_colliders, keep_r = 18 },
        { model = "rig", x = -110, y = 0, z = 55, scale = 6.0, rot = 0.5, collider = { r = 3.2 }, keep_r = 12 },
        { model = "rig", x = 120, y = 25, z = 90, scale = 5.5, rot = 1.5, collider = { r = 3.2 }, keep_r = 12 },
        { model = "rig", x = -45, y = -35, z = -125, scale = 6.5, rot = 2.3, collider = { r = 3.2 }, keep_r = 12 },
        { model = "rig", x = 150, y = -18, z = -35, scale = 5.0, rot = 0.9, collider = { r = 3.2 }, keep_r = 12 },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 70 }, { -150, -25, 118, 46 }, { 150, 30, -108, 46 },
    }, props)
    M.LAYOUTS.drydock = {
        id = "drydock",
        theme = "rust",
        station = { x = 0, y = 0, z = 0, core_radius = 18.0 },
        hollow = nil,
        asteroids = gen_field(1618, 16, 10, 24, 90, 320, keep, 24, { 3, 1, 2 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- =================================================================== RING
-- Planetary ring around a gas giant: a thin, dense navigable annulus, two
-- precursor gates on the outer edge and a monolith spire above the relay.
do
    local rings = ring_loop(0, 0, 0, 222, 222, 4, 16, 0.0, 0.0)
    local path = { { 0, 0, 222 }, { 222, 0, 0 }, { 0, 0, -222 }, { -222, 0, 0 }, { 0, 0, 222 } }
    local beacons = {
        { id = "A", x = 0, y = 58, z = 0, radius = 22 },
        { id = "B", x = 0, y = 0, z = 230, radius = 22 },
        { id = "C", x = 0, y = 0, z = -230, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -70, y = 0, z = 0, radius = 9.0, respawn = 18.0 },
        { kind = "charge", x = 70, y = 0, z = 0, radius = 9.0, respawn = 18.0 },
        { kind = "repair", x = 0, y = -36, z = 0, radius = 9.0, respawn = 18.0 },
        { kind = "overcharge", x = 0, y = 36, z = 0, radius = 9.0, respawn = 22.0 },
    }
    local gate_collider_x = { kind = "torus", major_r = 4.6, minor_r = 0.52, ax = 1, az = 0 }
    local props = {
        { model = "gate", x = -278, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5,
          collider = gate_collider_x, keep_always = true },
        { model = "gate", x = 278, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5,
          collider = gate_collider_x, keep_always = true },
        { model = "monolith", x = 0, y = 120, z = 0, scale = 9.0, rot = 0.6,
          collider = { r = 1.5 }, keep_r = 12 },
        { model = "monolith", x = 0, y = -112, z = 0, scale = 7.0, rot = 1.8,
          collider = { r = 1.5 }, keep_r = 12 },
        { model = "comet", x = 90, y = 80, z = 280, scale = 7.0, rot = 0.4,
          collider = { r = 1.5 }, keep_r = 11 },
        { model = "comet", x = -90, y = -70, z = -285, scale = 8.0, rot = 2.2,
          collider = { r = 1.5 }, keep_r = 11 },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 70 }, { 0, 0, 230, 40 }, { 0, 0, -230, 40 },
        { -278, 0, 0, 36 }, { 278, 0, 0, 36 },
    }, props)
    M.LAYOUTS.ring = {
        id = "ring",
        theme = "ringworld",
        station = { x = 0, y = 0, z = 0, core_radius = 14.0 },
        hollow = nil,
        asteroids = gen_ring_field(8080, 30, 150, 305, 18, keep, 25, { 1, 2, 3, 4, 5 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ================================================================== CITADEL
-- Precursor Citadel: twin aligned slipstream jump gates form a high-speed tunnel
-- flanked by towering alien monoliths and luminous crystal clusters.
do
    local rings = ring_loop(0, 15, 0, 175, 195, 38, 14, 0.0, 0.18)
    local path = { { -185, -15, 170 }, { -95, 30, 65 }, { 0, 0, -25 }, { 105, -25, -110 }, { 195, 15, -165 } }
    local beacons = {
        { id = "A", x = 0, y = 72, z = 0, radius = 24 },
        { id = "B", x = -135, y = -18, z = -75, radius = 22 },
        { id = "C", x = 135, y = 18, z = 75, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -75, y = 24, z = 0, radius = 9.0, respawn = 17.0 },
        { kind = "charge", x = 75, y = -24, z = 0, radius = 9.0, respawn = 17.0 },
        { kind = "overcharge", x = 0, y = -58, z = 0, radius = 9.0, respawn = 22.0 },
        { kind = "repair", x = 0, y = 0, z = 145, radius = 9.0, respawn = 18.0 },
    }
    local gate_collider = { kind = "torus", major_r = 4.6, minor_r = 0.52 }
    local props = {
        { model = "gate", x = 0, y = 0, z = 115, scale = 4.2, rot = 0.0, collider = gate_collider, keep_always = true },
        { model = "gate", x = 0, y = 0, z = -115, scale = 4.2, rot = 0.0, collider = gate_collider, keep_always = true },
        { model = "monolith", x = -92, y = 42, z = 0, scale = 7.5, rot = 0.3, collider = { r = 1.5 }, keep_r = 12 },
        { model = "monolith", x = 92, y = -42, z = 0, scale = 7.5, rot = 1.9, collider = { r = 1.5 }, keep_r = 12 },
        { model = "monolith", x = 0, y = 115, z = -75, scale = 6.5, rot = 1.1, collider = { r = 1.5 }, keep_r = 12 },
        { model = "monolith", x = 0, y = -115, z = 75, scale = 6.5, rot = 2.7, collider = { r = 1.5 }, keep_r = 12 },
        { model = "crystal", x = -165, y = 28, z = 95, scale = 14, rot = 0.8, collider = { r = 1.0 }, keep_r = 9 },
        { model = "crystal", x = 165, y = -28, z = -95, scale = 14, rot = 2.2, collider = { r = 1.0 }, keep_r = 9 },
        { model = "crystal", x = -155, y = -40, z = -125, scale = 12, rot = 1.5, collider = { r = 1.0 }, keep_r = 9 },
        { model = "crystal", x = 155, y = 40, z = 125, scale = 12, rot = 0.2, collider = { r = 1.0 }, keep_r = 9 },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 62 }, { 0, 0, 115, 36 }, { 0, 0, -115, 36 },
    }, props)
    M.LAYOUTS.citadel = {
        id = "citadel",
        theme = "citadel",
        station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
        hollow = nil,
        asteroids = gen_field(6180, 14, 10, 22, 95, 325, keep, 25, { 2, 5, 3 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ================================================================ MAELSTROM
-- Plasma Maelstrom: chaotic storm vortex with derelict wrecks, volcanic rocks,
-- drill rigs and outer slipstream gates.
do
    local rings = ring_loop(0, 10, 0, 195, 195, 48, 14, 0.3, 0.24)
    local path = { { -205, 18, 155 }, { -105, -30, 60 }, { 0, 22, -45 }, { 115, -24, -130 }, { 205, 8, -165 } }
    local beacons = {
        { id = "A", x = 0, y = 0, z = 0, radius = 24 },
        { id = "B", x = -145, y = 34, z = 105, radius = 22 },
        { id = "C", x = 145, y = -34, z = -105, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -65, y = -38, z = 48, radius = 9.0, respawn = 17.0 },
        { kind = "charge", x = 65, y = 38, z = -48, radius = 9.0, respawn = 17.0 },
        { kind = "overcharge", x = 0, y = 78, z = 0, radius = 9.0, respawn = 21.0 },
        { kind = "repair", x = 0, y = -74, z = 0, radius = 9.0, respawn = 17.0 },
    }
    local hull_colliders = {
        { -0.2, 0, -3.4, 2.2 }, { 0.1, 0, 0.8, 2.3 },
        { 0, 0, 4.2, 2.0 }, { 0, 0, 6.2, 1.5 },
    }
    local gate_collider_x = { kind = "torus", major_r = 4.6, minor_r = 0.52, ax = 1, az = 0 }
    local props = {
        { model = "gate", x = -220, y = 0, z = 0, scale = 4.0, rot = math.pi * 0.5, collider = gate_collider_x, keep_always = true },
        { model = "gate", x = 220, y = 0, z = 0, scale = 4.0, rot = math.pi * 0.5, collider = gate_collider_x, keep_always = true },
        { model = "derelict", x = -135, y = 14, z = -95, scale = 5.4, rot = 0.7, colliders = hull_colliders, keep_r = 16 },
        { model = "derelict", x = 145, y = -18, z = 95, scale = 5.6, rot = 2.4, colliders = hull_colliders, keep_r = 16 },
        { model = "rig", x = 95, y = 42, z = 128, scale = 5.8, rot = 1.1, collider = { r = 3.2 }, keep_r = 12 },
        { model = "rig", x = -95, y = -42, z = -128, scale = 5.8, rot = 2.6, collider = { r = 3.2 }, keep_r = 12 },
        { model = "comet", x = 45, y = 94, z = -85, scale = 8.0, rot = 0.9, collider = { r = 1.5 }, keep_r = 11 },
        { model = "comet", x = -45, y = -94, z = 85, scale = 8.0, rot = 2.1, collider = { r = 1.5 }, keep_r = 11 },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 64 }, { -220, 0, 0, 36 }, { 220, 0, 0, 36 },
    }, props)
    M.LAYOUTS.maelstrom = {
        id = "maelstrom",
        theme = "maelstrom",
        station = nil,
        hollow = { x = 0, y = 0, z = 0, scale = 32.0 },
        asteroids = gen_field(4049, 20, 10, 24, 85, 325, keep, 24, { 4, 5, 3, 4 }),
        props = props,
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- Visual themes per campaign sector. Each sector gets a distinct deep-space
-- gradient, nebula colour, sun tint, planet-limb atmosphere and speed dust.
--  * kepler  — Sector 1 Kepler Verge: deep blue-teal.
--  * ion     — Sector 2 Asteroid Rift: cold indigo with icy crystal light.
--  * crimson — Sector 3 Nebula Core: saturated purple-magenta ion storm.
--  * void    — Sector 4 Void Core: anxious amber-orange dreadnought graveyard.
--  * abyss    — Nexus: alien violet precursor sky.
--  * magma    — Caldera: volcanic red-orange ash.
--  * glacier  — Glacier: pale cyan ice haze.
--  * rust     — Drydock: amber-brown industrial dusk.
--  * ringworld — Ringworld: deep blue planetary ring with a gas giant.
M.THEMES = {
    -- Kepler is the "ordinary arena" look from the art bible: deep violet space
    -- with a saturated magenta nebula and a huge ringed planet.
    kepler = {
        clear = { 0.055, 0.035, 0.140 }, stars = { 1.0, 0.94, 1.0, 1.0 },
        dust = { 0.55, 0.96, 1.0 }, nebula = { 0.68, 0.20, 0.60 }, nebula_alpha = 0.62,
        planet = { 0.95, 0.55, 0.95 }, sun = { 1.50, 1.20, 0.90 }, sky_rot = 0.10,
    },
    -- Ion: cold indigo with an electric blue cloud bank (hangar backdrop).
    ion = {
        clear = { 0.030, 0.040, 0.130 }, stars = { 0.90, 0.95, 1.0, 1.0 },
        dust = { 0.60, 0.82, 1.0 }, nebula = { 0.34, 0.48, 1.0 }, nebula_alpha = 0.58,
        planet = { 0.55, 0.74, 1.0 }, sun = { 1.25, 1.32, 1.55 }, sky_rot = 0.20,
    },
    crimson = {
        clear = { 0.095, 0.018, 0.085 }, stars = { 1.0, 0.82, 0.95, 1.0 },
        dust = { 1.0, 0.55, 0.85 }, nebula = { 0.98, 0.22, 0.62 }, nebula_alpha = 0.68,
        planet = { 1.0, 0.36, 0.82 }, sun = { 1.68, 0.88, 1.22 }, sky_rot = -0.10,
    },
    -- Fire-amber dreadnought sky from the boss reference.
    void = {
        clear = { 0.110, 0.045, 0.020 }, stars = { 1.0, 0.86, 0.68, 1.0 },
        dust = { 1.0, 0.68, 0.30 }, nebula = { 1.0, 0.46, 0.12 }, nebula_alpha = 0.66,
        planet = { 1.0, 0.60, 0.24 }, sun = { 1.80, 1.08, 0.56 }, sky_rot = 0.12,
    },
    -- Location themes for the wider arena roster.
    cryo = {
        clear = { 0.028, 0.058, 0.135 }, stars = { 0.88, 0.96, 1.0, 1.0 },
        dust = { 0.66, 0.92, 1.0 }, nebula = { 0.34, 0.72, 1.0 }, nebula_alpha = 0.56,
        planet = { 0.58, 0.88, 1.0 }, sun = { 1.22, 1.38, 1.60 }, sky_rot = 0.18,
    },
    ember = {
        clear = { 0.105, 0.040, 0.016 }, stars = { 1.0, 0.84, 0.64, 1.0 },
        dust = { 1.0, 0.64, 0.28 }, nebula = { 1.0, 0.38, 0.08 }, nebula_alpha = 0.62,
        planet = { 1.0, 0.54, 0.20 }, sun = { 1.72, 0.98, 0.46 }, sky_rot = 0.08,
    },
    miasma = {
        clear = { 0.024, 0.085, 0.055 }, stars = { 0.78, 1.0, 0.86, 1.0 },
        dust = { 0.54, 1.0, 0.66 }, nebula = { 0.20, 0.96, 0.46 }, nebula_alpha = 0.54,
        planet = { 0.42, 0.94, 0.56 }, sun = { 1.12, 1.52, 1.02 }, sky_rot = 0.22,
    },
    abyss = {
        clear = { 0.060, 0.020, 0.115 }, stars = { 0.92, 0.78, 1.0, 1.0 },
        dust = { 0.72, 0.52, 1.0 }, nebula = { 0.64, 0.20, 1.0 }, nebula_alpha = 0.62,
        planet = { 0.74, 0.42, 1.0 }, sun = { 1.40, 0.82, 1.76 }, sky_rot = 0.15,
    },
    -- Second wave of location themes: volcanic, frozen, industrial and
    -- planetary-ring palettes for the expanded arena roster.
    magma = {
        clear = { 0.120, 0.028, 0.010 }, stars = { 1.0, 0.76, 0.60, 1.0 },
        dust = { 1.0, 0.54, 0.18 }, nebula = { 1.0, 0.22, 0.04 }, nebula_alpha = 0.64,
        planet = { 1.0, 0.44, 0.12 }, sun = { 1.82, 0.88, 0.32 }, sky_rot = -0.05,
    },
    glacier = {
        clear = { 0.020, 0.062, 0.115 }, stars = { 0.86, 0.96, 1.0, 1.0 },
        dust = { 0.62, 0.92, 1.0 }, nebula = { 0.26, 0.68, 1.0 }, nebula_alpha = 0.48,
        planet = { 0.50, 0.86, 1.0 }, sun = { 1.14, 1.38, 1.62 }, sky_rot = 0.25,
    },
    rust = {
        clear = { 0.085, 0.052, 0.028 }, stars = { 1.0, 0.86, 0.64, 1.0 },
        dust = { 0.94, 0.68, 0.34 }, nebula = { 0.72, 0.38, 0.16 }, nebula_alpha = 0.50,
        planet = { 0.82, 0.56, 0.32 }, sun = { 1.48, 1.04, 0.56 }, sky_rot = 0.10,
    },
    ringworld = {
        clear = { 0.024, 0.040, 0.110 }, stars = { 0.90, 0.95, 1.0, 1.0 },
        dust = { 0.58, 0.76, 1.0 }, nebula = { 0.30, 0.40, 0.98 }, nebula_alpha = 0.46,
        planet = { 0.76, 0.84, 1.0 }, sun = { 1.30, 1.22, 1.08 }, sky_rot = 0.00,
    },
    citadel = {
        clear = { 0.018, 0.080, 0.070 }, stars = { 0.86, 1.0, 0.94, 1.0 },
        dust = { 0.50, 1.0, 0.82 }, nebula = { 0.14, 0.94, 0.70 }, nebula_alpha = 0.52,
        planet = { 0.38, 0.95, 0.80 }, sun = { 1.54, 1.40, 0.86 }, sky_rot = 0.28,
    },
    maelstrom = {
        clear = { 0.060, 0.026, 0.130 }, stars = { 0.94, 0.86, 1.0, 1.0 },
        dust = { 0.58, 0.94, 1.0 }, nebula = { 0.32, 0.76, 1.0 }, nebula_alpha = 0.58,
        planet = { 0.90, 0.44, 1.0 }, sun = { 1.24, 1.46, 1.72 }, sky_rot = 0.16,
    },
}

function M.get_layout(id)
    return M.LAYOUTS[id] or M.LAYOUTS.rift
end

return M
