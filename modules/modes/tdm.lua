-- Team Deathmatch: first team to `target_score` pilot kills wins.
-- Periodic High-Value Bounty target awards bonus team point and shield/energy refill.
local audio = require("modules.audio")

local M = {}

function M.setup(match, api)
    api.build_environment()
    api.spawn_player()
    api.spawn_pilots(1, match.cfg.allies or 3)
    api.spawn_pilots(2, match.cfg.enemies or 4)
    match.score_kind = "kills"
    match.score_target = match.cfg.params.target_score or 12
    match.bounty_timer = 28.0
    match.bounty_target = nil
    api.hint("hint_tdm", 5.0)
end

function M.on_kill(match, api, victim, killer)
    if victim.ai ~= "pilot" and not victim.is_player then return end
    local t = (victim.team == 1) and 2 or 1
    local pts = 1
    if victim.is_bounty then
        victim.is_bounty = false
        match.bounty_target = nil
        match.bounty_timer = 32.0
        pts = 2
        if killer and killer.alive then
            killer.shield = killer.max_shield
            killer.energy = killer.max_energy
        end
        api.banner("bounty_down", "gold", victim.display_name or victim.name, 2.2)
        audio.play("objective", 0.65)
    end
    match.score[t] = math.min(match.score_target, match.score[t] + pts)
    if match.score[1] >= match.score_target then
        api.finish(true)
    elseif match.score[2] >= match.score_target then
        api.finish(false)
    end
end

function M.update(match, api, dt)
    if match.bounty_target and not match.bounty_target.alive then
        match.bounty_target.is_bounty = false
        match.bounty_target = nil
    end
    if not match.bounty_target and (match.score_target - match.score[1]) >= 2 then
        match.bounty_timer = (match.bounty_timer or 25) - (dt or 0.016)
        if match.bounty_timer <= 0 then
            local pool = {}
            for _, s in ipairs(match.ships) do
                if s.alive and s.team == 2 and s.ai == "pilot" then pool[#pool + 1] = s end
            end
            if #pool > 0 then
                local pick = pool[math.random(1, #pool)]
                pick.is_bounty = true
                match.bounty_target = pick
                api.banner("bounty_marked", "gold", pick.display_name or pick.name, 2.4)
                audio.play("objective", 0.5)
            else
                match.bounty_timer = 10.0
            end
        end
    end
    api.set_objective("obj_tdm", match.score[1], match.score_target, match.score[1] / math.max(1, match.score_target))
end

function M.on_timeout(match)
    return match.score[1] >= match.score[2]
end

return M
