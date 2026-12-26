local M = {}

local web = html5 ~= nil
local muted = false
local ad_paused = false
local focus_paused = false
local host_paused = false -- the portal asked for a pause
local host_muted = false  -- the portal switched the sound off
local ambient_wanted = false
local ambient_started = false
local interaction_seen = not web
local last_play_time = {}

-- Per-sound mix trim. Weapons and explosions sit under the danger signals so
-- an incoming-missile alarm always cuts through the dogfight.
local MIX = {
    laser = 0.60,
    kinetic = 0.52,
    railgun = 0.72,
    explosion = 0.82,
    shield_hit = 0.64,
    hit = 0.50,
    kill = 0.72,
    missile = 0.90,
    alarm = 1.15,
    recharge = 0.85,
    fanfare = 1.0,
}

-- Combat sounds get gently ducked while the danger alarm is ringing.
local DUCKED = { laser = true, kinetic = true, railgun = true, explosion = true, hit = true, shield_hit = true }

local COOLDOWNS = {
    laser = 0.08,
    kinetic = 0.09,
    railgun = 0.15,
    shield_hit = 0.10,
    explosion = 0.12,
    lock = 0.14,
    victory = 0.50,
    defeat = 0.50,
    fanfare = 0.9,
    recharge = 0.35,
    hit = 0.05,
    kill = 0.18,
    alarm = 1.0,
}

local master_gain = 1.0
local target_gain = 1.0
local duck_timer = 0

function M.is_paused()
    return ad_paused or focus_paused or host_paused or host_muted
end

local function desired_gain()
    if muted or M.is_paused() then return 0.0 end
    return 1.0
end

local function play_ambient()
    if ambient_started or not ambient_wanted or M.is_paused() then return end
    if not interaction_seen then return end
    ambient_started = true
    sound.play("/audio#ambient", { gain = 0.25 })
end

local function sync_ambient_pause()
    if ambient_started and sound.pause then
        sound.pause("/audio#ambient", M.is_paused())
    elseif ambient_wanted and not M.is_paused() then
        play_ambient()
    end
end

function M.start_ambient()
    ambient_wanted = true
    play_ambient()
end

-- Browser autoplay policy: the first click/touch/key press unlocks WebAudio.
-- Called from the global html5 interaction listener in the combat HUD.
function M.on_user_interaction()
    if interaction_seen then return end
    interaction_seen = true
    play_ambient()
end

function M.set_muted(is_muted)
    muted = is_muted and true or false
    target_gain = desired_gain()
end

function M.is_muted()
    return muted
end

-- Clean stop/resume around portal ads: master gain fades instead of clicking,
-- and the looping ambience is paused (not destroyed) so it can resume smoothly.
function M.set_ad_paused(paused)
    ad_paused = paused and true or false
    target_gain = desired_gain()
    sync_ambient_pause()
end

-- Tab hidden / window blurred: freeze the ambience and master gain without
-- touching the ad-pause flag (ads may be running at the same time).
function M.set_focus_paused(paused)
    focus_paused = paused and true or false
    target_gain = desired_gain()
    sync_ambient_pause()
end

local function set_flag(set)
    set()
    target_gain = desired_gain()
    sync_ambient_pause()
end

--- Requests of the portal itself. Each reason is separate: closing an ad never turns on
--- the sound that the portal or the player switched off.
function M.set_host_paused(on) set_flag(function() host_paused = on and true or false end) end
function M.set_host_muted(on) set_flag(function() host_muted = on and true or false end) end

local PITCH_JITTER = {
    laser = 0.08,
    kinetic = 0.08,
    railgun = 0.05,
    hit = 0.10,
    shield_hit = 0.09,
    explosion = 0.10,
}

function M.play(name, gain, pitch)
    if muted or M.is_paused() then return end
    if not interaction_seen then M.on_user_interaction() end
    local now = socket.gettime()
    local cd = COOLDOWNS[name]
    if cd then
        local prev = last_play_time[name] or 0
        if (now - prev) < cd then return end
    end
    last_play_time[name] = now
    local trim = MIX[name] or 1.0
    if duck_timer > 0 and DUCKED[name] then trim = trim * 0.55 end
    if name == "alarm" then duck_timer = 0.55 end
    local spd = pitch
    if not spd then
        local j = PITCH_JITTER[name]
        if j then spd = 1.0 + (math.random() * 2 - 1) * j end
    end
    sound.play("/audio#" .. name, { gain = (gain or 0.7) * trim, speed = spd or 1.0 })
end

function M.update(dt)
    if duck_timer > 0 then duck_timer = math.max(0, duck_timer - dt) end
    if math.abs(master_gain - target_gain) > 0.002 then
        local rate = (target_gain < master_gain) and 12.0 or 5.0
        local t = math.min(1.0, dt * rate)
        master_gain = master_gain + (target_gain - master_gain) * t
        sound.set_group_gain(hash("master"), master_gain)
    elseif master_gain ~= target_gain then
        master_gain = target_gain
        sound.set_group_gain(hash("master"), master_gain)
    end
end

return M
