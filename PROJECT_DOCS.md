# Void Clash — Project Documentation & Agent Guide

> **ОБЯЗАТЕЛЬНО ДЛЯ ВСЕХ АГЕНТОВ:** прочитайте этот файл и `docs/GAME_DESIGN.md` перед изменениями.
> Обновляйте оба при добавлении модулей, контента, изменении контрактов, ассетов или правил сборки.

---

## 1. Обзор
- **Название:** Void Clash (казуальный 3D космический экшен с командными боями, кампанией и боссами)
- **Движок:** Defold 1.14.0 (3D, Lua), `game.project` → `title = Void Clash 3D`
- **Платформы:** HTML5 (Poki, CrazyGames, Яндекс Игры), desktop + mobile web
- **Бандл:** ≤ 5–8 МБ; цель 60 FPS
- **Визуальный стиль:** аркадный cel-shaded sci-fi по арт-библии: 3-ступенчатый свет, тёмно-синий контур,
  циановый rim, неоновая палитра, фиолетовая туманность с гигантской планетой, золотые ворота,
  тёмно-синий HUD с циановыми/золотыми рамками и круговыми кнопками навыков. Ангар — панорамный док
  с голографической платформой (`hangar_bay` + `hangar_holo`).
- **Геймдизайн, контент, баланс:** `docs/GAME_DESIGN.md`

## 2. Жёсткие правила
1. **Без физического движка.** Никаких `collisionobject`. Коллизии — чистый Lua: сферы, торы, повёрнутые короба
   (`kind = "box"`, башни и баржи) и отрезок-сфера для снарядов (`combat_manager.find_hit`, без туннелирования на 500 м/с).
2. **Пулы, без `factory.create` в бою.** `modules/pool_manager.lua`: 20 кораблей, 168 лазеров (3 отдельных пула:
   plasma/kinetic/railgun), 40 ракет, 72 VFX, 40 камней и станций, 26 ориентиров арены (`entities/landmark`), 3 маяка, 9 частей дредноута, 32 пылинки,
   14 ящиков (2–4 своих у арены, 6 разбросанных, остальные падают с обломков), 16 колец.
3. **UI — Druid + код.** GUI-ноды строятся в `*.gui_script` через `gui/ui_helper.lua`. Боевые кнопки
   (мультитач) — собственный `gui.pick_node`, Druid только для оверлеев/меню.
4. **Строки — только `data/lang/*.lua`** (`en` — фолбэк, `ru`, `pt`, `tr`). Шрифт содержит ASCII, кириллицу,
   PT/TR диакритику и `° × • → —`. Других символов (★ … « » ✓) не использовать — звёзды и замки рисуются спрайтами.
5. **Площадка — только через `modules/platform.lua`** (Playgama Bridge или Poki SDK, смотря что в сборке).
   `game_ready` — после первых кадров меню или боя, `gameplay_start` — при первом вводе в бою, `gameplay_stop` — на паузе и в конце.
   Полноэкранная реклама: со второго боя и не чаще раза в 130 с. За награду: корабль на вылет, 2× награда за бой и за вход,
   +1 тир, случайная окраска. Кнопка с роликом всегда со значком `icon_ad` и прячется, если `rewarded_supported()` = false.
6. **Симуляция — в Lua-модулях**, `main/main.script` тикает `match_controller.update(dt)` и очищает одноразовые
   флаги ввода. Скрипты сущностей не используются.
7. **Генерация ассетов детерминирована:** UI/SFX/палитра/шрифт — `tools/gen_assets.js` (сидированный
   `Math.random`), HUD — `tools/gen_hud.js`,
   станция и ящики — `tools/gen_props.js`, ориентиры арен и детали неба — `tools/gen_arena.js`, остальные 3D-модели —
   `tools/blender/gen_models.py` (фиксированный сид, ручные примитивы).
   `tools/gen_assets.js` больше не перезаписывает модели (легаси-билдер — только с `VOID_LEGACY_MODELS=1`).

## 3. Структура

