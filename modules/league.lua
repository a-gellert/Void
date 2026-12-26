-- Weekly league: enemies shot down since Monday, 00:00 UTC. Pilots of close levels share a
-- division, and every division is a separate leaderboard of the portal, so all rivals are
-- real players. Rewards depend only on the pilot's own kills: they work for guests and on
-- portals without leaderboards too.
--
-- Portal leaderboards never reset. The score therefore carries the week number:
--     score = week * 1 000 000 + kills
-- A new week always outranks the old ones, and rows of other weeks are not shown.
local platform = require("modules.platform")

local M = {}

local MONDAY = 1767571200 -- 2026-01-05 00:00 UTC
local WEEK = 7 * 86400
local BASE = 1000000

M.DIVISIONS = {
    { id = "league_1", from = 1, to = 4 },
    { id = "league_2", from = 5, to = 9 },
    { id = "league_3", from = 10, to = 17 },
    { id = "league_4", from = 18, to = 30 },
}

M.GOALS = {
    { kills = 15, credits = 200, parts = 1 },
    { kills = 40, credits = 400, parts = 2 },
    { kills = 80, credits = 700, parts = 4 },
    { kills = 150, credits = 1200, parts = 8 },
}

-- ============================================================ PURE RULES
function M.week_number(time) return math.floor((time - MONDAY) / WEEK) end
function M.seconds_left(time) return WEEK - (time - MONDAY) % WEEK end

function M.division_for(level)
    for i, d in ipairs(M.DIVISIONS) do
        if level <= d.to then return i end
    end
    return #M.DIVISIONS
end

function M.new() return { week = -1, kills = 0, division = 1, claimed = 0 } end

--- Starts a new week when it is time. The division is fixed until the week ends, so a level
--- gained on Wednesday does not throw the pilot out of the table.
function M.roll(l, time, level)
    local week = M.week_number(time)
    if week <= (l.week or -1) then return false end
    l.week, l.kills, l.claimed = week, 0, 0
    l.division = M.division_for(level)
    return true
end

function M.encode(week, kills) return week * BASE + math.min(BASE - 1, math.max(0, math.floor(kills))) end

--- Kills of a leaderboard row, nil for a row of another week.
function M.decode(week, score)
    score = tonumber(score) or 0
    if math.floor(score / BASE) ~= week then return nil end
    return score % BASE
end

--- Goals are taken in order: the index of the next goal ready to be claimed, or nil.
function M.ready_goal(l)
    local g = M.GOALS[(l.claimed or 0) + 1]
    return g and l.kills >= g.kills and (l.claimed or 0) + 1 or nil
end

function M.claim(l)
    local i = M.ready_goal(l)
    if not i then return nil end
    l.claimed = i
    return M.GOALS[i], i
end

--- Rows of this week with ranks counted anew. rows: { { id, name, score } }.
function M.standings(l, rows, my_id)
    local out, seen_me = {}, false
    for _, r in ipairs(rows or {}) do
        local kills = M.decode(l.week, r.score)
        if kills then
            local me = my_id ~= nil and tostring(r.id) == my_id
            -- The portal may lag behind the last battle: the pilot's own row uses local kills.
            if me then kills, seen_me = math.max(kills, l.kills), true end
            out[#out + 1] = { name = r.name, kills = kills, me = me }
        end
    end
    table.sort(out, function(a, b)
        if a.kills ~= b.kills then return a.kills > b.kills end
        return a.me and not b.me
    end)
    for i, r in ipairs(out) do r.rank = i end
    return out, seen_me
end

-- ========================================================== LEADERBOARDS
local sent = {}

function M.has_tables()
    local ok, kind = platform.call("leaderboards", "type")
    return ok and kind == "in_game"
end

--- Sends the week's kills. Guests are skipped: portals keep scores of signed-in players only.
function M.submit(l)
    if l.week < 0 or l.kills <= 0 or not M.has_tables() or not platform.is_authorized() then return false end
    local id, score = M.DIVISIONS[l.division].id, M.encode(l.week, l.kills)
    if (sent[id] or 0) >= score then return false end
    local ok = platform.call("leaderboards", "set_score", id, score, function() sent[id] = math.max(sent[id] or 0, score) end, function() end)
    return ok
end

--- done(rows|nil): standings of the pilot's division for this week.
function M.fetch(l, done)
    done = platform.once(done)
    if not M.has_tables() then done(nil) return end
    local ok = platform.call("leaderboards", "get_entries", M.DIVISIONS[l.division].id, function(_, data)
        if type(data) ~= "table" then done(nil) return end
        done((M.standings(l, data, platform.player_id())))
    end, function() done(nil) end)
    if not ok then done(nil) end
end

return M
