-- Arena check without the engine: luajit tools/test_arenas.lua
-- For every arena: routes, beacons, crates and spawns are free, pools are big enough, rules are sane.
package.path = "./?.lua;" .. package.path
local arenas = require("data.arenas_db")
local layout = require("modules.arena_layout")
local crates = require("modules.crates")
local campaign = require("data.campaign_db")

local ASTEROID_POOL, LANDMARK_POOL = 40, 26
do
    local f = assert(io.open("modules/pool_manager.lua", "rb")):read("*a")
    ASTEROID_POOL = tonumber(f:match("M%.ASTEROID_POOL = (%d+)"))
    LANDMARK_POOL = tonumber(f:match("M%.LANDMARK_POOL = (%d+)"))
end

local fails, checks = 0, 0
local function check(ok, text, ...)
    checks = checks + 1
    if not ok then
        fails = fails + 1
        print("  FAIL  " .. string.format(text, ...))
    end
end

-- Free space between a point and the nearest solid thing.
local function clearance(obs, x, y, z)
    local best, who = 1e9, nil
    for _, o in ipairs(obs) do
        local d
        if o.kind == "box" then
            local _, _, _, sq, depth = layout.box_closest_offset(x, y, z, o)
            d = depth > 0 and -depth or math.sqrt(sq)
        elseif o.kind == "torus" then
            local dx, dy, dz = x - o.x, y - o.y, z - o.z
            local a = dx * o.ax + dy * o.ay + dz * o.az
            local rx, ry, rz = dx - a * o.ax, dy - a * o.ay, dz - a * o.az
            local q = math.sqrt(rx * rx + ry * ry + rz * rz) - o.major_r
            d = math.sqrt(q * q + a * a) - o.minor_r
        else
            d = math.sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2 + (z - o.z) ^ 2) - o.r
        end
        if d < best then best, who = d, o end
    end
    return best, who
end