```text
├── PROJECT_DOCS.md / docs/GAME_DESIGN.md / README.md
├── game.project                     # Defold-конфиг, зависимости (defold-event, Druid 1.3.0, площадка подставляется сборкой)
├── input/game.input_binding         # мышь, WASD/стрелки, Shift, Space, Q/E/1/2, F/R/ПКМ, Tab, Esc/P, тач, геймпад
├── res/web/                         # кастомный HTML5-шаблон + playgama-bridge-config.json (Playgama Bridge)
├── main/
│   ├── main.collection              # controller, factories, star_dome, audio, hud, hangar
│   ├── main.script                  # поток игры: ангар ↔ бой, retry/next, превью корабля
│   ├── factories.go / audio.go      # фабрики пулов (+ring) / 24 звука
│   ├── controller.go                # flow + embedded hangar_bay / hangar_holo
│   └── game.appmanifest             # вырезание физики/профайлеров из WASM
├── render/space.render_script       # 3D-проход, emissive-проход, GUI; сообщения set_space_camera, clear_color
├── assets/                          # сгенерировано tools/gen_assets.js (палитра, SFX, UI, шрифт)
│   └── models/                      # 49 glTF 2.0 из Blender, включая hangar_bay / hangar_holo и небо
├── data/
│   ├── ships_db.lua                 # 6 корпусов игрока + дрон/камикадзе/грузовик, апгрейды, скины, DURABILITY
│   ├── modules_db.lua               # DASH, AFTERBURNER, BRAKE, MISSILE, 9 модулей, ROLE_DEFAULTS
│   ├── arenas_db.lua                # 20 арен: камни, ориентиры, поля (gravity/storm/lake), баржи, орбиты, споры, кольца, маршрут эскорта, волны, RULES
│   ├── themes_db.lua                # 20 тем неба: два цвета туманности, форма облаков, цвет камней, планеты, звезда, галактика
│   ├── shop_db.lua                  # 8 товаров за деньги: окраски 25–28, следы 13–15, набор
│   ├── campaign_db.lua              # 4 сектора × 6 миссий, правила звёзд, награды, 6 пресетов SKIRMISH + MUTATORS
│   ├── progression_db.lua           # уровни пилота, награды за уровень, шаблоны контрактов, награды схватки
│   ├── bots_db.lua                  # имена, асы, архетипы, skill(difficulty)
│   └── lang/{en,ru,pt,tr}.lua       # строки
├── modules/
│   ├── match_controller.lua         # ядро матча: спавн, респавн, ввод игрока, события HUD, живое окружение, финиш, награды
│   ├── modes/*.lua                  # tdm, domination, survival, escort, intercept, koth, race, hunt, ace, boss, tutorial
│   ├── arena_layout.lua             # чистый Lua: план арены (что где стоит, коллайдеры, поля, маршруты), проверяется tools/test_arenas.lua
│   ├── arena.lua                    # план → пулы, небо, движение: орбиты, баржи, споры, притяжение, лава, врата
│   ├── crates.lua, streak.lua       # ящики с ремонтом и зарядом; ускорение огня за серию (чистый Lua)
│   ├── touch_math.lua               # стик, веер кнопок, свайп, замедление у цели (чистый Lua)
│   ├── daily.lua, league.lua, shop.lua  # награда за вход, недельная лига, покупки
│   ├── test_bridge.lua              # состояние для проверок в браузере; команды — только debug и --bench
│   ├── flight_physics.lua           # rate-управление игрока, ИИ-руление, тяга/энергия/тормоз/стрейф, бочка, препятствия
│   ├── combat_manager.lua           # оружие, ракеты, модули, урон, лок-он, камикадзе, коллизии снарядов
│   ├── ai_controller.lua            # pilot / drone / kamikaze / dummy
│   ├── camera_rig.lua               # чейз-камера, камера смерти, орбита ангара, aim point, world_to_screen
│   ├── input_state.lua              # общее состояние ввода (оси, удержания, одноразовые нажатия, устройство)
│   ├── progress.lua                 # сейв v2 + миграция v1, ангар, кампания, контракты, настройки
│   ├── platform.lua                 # единый шлюз площадок: реклама, вход, облако, время, язык
│   ├── web_overlay.lua              # фон страницы, CSS-оверлей портретной ориентации, portrait detect
│   ├── pool_manager.lua, math3d.lua, audio.lua, poki.lua, i18n.lua
├── gui/
│   ├── hud_combat.gui(_script)      # HUD, весь боевой ввод, пауза, результаты
│   ├── hangar.gui(_script)          # меню: HUB / CAMPAIGN / SKIRMISH / HANGAR / SETTINGS
│   ├── screen_preflight/daily/league/shop.lua  # экраны меню: вылет (корабль, арена, улучшения), награда за вход, лига, магазин
│   ├── hud_panel.lua, view.lua, options.lua    # пластины и шкалы HUD, видимая область, сетка настроек
│   └── ui_helper.lua                # box/text/para/button/bar, палитра UI, auto panel frames, orientation_overlay
├── entities/                        # .go с моделями пулов (ship: 9 мешей + T2–T5 + trail + dome; asteroid: 5 + station + hollow + crystal/rig/derelict/gate/monolith/comet; projectile: 3 класса снарядов; vfx: sphere + ring; pickup; debris)
└── tools/                           # gen_assets.js (2D/SFX/UI/планетные текстуры), blender/gen_models.py + mcp_boot.py/mcp_client.py (3D, небо и планеты через Blender MCP), check_models.js (контракт и бюджет)
```

## 4. Контракты модулей

### Матч (`match_controller`)
- `M.start(cfg)` — cfg из `M.campaign_config(mission_id)` или `M.skirmish_config(preset_id)`:
  `{ kind, mission_id?, preset_id?, mode, layout, theme, difficulty, bot_tier, allies, enemies, params, time_limit, modifiers }`.
- `M.update(dt)`, `M.set_paused(bool)`, `M.stop_match()`, `M.get_state()`, `M.finish(won)`.
- Режим (`modules/modes/<mode>.lua`) реализует `setup(match, api)`, `update(match, api, dt)` и опционально
  `on_kill`, `on_structure_killed`, `on_timeout → won`, `on_finish`.
- `api`: `spawn_ship(opts)`, `spawn_player()`, `spawn_pilots(team, n, opts)`, `spawn_drone(kind, pos, team)`,
  `build_environment(opts)` (`keepout`, `keep_r`, `no_hollow`, `no_station`, `no_pickups`, `extra_obstacles`),
  `add_structure(s)`, `spawn_point`, `free_slots`, `skill(team)`, `banner`, `hint`, `set_objective`, `track`, `finish`.
- Состояние для HUD: `score[1..2]`, `score_kind` (`kills|percent|waves|none`), `objective {key,a,b,pct}`,
  `boss_bar {key,pct}`, `protect {entity,key}`, `waypoints[1]`, `banner`, `hint`, `feed[5]`, `dmg_numbers[12]`,
  `hit_marker_*`, `kill_banner_timer`, `hurt_timer`, `missile_warning`, `stats`, `result`.
- Сущности: корабли (`match.ships`, поле `ai` = player/pilot/drone/kamikaze/dummy/freighter) и структуры
  (`match.structures`: части босса, станция; `is_structure`, `targetable`, `shielded`).

### Бой (`combat_manager`)
- `reset(ctx)` с колбэками `on_hit(target, attacker, dealt, is_kill)`, `on_kill`, `on_structure_killed`, `on_module`, `on_missile_kill`.
- `fire_primary(ship, target?, aim_point?)`, `fire_missile(ship, target)`, `activate_dash(ship, sign)`,
  `activate_module(ship, slot, ships, structures)`, `detonate(ship, ...)`, `apply_damage(...)`, `acquire_player_lock(...)`.
- Урон: `damage × (1 + 0.15·(tier−1)) × dmg_mult × type_mult`; щит восстанавливается 25 %/с через 3 с.

### Ввод
- HUD пишет `modules/input_state.lua`: `steer_x/y`, `strafe`, `fire`, `boost`, `brake`, одноразовые `dash/missile/mod1/mod2`,
  `device` (`mouse|touch|gamepad` — переключает подсказки и раскладку кнопок).
- Мышь — mouse-aim: дельты мыши копятся в `aim_dx/aim_dy` (рад), `match_controller.update_aim` вращает мировой
  вектор `player.aim_dir` (поводок 70° от носа, ассист по лок-цели), `flight_physics.update_player_aim` доворачивает
  корабль, `camera_rig.update_battle(ship, aim_dir)` ставит камеру по прицелу. Захват курсора —
  `window.set_mouse_lock` из `html5.set_interaction_listener` (только в жесте пользователя); потеря захвата = пауза;
  без захвата — дельты по позиции + поворот у края экрана. Стик/геймпад пишут `steer_x/y` (скорость вращения прицела). Тач: `touch_multi` с назначением пальцев
  (стик слева, удержание FIRE/BOOST, нажатия EVADE/MSL/M1/M2). Событие `touch` игнорируется при тач-устройстве.

