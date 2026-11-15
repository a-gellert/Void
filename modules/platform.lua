-- Unified platform adapter for Web & Standalone: Playgama Bridge, Poki SDK and local mock.
-- Provides a clean, resilient API for ads, platform detection, device info, cloud saves, and audio sync.
local audio = require("modules.audio")
local poki = require("modules.poki")

local M = {}

local is_initialized = false
local gameplay_active = false
local last_commercial_time = -999
local COMMERCIAL_COOLDOWN = 130 -- seconds between interstitial ads

-- Cached platform properties
local platform_id = "local"
local device_type = "desktop"
local platform_language = "en"

-- Safely get global bridge reference (from bridge-defold extension)
local function get_bridge()
    if _G.bridge then return _G.bridge end
    local ok, b = pcall(require, "bridge.bridge")
    if ok and b then return b end
    return nil
end

function M.init(on_ready)
    if is_initialized then
        if on_ready then on_ready() end
        return
    end
    is_initialized = true

    local b = get_bridge()
    if b then
        -- Read platform ID
        if b.platform and b.platform.id then
            local pid = b.platform.id()
            if pid and pid ~= "" then platform_id = string.lower(pid) end
        end

        -- Read device type (desktop / mobile / tablet)
        if b.device and b.device.type then
            local dt = b.device.type()
            if dt and dt ~= "" then device_type = string.lower(dt) end
        end

        -- Read platform language
        if b.platform and b.platform.language then
            local plang = b.platform.language()
            if plang and plang ~= "" then
                platform_language = string.lower(string.sub(plang, 1, 2))
            end
        end

        -- Configure interstitial ad delay in bridge
        if b.advertisement and b.advertisement.set_minimum_delay_between_interstitial then
            pcall(b.advertisement.set_minimum_delay_between_interstitial, COMMERCIAL_COOLDOWN)
        end

        -- Synchronize audio pause when platform requests it (e.g. ad playing or tab inactive)
        if b.advertisement and b.advertisement.on and b.EVENT_NAME then
            pcall(b.advertisement.on, b.EVENT_NAME.AUDIO_STATE_CHANGED, function(_, audio_enabled)
                audio.set_ad_paused(not audio_enabled)
            end)

            -- Tab / overlay pause notification
            pcall(b.advertisement.on, b.EVENT_NAME.PAUSE_STATE_CHANGED, function(_, is_paused)
                if is_paused then
                    msg.post("/controller#main", "pause_requested")
                end
            end)
        end
    end

    -- Also initialize Poki SDK if present
    if _G.poki_sdk then
        platform_id = "poki"
        local dinfo = poki.get_device_info()
        if dinfo and dinfo.category then
            device_type = string.lower(dinfo.category)
        end
        poki.init()
    end

    -- Fallback device detection if bridge reported mock/nil
    if device_type == "desktop" then
        local sys_info = sys.get_sys_info()
        local sys_name = string.lower(sys_info.system_name or "")
        if sys_name == "iphone" or sys_name == "android" or sys_name == "ipad" then
            device_type = "mobile"
        end
    end

    if on_ready then on_ready() end
end

function M.get_platform_id()
    return platform_id
end

function M.is_poki()
    return platform_id == "poki"
end

function M.is_yandex()
    return platform_id == "yandex"
end

function M.is_crazy_games()
    return platform_id == "crazy_games"
end

function M.is_vk()
    return platform_id == "vk"
end

function M.get_device_type()
    return device_type
end

function M.is_mobile()
    return device_type == "mobile" or device_type == "tablet"
end

function M.get_language()
    if platform_language == "ru" or platform_language == "pt" or platform_language == "tr" then
        return platform_language
    end
    -- Fallback to system info
    local sys_info = sys.get_sys_info()
    local lang = string.lower(string.sub(sys_info.language or "en", 1, 2))
    if lang == "ru" or lang == "pt" or lang == "tr" then
        return lang
    end
    return "en"
end

function M.gameplay_start()
    if gameplay_active then return end
    gameplay_active = true

    local b = get_bridge()
    if b and b.platform and b.platform.send_message and b.PLATFORM_MESSAGE then
        pcall(b.platform.send_message, b.PLATFORM_MESSAGE.GAMEPLAY_STARTED)
    end

    if _G.poki_sdk then
        poki.gameplay_start()
    end
end

