-- Turns an arena layout (data/arenas_db.lua) into a flat plan: what to place, what is solid,
-- what pulls, burns, moves or bursts. Pure Lua, no engine calls: tools/test_arenas.lua runs it as is.
local M = {}

-- ------------------------------------------------------------------ rotations
-- Quaternions are plain numbers x, y, z, w.
local function qmul(ax, ay, az, aw, bx, by, bz, bw)
    return aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz
end

local function rotate(qx, qy, qz, qw, x, y, z)
    local tx, ty, tz = 2 * (qy * z - qz * y), 2 * (qz * x - qx * z), 2 * (qx * y - qy * x)
    return x + qw * tx + qy * tz - qz * ty, y + qw * ty + qz * tx - qx * tz, z + qw * tz + qx * ty - qy * tx
end
M.rotate = rotate

-- Rotation of a prop: `dir` stands it up along a direction, then rx, rot (around Y) and rz.
local function prop_quat(p)
    local s = math.sin((p.rot or 0) * 0.5)
    local qx, qy, qz, qw = 0, s, 0, math.cos((p.rot or 0) * 0.5)
    if p.rx then qx, qy, qz, qw = qmul(qx, qy, qz, qw, math.sin(p.rx * 0.5), 0, 0, math.cos(p.rx * 0.5)) end
    if p.rz then qx, qy, qz, qw = qmul(qx, qy, qz, qw, 0, 0, math.sin(p.rz * 0.5), math.cos(p.rz * 0.5)) end
    if p.dir then
        local d = p.dir
        local len = math.sqrt(d[1] * d[1] + d[2] * d[2] + d[3] * d[3])
        local x, y, z = d[1] / len, d[2] / len, d[3] / len
        -- Shortest turn from +Y to the direction.
        local ax, ay, az, aw = z, 0, -x, 1 + y
        local n = math.sqrt(ax * ax + az * az + aw * aw)
        if n < 1e-4 then ax, ay, az, aw, n = 1, 0, 0, 0, 1 end
        qx, qy, qz, qw = qmul(ax / n, ay / n, az / n, aw / n, qx, qy, qz, qw)
    end
    return qx, qy, qz, qw
end

-- --------------------------------------------------------------------- shapes
-- Colliders in model units. Spheres: { x, y, z, r }. Boxes: half sizes. Tori: axis in model space.
local HULL = { { -0.2, 0, -3.4, 2.2 }, { 0.1, 0, 0.8, 2.3 }, { 0, 0, 4.2, 2.0 }, { 0, 0, 6.2, 1.5 } }
local ARC = {
    { box = { 0.75, 1.0, 1.45 }, at = { 9.80, 0, 0 } },
    { box = { 0.75, 0.95, 1.45 }, at = { 9.42, 1.83, 0 }, rz = 0.19 },
    { box = { 0.75, 0.95, 1.45 }, at = { 9.42, -1.83, 0 }, rz = -0.19 },
}
M.SHAPES = {
    crystal = { { 0, 0, 0, 1.0 } },
    comet = { { 0, 0, 0, 1.5 } },
    monolith = { { 0, 0, 0, 1.5 } },
    rig = { { 0, 0, 0, 3.2 } },
    pod = { { 0, 0, 0, 0.98 } },
    derelict = HULL,
    gate = { { torus = { 4.6, 0.52 }, axis = { 0, 0, 1 } } },
    hollow = { { torus = { 1.0, 0.36 }, axis = { 0, 1, 0 } } },
    solar = { { box = { 26.4, 11.6, 0.7 } } },
    tower = { { box = { 7.6, 27.5, 7.6 }, at = { 0, 0.5, 0 } } },
    cargo = { { box = { 4.0, 2.5, 14.6 } } },
    arc = ARC, arc_broken = ARC,
    hole = { { 0, 0, 0, 1.0 } },
    disc = {},
}
-- How far the shape reaches from its centre, in model units: used by keep-outs.
M.REACH = {
    crystal = 1.3, comet = 1.6, monolith = 1.9, rig = 3.2, pod = 1.3, derelict = 7.4, gate = 5.2, hollow = 1.4,
    solar = 27, tower = 28, cargo = 15, arc = 3.2, arc_broken = 3.2, hole = 1.0, disc = 0,
}
-- Pieces whose body is away from the origin of the model: ring sections hang on the ring line.
M.CENTER = { arc = { 9.9, 0, 0 }, arc_broken = { 9.9, 0, 0 } }
-- Models of the landmark pool; everything else lives in the asteroid pool.
M.LANDMARKS = { solar = true, tower = true, cargo = true, arc = true, arc_broken = true, pod = true, spore = true, hole = true, disc = true }