### HUD и веб-контролы (`gui/hud_combat.gui_script`, `modules/web_overlay.lua`)
- Раскладка определяется `input_state.device`: `touch` — две дуги кнопок справа (пассивная
  прозрачность 35 %, вспышка при нажатии, пиктограммы); `mouse`/`gamepad` — тач-круги скрыты,
  кулдауны вынесены в панель «СИСТЕМЫ» над шкалами. Тач-устройство определяется по UA
  (`html5.run`), первый тач-ивент также переключает раскладку.
- Баннеры/подсказки/предупреждение о ракете — верхняя треть; центральный радиус 200 px свободен.
  Прицел: белый нейтральный / неоново-зелёный при локе.
- Верхний правый угол: Fullscreen (`document.getElementById('app-container').requestFullscreen`)
  и Mute; `window.set_listener` из `main.script` шлёт `auto_pause` при потере фокуса и
  `orientation_changed` при resize. `window.get_safe_area()` двигает HUD-якоря под вырезы.
- Портрет: полноэкранный CSS-оверлей `#void-portrait-gate` через `modules/web_overlay.lua`
  (+ резервный in-canvas оверлей на нативной мобильной сборке).

### Площадка (`modules/platform.lua`, `res/web/*`)
- `init`, `game_ready`, `gameplay_start/stop`, `interstitial(match_count, done)`, `rewarded(placement, done(ok))`, `rewarded_supported`,
  `time` (часы площадки), `zone`, `is_authorized`, `authorize`, `load_cloud/save_cloud`, `get_language`, `override(mock)` для тестов.
- Ответ рекламы приходит в скрипт, который её просил, поэтому в `done` можно вызывать `gui.*`. Ответы покупок, лиги и входа приходят
  в чужом контексте: экран складывает их в поле и разбирает в `update()`.
- Не открылась реклама за 8 с — игра идёт дальше без неё. Награда только после `rewarded` от площадки.
- `progress.sync_cloud`: побеждает профиль, который ушёл дальше; корабли, окраски и покупки обоих складываются. Непрочитанное облако не перезаписывается.
- `res/web/engine_template.html` — свой загрузчик с полосой и повтором, `playgama-bridge-config.json` — товары и таблицы.

### Арены (`data/arenas_db.lua` → `modules/arena_layout.lua` → `modules/arena.lua`)
- `arena_layout.plan(L, opts)` считает всё без движка: `items`, `obstacles`, `gates`, `spores`, `lanes`, `fields`.
  `opts`: `keepout`, `keep_r`, `no_station`, `no_hollow`, `no_pickups`, `calm`, `extra_obstacles`.
- Режимы с маршрутом (гонка, конвой, перехват, обучение) спокойные: ничего не движется и не взрывается.
- Поля: `gravity` и `storm` толкают (`field_push`), ядро и лава жгут; боты обходят их через `field_avoid`.
- Новая арена: раскладка в `arenas_db`, тема в `themes_db`, строки `arena_<id>` и при своём правиле `rule_<id>` + `M.RULES`,
  id в `campaign_db.ALL_ARENAS`. Потом `luajit tools/test_arenas.lua`: он проверит маршруты, маяки, ящики, спавны и пулы.

### Аудио (`modules/audio.lua`)
- `MIX` тримит выстрелы/взрывы под сигналы опасности, `alarm` на 0.55 s приглушает боевые SFX.
- `on_user_interaction` запускает ambient после первого жеста (WebAudio autoplay policy).
- `set_ad_paused` плавно глушит мастер-гейн и ставит ambient на паузу; `update(dt)` интерполирует.
- `fanfare` — волна/победа, `recharge` — восстановление щита/модулей.

### Сейв (`progress`, файл `save_v2`)
`credits, parts, xp, level, owned{}, selected, upgrades{ship}, loadouts{ship}, unlocked_skins/trails, equipped_*,
campaign{stars{}, best_time{}}, contracts[3], stats{}, match_count, skirmish_round, test_drive_active, settings{},
saved_at, daily{last, streak}, league{week, kills, division, claimed}, products{}, gift_ship`.
Старый `save_v1` мигрирует автоматически (классы → wasp/falcon/bastion, кредиты, детали, скины, настройки).

### Палитра и шейдеры
- `palette_256.png`: строки 0–5 — 24 скина (сдвиг `skin_offset`), строка 8 — механика/дрон/грузовик,
  9 — астероиды/станция (тёмный сине-серый камень), 10 — дредноут (графит/алый/золото),
  14–15 — эмиссив (циан/алый/золото/белое ядро).
- `space_palette`: аркадный **3-ступенчатый cel-shading** (фиолетовая тень → базовый цвет → светлая грань),
  тёмно-синий ink-контур по grazing-angle, циановый rim, неоновое свечение 4-й ячейки скина и строк 14–15.
  `tint` (rgb < 1 — затемнение/маскировка/свет ангара; rgb > 1 — вспышка попадания), `skin_offset`.
- `space_emissive`: `tint`, `glow` (яркость ядра; для голограммы ангара задаётся отдельно), вершинная
  `stretch` (растяжение шлейфа при форсаже/рывке). Горячее белое ядро + цветной halo.
- `space_trail`: отдельный шейдер шлейфа: белое горячее сопло → цветной хвост, Fresnel-объём,
  растяжение `stretch.z` до ×2.5 на boost/dash; модель шлейфа удлинена до 6 м.
- `space_stars`: звёздный купол; billboard-квады используют UV углов ячейки, поэтому шейдер рисует
  процедурную 4-лучёвую вспышку, а не плоский квадрат; luminance-alpha оставляет туманность под звёздами.
- `space_planet`: гладкие UV-сферы с атмосферным лимбом; лёд/красный мир используют палитровые
  широтные полосы, газовый гигант — отдельную экваториальную текстуру `planet_giant.png` (широкие
  полосы, шторм, полярная дымка), цвет halo — `THEMES[theme].planet`.
- `space_planet_ring` + `planet_rings.png`: прозрачные кольца с щелями; рисуются после тел планет,
  depth-test без depth-write, поэтому дальняя половина колец скрывается за планетой, а ближняя
  корректно проходит перед ней (тег `model_sky_ring`).
- `nebula_soft.png` + `space_nebula.material` + `sky_nebula_sphere.gltf`: бесшовная UV-сфера
  (генерируется через Blender MCP вместе с планетами), текстура 1024×512 с periodic-U и
  полярным затуханием, тег `model_nebula`. Шейдер миксует цвет темы с тёплым оранжевым ядром;
  плотность/прозрачность — `THEMES[theme].nebula`, проход **под** звёздным куполом и миром.
  `kepler`/`void` темы повторяют фиолетовую и огненную палитры арт-библии.
