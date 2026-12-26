-- The only place where the game talks to a portal: Playgama Bridge (Yandex Games, VK,
-- CrazyGames...) or the Poki SDK, whichever the build contains (tools/build.py).
--
-- Ads: one request at a time. If the portal does not open an ad within OPEN_TIMEOUT, the
-- game goes on without it, so a lost callback never leaves the player on a frozen screen.
-- `done` of an ad runs in the script that asked for it: gui.* calls are legal there.
-- A reward is given only after the portal reported it.
-- Without a portal (desktop build, unit tests) rewarded ads succeed at once.
local audio = require("modules.audio")
local poki = require("modules.poki")

local M = {}

M.INTERSTITIAL_GAP = 130        -- seconds between fullscreen ads
M.INTERSTITIAL_FROM_MATCH = 2   -- the first battles are never interrupted

local OPEN_TIMEOUT = 8
local INTER_TIMEOUT = 120
local REWARD_TIMEOUT = 240

local bridge, bridge_loaded = nil, false
local st = {}

local function reset()
    st = { inited = false, ready = false, playing = false, ad = nil, watchdog = 0, last_ad = nil, time_offset = 0 }
end
reset()

local function load_bridge() return require("bridge.bridge") end

local function get_bridge()
    if not bridge_loaded then
        bridge_loaded = true
        local ok, b = pcall(load_bridge)
        bridge = ok and b or nil
    end
    return bridge
end

--- Unit tests put a fake Bridge here.
function M.override(mock)
    reset()
    bridge, bridge_loaded = mock, true
end

-- Calls bridge.<module>.<fn>(...) safely: ok, result.
local function call(module, fn, ...)
    local b = get_bridge()
    local m = b and b[module]
    if not m or not m[fn] then return false, nil end
    return pcall(m[fn], ...)
end
M.call = call

local function is(module, fn)
    local ok, v = call(module, fn)
    return ok and v == true
end
M.is = is

local function now()
    return socket and socket.gettime() or os.time()
end

-- Wraps a callback so that a portal can fire it only once.
local function once(fn)
    local called = false
    return function(...)
        if called then return end
        called = true
        if fn then fn(...) end
    end
end
M.once = once

local function send(name)
    local b = get_bridge()
    if b and b.PLATFORM_MESSAGE and b.PLATFORM_MESSAGE[name] then
        call("platform", "send_message", b.PLATFORM_MESSAGE[name])
    end
end

-- =============================================================== LIFECYCLE
local on_ad_state

function M.init()
    if st.inited then return end
    st.inited = true
    local b = get_bridge()
    if b then
        local ev = b.EVENT_NAME or {}
        call("advertisement", "set_minimum_delay_between_interstitial", M.INTERSTITIAL_GAP)
        call("advertisement", "on", ev.INTERSTITIAL_STATE_CHANGED, function(_, s) on_ad_state("interstitial", s) end)
        call("advertisement", "on", ev.REWARDED_STATE_CHANGED, function(_, s) on_ad_state("rewarded", s) end)
        call("platform", "on", ev.PAUSE_STATE_CHANGED, function(_, paused)
            audio.set_host_paused(paused == true)
            if paused == true then msg.post("/controller#main", "pause_requested") end
        end)
        call("platform", "on", ev.AUDIO_STATE_CHANGED, function(_, enabled) audio.set_host_muted(enabled ~= true) end)
        local ok, enabled = call("platform", "is_audio_enabled")
        if ok then audio.set_host_muted(enabled == false) end
    end
    if poki.is_available() then poki.init() end
end

function M.id()
    if poki.is_available() then return "poki" end
    local ok, id = call("platform", "id")
    return ok and id and string.lower(tostring(id)) or "local"
end

local NEAR_RU = { be = true, uk = true, kk = true, uz = true, ky = true, tg = true, hy = true, az = true }

--- Two-letter language of the portal, or of the device.
function M.get_language()
    local ok, code = call("platform", "language")
    if not ok or type(code) ~= "string" or code == "" then
        code = sys.get_sys_info().language or "en"
    end
    code = string.lower(string.sub(code, 1, 2))
    return NEAR_RU[code] and "ru" or code
end

--- The first screen is on and answers to input.
function M.game_ready()
    if st.ready then return end
    st.ready = true
    send("GAME_READY")
end

--- Active play: from the first input of a battle until a pause, a menu or its end.
function M.gameplay_start()
    if st.playing or st.ad then return end
    st.playing = true
    send("GAMEPLAY_STARTED")
    poki.gameplay_start()
end

function M.gameplay_stop()
    if not st.playing then return end
    st.playing = false
    send("GAMEPLAY_STOPPED")
    poki.gameplay_stop()
end

-- ===================================================================== ADS
local finish

local function arm(seconds)
    st.watchdog = st.watchdog + 1
    local token = st.watchdog
    if not timer then return end
    timer.delay(seconds, false, function()
        if token == st.watchdog and st.ad then finish(st.ad.rewarded) end
    end)