function M.gameplay_stop()
    if not gameplay_active then return end
    gameplay_active = false

    local b = get_bridge()
    if b and b.platform and b.platform.send_message and b.PLATFORM_MESSAGE then
        pcall(b.platform.send_message, b.PLATFORM_MESSAGE.GAMEPLAY_STOPPED)
    end

    if _G.poki_sdk then
        poki.gameplay_stop()
    end
end

function M.try_commercial_break(on_done)
    local now = socket.gettime()
    if (now - last_commercial_time) < COMMERCIAL_COOLDOWN then
        if on_done then on_done() end
        return false
    end

    M.gameplay_stop()
    audio.set_ad_paused(true)

    -- Try Poki SDK commercial break first if running under Poki
    if _G.poki_sdk then
        return poki.try_commercial_break(on_done)
    end

    local b = get_bridge()
    -- Try Playgama Bridge interstitial first if supported
    if b and b.advertisement and b.advertisement.is_interstitial_supported and b.advertisement.is_interstitial_supported() then
        local finished = false
        local function finish_ad()
            if finished then return end
            finished = true
            audio.set_ad_paused(false)
            last_commercial_time = socket.gettime()
            if on_done then on_done() end
        end

        if b.advertisement.on and b.EVENT_NAME and b.INTERSTITIAL_STATE then
            local function on_state(_, state)
                if state == b.INTERSTITIAL_STATE.CLOSED or state == b.INTERSTITIAL_STATE.FAILED then
                    finish_ad()
                end
            end
            b.advertisement.on(b.EVENT_NAME.INTERSTITIAL_STATE_CHANGED, on_state)
        end

        pcall(b.advertisement.show_interstitial)
        -- Fallback timer in case ad fails or gets blocked
        timer.delay(2.0, false, function()
            if not finished and b.advertisement.interstitial_state and b.advertisement.interstitial_state() == b.INTERSTITIAL_STATE.FAILED then
                finish_ad()
            end
        end)
        return true
    end

    -- Local / unsupported fallback
    audio.set_ad_paused(false)
    last_commercial_time = socket.gettime()
    if on_done then on_done() end
    return false
end

function M.rewarded_break(on_result)
    M.gameplay_stop()
    audio.set_ad_paused(true)

    -- Try Poki SDK rewarded break first if running under Poki
    if _G.poki_sdk then
        poki.rewarded_break(on_result)
        return
    end

    local b = get_bridge()
    -- Try Playgama Bridge rewarded ad
    if b and b.advertisement and b.advertisement.is_rewarded_supported and b.advertisement.is_rewarded_supported() then
        local got_reward = false
        local finished = false
        local function finish_reward()
            if finished then return end
            finished = true
            audio.set_ad_paused(false)
            last_commercial_time = socket.gettime()
            if on_result then on_result(got_reward) end
        end

        if b.advertisement.on and b.EVENT_NAME and b.REWARDED_STATE then
            local function on_reward_state(_, state)
                if state == b.REWARDED_STATE.REWARDED then
                    got_reward = true
                elseif state == b.REWARDED_STATE.CLOSED or state == b.REWARDED_STATE.FAILED then
                    finish_reward()
                end
            end
            b.advertisement.on(b.EVENT_NAME.REWARDED_STATE_CHANGED, on_reward_state)
        end

        pcall(b.advertisement.show_rewarded)
        return
    end

    -- Local dev fallback: grant reward immediately
    audio.set_ad_paused(false)
    last_commercial_time = socket.gettime()
    if on_result then on_result(true) end
end

-- Cloud storage save
function M.save_cloud(key, data, on_done)
    local b = get_bridge()
    if b and b.storage and b.storage.set then
        local payload = {}
        payload[key] = data
        b.storage.set(payload, function()
            if on_done then on_done(true) end
        end, function()
            if on_done then on_done(false) end
        end)
    else
        if on_done then on_done(false) end
    end
end

-- Cloud storage load
function M.load_cloud(key, on_result)
    local b = get_bridge()
    if b and b.storage and b.storage.get then
        b.storage.get({ key }, function(_, loaded_data)
            if loaded_data and loaded_data[key] ~= nil then
                if on_result then on_result(loaded_data[key]) end
            else
                if on_result then on_result(nil) end
            end
        end, function()
            if on_result then on_result(nil) end
        end)
    else
        if on_result then on_result(nil) end
    end
end

-- Fullscreen toggle helper for HTML5
function M.toggle_fullscreen()
    if _G.html5 and _G.html5.toggle_fullscreen then
        pcall(_G.html5.toggle_fullscreen)
    end
end

return M