- `hangar_bay` (space_palette) — кольцевой док с пилонами, рейлингом и компактным палубным диском;
  `hangar_holo` (space_emissive, отдельные `tint`/`glow`) — тёмная стеклянная платформа с циановыми
  кольцами и колоннами. Оба компонента в `main/controller.go`, включаются только в ангаре.

### Render-проходы (`render/space.render_script`)
`clear` → `model_nebula` (сфера туманности) → `model_sky` (звёздный купол/солнце) →
`model_sky_depth` (непрозрачные планеты, depth-write) → `model_sky_ring` (прозрачные кольца,
depth-test) → `model` (корабли/астероиды, depth-write) → `model_emissive` (взрывы, щиты, маяки,
подборы; alpha-blend) → `model_additive` (снаряды/ракеты; аддитивный glow) → GUI.
Туманность, звёздный купол и планеты позиционируются по камере и рисуются под миром; глубина
планет позволяет кольцам и кораблям корректно перекрываться.

## 5. Сборка и проверка
```bash
# 2D/UI/SFX/палитра/шрифт (модели не трогает)
node tools/gen_assets.js
# 3D-модели, небо, планеты и кольца: Blender 5.2+, GLB -> self-contained glTF,
# превью в docs/model_previews/ (скайбокс-сфера и планеты создаются через Blender MCP)
"D:/Programs/Blender/blender.exe" --background --factory-startup --python tools/blender/gen_models.py
# Или через живой Blender MCP (GUI; сервер на 127.0.0.1:9876):
"D:/Programs/Blender/blender.exe" --factory-startup --python tools/blender/mcp_boot.py
python tools/blender/mcp_client.py --code "import os,sys,runpy; os.environ['VOID_KEEP_SCENE']='1'; sys.path.insert(0,r'D:/DProjects/Void/tools/blender'); os.chdir(r'D:/DProjects/Void'); runpy.run_path(r'D:/DProjects/Void/tools/blender/gen_models.py', run_name='__main__')"
# контракт моделей: атрибуты, palette-UV, skin-строки, ссылки из .go, tri-бюджет
node tools/check_models.js
# ориентиры арен, станция и ящики, картинки HUD
node tools/gen_arena.js && node tools/gen_props.js && node tools/gen_hud.js

# ПРОВЕРКИ БЕЗ ДВИЖКА
luajit tools/check_lua.lua          # синтаксис всех скриптов
luajit tools/test_arenas.lua        # 20 арен: маршруты, ящики, поля, пулы
luajit tools/test_gameplay.lua      # серии, ящики, касания, награды, лига, реклама, покупки, облако
python tools/check_i18n.py          # одинаковые ключи во всех 4 языках

# СБОРКИ -> dist/web/<площадка>
python tools/build.py bridge --zip  # Яндекс Игры, CrazyGames, VK: web_bridge_release.zip
python tools/build.py poki --zip    # Poki: poki.zip
python tools/build.py bridge --debug   # ошибки Lua видны в консоли
python tools/build.py bridge --bench   # релизный движок с командами проверок, для FPS; не выкладывать

# ПРОВЕРКА В НЕВИДИМОМ БРАУЗЕРЕ (шаги описаны в начале файла)
node tools/web_smoke.js dist/web/bridge_debug captures/x --size=844x390 --touch=1 --platform=1 --steps="ready;wait:3;shot:menu"
```
- Сборка идёт в копии проекта (`%TEMP%/void-clash-build`): `game.project` не меняется, открытый редактор не мешает.
- FPS мерить только на `--bench` и с `--uncap=1`: отладочная сборка медленная, а невидимый браузер сам держит около 32 кадров.
- Нативные расширения собираются на build.defold.com (нужен интернет), движок кешируется в `.internal/cache`.
- E2E: бандл раздаётся локальным HTTP-сервером и открывается в headless Chrome/Edge через CDP (скриншоты, консоль,
  ввод мышью/клавиатурой). Ошибки Lua видны в консоли как `ERROR:SCRIPT:`.

## 6. Журнал изменений
- **2026-12-25 — Арены, магазин, лига, касания:**
  - **Арены:** 6 новых (canyon, helios, hive, port, horizon, titan), 13 старых получили новую форму и небо. Правила своих арен: притяжение,
    шторм, лава, споры, баржи, быстрая энергия у звезды. Модели `gen_arena.js`, шейдеры `space_vortex`, `space_hole`, `space_rock`, `space_station`.
  - **HUD:** пластины, шкалы и кнопки в стиле кораблей, раскладка от края до края на любом телефоне. Касания: плавающий стик, свайп,
    захват касанием, фиксация форсажа, автоогонь, размер кнопок и режим для левши.
  - **Бой:** серия из 3 сбитых ускоряет огонь, ящики с ремонтом и зарядом разбросаны по арене и падают с обломков, выбор корабля и арены перед вылетом.
  - **Экономика:** корабль на вылет за ролик, 8 товаров (только вид), награда за вход, недельная лига по 4 дивизионам, улучшения на экране вылета.
  - **Площадка:** `platform.lua` переписан, облако не теряет покупки, свой загрузчик, `build.py` вместо двух скриптов.
- **2026-12-05 — Арт-оверхаул «Cel-Shaded Sci-Fi»:**
  - **Рендер:** `space_palette.fp` переписан на 3-ступенчатый cel-shading (фиолетовая тень `#382B66`,
    чистый базовый цвет, узкий блик), тёмно-синий ink-контур по grazing-angle, циановый rim,
    неоновые акцентные ячейки скинов и удлинённый мягкий highlight-knee. `tint` снова умножает базу
    (затемнение/свет ангара/маскировка), значения >1 остаются для hit flash. Эмиссивный шейдер получил
    более горячее белое ядро и отдельный `glow` для голограмм; шлейф стал длиннее (6 м) и ярче.
  - **Небо и планеты:** куб из 6 плоскостей заменён бесшовной UV-сферой `sky_nebula_sphere` с
    equirectangular-текстурой 1024×512 (periodic-U, полярное затухание) — угловые швы «коробки»
    исчезли. Газовая планета пересобрана через Blender MCP: гладкая сфера с UV-текстурой
    `planet_giant.png` (широкие полосы, шторм, дымка) и отдельная прозрачная система колец
    `planet_rings.png` с depth-test; дальняя половина колец теперь уходит за планету. Ледяной и
    красный миры — гладкие сферы с широтными палитровыми полосами; звёзды рисуются как
    процедурные 4-лучёвые вспышки по UV углов палитровой ячейки.
  - **Модели:** 49 glTF (добавлены `hangar_bay`, `hangar_holo`, `sky_nebula_sphere`,
    `sky_planet_giant`, `sky_planet_rings`). У астероидов появились светящиеся циановые жилы,
    палитра камня переведена в холодный сине-серый; палитра дредноута — графит/алый/золото.
    Шейдерные контуры усиливают силуэты, rim отделяет корабли от туманности.
  - **Ангар:** кольцевой панорамный док с пилонами, рейлингом, палубой и тёмной стеклянной
    голографической платформой (циановые кольца/колонны, отдельные `tint`/`glow`). Камера получила
    трёхчетвертной ракурс, звёздный купол удерживает гигантскую планету в окне. В бою компоненты дока
    выключаются; в меню — включаются. Для арт-ревью доступен `index.html?hangar=1`.
  - **HUD/меню:** палитра UI переведена на `#0C1428` / `#1DF2FF` / `#FFB81C` / `#FF2A4B`; у панелей
    появился автоматический тонкий неоновый bezel (`panel_frame`), у таймера — золотые скобки
    (`timer_frame`), у радара — минималистичная разметка. Круговые кнопки навыков с тёмной серединой и
    цветным ободком теперь видны и на десктопе (с бейджами клавиш), нижняя панель «СИСТЕМЫ» скрыта.
    Прицел циановый, лок — золотой; кнопка PLAY и апгрейды — золотые; кружки скинов/шлейфов — круглые.
  - **Проверка:** `node tools/check_models.js` — 49/49, бюджет ≈54.8k tris / 4.4 MiB glTF,
    headless Chromium — ангар и бой без `ERROR:SCRIPT`; скриншоты в `docs/ui_previews/`.
    Dev-превью: `index.html?hangar=1` и `index.html?battle=1`.