end

finish = function(ok)
    local ad = st.ad
    if not ad then return end
    st.ad = nil
    st.watchdog = st.watchdog + 1
    st.last_ad = now()
    audio.set_ad_paused(false)
    ad.ok, ad.finished = ok and true or false, true
    if not ad.polled then ad.done(ad.ok) end
end

local function begin(kind, done)
    local ad = { kind = kind, done = done, rewarded = false }
    st.ad = ad
    if timer then
        -- The timer belongs to the calling script, so `done` runs in its context.
        ad.polled = true
        timer.delay(0.03, true, function(_, handle)
            if not ad.finished then return end
            timer.cancel(handle)
            ad.done(ad.ok)
        end)
    end
    M.gameplay_stop()
    audio.set_ad_paused(true)
    arm(OPEN_TIMEOUT)
end

on_ad_state = function(kind, s)
    local ad = st.ad
    if not ad or ad.kind ~= kind then return end
    if s == "opened" then arm(kind == "rewarded" and REWARD_TIMEOUT or INTER_TIMEOUT)
    elseif s == "rewarded" then ad.rewarded = true
    elseif s == "closed" then finish(kind == "interstitial" or ad.rewarded)
    elseif s == "failed" then finish(ad.rewarded) end
end

function M.ad_active() return st.ad ~= nil end

--- Fullscreen ad between battles. `done` always runs, shown or not.
function M.interstitial(match_count, done)
    done = done or function() end
    local recent = st.last_ad and now() - st.last_ad < M.INTERSTITIAL_GAP
    if st.ad or recent or (match_count or 0) < M.INTERSTITIAL_FROM_MATCH then done(false) return end
    if poki.is_available() then
        begin("interstitial", done)
        poki.commercial_break(function(s) on_ad_state("interstitial", s) end)
    elseif is("advertisement", "is_interstitial_supported") then
        begin("interstitial", done)
        if not call("advertisement", "show_interstitial", "after_battle") then finish(false) end
    else
        done(false)
    end
end

--- Buttons with a video reward are hidden where this is false.
function M.rewarded_supported()
    if poki.is_available() or not get_bridge() then return true end
    return is("advertisement", "is_rewarded_supported")
end

--- Video for a reward; done(true) only when the reward is earned.
function M.rewarded(placement, done)
    done = done or function() end
    if st.ad then done(false) return end
    if poki.is_available() then
        begin("rewarded", done)
        poki.rewarded_break(function(s) on_ad_state("rewarded", s) end)
    elseif not get_bridge() then
        done(true)
    elseif M.rewarded_supported() then
        begin("rewarded", done)
        if not call("advertisement", "show_rewarded", placement) then finish(false) end
    else
        done(false)
    end
end

-- ==================================================================== TIME
--- UTC seconds by the portal clock; the device clock until the portal answers.
function M.time() return math.floor(now() + st.time_offset) end

--- Offset of the player's time zone in seconds.
function M.zone()
    local t = os.time()
    local utc = os.date("!*t", t)
    utc.isdst = false
    local diff = os.difftime(t, os.time(utc))
    return math.max(-43200, math.min(50400, diff))
end

function M.sync_time(done)
    done = once(done)
    local ok = call("platform", "get_server_time", function(_, t)
        t = tonumber(t)
        if t then
            if t > 1e11 then t = t / 1000 end
            st.time_offset = t - now()
        end
        done()
    end, function() done() end)
    if not ok then done() end
end

-- ================================================================== PLAYER
function M.is_authorized() return is("player", "is_authorized") end
function M.can_authorize() return is("player", "is_authorization_supported") and not M.is_authorized() end

function M.player_id()
    local ok, id = call("player", "id")
    return ok and id ~= nil and tostring(id) or nil
end

function M.authorize(done)
    done = once(done)
    local ok = call("player", "authorize", {}, function() done(true) end, function() done(false) end)
    if not ok then done(false) end
end

-- =========================================================== CLOUD STORAGE
--- done(value|nil, status): "ok", "empty" or "error". "error" is not "empty": writing over a
--- save that could not be read would destroy it.
function M.load_cloud(key, done)
    done = once(done)
    if not get_bridge() then done(nil, "empty") return end
    local ok = call("storage", "get", { key }, function(_, data)
        local v = type(data) == "table" and data[key] or nil
        if v == nil then done(nil, "empty")
        elseif type(v) == "table" then done(v, "ok")
        else done(nil, "error") end
    end, function() done(nil, "error") end)
    if not ok then done(nil, "error") end
    if timer then timer.delay(8, false, function() done(nil, "error") end) end
end

function M.save_cloud(key, data, done)
    done = once(done)
    local ok = call("storage", "set", { [key] = data }, function() done(true) end, function() done(false) end)
    if not ok then done(false) end
end

return M
