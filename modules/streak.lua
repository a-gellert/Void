-- Kill streak: a few kills in a row give a short burst of faster fire.
-- Pure Lua, no engine calls: tools/test_gameplay.lua runs it as is.
local M = {}

M.NEED = 3          -- kills to light the burst
M.WINDOW = 12.0     -- seconds to land the next kill before the chain breaks
M.TIME = 5.0        -- burst length
M.EXTEND = 1.5      -- every kill during the burst adds this much
M.MAX_TIME = 8.0
M.RATE = 1.40       -- fire rate multiplier while it lasts

function M.new()
    return { chain = 0, window = 0, time = 0, peak = 0, bursts = 0 }
end

--- Registers a kill. Returns "start", "extend" or nil.
function M.kill(s)
    if s.time > 0 then
        s.time = math.min(M.MAX_TIME, s.time + M.EXTEND)
        s.peak = math.max(s.peak, s.time)
        return "extend"
    end
    s.chain = s.chain + 1
    s.window = M.WINDOW
    if s.chain >= M.NEED then
        s.chain, s.window = 0, 0
        s.time, s.peak = M.TIME, M.TIME
        s.bursts = s.bursts + 1
        return "start"
    end
    return nil
end

--- The player died: the chain and the burst are gone.
function M.reset(s)
    s.chain, s.window, s.time, s.peak = 0, 0, 0, 0
end

--- Returns true on the tick when the burst ends.
function M.tick(s, dt)
    if s.time > 0 then
        s.time = math.max(0, s.time - dt)
        return s.time == 0
    end
    if s.window > 0 then
        s.window = math.max(0, s.window - dt)
        if s.window == 0 then s.chain = 0 end
    end
    return false
end

function M.rate(s)
    return (s and s.time > 0) and M.RATE or 1.0
end

return M