- **2026-12-01 — Ощущения от игры, управление, новые режимы и живое окружение:**
  - **Управление:** улучшен трекинг mouse-aim (меньший поводок 56°, резвее доводка на малых углах, мягкий аим-ассист при медленном ведении, прогрессивный edge-turn без захвата), добавлен двойной тап `A`/`D` для направленной бочки со сдвигом, смена цели (`C` / СКМ / крестовина), поддержка правого стика геймпада с радиальным deadzone и плавный deadzone тач-стика.
  - **Game feel и камера:** 13% крен камеры в вираже, боковое запаздывание при стрейфе и уклоне, всплески FOV на форсаже/слипстриме, вариация высоты тона (`speed`) в `audio.play`, шоквейв пробоя щита, отдача прицела при стрельбе, анимация захвата, направленные индикаторы входящего урона и ракет, магнитный захват подборов (радиус 24 м) и исправление очистки лазеров в `pool_manager.hide_all`.
  - **Режимы:** добавлены `intercept` (перехват конвоев синдиката до выхода через врата) и `koth` (удержание смещающейся аномалии с оверчарджем), 6 карточек и переключатель мутаторов (`MUTATORS`: Standard / Ion Storm / Solar Surge / Hyper Flux / Glass Cannon) в Схватке, а также цели с наградой (`tdm`), бонус тотального контроля (`domination`), элитные рейдеры на каждой 3-й волне (`survival`) и цепочка слипстрима (`race`).
  - **Окружение:** добавлены арены **Citadel** (`citadel`) и **Maelstrom** (`maelstrom`) и их небесные темы, 3-й тип подбора `overcharge` (+35% урона и скорострельности, 4-й слот пула), вращение станций/астероидов/комет/буровых, интерактивные врата предтеч со слипстрим-ускорением, дрейф звёздного купола и разряды ионного шторма.
- **2026-11-18 — Расширение арен в духе Star Conflict (12 локаций):**
  - Добавлены **Caldera** (вулканический кальдер-рудник, тема `magma`), **Glacier** (ледяной каньон из кристаллов, тема `glacier`), **Drydock** (ремонтный док с шестью капитальными корпусами, тема `rust`) и **Ringworld** (тонкое планетарное кольцо вокруг газового гиганта, тема `ringworld`).
  - Новый генератор `gen_ring_field` строит плоское навигабельное кольцо астероидов; Caldera/Glacier/Drydock переиспользуют существующий Blender-кит (rigs, crystals, derelict, comets) в новых композициях. `layout_keep` резервирует место вокруг ручных лендмарков, чтобы процедурные камни не прорастали сквозь них.
  - Кампания: 2-3 Ion Slalom → `glacier`, 3-1 Storm Convoy → `drydock`, 3-3 Crimson Hold → `caldera`, 4-1 Void Vanguard → `ring`. Схватка TDM/Domination ротирует 11 арен, Survival — 10.
  - Четыре новых небесных палитры с индивидуальной плотностью туманности (`nebula_alpha`); эскортный keepout интерполируется плотнее (6 точек на сегмент), чтобы трасса конвоя оставалась чистой.
- **2026-11-15 — Человечный ИИ ботов:**
  - Убрана «идеальная» реакция: после смены цели бот берёт паузу (`lock_time`), первые выстрелы идут с увеличенным разбросом, затем прицел сходится.
  - Огонь очередями (`burst_on`/`burst_off`) вместо непрерывного удержания гашетки; уклонение от ракет и активация модулей идут с задержкой реакции и по «тикам» принятия решений.
  - Боты используют не весь поворот корпуса (`turn_mult` ниже игрока на низких сложностях), реже липнут к игроку и чаще меняют цель (индивидуальный `player_bias` + шум выбора). Отход к ремонту включается только с 5-й сложности.
- **2026-11-15 — Визуальный оверхаул, классы оружия и подготовка к релизу:**
  - **Blender MCP:** добавлены `tools/blender/mcp_boot.py` и `mcp_client.py`; модели и превью пересобираются через
    живой Blender MCP-сервер (порт 9876), генератор поддерживает `VOID_KEEP_SCENE=1` для работы без сброса сцены.
  - **Модели (45):** все 6 корпусов и враги получили броневые плиты, панельные швы, вентиляцию, окна мостика,
    ангарные рамы, кольца двигателей, антенны и асимметричные сенсоры. Добавлены `asteroid_04` (вулканические
    трещины), `asteroid_05` (ледяные кристаллы), `vfx_ring` (трёхосная ударная волна) и 3 снаряда:
    `projectile_plasma`, `projectile_kinetic`, `projectile_railgun`.
  - **Оружие по классам:** `ships_db.WEAPON_STYLES` задаёт меш, масштаб, вспышку, искры, отдачу и тип попадания.
    Перехватчики — тонкие плазменные иглы, истребители — кинетические трассеры (Falcon чередует верхние/нижние
    крылья), фрегаты — тяжёлые рельсы с растянутой вспышкой, тряской камеры и ударной волной. `pool_manager`
    использует три отдельных лёгких прототипа (plasma/kinetic/railgun) вместо трёх мешей на каждой пуле.
  - **Графика:** аддитивный emissive-проход, двухлепестковый блик, холодный заполняющий свет, усиленный Fresnel,
    дистанционная дымка, более горячие шлейфы; VFX-пул получил `ring`-меши для взрывов и рельсовых попаданий.
  - **Анти-пересвет:** аддитивный блендинг оставлен только для снарядов/ракет (`model_additive`); солнце, щиты,
    взрывы, маяки и подборы вернулись на alpha-blend. Снижены hit-flash, яркость планет/туманности/шлейфов,
    alpha VFX и tone-mapping палитры — плотный бой больше не выжигает кадр в белый.
  - **Оптимизация/Zero-GC:** статические векторы для масштаба снарядов и tint/scale VFX; `check_models.js`
    печатает суммарный бюджет (≈40k tris / 3.7 MiB glTF) и предупреждает о превышении лимитов.
  - **Релиз:** `check_models.js` 45/45, i18n 293×4, Bob wasm-web + wasm_pthread-web; собраны `poki.zip`
    (3.34 МБ) и `web_bridge_release.zip` (3.45 МБ); smoke-тест обоих шаблонов без `ERROR:SCRIPT`/`ERROR:GAMESYS`.