-- A keep-out point may carry its own radius: { x, y, z, r }.
local function near_any(x, y, z, pts, base, size)
    for i = 1, #pts do
        local p = pts[i]
        local dx, dy, dz = x - p[1], y - p[2], z - p[3]
        local r = (p[4] or base) + size
        if dx * dx + dy * dy + dz * dz < r * r then return true end
    end
    return false
end

-- World-space colliders of one placed model.
local function add_colliders(out, shape, x, y, z, qx, qy, qz, qw, sc)
    for i = 1, #shape do
        local c = shape[i]
        local at = c.at or ((c.torus or c.box) and { 0, 0, 0 }) or c
        local ox, oy, oz = rotate(qx, qy, qz, qw, at[1] * sc, at[2] * sc, at[3] * sc)
        local o = { x = x + ox, y = y + oy, z = z + oz }
        if c.torus then
            o.kind = "torus"
            o.major_r, o.minor_r = c.torus[1] * sc, c.torus[2] * sc
            o.ax, o.ay, o.az = rotate(qx, qy, qz, qw, c.axis[1], c.axis[2], c.axis[3])
        elseif c.box then
            local bx, by, bz, bw = qx, qy, qz, qw
            if c.rz then bx, by, bz, bw = qmul(qx, qy, qz, qw, 0, 0, math.sin(c.rz * 0.5), math.cos(c.rz * 0.5)) end
            o.kind = "box"
            o.hx, o.hy, o.hz = c.box[1] * sc, c.box[2] * sc, c.box[3] * sc
            o.r = math.sqrt(o.hx * o.hx + o.hy * o.hy + o.hz * o.hz) -- bounding ball: quick reject
            o.ux, o.uy, o.uz = rotate(bx, by, bz, bw, 1, 0, 0)
            o.vx, o.vy, o.vz = rotate(bx, by, bz, bw, 0, 1, 0)
            o.wx, o.wy, o.wz = rotate(bx, by, bz, bw, 0, 0, 1)
        else
            o.r = c[4] * sc
        end
        out[#out + 1] = o
    end
end

--- Points along a route for `keepout`: corners keep the default radius, the legs between them get `leg_r`.
function M.route_keep(path, leg_r, closed)
    local out = {}
    for i = 1, #path do out[i] = { path[i][1], path[i][2], path[i][3] } end
    for i = 1, closed and #path or #path - 1 do
        local a, b = path[i], path[i % #path + 1]
        local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
        local n = math.max(2, math.ceil(math.sqrt(dx * dx + dy * dy + dz * dz) / 18))
        for k = 1, n - 1 do
            local t = k / n
            out[#out + 1] = { a[1] + dx * t, a[2] + dy * t, a[3] + dz * t, leg_r }
        end
    end
    return out
end

--- Nearest point of a box collider. Returns the offset from it, its square and how deep
--- inside the point is (0 outside): push out by `depth + radius` along the offset.
function M.box_closest_offset(px, py, pz, o)
    local dx, dy, dz = px - o.x, py - o.y, pz - o.z
    local a = dx * o.ux + dy * o.uy + dz * o.uz
    local b = dx * o.vx + dy * o.vy + dz * o.vz
    local c = dx * o.wx + dy * o.wy + dz * o.wz
    local ca = math.max(-o.hx, math.min(o.hx, a))
    local cb = math.max(-o.hy, math.min(o.hy, b))
    local cc = math.max(-o.hz, math.min(o.hz, c))
    local ra, rb, rc = a - ca, b - cb, c - cc
    local depth = 0
    if ra == 0 and rb == 0 and rc == 0 then
        -- Inside: leave through the closest face.
        local da, db, dc = o.hx - math.abs(a), o.hy - math.abs(b), o.hz - math.abs(c)
        local e = 0.01
        if da <= db and da <= dc then ra, depth = (a < 0) and -e or e, da
        elseif db <= dc then rb, depth = (b < 0) and -e or e, db
        else rc, depth = (c < 0) and -e or e, dc end
        depth = depth + e
    end
    local x = ra * o.ux + rb * o.vx + rc * o.wx
    local y = ra * o.uy + rb * o.vy + rc * o.wy
    local z = ra * o.uz + rb * o.vz + rc * o.wz
    return x, y, z, ra * ra + rb * rb + rc * rc, depth
end

-- -------------------------------------------------------------------- traffic
--- Place on a lane at a given time: x, y, z, scale. Barges fade in and out at the ends.
function M.lane_point(lane, i, time)
    local d = (i - 1) / lane.count * lane.len + time * lane.speed
    d = d % lane.len
    local t = d / lane.len
    local edge = math.min(1, d / 26, (lane.len - d) / 26)
    return lane.a[1] + (lane.b[1] - lane.a[1]) * t, lane.a[2] + (lane.b[2] - lane.a[2]) * t,
        lane.a[3] + (lane.b[3] - lane.a[3]) * t, edge * edge * (3 - 2 * edge)
end

-- --------------------------------------------------------------------- fields
--- Push of a gravity well or a storm at a point: velocity x, y, z and danger 0..1.
--- pull — m/s towards the centre next to the core, swirl — m/s around the axis.
function M.field_push(f, x, y, z)
    local dx, dy, dz = f.x - x, f.y - y, f.z - z
    if f.kind == "lake" then
        -- Heat above a lava lake: lifts the ship and burns it close to the surface.
        if dx * dx + dz * dz > f.r * f.r then return 0, 0, 0, 0 end
        local h = -dy
        if h > f.h then return 0, 0, 0, 0 end
        local k = 1 - math.max(0, h) / f.h
        return 0, (f.lift or 0) * k, 0, k > 0.45 and k or 0
    end
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d >= f.r or d < 1e-3 then return 0, 0, 0, 0 end
    local k = (1 - d / f.r)
    k = k * math.sqrt(k)
    local p = (f.pull or 0) * k / d
    local vx, vy, vz = dx * p, dy * p, dz * p
    local flat = math.sqrt(dx * dx + dz * dz)
    if (f.swirl or 0) ~= 0 and flat > 1 then
        vx = vx - dz / flat * f.swirl * k
        vz = vz + dx / flat * f.swirl * k
    end
    local danger = 0
    if f.core and d < f.core then danger = 1 - 0.6 * d / f.core end
    return vx, vy, vz, danger
end

--- How a bot leans away from the part of a field that burns: a steering vector, zero when it is safe.
--- Stronger than a dogfight goal near the edge, so a chase never ends in the core.
function M.field_avoid(f, x, y, z)
    if f.kind == "lake" then
        local dx, dz = x - f.x, z - f.z
        local h = y - f.y
        local safe = f.h * 1.7
        if dx * dx + dz * dz > f.r * f.r or h > safe then return 0, 0, 0 end
        return 0, 3.6 * (1 - math.max(0, h) / safe), 0
    end
    if not f.core then return 0, 0, 0 end
    local dx, dy, dz = x - f.x, y - f.y, z - f.z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    local safe = f.core + 46
    if d >= safe or d < 1e-3 then return 0, 0, 0 end
    local k = 4.2 * (safe - d) / 46 / d
    return dx * k, dy * k, dz * k
end

-- ------------------------------------------------------------------- the plan
--- opts: keepout = { {x,y,z} }, keep_r, no_station, no_hollow, no_pickups, calm (nothing moves or bursts),
--- extra_obstacles.
function M.plan(L, opts)
    opts = opts or {}
    local keep, keep_r = opts.keepout or {}, opts.keep_r or 26
    local items, obstacles, gates, spores = {}, {}, {}, {}

    local function put(it, shape)
        items[#items + 1] = it
        local first = #obstacles + 1
        add_colliders(obstacles, shape, it.x, it.y, it.z, it.qx, it.qy, it.qz, it.qw, it.scale)
        it.colliders = {}
        for i = first, #obstacles do it.colliders[#it.colliders + 1] = obstacles[i] end
        return it
    end

    if L.station and not opts.no_station then
        local st = L.station
        items[#items + 1] = {
            model = "station", x = st.x, y = st.y, z = st.z, qx = 0, qy = 0, qz = 0, qw = 1, scale = 1, seed = 0,
            spin = { 0, 1, 0, 0.08, 0 }, colliders = {},
        }
        obstacles[#obstacles + 1] = { x = st.x, y = st.y, z = st.z, r = st.core_radius }
        obstacles[#obstacles + 1] = { kind = "torus", x = st.x, y = st.y, z = st.z, ax = 0, ay = 1, az = 0, major_r = 26, minor_r = 3.5 }
    end
    if L.hollow and not opts.no_hollow and not near_any(L.hollow.x, L.hollow.y, L.hollow.z, keep, keep_r, L.hollow.scale * 1.4) then
        local h = L.hollow
        put({ model = "hollow", x = h.x, y = h.y, z = h.z, qx = math.sin(math.pi / 4), qy = 0, qz = 0, qw = math.cos(math.pi / 4), scale = h.scale, seed = 1.7 }, M.SHAPES.hollow)
    end

    for _, a in ipairs(L.asteroids or {}) do
        if not near_any(a.x, a.y, a.z, keep, keep_r, a.r) then
            local phase = a.x * 0.37 + a.z * 0.11
            local it = {
                model = "mesh" .. math.max(1, math.min(5, a.model or 1)), x = a.x, y = a.y, z = a.z,
                qx = 0, qy = math.sin(phase * 0.5), qz = 0, qw = math.cos(phase * 0.5), scale = a.r, seed = math.abs(phase),
                spin = { math.sin(phase) * 0.45, 0.85, math.cos(phase) * 0.45, 0.04 + math.abs(math.sin(a.z * 0.17)) * 0.09, phase },
            }
            put(it, { { 0, 0, 0, 1.0 } })
            if L.orbit and not opts.calm then
                local dist = math.sqrt(a.x * a.x + a.z * a.z)
                it.orbit = { r = dist, a = math.atan2(a.z, a.x), speed = L.orbit * 100 / math.max(60, dist) }
            end
        end
    end

    for _, p in ipairs(L.props or {}) do
        local sc = p.scale or 1
        local reach = p.keep_r or (M.REACH[p.model] or 1) * sc
        local qx, qy, qz, qw = prop_quat(p)
        local x, y, z = p.x, p.y, p.z
        local cx, cy, cz = x, y, z
        local mid = M.CENTER[p.model]
        if mid then
            local ox, oy, oz = rotate(qx, qy, qz, qw, mid[1] * sc, mid[2] * sc, mid[3] * sc)
            -- `piece` gives the place of the body itself, otherwise of the ring centre.
            if p.piece then x, y, z = x - ox, y - oy, z - oz else cx, cy, cz = x + ox, y + oy, z + oz end
        end
        if p.keep_always or not near_any(cx, cy, cz, keep, keep_r, reach) then
            local it = { model = p.model, x = x, y = y, z = z, qx = qx, qy = qy, qz = qz, qw = qw, scale = sc, seed = math.abs(p.x * 0.21 + p.z * 0.13), look = p.look }
            if p.model == "rig" or p.model == "comet" then
                it.spin = { 0, 1, 0, (p.model == "comet") and 0.14 or 0.06, p.rot or 0 }
            end
            put(it, M.SHAPES[p.model] or {})
            for _, o in ipairs(it.colliders) do
                if p.model == "hole" then o.wide = 26 end -- pilots keep a respectful distance
            end
            if p.model == "gate" then
                local ax, ay, az = rotate(qx, qy, qz, qw, 0, 0, 1)
                gates[#gates + 1] = { x = x, y = y, z = z, ax = ax, ay = ay, az = az, r = 4.6 * sc * 0.86 }
            end
        end
    end

    if not opts.calm then
        for _, s in ipairs(L.spores or {}) do
            if not near_any(s[1], s[2], s[3], keep, keep_r, 8) then
                local it = { model = "spore", x = s[1], y = s[2], z = s[3], qx = 0, qy = 0, qz = 0, qw = 1, scale = s[4] or 4.6, seed = math.abs(s[1] * 0.3 + s[3] * 0.7), colliders = {} }
                items[#items + 1] = it
                spores[#spores + 1] = it
            end
        end
    end

    local lanes = {}
    if not opts.calm then
        for _, t in ipairs(L.traffic or {}) do
            local a, b = t.from, t.to
            local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
            local len = math.sqrt(dx * dx + dy * dy + dz * dz)
            local lane = { a = a, b = b, len = len, speed = t.speed or 14, count = t.count or 3, items = {} }
            local yaw = math.atan2(-dx, -dz)
            for i = 1, lane.count do
                local x, y, z = M.lane_point(lane, i, 0)
                local it = {
                    model = "cargo", x = x, y = y, z = z, qx = 0, qy = math.sin(yaw * 0.5), qz = 0, qw = math.cos(yaw * 0.5),
                    scale = t.scale or 1.0, seed = i * 2.3 + len * 0.01,
                }
                put(it, M.SHAPES.cargo)
                lane.items[i] = it
            end
            lanes[#lanes + 1] = lane
        end
    end

    for _, o in ipairs(opts.extra_obstacles or {}) do obstacles[#obstacles + 1] = o end
    return { items = items, obstacles = obstacles, gates = gates, spores = spores, lanes = lanes, fields = L.fields or {} }
end

--- How many slots of each pool the plan needs.
function M.pool_use(plan)
    local rocks, marks = 0, 0
    for _, it in ipairs(plan.items) do
        if M.LANDMARKS[it.model] then marks = marks + 1 else rocks = rocks + 1 end
    end
    return rocks, marks
end

return M
