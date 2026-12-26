-- Dedicated Poki SDK adapter for Defold 1.14 (extension-poki-sdk).
-- Thin wrapper: pauses, sound and the time between ads live in modules/platform.lua.

local M = {}

local is_initialized = false
local gameplay_active = false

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

-- Ads report "opened", "rewarded", "closed" or "failed" to `on_state`: the same words as the
-- Bridge events, so modules/platform.lua handles both portals in one place.
function M.commercial_break(on_state)
    local sdk = _G.poki_sdk
    local ok = pcall(sdk.commercial_break, function(_, status)
        if status == (sdk.COMMERCIAL_BREAK_START or M.COMMERCIAL_BREAK_START) then on_state("opened")
        else on_state("closed") end
    end)
    if not ok then on_state("failed") end
end

function M.rewarded_break(on_state)
    local sdk = _G.poki_sdk
    local ok = pcall(sdk.rewarded_break, function(_, status)
        if status == (sdk.REWARDED_BREAK_START or M.REWARDED_BREAK_START) then
            on_state("opened")
        elseif status == (sdk.REWARDED_BREAK_SUCCESS or M.REWARDED_BREAK_SUCCESS) then
            on_state("rewarded")
            on_state("closed")
        else
            on_state("failed")
        end
    end)
    if not ok then on_state("failed") end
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