- **2026-11-15 — Расширение арен: 8 боевых локаций и новые Blender-модели:**
  - **Blender (`tools/blender/gen_models.py`):** добавлены 6 средовых моделей — `crystal_spire` (кристаллический риф),
    `mining_rig` (рудная платформа), `derelict_hull` (разрушенный корпус дредноута), `jump_gate` (вертикальные врата
    Предтеч), `monolith` (инопланетные обелиски), `comet_core` (ледяная комета с хвостом). Всего 39 моделей;
    `tools/check_models.js` — 39/39, palette-UV и ссылки из `.go` проверены.
  - **Новые арены (`data/arenas_db.lua`):** `crystal` (ледяной риф с 12 кристаллическими шпилями), `foundry`
    (промышленный рудник с 7 платформами), `graveyard` (кладбище дредноутов с 5 составными корпусами-укрытиями),
    `nexus` (4 колоссальных врат + монолиты, гонка пролетает сквозь апертуры). Итого 8 локаций, у каждой свои
    кольца, маршрут эскорта, волны, 3 маяка, спавны и тема неба (`cryo`, `ember`, `miasma`, `abyss`).
  - **Интеграция:** миссии 2-3/2-4 → `crystal`, 2-5/3-3/4-2 → `foundry`, 3-4/4-4 → `graveyard`,
    3-2/4-3 → `nexus`; схватка TDM/Domination ротирует 7 арен, Survival — 6 арен со станцией. `theme`
    миссии переопределяет тему сектора; схватка берёт тему локации.
  - **Движок:** пул препятствий расширен до 40 слотов; `entities/asteroid/asteroid.go` получил 6 новых
    mesh-компонентов; `match_controller.build_environment` спавнит `props` сферическими и торовыми
    коллайдерами (врата можно облетать/пролетать сквозь), `keep_always` сохраняет врата на трассе.
- **2026-11-15 — Интеграция Poki SDK и Poki Inspector Compliance:**
  - **Причина реджекта Poki Inspector:** архив `poki.zip` ранее упаковывался с корневой поддиректорией `Void Clash 3D/index.html` вместо `/index.html`, из-за чего Poki Inspector не находил SDK; в `platform.lua` проверка `_G.poki_sdk.init` была ложной (у расширения нет `init` в Lua); колбэки `commercial_break` и `rewarded_break` не различали фазы `START` (2) и `SUCCESS` (1), завершая показ рекламы раньше времени.
  - **Выделенный HTML5-шаблон Poki (`res/web/poki_template.html`):** DNS-prefetch `api.poki.com`/`a.poki-cdn.com`, подключение `poki-sdk.js`, привязка `PokiSDK.init()` перед запуском WASM, отслеживание `Progress.addListener` для `gameLoadingProgress`, гарантированный вызов `gameLoadingFinished()`.
  - **Выделенный модуль `modules/poki.lua` и адаптер `modules/platform.lua`:**
    - Константы `COMMERCIAL_BREAK_START` (2), `COMMERCIAL_BREAK_SUCCESS` (1), `REWARDED_BREAK_START` (2), `REWARDED_BREAK_SUCCESS` (1), `REWARDED_BREAK_ERROR` (0).
    - Автоматическое глушение и восстановление звука вокруг рекламных пауз (`audio.set_ad_paused`).
    - Старт геймплея `gameplay_start` строго на первом действии игрока в бою, остановка `gameplay_stop` на паузе и экране результатов.
    - Кулдаун межстраничной рекламы 130 с.
  - **Автоматические скрипты сборки (`tools/build_poki.py` и `tools/build_bridge.py`):**
    - Изоляция кэша зависимостей `.internal/lib` и сброс кэша Extender при смене расширений.
    - Упаковка файлов в корень архивов: `poki.zip` (3.20 МБ) и `web_bridge_release.zip` (3.31 МБ).
    - Валидация: 33/33 модели, 100% паритет i18n, headless запуск без скриптовых ошибок.
- **2026-11-14 — Фаза 6: Маркетинг, промо-ассеты, метаданные витрин и чеклист модерации:**
  - **Промо-ассеты (`assets/store_assets/`):** сгенерирован полный комплект графики для витрин через `tools/gen_store_assets.py` (Pillow 13.0):
    - Иконки: `icon_512x512.png` (Google Play/веб), `icon_800x800.png` (Poki/CrazyGames), `icon_squircle_800x800.png` и `.jpg` (Яндекс.Игры).
    - Обложки: `cover_16x9_1920x1080.jpg` (Hero cover фичеринга), `cover_16x9_1200x630.jpg` (OpenGraph/соцсети), `cover_4x3_1200x900.jpg` (карточка каталога), `cover_portrait_600x800.jpg` (мобильная витрина), `cover_vertical_1080x1920.jpg` (вертикальный постер).
    - Галерея скриншотов 1920×1080: `screenshot_01_dogfight.jpg` (бой у станции), `screenshot_02_hangar.jpg` (ангар и модули), `screenshot_03_evade.jpg` (маневры уклонения), `screenshot_04_sector.jpg` (туманности и базы).
  - **Метаданные (`docs/STORE_METADATA.md`):** подготовлены полные описания, короткие питчи, инструкции по управлению, списки фич и теги для Яндекс.Игр (RU/EN), Poki (EN) и CrazyGames (EN).
  - **Локализация:** выполнена автоматическая верификация через `tools/check_i18n.py` — подтверждён 100% паритет ключей (все 293 ключа присутствуют во всех 4 языках: EN, RU, PT, TR).
  - **Чеклист модерации (`docs/SUBMISSION_CHECKLIST.md`):** пошаговые инструкции и критерии приёмки для публикации на Яндекс.Играх, Poki и CrazyGames.
