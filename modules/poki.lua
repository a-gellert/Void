-- Dedicated Poki SDK adapter for Defold 1.14 (extension-poki-sdk).
-- Handles ad callbacks (START / SUCCESS / ERROR), audio muting, cooldowns, and gameplay tracking.

local audio = require("modules.audio")

local M = {}

local is_initialized = false
local gameplay_active = false
local last_commercial_time = -999
local COMMERCIAL_COOLDOWN = 130 -- Poki requires min 120-130s between commercial breaks

-- Constants matching extension-poki-sdk
M.COMMERCIAL_BREAK_SUCCESS = 1
M.COMMERCIAL_BREAK_START = 2

M.REWARDED_BREAK_ERROR = 0
M.REWARDED_BREAK_SUCCESS = 1
M.REWARDED_BREAK_START = 2

function M.is_available()
    return _G.poki_sdk ~= nil
end

function M.init()
    if is_initialized then return end
    is_initialized = true

    -- Ensure gameLoadingFinished is flagged
    M.game_loading_finished()
end

function M.game_loading_finished()
    if _G.html5 and _G.html5.run then
        pcall(_G.html5.run, "if (window.poki_game_loading_finished) window.poki_game_loading_finished();")
    end
end

function M.gameplay_start()
    if gameplay_active then return end
    gameplay_active = true

    if _G.poki_sdk and _G.poki_sdk.gameplay_start then
        pcall(_G.poki_sdk.gameplay_start)
    end
end

function M.gameplay_stop()
    if not gameplay_active then return end
    gameplay_active = false

    if _G.poki_sdk and _G.poki_sdk.gameplay_stop then
        pcall(_G.poki_sdk.gameplay_stop)
    end
end

function M.try_commercial_break(on_done)
    local now = socket.gettime()
    if (now - last_commercial_time) < COMMERCIAL_COOLDOWN then
        if on_done then on_done() end
        return false
    end

    M.gameplay_stop()

    if _G.poki_sdk and _G.poki_sdk.commercial_break then
        audio.set_ad_paused(true)
        local finished = false

        _G.poki_sdk.commercial_break(function(_, status)
            if status == _G.poki_sdk.COMMERCIAL_BREAK_START or status == M.COMMERCIAL_BREAK_START then
                audio.set_ad_paused(true)
            elseif status == _G.poki_sdk.COMMERCIAL_BREAK_SUCCESS or status == M.COMMERCIAL_BREAK_SUCCESS then
                if not finished then
                    finished = true
                    audio.set_ad_paused(false)
                    last_commercial_time = socket.gettime()
                    if on_done then on_done() end
                end
            end
        end)
        return true
    end

    -- Standalone / mock fallback
    audio.set_ad_paused(false)
    last_commercial_time = socket.gettime()
    if on_done then on_done() end
    return false
end

function M.rewarded_break(on_result)
    M.gameplay_stop()

    if _G.poki_sdk and _G.poki_sdk.rewarded_break then
        audio.set_ad_paused(true)
        local finished = false

        _G.poki_sdk.rewarded_break(function(_, status)
            if status == _G.poki_sdk.REWARDED_BREAK_START or status == M.REWARDED_BREAK_START then
                audio.set_ad_paused(true)
            elseif status == _G.poki_sdk.REWARDED_BREAK_SUCCESS or status == M.REWARDED_BREAK_SUCCESS then
                if not finished then
                    finished = true
                    audio.set_ad_paused(false)
                    last_commercial_time = socket.gettime()
                    if on_result then on_result(true) end
                end
            elseif status == _G.poki_sdk.REWARDED_BREAK_ERROR or status == M.REWARDED_BREAK_ERROR then
                if not finished then
                    finished = true
                    audio.set_ad_paused(false)
                    last_commercial_time = socket.gettime()
                    if on_result then on_result(false) end
                end
            end
        end)
        return
    end

    -- Standalone dev fallback: grant reward
    audio.set_ad_paused(false)
    last_commercial_time = socket.gettime()
    if on_result then on_result(true) end
end

function M.get_device_info()
    if _G.poki_sdk and _G.poki_sdk.get_device_info then
        local ok, info = pcall(_G.poki_sdk.get_device_info)
        if ok and info then return info end
    end
    return { category = "desktop" }
end

function M.is_ad_blocked()
    if _G.poki_sdk and _G.poki_sdk.is_ad_blocked then
        local ok, blocked = pcall(_G.poki_sdk.is_ad_blocked)
        if ok then return blocked == 1 or blocked == true end
    end
    return false
end

function M.shareable_url(params, callback)
    if _G.poki_sdk and _G.poki_sdk.shareable_url then
        pcall(_G.poki_sdk.shareable_url, params, callback)
    elseif callback then
        callback(self, "")
    end
end

function M.get_url_param(key)
    if _G.poki_sdk and _G.poki_sdk.get_url_param then
        local ok, val = pcall(_G.poki_sdk.get_url_param, key)
        if ok then return val end
    end
    return nil
end

return M
