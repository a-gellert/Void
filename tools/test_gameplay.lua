-- Проверка правил без движка: серии, ящики, касания, экран, награды за вход, лига, профиль,
-- облако, реклама и покупки. Площадка подставная.
--   luajit tools/test_gameplay.lua
package.path = "./?.lua;" .. package.path

local total, failed = 0, 0
local function check(ok, text, ...)
    total = total + 1
    if ok then return end
    failed = failed + 1
    print("FAIL " .. string.format(text, ...))
end
local function eq(a, b, text) check(a == b, "%s: %s вместо %s", text, tostring(a), tostring(b)) end

-- ============================================================ ДВИЖОК
local clock = 1798200000 -- 2026-12-25
local files, timers = {}, {}
os.time = (function(real) return function(t) return t and real(t) or clock end end)(os.time)
sys = {
    get_save_file = function(app, name) return app .. "/" .. name end,
    load = function(path) return files[path] or {} end,
    save = function(path, t) files[path] = t return true end,
    get_sys_info = function() return { language = "ru" } end,
    get_config_int = function(_, d) return d end,
    get_config_string = function(_, d) return d end,
    get_engine_info = function() return { is_debug = false } end,
}
msg = { post = function() end, url = function() return {} end }
hash = function(s) return s end
sound = setmetatable({}, { __index = function() return function() end end })
go = setmetatable({}, { __index = function() return function() end end })
timer = {
    delay = function(sec, rep, fn)
        local t = { at = clock + sec, sec = sec, rep = rep, fn = fn }
        timers[#timers + 1] = t
        return t
    end,
    cancel = function(t) t.off = true end,
}
local function pass(seconds)
    local stop = clock + seconds
    while clock < stop do
        clock = clock + 0.05
        for i = #timers, 1, -1 do
            local t = timers[i]
            if t.off then table.remove(timers, i)
            elseif clock >= t.at then
                if t.rep then t.at = clock + t.sec else table.remove(timers, i) end
                t.fn(nil, t)
            end
        end
    end
    clock = math.floor(clock + 0.5)
end

-- ============================================================ ПЛОЩАДКА
local portal
local function new_portal()
    portal = { log = {}, on = {}, cloud = nil, cloud_fail = false, owned = {}, authorized = true, scores = {}, rows = {} }
    local function say(s) portal.log[#portal.log + 1] = s end
    portal.bridge = {
        EVENT_NAME = { INTERSTITIAL_STATE_CHANGED = "i", REWARDED_STATE_CHANGED = "r", PAUSE_STATE_CHANGED = "p", AUDIO_STATE_CHANGED = "a" },
        PLATFORM_MESSAGE = { GAME_READY = "game_ready", GAMEPLAY_STARTED = "start", GAMEPLAY_STOPPED = "stop" },
        platform = {
            on = function(ev, f) portal.on[ev] = f end, send_message = say, id = function() return "yandex" end,
            language = function() return "tr" end, is_audio_enabled = function() return true end,
        },
        advertisement = {
            on = function(ev, f) portal.on[ev] = f end, set_minimum_delay_between_interstitial = function() end,
            is_interstitial_supported = function() return true end, is_rewarded_supported = function() return true end,
            show_interstitial = function() say("inter") end, show_rewarded = function(p) say("reward:" .. p) end,
        },
        payments = {
            is_supported = function() return true end,
            get_catalog = function(ok) ok(nil, { { id = "skin_prism", price = "79 YAN" }, { id = "style_pack", priceValue = 299, priceCurrencyCode = "YAN" }, { id = "alien", price = "1 YAN" } }) end,
            purchase = function(id, _, ok, fail) if portal.refuse then fail() else portal.owned[#portal.owned + 1] = { id = id } ok(nil, { id = id }) end end,
            get_purchases = function(ok) ok(nil, portal.owned) end,
        },
        player = { is_authorized = function() return portal.authorized end, is_authorization_supported = function() return true end, id = function() return "me" end },
        leaderboards = {
            type = function() return "in_game" end,
            set_score = function(id, v, ok) portal.scores[id] = v say("score") ok() end,
            get_entries = function(_, ok) ok(nil, portal.rows) end,
        },
        storage = {
            get = function(_, ok, fail) if portal.cloud_fail then fail() else ok(nil, { void_profile = portal.cloud }) end end,
            set = function(t, ok) portal.cloud = t.void_profile say("cloud") ok() end,
        },
    }
    return portal
end
local function count(what) local n = 0 for _, s in ipairs(portal.log) do if s == what then n = n + 1 end end return n end

local platform, progress, shop
local function fresh()
    for _, m in ipairs({ "platform", "progress", "shop", "league", "daily" }) do package.loaded["modules." .. m] = nil end
    files, timers = {}, {}
    platform, progress, shop = require("modules.platform"), require("modules.progress"), require("modules.shop")
    platform.override(new_portal().bridge)
    platform.init()
    progress.load()
end

-- ============================================================ СЕРИЯ
do
    local streak = require("modules.streak")
    local s = streak.new()
    eq(streak.kill(s), nil, "первый сбитый") streak.kill(s)
    eq(streak.kill(s), "start", "третий подряд включает ускорение")
    check(streak.rate(s) > 1.3, "ускорение не работает")
    eq(streak.kill(s), "extend", "сбитый во время ускорения")
    for _ = 1, 20 do streak.kill(s) end
    check(s.time <= streak.MAX_TIME, "ускорение длиннее предела")
    local ended = 0
    for _ = 1, 200 do if streak.tick(s, 0.1) then ended = ended + 1 end end
    eq(ended, 1, "ускорение кончается один раз") eq(streak.rate(s), 1, "темп после ускорения")
    streak.kill(s) streak.kill(s)
    for _ = 1, 130 do streak.tick(s, 0.1) end
    eq(streak.kill(s), nil, "серия рвётся по времени")
    streak.kill(s) streak.reset(s)
    eq(streak.kill(s), nil, "гибель обрывает серию")
end

-- ============================================================ ЯЩИКИ
do
    local crates = require("modules.crates")
    local a, b = crates.scatter(77, 6, {}, {}), crates.scatter(77, 6, {}, {})
    eq(#a, 6, "ящиков на арене")
    local kinds = {}
    for i, c in ipairs(a) do
        kinds[c.kind] = true
        check(c.x == b[i].x and c.kind == b[i].kind, "ящик %d не повторяется", i)
        check(math.sqrt(c.x ^ 2 + c.y ^ 2 + c.z ^ 2) < 300, "ящик %d за ареной", i)
    end
    check(kinds.repair and kinds.charge, "нет ремонта или заряда")
    local s = { hull = 10, max_hull = 100, shield = 0, max_shield = 50, energy = 1, max_energy = 100, missiles = 0, missiles_max = 2, dash_cd = 3, mod1_cd = 9, mod2_cd = 9 }
    crates.apply("repair", s) eq(s.hull, 50, "ремонт")
    crates.apply("charge", s) check(s.shield == 50 and s.missiles == 2 and s.mod1_cd == 0, "заряд")
    check(not crates.can_use("charge", s), "полный корабль тратит заряд")
    s.hull = 100 check(not crates.can_use("repair", s), "целый корабль тратит ремонт")
    eq(crates.drop_kind("pilot", 1, 0.99, 0), nil, "ящик падает не всегда")
    eq(crates.drop_kind("ace", 0.2, 0.99, 0), "repair", "ас раненому")
end

-- ============================================================ КАСАНИЯ И ЭКРАН
do
    local t, view = require("modules.touch_math"), require("gui.view")
    local x, y, bx = t.stick(300, 300, 300 + t.STICK_R, 300)
    check(x > 0.99 and y == 0 and bx == 300, "полный наклон")
    x = t.stick(300, 300, 304, 300) eq(x, 0, "мёртвая зона")
    x, y, bx = t.stick(300, 300, 300 + t.STICK_R * 2, 300)
    check(math.abs(bx - 300 - t.STICK_R) < 0.01, "основание не едет за пальцем")
    check(t.is_tap(0.1, 5, 5) and not t.is_tap(0.5, 5, 5) and not t.is_tap(0.1, 90, 0), "короткое касание")
    -- Кнопки не налезают друг на друга и не вылезают за край ни на одном экране.
    for _, w in ipairs({ { 844, 390 }, { 667, 375 }, { 1024, 768 }, { 915, 412 }, { 1280, 720 } }) do
        local ex, ey = view.extents(w[1], w[2])
        for _, scale in ipairs({ 0.86, 1.0, 1.14 }) do
            for _, lefty in ipairs({ false, true }) do
                local x0, x1, y0 = -ex, 1920 + ex, -ey
                local f = t.fan(x0, x1, y0, scale, lefty)
                for id, b in pairs(f) do
                    check(b.x - b.size / 2 >= x0 and b.x + b.size / 2 <= x1 and b.y - b.size / 2 >= y0, "%dx%d: %s за краем", w[1], w[2], id)
                    for id2, c in pairs(f) do
                        if id < id2 then
                            local d = math.sqrt((b.x - c.x) ^ 2 + (b.y - c.y) ^ 2)
                            check(d > (b.size + c.size) * 0.5 * 0.88, "%dx%d: %s и %s рядом", w[1], w[2], id, id2)
                        end
                    end
                end
            end
        end
    end
    local ex, ey = view.extents(1920, 1080) check(ex == 0 and ey == 0, "16:9 без полей")
    ex, ey = view.extents(844, 390) check(ex > 200 and ey == 0, "широкий телефон")
    check(t.friction(0, 0.4) == 0.4 and t.friction(1, 0.4) == 1, "замедление у цели")
end

-- ============================================================ НАГРАДА ЗА ВХОД
do
    local daily = require("modules.daily")
    local d, sum = daily.new(), {}
    for day = 100, 115 do
        local r = daily.claim(d, day)
        sum[#sum + 1] = r.credits
        eq(daily.claim(d, day), nil, "вторая награда за день")
    end
    for i = 2, 7 do check(sum[i] > sum[i - 1], "день %d не больше прошлого", i) end
    check(sum[8] > sum[1] and sum[14] > sum[7], "вторая неделя не щедрее")
    eq(daily.claim(d, 50), nil, "часы назад")
    local st = daily.status(d, 120)
    check(st.ready and st.slot == 1 and st.missed, "пропуск не начал счёт заново")
    eq(daily.day_number(86400 * 10 - 3600, 5 * 3600), 10, "местный день")
end

-- ============================================================ ЛИГА
do
    fresh()
    local league = require("modules.league")
    local l = league.new()
    check(league.roll(l, clock, 6), "неделя не началась") eq(l.division, 2, "дивизион")
    check(not league.roll(l, clock + 3600, 20) and l.division == 2, "дивизион поменялся среди недели")
    l.kills = 50
    eq(league.claim(l).credits, 200, "первая цель") eq(league.claim(l).credits, 400, "вторая цель") eq(league.claim(l), nil, "третья рано")
    check(league.encode(l.week + 1, 0) > league.encode(l.week, 9999), "новая неделя ниже старой")
    local rows, me = league.standings(l, {
        { id = "a", name = "A", score = league.encode(l.week, 70) }, { id = "old", name = "O", score = league.encode(l.week - 1, 900) },
        { id = "me", name = "M", score = league.encode(l.week, 20) } }, "me")
    check(me and #rows == 2 and rows[2].me and rows[2].kills == 50, "таблица недели")
    check(league.submit(l), "очки не ушли") check(not league.submit(l), "те же очки ушли дважды")
    portal.authorized = false l.kills = 60
    check(not league.submit(l), "очки гостя ушли на площадку")
    check(league.roll(l, clock + 7 * 86400, 6) and l.kills == 0 and l.claimed == 0, "сброс недели")
end

-- ============================================================ РЕКЛАМА
do
    fresh()
    local got
    platform.rewarded("x", function(ok) got = ok end)
    portal.on.r(nil, "opened") portal.on.r(nil, "closed") pass(0.2)
    eq(got, false, "закрыли ролик раньше")
    got = nil
    platform.rewarded("x", function(ok) got = ok end)
    platform.rewarded("y", function(ok) eq(ok, false, "второй ролик поверх первого") end)
    portal.on.r(nil, "opened") portal.on.r(nil, "rewarded") portal.on.r(nil, "closed") portal.on.r(nil, "closed") pass(0.2)
    eq(got, true, "досмотренный ролик") eq(count("reward:y"), 0, "лишний запрос ролика")
    got = nil
    platform.rewarded("x", function(ok) got = ok end) pass(10)
    eq(got, false, "ролик не открылся, а игра ждёт")
    check(not platform.ad_active(), "реклама висит")
    pass(200)
    local shown
    platform.interstitial(0, function() shown = true end)
    check(shown and count("inter") == 0, "реклама до второго боя")
    platform.interstitial(5, function() end) portal.on.i(nil, "opened") portal.on.i(nil, "closed") pass(0.2)
    platform.interstitial(6, function() end)
    eq(count("inter"), 1, "реклама чаще положенного")
    platform.game_ready() platform.game_ready() eq(count("game_ready"), 1, "game_ready")
    platform.gameplay_start() platform.gameplay_start() platform.gameplay_stop() platform.gameplay_stop()
    check(count("start") == 1 and count("stop") == 1, "начало и конец игры дважды")
end

-- ============================================================ ПОКУПКИ
do
    fresh() shop.load()
    eq(shop.price("skin_prism"), "79 YAN", "цена строкой") eq(shop.price("style_pack"), "299 YAN", "цена числом") eq(shop.price("alien"), nil, "чужой товар")
    local r
    portal.refuse = true shop.buy("skin_prism", function(s) r = s end)
    check(r == "cancel" and not progress.owns_product("skin_prism"), "отказ выдал товар")
    portal.refuse = false shop.buy("skin_prism", function(s) r = s end)
    local s = progress.get()
    check(r == "ok" and s.unlocked_skins[25] and s.equipped_skin == 25, "покупка не выдана")
    shop.buy("skin_prism", function(x) r = x end) eq(r, "unavailable", "второй раз то же")
    shop.buy("style_pack", function(x) r = x end)
    for i = 25, 28 do check(s.unlocked_skins[i], "в наборе нет окраски %d", i) end
    for i = 13, 15 do check(s.unlocked_trails[i], "в наборе нет следа %d", i) end
    -- Новое устройство: пустой профиль, покупки на площадке.
    local owned = portal.owned
    fresh() portal.owned = owned
    local n
    shop.restore(function(k) n = k end)
    check(n and n > 0 and progress.get().unlocked_skins[28], "покупки не вернулись")
end

-- ============================================================ ПРОФИЛЬ И ОБЛАКО
do
    fresh()
    local s = progress.get()
    check(progress.is_fresh(), "новый пилот")
    progress.sync_cloud() s.credits = 777 progress.save() pass(6)
    eq(portal.cloud and portal.cloud.credits, 777, "профиль не ушёл в облако")
    check(portal.cloud.unlocked_skins["1"] == true or portal.cloud.unlocked_skins[1] == true, "окраски в облаке")
    -- Другое устройство забирает дальний профиль, но свои корабли и покупки не теряет.
    local far = progress.to_cloud(s)
    far.level, far.credits, far.owned = 7, 5000, { wasp = true, raptor = true }
    far.unlocked_skins = { ["1"] = true, ["9"] = true }
    s.owned.falcon, s.products.skin_gold = true, true
    s.settings.muted = true
    check(progress.adopt(far), "дальний профиль не взят")
    s = progress.get()
    check(s.level == 7 and s.owned.raptor and s.owned.falcon and s.products.skin_gold and s.unlocked_skins[9] and s.settings.muted, "что-то потеряно при слиянии")
    check(not progress.adopt({ version = 2, level = 2, xp = 0, products = { skin_magma = true } }), "слабый профиль затёр сильный")
    check(progress.get().products.skin_magma, "покупка из слабого профиля потеряна")
    -- Облако не прочиталось: писать в него нельзя.
    fresh() portal.cloud, portal.cloud_fail = { version = 2, level = 9 }, true
    progress.sync_cloud() progress.get().credits = 1 progress.save() pass(6)
    eq(portal.cloud.level, 9, "непрочитанное облако затёрто")
end

-- ============================================================ АРЕНДА, ПОДАРОК, УЛУЧШЕНИЯ, КАЛЕНДАРЬ
do
    fresh()
    local s = progress.get()
    s.credits, s.parts = 10000, 50
    local before = progress.get_player_tier("wasp")
    for _, k in ipairs({ "hull", "weapon", "shield", "engine" }) do check(progress.upgrade_node("wasp", k), "улучшение %s", k) end
    eq(progress.get_player_tier("wasp"), before + 1, "тир после улучшений") check(s.credits < 10000, "улучшение бесплатно")
    s.credits, s.parts = 0, 0
    check(not progress.upgrade_node("wasp", "hull"), "улучшение без денег") eq(progress.affordable_upgrades("wasp"), 0, "хватает на улучшения")
    local up = progress.sortie_upgrades("aegis")
    check(up and up.hull == before + 1, "корабль за ролик слабее своего")
    check(not s.owned.aegis, "корабль за ролик остался насовсем")
    local r = progress.claim_daily(true)
    eq(r.credits, 200, "удвоенная награда") eq(s.credits, 200, "кредиты за вход") eq(progress.claim_daily(false), nil, "вторая награда за вход")
end

print(string.format("%d checks, %d failed", total, failed))
os.exit(failed == 0 and 0 or 1)