- **2026-11-14 — Фазы 1–2: HUD/адаптивность, космическая атмосфера, juice и аудио:**
  - **HUD:** тач-круги только на `touch`; на ПК — компактная панель «СИСТЕМЫ» с кулдаунами
    модулей/ракет над щитом. Тач: две дуги под правый палец, пиктограммы, 35 % в покое,
    вспышка при нажатии. Баннеры/подсказки/ракетная тревога — в верхней трети; прицел тонкий,
    белый/неоново-зелёный; восстановление щита/модулей — свечение шкал + `recharge`.
  - **Веб/мобильное:** Fullscreen/Mute рядом с паузой, `scale_mode = fit`, автопауза по
    `WINDOW_EVENT_FOCUS_LOST`/`ICONIFIED`, `window.get_safe_area()` для вырезов, полноэкранный
    CSS-портретный оверлей (`modules/web_overlay.lua`) + резервный in-canvas. `main.script`
    централизует `window.set_listener` (auto_pause/orientation_changed).
  - **Космос:** `sky_nebula_box.gltf` (генератор `tools/gen_nebula_box.js`) — 4 плоскости
    туманности в отдельном проходе `model_nebula`; `space_stars` (luminance-alpha) пропускает
    туманность под звёздами; `space_planet` даёт атмосферный лимб; 4 сектора с
    clear/stars/dust/nebula/planet/sun/sky_rot.
  - **Juice:** Fresnel-сферы щита 0.2 с (бирюза/розовый), пул 28 обломков (`entities/debris`),
    `space_trail` (белое сопло → цветной хвост, ×2.5 на boost/dash), радиальные speed lines,
    screen shake, `model.max_count = 1536`.
  - **Аудио:** микс-трим + ducking под сирену, `fanfare` на волнах/победе, `recharge`, ambient
    после первого жеста, плавные fade in/out вокруг рекламы.
  - Проверено: `node tools/check_models.js` — 33/33, release-сборка wasm-web + wasm_pthread-web,
    headless Edge — бой/HUD/туманность/планеты/touch/portrait без `ERROR:SCRIPT`.
- **2026-11-14 — Фазы 3, 4 и 5: Мультиплатформенность (Playgama Bridge), Zero-GC и релизная сборка:**
  - **Фаза 4 (Платформы & SDK):**
    - Добавлен Playgama Bridge (`bridge-defold` v2.4.0, теперь v2.5.0) — единый шлюз для 20+ веб-платформ (Яндекс.Игры, CrazyGames, VK, GameDistribution, Poki).
    - Разработан универсальный адаптер `modules/platform.lua`: автоматический детект платформы, девайса (desktop/mobile/tablet), языка; единый API для `gameplay_start`/`stop`, `try_commercial_break` (строгий кулдаун 130 с), `rewarded_break` (2× награды, тест-драйв) и облачных сохранений `save_cloud`/`load_cloud`.
    - Создана конфигурация `res/web/playgama-bridge-config.json` с фиксацией landscape-ориентации и настройками рекламы.
    - Разработан и подключен кастомный HTML5-шаблон `res/web/engine_template.html` (`htmlfile = /res/web/engine_template.html` в `game.project`) с загрузчиком Playgama Bridge CDN + локальным фолбэком и автостандартом Defold.
    - `modules/poki.lua` переведён на проксирование в `modules/platform.lua` для 100% обратной совместимости.
  - **Фаза 3 (Геймдизайн, онбординг, прогрессия):**
    - `modules/i18n.lua`: автоопределение языка игрока из платформы (`platform.get_language()`), фолбэк на систему и `en`.
    - `modules/progress.lua`: фоновая синхронизация сохранений с облаком платформы (`sync_cloud`), защита от потери прогресса при смене браузера/устройства.
    - Валидирована экономика кампании: стартовые 300 кредитов + 155 кредитов за миссию 1 позволяют купить Falcon (400) сразу после туториала.
  - **Фаза 5 (Оптимизация и Zero-GC):**
    - `modules/camera_rig.lua`: устранены покадровые аллокации `vmath.vector3` и таблиц сообщений в `update_battle` и `apply_shake` (переход на переиспользуемые статические векторы `shake_vec`, `aim_h_vec`, `desired_pos`, `desired_look`, `msg_cam`).
    - `render/space.render_script`: устранены аллокации таблиц параметров отрисовки `world_opts` и матриц `gui_view`/`gui_proj` в каждом кадре (обновление ортографической проекции только при ресайзе окна).
    - Валидация качества: `node tools/check_models.js` (33/33 модели ОК), сборка релизного бандла Bob wasm-web + wasm_pthread-web прошла без единой ошибки.
    - Созданы релизные архивы: `web_bridge_release.zip` (3.31 МБ, Playgama Bridge для Яндекс.Игр, CrazyGames, VK) и `poki.zip` (2.95 МБ, Poki SDK). Оба в пределах целевого бюджета ≤ 5 МБ.
- **2026-11-14 — Масштаб арены, баланс скорости и кинематографичная графика:**
  - **Арена и скорость:** `ARENA_RADIUS` увеличен с 250 м до 380 м (+52% по радиусу, ×3.5 по объёму боевой зоны). Спавны, волны и астероидные пояса раздвинуты под просторный бой. `RADAR_RANGE` увеличен до 390 м. Скорости кораблей оптимизированы для тактического догфайта (круиз 32–54 м/с вместо 40–72 м/с, форсаж 50–97 м/с) с сохранением высокой маневренности (3.0–3.9 рад/с). Дальности и скорости снарядов сбалансированы под новый масштаб.
  - **Шейдеры и освещение:**
    - `space_palette.fp`: добавлен Блинн-Фонг блик (спекуляр) от солнца на гранях обшивки и кокпите, двухтоновый космический амбиент (тёплый зенит + холодный надир бездны), Френель-свечение силуэта кораблей в космосе, усиленное свечение сопел двигателей (строки палитры 14–15).
    - `space_emissive.vp` + `space_emissive.fp`: Френель-эффект силового поля для щитовых куполов, пикапов и взрывных волн; ядро лазерных лучей усилено высокоэнергетическим горячим плазменным ядром.
    - `space_nebula.fp`: вынесен отдельный шейдер мягких космических туманностей без артефактов контуров.
    - Небесный купол (`/star_dome`): привязан к позиции камеры каждый кадр (`go.set_position(camera_rig.get_pos(), "/star_dome")`), обеспечивая бесконечную глубину космоса без параллакса и клиппинга.
  - **VFX и частицы:**
    - Многоступенчатые кинематографичные взрывы: центральная горячая вспышка, расширяющийся огненный шар, кольцевая ударная волна и разлетающиеся во все стороны 3D-осколки/искры с затухающей скоростью.
    - Динамические искры при попаданиях лазеров (электрические бирюзовые по щитам, золотистые металлические по обшивке и астероидам).
    - Пул VFX увеличен с 56 до 72 сфер.
  - Сборка: проверено `tools/check_models.js` (33/33), полный билд `Bob` wasm-web/wasm_pthread-web без ошибок, обновлён `poki.zip` (2.95 МБ).
