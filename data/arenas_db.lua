-- Arena layouts. All coordinates are metres, arena is a soft sphere of ARENA_RADIUS.
-- Each layout provides: obstacles, 3 beacons, pickups, team spawns, a race ring loop,
-- an escort path and wave entry points. Colliders of the props are in modules/arena_layout.lua.
-- Optional rules of an arena: fields (gravity, storm, lava heat), traffic (moving barges),
-- spores (burst when shot), orbit (rocks circle the centre), energy_regen (multiplier).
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

-- Points every ~26 m along a polyline: rocks keep off the whole route, not only its corners.
local function along(path, r, closed)
    local out = {}
    for i = 1, closed and #path or #path - 1 do
        local a, b = path[i], path[i % #path + 1]
        local n = math.max(1, math.ceil(dist3(a, b) / 26))
        for k = 0, n do
            local t = k / n
            out[#out + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, r }
        end
    end
    return out
end

local function join(...)
    local out = {}
    for _, list in ipairs({ ... }) do for _, v in ipairs(list) do out[#out + 1] = v end end
    return out
end

-- Rocks where `sample(rnd, i)` says: it returns x, y, z, r. Taken spots are tried again.
local function gen_shape(seed, count, sample, keepout, models, gap)
    local rnd, out, guard = lcg(seed), {}, 0
    while #out < count and guard < 5000 do
        guard = guard + 1
        local x, y, z, r = sample(rnd, #out + 1)
        local p, ok = { x, y, z }, true
        for _, k in ipairs(keepout) do
            if dist3(p, k) < r + k[4] then ok = false; break end
        end
        if ok then
            for _, o in ipairs(out) do
                if dist3(p, { o.x, o.y, o.z }) < r + o.r + (gap or 8) then ok = false; break end
            end
        end
        if ok then out[#out + 1] = { x = x, y = y, z = z, r = r, model = models[(#out % #models) + 1] } end
    end
    return out
end

-- Islands: one big rock with a flock of small ones around it. Giants stand exactly where they are put.
local function gen_islands(seed, centers, small, keepout, models)
    local out, keep = {}, join(keepout)
    for i, c in ipairs(centers) do
        out[i] = { x = c[1], y = c[2], z = c[3], r = c[4], model = models[(i % #models) + 1] }
        keep[#keep + 1] = { c[1], c[2], c[3], c[4] + 5 }
    end
    return join(out, gen_shape(seed, #centers * small, function(rnd, i)
        local c = centers[(i - 1) % #centers + 1]
        local a, h, d = rnd() * math.pi * 2, (rnd() * 2 - 1) * 0.7, c[4] + 14 + rnd() * 34
        return c[1] + math.cos(a) * d, c[2] + h * d, c[3] + math.sin(a) * d, 5 + rnd() * 7
    end, keep, models, 4))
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
    return join(keep, along(path or {}, 28), along(rings or {}, 18, true))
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
    props = {
        { model = "solar", x = 62, y = -52, z = -78, rot = 0.5 },
        { model = "solar", x = -70, y = 72, z = 92, rot = -0.4 },
    },
    traffic = { { from = { -330, -78, -190 }, to = { 330, -52, -150 }, count = 3, speed = 15 } },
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
    keep = join(keep, along(path, 26), along(rings, 18, true))
    keep[#keep + 1] = { 0, 0, 0, 56 }
    keep[#keep + 1] = { 0, -50, 80, 20 }
    keep[#keep + 1] = { 55, 38, -65, 20 }
    keep[#keep + 1] = { -80, 38, 40, 20 }
    M.LAYOUTS.belt = {
        id = "belt",
        theme = "ion",
        station = nil,
        hollow = { x = 0, y = 0, z = 0, scale = 34.0 },
        -- A river of rock: one dense meandering stream, open space on both sides.
        asteroids = gen_shape(1337, 36, function(rnd)
            local x = -315 + rnd() * 630
            return x, math.sin(x / 70) * 26 + (rnd() * 2 - 1) * 34, math.sin(x / 88 + 0.7) * 105 + (rnd() * 2 - 1) * 52, 7 + rnd() * rnd() * 20
        end, keep, { 1, 3, 2 }),
        beacons = beacons,
        pickups = {
            { kind = "repair", x = 0, y = -50, z = 80, radius = 9.0, respawn = 18.0 },
            { kind = "charge", x = 55, y = 38, z = -65, radius = 9.0, respawn = 18.0 },
            { kind = "repair", x = -80, y = 38, z = 40, radius = 9.0, respawn = 18.0 },
            { kind = "overcharge", x = 0, y = 68, z = 0, radius = 9.0, respawn = 22.0 },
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
    keep = join(keep, along(path, 26), along(rings, 18, true))
    keep[#keep + 1] = { 80, -65, 0, 20 }
    keep[#keep + 1] = { -80, 25, 95, 20 }
    M.LAYOUTS.nebula = {
        id = "nebula",
        theme = "crimson",
        station = { x = 0, y = -12, z = 0, core_radius = 18.0 },
        hollow = { x = 145, y = 38, z = 80, scale = 30.0 },
        -- Islands: a few giants, each with its own flock.
        asteroids = gen_islands(4242, {
            { -215, 35, -30, 34 }, { 120, -75, -150, 30 }, { 225, -30, 10, 32 }, { -95, -60, 165, 27 }, { 55, 105, 95, 25 },
        }, 5, keep, { 2, 1, 4 }),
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
        { model = "comet", x = -40, y = 88, z = 40, scale = 8, rot = 0.6, keep_r = 10 },
        { model = "comet", x = 150, y = -75, z = -150, scale = 7, rot = 2.4, keep_r = 10 },
    }
    -- Groves: a mother rock bristles with crystals that grow straight out of it.
    local groves = {
        { -112, 14, -36, 17 }, { 104, 26, 62, 16 }, { 168, -34, -58, 20 }, { -226, 34, 150, 22 }, { 34, -78, -140, 18 },
    }
    local mothers = {}
    for i, g in ipairs(groves) do
        mothers[i] = { x = g[1], y = g[2], z = g[3], r = g[4], model = i % 2 == 0 and 5 or 2 }
        for k = 1, 4 do
            local a, h = i * 1.3 + k * 1.75, (k % 2 == 0) and 0.75 or -0.25
            local dx, dy, dz = math.cos(a), h + (k == 1 and 0.6 or 0), math.sin(a)
            local n = math.sqrt(dx * dx + dy * dy + dz * dz)
            local d = g[4] * 1.15
            props[#props + 1] = { model = "crystal", x = g[1] + dx / n * d, y = g[2] + dy / n * d, z = g[3] + dz / n * d, scale = g[4] * (0.55 + 0.12 * (k % 3)), dir = { dx, dy, dz } }
        end
    end
    local keep = build_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 62 }, { -150, 25, 95, 56 },
    })
    M.LAYOUTS.crystal = {
        id = "crystal",
        theme = "cryo",
        station = { x = 0, y = 0, z = 0, core_radius = 17.0 },
        hollow = { x = -150, y = 25, z = 95, scale = 26.0 },
        asteroids = join(mothers, gen_field(2026, 10, 9, 18, 90, 320, join(keep, along(path, 26), groves), 40, { 1, 2, 5 })),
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
        { model = "rig", x = -118, y = 0, z = 58, scale = 6.0, rot = 0.3, keep_r = 10 },
        { model = "rig", x = 112, y = 26, z = 88, scale = 5.5, rot = 1.2, keep_r = 10 },
        { model = "rig", x = -58, y = -40, z = -128, scale = 7.0, rot = 2.0, keep_r = 10 },
        { model = "rig", x = 142, y = -16, z = -42, scale = 6.0, rot = 0.8, keep_r = 10 },
        { model = "rig", x = -152, y = 34, z = -82, scale = 5.5, rot = 1.7, keep_r = 10 },
        { model = "rig", x = 36, y = 62, z = 146, scale = 5.0, rot = 2.5, keep_r = 10 },
        { model = "rig", x = 72, y = -56, z = -154, scale = 6.0, rot = 0.5, keep_r = 10 },
    }
    local keep = build_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 62 }, { 140, -30, -110, 52 },
    })
    M.LAYOUTS.foundry = {
        id = "foundry",
        theme = "ember",
        traffic = {
            { from = { -330, -66, -46 }, to = { 330, -66, -46 }, count = 4, speed = 17 },
            { from = { 330, 78, 62 }, to = { -330, 78, 62 }, count = 3, speed = 15 },
        },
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
    local path = { { -190, 20, 160 }, { -95, 45, 40 }, { 10, -58, -52 }, { 125, 20, -160 }, { 200, -5, -120 } }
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
    local props = {
        { model = "derelict", x = -210, y = 10, z = 70, scale = 5.5, rot = 0.3, keep_r = 16 },
        { model = "derelict", x = 200, y = -18, z = -140, scale = 6.0, rot = 2.1, keep_r = 16 },
        { model = "derelict", x = 30, y = 58, z = 150, scale = 4.6, rot = 0.9, keep_r = 16 },
        { model = "derelict", x = -58, y = -44, z = -168, scale = 5.0, rot = 1.7, keep_r = 16 },
        { model = "derelict", x = 205, y = 18, z = 30, scale = 4.2, rot = 2.8, keep_r = 16 },
        { model = "arc_broken", piece = true, x = -95, y = 74, z = -140, scale = 10, rot = 0.7, rz = 1.1 },
        { model = "arc_broken", piece = true, x = 92, y = -66, z = 128, scale = 11, rot = 2.4, rz = -0.6 },
        { model = "arc_broken", piece = true, x = 115, y = 80, z = -10, scale = 8, rot = 1.2, rz = 2.2 },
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
-- monoliths drift between them, and the race loop runs inside the square of gates.
do
    local rings = ring_loop(0, 0, 0, 130, 130, 30, 12, 0.0, 0.0)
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
    local props = {
        { model = "gate", x = 0, y = 0, z = 172, scale = 4.2, rot = 0.0, keep_always = true },
        { model = "gate", x = 0, y = 0, z = -172, scale = 4.2, rot = 0.0, keep_always = true },
        { model = "gate", x = 172, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5, keep_always = true },
        { model = "gate", x = -172, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5, keep_always = true },
        { model = "monolith", x = -78, y = 32, z = 62, scale = 7.0, rot = 0.4, keep_r = 10 },
        { model = "monolith", x = 84, y = -28, z = -64, scale = 6.0, rot = 2.2, keep_r = 10 },
        { model = "monolith", x = 0, y = 94, z = 0, scale = 5.0, rot = 1.0, keep_r = 10 },
    }
    local keep = build_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 58 }, { 0, 0, 172, 36 }, { 0, 0, -172, 36 },
        { 172, 0, 0, 36 }, { -172, 0, 0, 36 }, { 0, 94, 0, 28 },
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
        { model = "rig", x = -112, y = 4, z = -58, scale = 6.0, rot = 0.3, keep_r = 12 },
        { model = "rig", x = 118, y = 28, z = 92, scale = 5.5, rot = 1.2, keep_r = 12 },
        { model = "rig", x = -58, y = -42, z = -136, scale = 7.0, rot = 2.0, keep_r = 12 },
        { model = "rig", x = 158, y = -16, z = -38, scale = 6.0, rot = 0.8, keep_r = 12 },
        { model = "comet", x = 42, y = 86, z = 48, scale = 8.0, rot = 0.6, keep_r = 11 },
        { model = "comet", x = -188, y = -42, z = 148, scale = 7.0, rot = 2.4, keep_r = 11 },
        { model = "disc", x = 0, y = -98, z = 0, scale = 156, keep_always = true,
          look = { style = 1, inner = { 1.0, 0.62, 0.14 }, outer = { 0.40, 0.06, 0.04 }, alpha = 1 } },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 66 }, { -150, 20, 82, 46 },
    }, props)
    M.LAYOUTS.caldera = {
        id = "caldera",
        theme = "magma",
        fields = { { kind = "lake", x = 0, y = -98, z = 0, r = 142, h = 32, lift = 15, dps = 26 } },
        station = { x = 0, y = 0, z = 0, core_radius = 17.0 },
        hollow = { x = -150, y = 36, z = 82, scale = 34.0 },
        -- The rim of the crater, then loose rocks above it.
        asteroids = join(gen_shape(3141, 15, function(rnd, i)
            local a, d = i / 15 * math.pi * 2 + rnd() * 0.2, 158 + rnd() * 26
            return math.cos(a) * d, -88 + rnd() * 30, math.sin(a) * d, 19 + rnd() * 11
        end, keep, { 4, 3 }, -4), gen_shape(2718, 9, function(rnd)
            local a, d = rnd() * math.pi * 2, 90 + rnd() * 220
            return math.cos(a) * d, 20 + rnd() * 90, math.sin(a) * d, 9 + rnd() * 9
        end, keep, { 4, 1 })),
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
        { kind = "charge", x = -76, y = 4, z = -62, radius = 9.0, respawn = 18.0 },
        { kind = "repair", x = 0, y = -32, z = 152, radius = 9.0, respawn = 18.0 },
    }
    local props = {
        { model = "crystal", x = -112, y = 10, z = -44, scale = 15, rot = 0.4, keep_r = 8 },
        { model = "crystal", x = -78, y = -32, z = 70, scale = 12, rot = 1.1, keep_r = 8 },
        { model = "crystal", x = 98, y = 22, z = 58, scale = 14, rot = 2.0, keep_r = 8 },
        { model = "crystal", x = 124, y = -24, z = -58, scale = 16, rot = 0.7, keep_r = 8 },
        { model = "crystal", x = -205, y = 40, z = 140, scale = 18, rot = 1.4, keep_r = 8 },
        { model = "crystal", x = 170, y = 44, z = 132, scale = 13, rot = 2.6, keep_r = 8 },
        { model = "crystal", x = 44, y = 74, z = -150, scale = 11, rot = 0.2, keep_r = 8 },
        { model = "crystal", x = -48, y = -74, z = -132, scale = 12, rot = 1.8, keep_r = 8 },
        { model = "crystal", x = 72, y = -46, z = 168, scale = 10, rot = 2.2, keep_r = 8 },
        { model = "crystal", x = -196, y = -38, z = -18, scale = 14, rot = 0.9, keep_r = 8 },
        { model = "crystal", x = 200, y = 10, z = 22, scale = 12, rot = 1.5, keep_r = 8 },
        { model = "crystal", x = 58, y = 92, z = 82, scale = 9, rot = 2.9, keep_r = 8 },
        { model = "comet", x = -40, y = 88, z = 40, scale = 8, rot = 0.6, keep_r = 10 },
        { model = "comet", x = 150, y = -75, z = -150, scale = 7, rot = 2.4, keep_r = 10 },
        -- Ice tunnel: three hollow rocks in a row, a fast way across the middle.
        { model = "hollow", x = -74, y = 52, z = -104, scale = 27, rot = math.pi * 0.5, rx = math.pi * 0.5 },
        { model = "hollow", x = 0, y = 56, z = -108, scale = 30, rot = math.pi * 0.5, rx = math.pi * 0.5 },
        { model = "hollow", x = 74, y = 52, z = -104, scale = 27, rot = math.pi * 0.5, rx = math.pi * 0.5 },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 64 }, { -158, 28, 108, 44 },
    }, props)
    M.LAYOUTS.glacier = {
        id = "glacier",
        theme = "glacier",
        station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
        hollow = { x = -158, y = 28, z = 108, scale = 28.0 },
        asteroids = gen_field(2718, 18, 9, 22, 80, 320, join(keep, along({ { -110, 52, -104 }, { 110, 52, -104 } }, 44)), 24, { 5, 5, 2, 2 }),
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
    local props = {
        { model = "derelict", x = -205, y = 10, z = 80, scale = 6.0, rot = 0.3, keep_r = 18 },
        { model = "derelict", x = 195, y = -20, z = -150, scale = 6.2, rot = 2.1, keep_r = 18 },
        { model = "derelict", x = 30, y = 60, z = 170, scale = 4.8, rot = 0.9, keep_r = 18 },
        { model = "derelict", x = -60, y = -45, z = -180, scale = 5.2, rot = 1.7, keep_r = 18 },
        { model = "derelict", x = 215, y = 15, z = 40, scale = 4.4, rot = 2.8, keep_r = 18 },
        { model = "derelict", x = -252, y = -8, z = -62, scale = 5.2, rot = 0, keep_r = 18 },
        { model = "rig", x = -110, y = 0, z = 55, scale = 6.0, rot = 0.5, keep_r = 12 },
        { model = "rig", x = 120, y = 25, z = 90, scale = 5.5, rot = 1.5, keep_r = 12 },
        { model = "rig", x = -45, y = -35, z = -125, scale = 6.5, rot = 2.3, keep_r = 12 },
        { model = "rig", x = 150, y = -18, z = -35, scale = 5.0, rot = 0.9, keep_r = 12 },
    }
    -- Dock ribs over the hull under repair.
    for i = 0, 3 do
        for k = 1, 5 do
            props[#props + 1] = { model = "arc", x = -252, y = -14, z = -110 + i * 32, scale = 4.6, rz = k * math.pi / 6 }
        end
    end
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 70 }, { -150, -25, 118, 46 }, { 150, 30, -108, 46 }, { -252, 0, -62, 84 },
    }, props)
    M.LAYOUTS.drydock = {
        id = "drydock",
        theme = "rust",
        traffic = { { from = { 330, -62, 70 }, to = { -330, -62, 10 }, count = 3, speed = 13 } },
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
    local props = {
        { model = "gate", x = -278, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5, keep_always = true },
        { model = "gate", x = 278, y = 0, z = 0, scale = 4.2, rot = math.pi * 0.5, keep_always = true },
        { model = "monolith", x = 0, y = 120, z = 0, scale = 9.0, rot = 0.6, keep_r = 12 },
        { model = "monolith", x = 0, y = -112, z = 0, scale = 7.0, rot = 1.8, keep_r = 12 },
        { model = "comet", x = 90, y = 80, z = 280, scale = 7.0, rot = 0.4, keep_r = 11 },
        { model = "comet", x = -90, y = -70, z = -285, scale = 8.0, rot = 2.2, keep_r = 11 },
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
    local path = { { -185, -15, 170 }, { -95, 30, 65 }, { 0, -52, -20 }, { 105, -25, -110 }, { 195, 15, -165 } }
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
    local props = {
        { model = "gate", x = 0, y = 0, z = 115, scale = 4.2 },
        { model = "gate", x = 0, y = 0, z = -115, scale = 4.2 },
        { model = "monolith", x = -92, y = 42, z = 0, scale = 7.5, rot = 0.3, keep_r = 12 },
        { model = "monolith", x = 92, y = -42, z = 0, scale = 7.5, rot = 1.9, keep_r = 12 },
        { model = "monolith", x = 0, y = 115, z = -75, scale = 6.5, rot = 1.1, keep_r = 12 },
        { model = "monolith", x = 0, y = -115, z = 75, scale = 6.5, rot = 2.7, keep_r = 12 },
        { model = "crystal", x = -165, y = 28, z = 95, scale = 14, rot = 0.8, keep_r = 9 },
        { model = "crystal", x = 165, y = -28, z = -95, scale = 14, rot = 2.2, keep_r = 9 },
        { model = "crystal", x = -155, y = -40, z = -125, scale = 12, rot = 1.5, keep_r = 9 },
        { model = "crystal", x = 155, y = 40, z = 125, scale = 12, rot = 0.2, keep_r = 9 },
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
-- Plasma Maelstrom: the storm carries ships and rocks around its eye. Wrecks, drill rigs
-- and outer slipstream gates.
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
    local props = {
        { model = "gate", x = -220, y = 0, z = 0, scale = 4.0, rot = math.pi * 0.5, keep_always = true },
        { model = "gate", x = 220, y = 0, z = 0, scale = 4.0, rot = math.pi * 0.5, keep_always = true },
        { model = "derelict", x = -135, y = 14, z = -95, scale = 5.4, rot = 0.7, keep_r = 16 },
        { model = "derelict", x = 145, y = -18, z = 95, scale = 5.6, rot = 2.4, keep_r = 16 },
        { model = "rig", x = 95, y = 42, z = 128, scale = 5.8, rot = 1.1, keep_r = 12 },
        { model = "rig", x = -95, y = -42, z = -128, scale = 5.8, rot = 2.6, keep_r = 12 },
        { model = "comet", x = 45, y = 94, z = -85, scale = 8.0, rot = 0.9, keep_r = 11 },
        { model = "comet", x = -45, y = -94, z = 85, scale = 8.0, rot = 2.1, keep_r = 11 },
        { model = "disc", x = 0, y = -92, z = 0, scale = 190, keep_always = true,
          look = { style = 0, inner = { 0.70, 0.96, 1.0 }, outer = { 0.52, 0.18, 0.92 }, radius = 0.05, twist = 3.4, speed = 0.30, arms = 3, alpha = 0.72 } },
    }
    local keep = layout_keep(rings, path, beacons, pickups, {
        { 0, 0, 0, 64 }, { -220, 0, 0, 36 }, { 220, 0, 0, 36 },
    }, props)
    M.LAYOUTS.maelstrom = {
        id = "maelstrom",
        theme = "maelstrom",
        station = nil,
        hollow = nil,
        fields = { { kind = "storm", x = 0, y = -72, z = 0, r = 290, pull = 5, swirl = 21 } },
        orbit = 0.05,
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

-- =================================================================== CANYON
-- Two walls of red rock, a floor, arches overhead. Fast lane inside, long flanks outside.
do
    local rings = {
        { 0, 8, 150 }, { 0, -4, 60 }, { 0, 10, -40 }, { 0, 0, -140 }, { 55, 10, -222 }, { 145, 22, -208 },
        { 206, 28, -115 }, { 218, 10, -5 }, { 206, -8, 105 }, { 150, 0, 196 }, { 62, 8, 226 }, { 4, 10, 226 },
    }
    local path = { { 0, 8, 218 }, { 0, 6, 110 }, { 0, -4, 0 }, { 0, 6, -110 }, { 0, 8, -218 } }
    local asteroids = {}
    for side = -1, 1, 2 do
        for i, z in ipairs({ -158, -106, -22, 22, 106, 158 }) do
            asteroids[#asteroids + 1] = { x = side * (94 + 7 * math.sin(i * 2.1 + side)), y = -14 + 7 * math.cos(i * 1.7), z = z, r = 33 + 3 * math.sin(i * 3.3), model = i % 3 + 1 }
        end
        for i, z in ipairs({ -132, 0, 132 }) do
            asteroids[#asteroids + 1] = { x = side * 104, y = 48 + 5 * i, z = z, r = 26, model = i % 2 + 3 }
        end
        for i, z in ipairs({ -70, 66 }) do
            asteroids[#asteroids + 1] = { x = side * 78, y = -78, z = z + side * 8, r = 30, model = i + 1 }
        end
    end
    for i, z in ipairs({ -150, -60, 40, 130 }) do
        asteroids[#asteroids + 1] = { x = (i % 2 == 0) and 12 or -14, y = -98, z = z, r = 40, model = (i % 2 == 0) and 1 or 4 }
    end
    M.LAYOUTS.canyon = {
        id = "canyon",
        theme = "canyon",
        asteroids = asteroids,
        props = {
            { model = "hollow", x = 0, y = 62, z = 92, scale = 31, rx = math.pi * 0.5 },
            { model = "hollow", x = 0, y = 62, z = -92, scale = 31, rx = math.pi * 0.5 },
            { model = "gate", x = 0, y = 8, z = 160, scale = 4.4 },
            { model = "gate", x = 0, y = 8, z = -160, scale = 4.4 },
            { model = "crystal", x = 58, y = -40, z = 30, scale = 11, dir = { -0.8, 0.7, 0.1 } },
            { model = "crystal", x = -58, y = -42, z = -30, scale = 11, dir = { 0.8, 0.7, -0.1 } },
            { model = "crystal", x = 70, y = 66, z = -128, scale = 9, dir = { -0.9, 0.5, 0.2 } },
            { model = "crystal", x = -70, y = 66, z = 128, scale = 9, dir = { 0.9, 0.5, -0.2 } },
            { model = "rig", x = -205, y = 34, z = -70, scale = 6, rot = 0.8 },
            { model = "rig", x = 250, y = -40, z = 40, scale = 6, rot = 2.1 },
            { model = "comet", x = 0, y = 150, z = -60, scale = 9, rot = 1.0 },
        },
        beacons = {
            { id = "A", x = 0, y = 4, z = 0, radius = 24 },
            { id = "B", x = -188, y = 10, z = 62, radius = 22 },
            { id = "C", x = 188, y = 0, z = -62, radius = 22 },
        },
        pickups = {
            { kind = "repair", x = 0, y = -30, z = 62, radius = 9.0, respawn = 18.0 },
            { kind = "charge", x = 0, y = 26, z = -62, radius = 9.0, respawn = 18.0 },
            { kind = "overcharge", x = 0, y = 104, z = 0, radius = 9.0, respawn = 22.0 },
        },
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- =================================================================== HELIOS
-- Solar farm in front of its star: rows of thin sails. Energy comes back faster here.
do
    local rings = ring_loop(0, 0, 0, 226, 196, 22, 12, math.pi * 0.5, 0.0)
    local path = { { -205, 10, 190 }, { -128, 0, 60 }, { -44, -58, -58 }, { 60, -52, -62 }, { 128, 0, -62 }, { 208, 8, -188 } }
    local beacons = {
        { id = "A", x = 0, y = 60, z = 0, radius = 22 },
        { id = "B", x = -128, y = 0, z = 60, radius = 22 },
        { id = "C", x = 128, y = 0, z = -60, radius = 22 },
    }
    local pickups = {
        { kind = "charge", x = 0, y = -46, z = 60, radius = 9.0, respawn = 17.0 },
        { kind = "repair", x = -44, y = 20, z = -62, radius = 9.0, respawn = 17.0 },
        { kind = "repair", x = 44, y = 20, z = 62, radius = 9.0, respawn = 17.0 },
    }
    local props = {}
    for r, z in ipairs({ -122, 0, 122 }) do
        for c, x in ipairs({ -168, -84, 84, 168 }) do
            local up = ((r + c) % 2 == 0) and 1 or -1
            props[#props + 1] = { model = "solar", x = x, y = up * 30, z = z, rot = 0.33, scale = 1.12 }
        end
    end
    for _, q in ipairs({ { 0, 104, -84 }, { 0, -104, 84 }, { -84, 96, 62 }, { 84, -96, -62 } }) do
        props[#props + 1] = { model = "solar", x = q[1], y = q[2], z = q[3], rot = 0.33, scale = 1.12 }
    end
    M.LAYOUTS.helios = {
        id = "helios",
        theme = "helios",
        energy_regen = 1.5,
        station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
        asteroids = gen_field(6021, 9, 6, 13, 200, 325, layout_keep(rings, path, beacons, pickups, nil, props), 24, { 1, 3, 5 }),
        props = props,
        traffic = {
            { from = { -330, -76, 62 }, to = { 330, -76, 62 }, count = 3, speed = 14 },
            { from = { 330, 80, -62 }, to = { -330, 80, -62 }, count = 3, speed = 14 },
        },
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ===================================================================== HIVE
-- Living pods around a giant heart. Spores between them burst when shot and set off each other.
do
    local rings = ring_loop(0, 12, 0, 172, 182, 38, 12, math.pi * 0.5, 0.12)
    local path = { { -200, 15, 170 }, { -118, 60, 62 }, { -20, 74, -20 }, { 96, 46, -110 }, { 200, 0, -175 } }
    local beacons = {
        { id = "A", x = 0, y = 84, z = 0, radius = 24 },
        { id = "B", x = -136, y = -14, z = 84, radius = 22 },
        { id = "C", x = 136, y = 14, z = -84, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = 74, y = -20, z = 40, radius = 9.0, respawn = 17.0 },
        { kind = "charge", x = -74, y = 20, z = -40, radius = 9.0, respawn = 17.0 },
        { kind = "overcharge", x = 0, y = -88, z = 0, radius = 9.0, respawn = 22.0 },
    }
    local props = {
        { model = "pod", x = 0, y = 0, z = 0, scale = 34, rot = 0.2 },
        { model = "pod", x = 34, y = 22, z = -24, scale = 19, rot = 1.0, rz = -0.6 },
        { model = "pod", x = -34, y = -18, z = 24, scale = 21, rot = 2.0, rz = 0.7 },
        { model = "pod", x = 12, y = -40, z = -18, scale = 17, rot = 0.6, rx = 0.5 },
        { model = "pod", x = -16, y = 38, z = 14, scale = 15, rot = 2.6, rx = -0.4 },
        { model = "pod", x = -196, y = 20, z = -60, scale = 24, rot = 0.4, rz = 0.3 },
        { model = "pod", x = -172, y = -14, z = -84, scale = 15, rot = 1.4, rz = -0.8 },
        { model = "pod", x = 196, y = -20, z = 60, scale = 24, rot = 2.4, rz = -0.3 },
        { model = "pod", x = 172, y = 14, z = 84, scale = 15, rot = 0.9, rz = 0.8 },
        { model = "pod", x = -62, y = -56, z = -150, scale = 20, rot = 1.9, rx = 0.4 },
        { model = "pod", x = -36, y = -76, z = -134, scale = 12, rot = 0.3 },
        { model = "pod", x = 62, y = 60, z = 150, scale = 20, rot = 2.9, rx = -0.4 },
        { model = "pod", x = 36, y = 82, z = 136, scale = 12, rot = 1.2 },
    }
    M.LAYOUTS.hive = {
        id = "hive",
        theme = "hive",
        asteroids = gen_field(7177, 15, 7, 17, 110, 325, layout_keep(rings, path, beacons, pickups, { { 0, 0, 0, 76 } }, props), 24, { 4, 2, 4, 1 }),
        props = props,
        spores = {
            { 84, 8, -6, 5.0 }, { 98, 24, 12, 4.2 }, { -84, -8, 6, 5.0 }, { -98, -24, -12, 4.2 },
            { 10, 28, 96, 5.0 }, { -10, -28, -96, 5.0 }, { -150, 26, 18, 4.6 }, { 150, -26, -18, 4.6 },
            { -96, 44, -110, 4.6 }, { 96, -44, 110, 4.6 }, { 0, -58, 58, 4.4 },
        },
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ===================================================================== PORT
-- Neon port: twelve towers in a grid, streets between them and barges that never stop.
do
    local rings = {
        { 0, 0, 160 }, { 0, 6, 72 }, { 0, -4, -20 }, { 0, 6, -112 }, { 46, 10, -192 }, { 126, 12, -200 },
        { 206, 2, -145 }, { 222, -10, -52 }, { 222, -10, 48 }, { 204, 0, 140 }, { 132, 8, 204 }, { 46, 6, 212 },
    }
    local path = { { -64, 0, 226 }, { 0, 0, 150 }, { 0, 8, 20 }, { 0, -6, -115 }, { 58, 0, -188 }, { 176, 10, -200 } }
    local beacons = {
        { id = "A", x = 0, y = 0, z = 0, radius = 24 },
        { id = "B", x = -113, y = 4, z = 0, radius = 22 },
        { id = "C", x = 113, y = -4, z = 0, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -113, y = -20, z = 112, radius = 9.0, respawn = 18.0 },
        { kind = "repair", x = 113, y = 20, z = -112, radius = 9.0, respawn = 18.0 },
        { kind = "charge", x = 0, y = 46, z = 0, radius = 9.0, respawn = 18.0 },
    }
    local props, n = {}, 0
    for _, z in ipairs({ -112, 0, 112 }) do
        for _, x in ipairs({ -152, -75, 75, 152 }) do
            n = n + 1
            props[n] = { model = "tower", x = x, y = 16 * math.sin(n * 2.3), z = z, rot = (n % 4) * math.pi * 0.5, scale = 1.12 + 0.24 * ((n * 7) % 5) / 4 }
        end
    end
    M.LAYOUTS.port = {
        id = "port",
        theme = "port",
        asteroids = gen_field(3030, 8, 9, 18, 235, 330, layout_keep(rings, path, beacons, pickups, nil, props), 24, { 1, 5 }),
        props = props,
        traffic = {
            { from = { -330, 20, 56 }, to = { 330, 20, 56 }, count = 4, speed = 20 },
            { from = { 330, -20, -56 }, to = { -330, -20, -56 }, count = 4, speed = 20 },
            { from = { -113, 72, -330 }, to = { -113, 72, 330 }, count = 3, speed = 17 },
            { from = { 113, -70, 330 }, to = { 113, -70, -330 }, count = 3, speed = 17 },
        },
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

-- ================================================================== HORIZON
-- Black hole in the middle: it pulls everyone in, burns up close and swings the rocks around.
do
    local rings = ring_loop(0, 0, 0, 158, 158, 30, 12, math.pi * 0.5, 0.0)
    local path = { { -208, 10, 170 }, { -168, 0, 30 }, { -112, -10, -112 }, { 20, 0, -168 }, { 165, 10, -152 } }
    -- Two belts, the gap between them is left for the spawns.
    local function belt(seed, count, r1, r2)
        return gen_shape(seed, count, function(rnd)
            local a, d = rnd() * math.pi * 2, r1 + rnd() * (r2 - r1)
            return math.cos(a) * d, (rnd() * 2 - 1) * 44, math.sin(a) * d, 7 + rnd() * 9
        end, {}, { 1, 4, 2, 3 })
    end
    M.LAYOUTS.horizon = {
        id = "horizon",
        theme = "horizon",
        fields = { { kind = "gravity", x = 0, y = 0, z = 0, r = 250, pull = 24, swirl = 10, core = 48, dps = 62 } },
        orbit = 0.065,
        asteroids = join(belt(1919, 15, 180, 208), belt(2929, 14, 288, 322)),
        props = {
            { model = "hole", x = 0, y = 0, z = 0, scale = 23, keep_always = true },
            { model = "disc", x = 0, y = 0, z = 0, scale = 112, rx = 0.20, rz = 0.12, keep_always = true,
              look = { style = 0, inner = { 1.0, 0.84, 0.52 }, outer = { 0.92, 0.26, 0.08 }, radius = 0.225, twist = 3.0, speed = 0.42, arms = 0, alpha = 0.96 } },
            { model = "derelict", x = 236, y = 74, z = -40, scale = 5.5, rot = 1.1, rz = 0.5 },
            { model = "derelict", x = -240, y = -70, z = 50, scale = 5.5, rot = 2.6, rz = -0.4 },
        },
        beacons = {
            { id = "A", x = 0, y = 16, z = 134, radius = 22 },
            { id = "B", x = -116, y = -8, z = -67, radius = 22 },
            { id = "C", x = 116, y = 8, z = -67, radius = 22 },
        },
        pickups = {
            { kind = "repair", x = 134, y = 10, z = 60, radius = 9.0, respawn = 17.0 },
            { kind = "repair", x = -134, y = -10, z = 60, radius = 9.0, respawn = 17.0 },
            { kind = "charge", x = 0, y = 0, z = -140, radius = 9.0, respawn = 17.0 },
            { kind = "overcharge", x = 0, y = 82, z = 0, radius = 9.0, respawn = 20.0 },
        },
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = { { 0, 35, -264 }, { 186, 15, -186 }, { -186, -15, -186 }, { 262, 45, 30 }, { -262, -35, 30 }, { 0, 110, -235 } },
    }
end

-- ==================================================================== TITAN
-- A torn habitat ring stands across the arena, both teams fight through its opening.
do
    local rings = ring_loop(0, 0, 0, 102, 214, 24, 12, math.pi * 0.5, 0.0)
    local path = { { -80, 10, 212 }, { -84, 0, 80 }, { -62, -46, -20 }, { 44, -44, -112 }, { 160, 10, -188 } }
    local beacons = {
        { id = "A", x = 0, y = 74, z = 0, radius = 22 },
        { id = "B", x = -96, y = -28, z = 92, radius = 22 },
        { id = "C", x = 96, y = 28, z = -92, radius = 22 },
    }
    local pickups = {
        { kind = "repair", x = -80, y = 30, z = -50, radius = 9.0, respawn = 17.0 },
        { kind = "charge", x = 80, y = -30, z = 50, radius = 9.0, respawn = 17.0 },
        { kind = "overcharge", x = 0, y = -92, z = 0, radius = 9.0, respawn = 22.0 },
    }
    local SC = 15.5
    local props, ring_keep = {}, {}
    for k = 0, 11 do
        local a = k * math.pi / 6
        ring_keep[#ring_keep + 1] = { math.cos(a) * SC * 10, math.sin(a) * SC * 10, 0, 46 }
        -- Two gaps: upper right and lower left. The beams next to them are torn.
        if k ~= 2 and k ~= 8 then
            local torn = k == 1 or k == 3 or k == 7 or k == 9
            props[#props + 1] = { model = torn and "arc_broken" or "arc", x = 0, y = 0, z = 0, scale = SC, rz = a, keep_r = 24 }
        end
    end
    props[#props + 1] = { model = "arc_broken", piece = true, x = 118, y = 150, z = -78, scale = 12, rot = 0.9, rz = 1.3 }
    props[#props + 1] = { model = "arc_broken", piece = true, x = -120, y = -146, z = 82, scale = 12, rot = 2.2, rz = -0.9 }
    props[#props + 1] = { model = "arc_broken", piece = true, x = 205, y = 40, z = 96, scale = 7, rot = 1.7, rz = 0.4 }
    M.LAYOUTS.titan = {
        id = "titan",
        theme = "titan",
        station = { x = 0, y = 0, z = 0, core_radius = 16.0 },
        asteroids = gen_field(5757, 14, 7, 17, 120, 325, layout_keep(rings, path, beacons, pickups, join(ring_keep, { { 118, 150, -78, 40 }, { -120, -146, 82, 40 }, { 205, 40, 96, 26 } })), 24, { 2, 5, 1 }),
        props = props,
        traffic = {
            { from = { 58, -84, 330 }, to = { 58, -84, -330 }, count = 3, speed = 17 },
            { from = { -58, 88, -330 }, to = { -58, 88, 330 }, count = 3, speed = 17 },
        },
        beacons = beacons,
        pickups = pickups,
        spawns = STD_SPAWNS,
        rings = rings,
        escort_path = path,
        wave_spawns = WAVE_SPAWNS,
    }
end

M.THEMES = require("data.themes_db")

-- Arenas with a rule of their own: the text is rule_<id>, shown after the first hint of the match.
M.RULES = { helios = true, hive = true, port = true, horizon = true, caldera = true, maelstrom = true, canyon = true }

function M.get_layout(id)
    return M.LAYOUTS[id] or M.LAYOUTS.rift
end

return M
