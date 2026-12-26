-- Reward for coming back every day. Pure Lua: tools/test_gameplay.lua runs it as is.
-- The calendar has 7 days, every day gives more. A full week in a row raises all rewards of
-- the next one; a missed day starts the calendar over.
local M = {}

M.REWARDS = {
    { credits = 100, parts = 0 },
    { credits = 150, parts = 1 },
    { credits = 250, parts = 1 },
    { credits = 300, parts = 2 },
    { credits = 400, parts = 2 },
    { credits = 500, parts = 3 },
    { credits = 800, parts = 5 },
}
M.WEEK_BONUS = 0.25     -- per completed week in a row
M.MAX_WEEKS = 4

--- Number of the player's local day. `zone` is the offset from UTC in seconds.
function M.day_number(time, zone)
    return math.floor((time + (zone or 0)) / 86400)
end

function M.new()
    return { last = 0, streak = 0 }
end

--- What the calendar shows today: { ready, streak, slot (1..7), weeks, missed }.
--- `streak` counts today's visit if it is not claimed yet.
function M.status(d, today)
    local last, streak = d.last or 0, d.streak or 0
    -- A clock moved back must not give a second reward.
    if today <= last then
        local shown = math.max(1, streak)
        return { ready = false, streak = shown, slot = (shown - 1) % 7 + 1, weeks = math.floor((shown - 1) / 7) }
    end
    local missed = last > 0 and today > last + 1
    local n = missed and 1 or streak + 1
    return { ready = true, streak = n, slot = (n - 1) % 7 + 1, weeks = math.floor((n - 1) / 7), missed = missed and streak > 1 }
end

--- Reward of a calendar slot after `weeks` full weeks in a row.
function M.reward(slot, weeks)
    local r = M.REWARDS[slot]
    local k = 1 + M.WEEK_BONUS * math.min(M.MAX_WEEKS, weeks or 0)
    return { credits = math.floor(r.credits * k / 10 + 0.5) * 10, parts = math.floor(r.parts * k + 0.5) }
end

--- Takes today's reward: returns it, or nil when there is nothing to take.
function M.claim(d, today)
    local s = M.status(d, today)
    if not s.ready then return nil end
    d.last, d.streak = today, s.streak
    return M.reward(s.slot, s.weeks), s
end

return M