local function walk(path, closed, fn)
    for i = 1, closed and #path or #path - 1 do
        local a, b = path[i], path[i % #path + 1]
        for k = 0, 10 do
            local t = k / 10
            fn(a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, i)
        end
    end
end

local order = {}
for id in pairs(arenas.LAYOUTS) do order[#order + 1] = id end
table.sort(order)
for _, id in ipairs(order) do
    local L = arenas.LAYOUTS[id]
    local theme = arenas.THEMES[L.theme]
    check(L.id == id, "%s: id mismatch", id)
    check(theme ~= nil, "%s: no theme %s", id, tostring(L.theme))
    for _, key in ipairs({ "clear", "stars", "dust", "nebula", "planet", "rock", "rock2", "glow", "hull", "accent" }) do
        check(theme and theme[key], "%s: theme has no %s", id, key)
    end
    local plan = layout.plan(L, {})
    local rocks, marks = layout.pool_use(plan)
    check(rocks <= ASTEROID_POOL, "%s: %d rocks, the pool has %d", id, rocks, ASTEROID_POOL)
    check(marks <= LANDMARK_POOL, "%s: %d landmarks, the pool has %d", id, marks, LANDMARK_POOL)
    print(string.format("%-10s rocks %2d/%d  landmarks %2d/%d  obstacles %3d  spores %2d  lanes %d  fields %d", id, rocks, ASTEROID_POOL, marks, LANDMARK_POOL, #plan.obstacles, #plan.spores, #plan.lanes, #plan.fields))

    for team, list in pairs(L.spawns) do
        for i, p in ipairs(list) do check(clearance(plan.obstacles, p[1], p[2], p[3]) > 8, "%s: spawn %s %d is blocked (%.0f)", id, team, i, clearance(plan.obstacles, p[1], p[2], p[3])) end
    end
    for i, p in ipairs(L.wave_spawns) do
        local c = clearance(plan.obstacles, p[1], p[2], p[3])
        check(c > 4, "%s: wave spawn %d is blocked (%.0f)", id, i, c)
    end
    for _, b in ipairs(L.beacons) do
        local c = clearance(plan.obstacles, b.x, b.y, b.z)
        check(c > 12, "%s: beacon %s is blocked (%.0f)", id, b.id, c)
    end
    local fixed = {}
    for i, p in ipairs(L.pickups) do
        local c = clearance(plan.obstacles, p.x, p.y, p.z)
        check(c > 7, "%s: crate %d is blocked (%.0f)", id, i, c)
        fixed[i] = p
    end
    local s = crates.scatter(#plan.obstacles * 131 + #fixed, crates.SCATTER, plan.obstacles, fixed)
    check(#s == crates.SCATTER, "%s: only %d scattered crates", id, #s)

    if #L.rings > 0 then
        local race = layout.plan(L, { keepout = layout.route_keep(L.rings, 13, true), keep_r = 26, no_hollow = true, calm = true })
        for i, g in ipairs(L.rings) do
            local c = clearance(race.obstacles, g[1], g[2], g[3])
            check(c > 12, "%s: gate %d is blocked (%.0f)", id, i, c)
        end
        local worst, at = 1e9, 0
        walk(L.rings, true, function(x, y, z, i) local c = clearance(race.obstacles, x, y, z); if c < worst then worst, at = c, i end end)
        check(worst > 5, "%s: the race line hits something after gate %d (%.0f)", id, at, worst)
    end
    if #L.escort_path > 1 then
        local convoy = layout.plan(L, { keepout = layout.route_keep(L.escort_path, 30), keep_r = 30, calm = true })
        local worst, at = 1e9, 0
        walk(L.escort_path, false, function(x, y, z, i) local c = clearance(convoy.obstacles, x, y, z); if c < worst then worst, at = c, i end end)
        check(worst > 9, "%s: the convoy hits something on leg %d (%.0f)", id, at, worst)
    end
    for _, f in ipairs(plan.fields) do
        for d = 20, f.r, 10 do
            local vx, vy, vz = layout.field_push(f, f.x + d, f.y + 20, f.z)
            local v = math.sqrt(vx * vx + vy * vy + vz * vz)
            check(v < 30, "%s: the field is stronger than an engine (%.0f m/s at %d m)", id, v, d)
        end
    end
end

-- Bots lean out of the burning part of a field and ignore the harmless part.
for _, id in ipairs({ "horizon", "caldera" }) do
    local f = arenas.get_layout(id).fields[1]
    local ax, ay, az
    if f.kind == "lake" then ax, ay, az = layout.field_avoid(f, f.x + 20, f.y + f.h * 0.5, f.z)
    else ax, ay, az = layout.field_avoid(f, f.x + f.core, f.y, f.z) end
    check((f.kind == "lake" and ay or ax) > 1.2, "%s: a bot does not turn away from the burning zone", id)
    ax, ay, az = layout.field_avoid(f, f.x, f.y + 180, f.z)
    check(ax == 0 and ay == 0 and az == 0, "%s: a bot avoids a safe place", id)
end

-- Box colliders: outside, on a face, inside.
do
    local o = layout.plan({ props = { { model = "tower", x = 10, y = 0, z = 0, scale = 1, rot = math.pi / 2 } } }, {}).obstacles[1]
    local x, y, z, sq, depth = layout.box_closest_offset(30, 0.5, 0, o)
    check(math.abs(x - 12.4) < 0.01 and math.abs(math.sqrt(sq) - 12.4) < 0.01 and depth == 0, "box: outside offset %.2f", x)
    x, y, z, sq, depth = layout.box_closest_offset(16, 0.5, 0, o)
    check(x > 0 and math.abs(depth - 1.61) < 0.02, "box: inside pushes out through the near face (%.2f, %.2f)", x, depth)
end
-- Barges fade at both ends and never stop.
do
    local lane = layout.plan({ traffic = { { from = { -100, 0, 0 }, to = { 100, 0, 0 }, count = 2, speed = 10 } } }, {}).lanes[1]
    local x, _, _, k = layout.lane_point(lane, 1, 0)
    check(x == -100 and k == 0, "lane: starts hidden at the end (%.0f, %.2f)", x, k)
    x, _, _, k = layout.lane_point(lane, 1, 10)
    check(math.abs(x) < 0.01 and k == 1, "lane: full size in the middle (%.0f, %.2f)", x, k)
end
-- Missions and skirmishes use arenas that exist and fit the mode.
for _, m in ipairs(campaign.MISSIONS) do
    local L = arenas.LAYOUTS[m.layout]
    check(L ~= nil, "%s: no arena %s", m.id, m.layout)
    check(arenas.THEMES[m.theme or campaign.SECTORS[m.sector].theme] ~= nil, "%s: no theme", m.id)
    if m.mode == "survival" then check(L and L.station, "%s: survival needs a station", m.id) end
end
for _, p in ipairs(campaign.SKIRMISH) do
    for _, a in ipairs(p.layout_cycle) do
        check(arenas.LAYOUTS[a] ~= nil, "%s: no arena %s", p.id, a)
        if p.mode == "survival" then check(arenas.LAYOUTS[a] and arenas.LAYOUTS[a].station, "%s: %s has no station", p.id, a) end
    end
end
print(string.format("%d checks, %d failed", checks, fails))
os.exit(fails == 0 and 0 or 1)