- **2026-11-14 — Star Wars-стиль и живое небо:** корабли перерисованы в узнаваемых архетипах (A-wing — wasp,
  TIE Interceptor — phantom, X-wing — falcon, Y-wing — raptor, Star Destroyer wedge — bastion, Nebulon-B spine — aegis;
  дрон — TIE-истребитель, камикадзе — TIE-бомбер, у дредноута появились щитовые глобусы и ангар). Усилены
  контраст/rim палитры и эмиссия (×1.5). Небо: кольцевой газовый гигант с лунами, ледяная и красная планеты,
  далёкое солнце с золотой короной, плотная галактическая полоса (~1200 звёзд), мягкая туманность
  (`assets/textures/nebula_soft.png`, `space_nebula.material`, тема `nebula` в `THEMES`). Камера ангара поднята
  и получила индивидуальную дистанцию для каждого корпуса; небо/туманность не пересвечивают ангар.
  - Проверено: 33 модели (`node tools/check_models.js`), release-сборка, headless Edge — бой, HUD, планеты,
    станция и корабли рендерятся, `ERROR:SCRIPT` нет. Скриншоты: `docs/model_previews/`.
- **2026-11-14 — Blender-модели v3.0:** полный комплект 3D-моделей пересобран в Blender (`tools/blender/gen_models.py`,
  30 моделей): 6 уникальных корпусов (wasp/phantom/falcon/raptor/bastion/aegis), drone, kamikaze, freighter,
  4 части дредноута, 4 астероида (+ hollow), станция, маяк, кольцевые врата, снаряды, VFX-сфера, шлейф,
  кристалл бонуса, звёздный купол и 4 tier-обвеса. Модели сохраняют palette-UV: корпуса — только ячейки
  строк 0–5 (24 скина через `skin_offset`), механика — строки 8–10, эмиссия — строка 14.
  - Интеграция: `entities/ship/ship.go` — 9 мешей (6 корпусов + drone/kamikaze/freighter); `pool_manager` —
    ключи мешей, `TRAIL_SCALE`; `ships_db` — уникальный `mesh` для каждого корпуса и kamikaze;
    `asteroid_03` + `mesh3` + выбор 1..3 в `match_controller`/`arenas_db`; `pickup_crystal.gltf` для ядра бонуса;
    звёздный купол — двусторонние квады (материал без cull-настройки).
  - Инструменты: `tools/check_models.js` (30 моделей, UV/скины/ссылки), `gen_assets.js` больше не генерирует
    модели (легаси — `VOID_LEGACY_MODELS=1`). Превью: `docs/model_previews/` (ships/environment/hero).
  - Проверено: `node tools/check_models.js` — 30/30; release-сборка wasm-web + wasm_pthread-web; запуск в
    headless Edge (WebGL 2) — туториал, HUD и модель wasp рендерятся, `ERROR:SCRIPT` в консоли нет.
- **2026-11-13 — Управление v2:** mouse-aim вместо руления отклонением курсора (корабль больше не крутится, пока курсор
  не в центре), камера по прицелу, маркер носа, pointer lock с авто-паузой, поворот у края экрана без захвата,
  мягкий аим-ассист, мягче удары об астероиды. Старый `flight_physics.update_player` удалён.
- **2026-11-13 — Полная переработка (v2.0):**
  - Геймлуп: хаб-меню (кампания, схватка, ангар, контракты, настройки), уровни пилота 1–30, 24 миссии в 4 секторах
    со звёздами и гейтами, 4 пресета схватки, 3 контракта, экран результатов (звёзды, XP-бар, level-up, 2× за рекламу,
    retry / next / hangar). Первый запуск сразу стартует обучение (правило первых 15 секунд).
  - Управление: rate-руление с экспонентой и инерцией, форсаж на энергии, тормоз (резче поворот), стрейф A/D, рывок-бочка
    со сбросом ракет, управляемые ракеты с зарядами, модули Q/E, автоогонь как настройка, чувствительность и инверсия Y,
    мультитач (стик + удержание огня/форсажа), геймпад. Прицел по лучу через центр экрана.
  - Контент: 9 режимов (`modules/modes/`), 6 корпусов, 9 модулей с выбором 2 из 3, пиратские дроны, камикадзе, грузовик,
    асы, дредноут Mk I–III с волнами дронов; 3 новые раскладки (belt, nebula + обновлённый rift) и 4 темы секторов.
  - HUD: радар, маркеры с HP/щитом, числа урона, виньетка урона и низкого корпуса, кнопки с кулдауном (stencil),
    энергия и ракеты, цель/прогресс, полоса босса/защиты, баннеры (стрики, волны, маяки), таблица счёта (Tab), камера смерти.
  - ИИ: архетипы + сложность 1–10, цели по режиму (маяки, станция, грузовик, части босса), отход к ремонту, стрейф-уклонение,
    ракеты, ситуативные модули, реактивный рывок.
  - Ассеты: модели ring_gate, drone, freighter; спрайты star, radar, vignette, padlock, dot; 10 новых SFX.
    Исправлен `white.png` (был с альфой 0.5 — все полосы HUD выглядели тусклыми). Генерация детерминирована.
  - Баланс: DURABILITY ×1.5, урон ботов 0.42–0.82, захват маяков 16 %/с, 0.5 очка/с за маяк.
  - Локализация вынесена в `data/lang/` (en, ru, pt, tr; 285+ ключей).
- **2026-11-12 (Этапы 0–7, v1):** базовый прототип — 3 класса, TDM/Domination/Dreadnought, пулы, Druid HUD/ангар,
  Poki SDK, пыль скорости, полый астероид, бонусы, детали и крафт, исправление «закручивания» корабля
  (`math3d.rotate_towards`, `clamp_pitch`, мягкая граница арены). Подробности — в истории git.
