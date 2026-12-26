# Void Clash

Casual 3D arcade space combat for the web, built with Defold 1.14 for Poki / CrazyGames / Yandex Games.

Model previews: `docs/model_previews/` (ships, environment, hero sheet, in-game screenshot).

- 24-mission campaign in 4 sectors (team battles, beacon domination, survival, escort, gate runs, ace hunts,
  dreadnought raids), quick skirmish battles, pilot levels, contracts.
- 20 battle locations with their own shape, sky and rules: a black hole that pulls ships in, a lava lake, a storm that carries
  them around, bursting spores, barges between neon towers, a canyon, a solar farm, a broken ringworld and more.
- Kill streaks, repair and charge crates, ship and arena choice before every sortie.
- Daily reward, weekly league by pilot level, permanent upgrades, animated paints and trails in the shop.
- 6 ships in 3 roles (unique Blender-authored hulls in classic space-opera archetypes), 4 upgrade nodes, 9 role modules, guided missiles, cosmetics.
- Class-specific weapons and effects: plasma needles for interceptors, alternating kinetic tracers for fighters, heavy
  railgun lances with recoil and shockwaves for frigates; additive energy, brighter trails and new volcanic/ice asteroids.
- Seamless nebula sky sphere, textured ringed gas giant with depth-correct rings, smooth ice/red worlds,
  distant sun, galactic star band and soft nebula in every arena.
- Cel-shaded arcade art: 3-step light, ink contours, cyan rim, saturated violet/magenta skies, cyan crystal
  asteroid veins, gold gate rings, and a dark-navy HUD with cyan/gold bezels and a circular skill fan.
- Panoramic hangar dock with a holographic launch platform, class cards, upgrade rows and gold PLAY button.
- Mouse + keyboard, touch (multi-touch stick + buttons) and gamepad. EN / RU / PT / TR.

Docs:
- `docs/GAME_DESIGN.md` — controls, ships, modules, modes, campaign, economy.
- `docs/RELEASE_PLAN.md` — release roadmap, task breakdown and platform checklist.
- `docs/STORE_METADATA.md` — store descriptions, metadata and asset specs for Yandex Games, Poki, CrazyGames.
- `docs/SUBMISSION_CHECKLIST.md` — platform moderation requirements and step-by-step submission guide.
- `docs/RELEASE_YANDEX.md` — release steps for Yandex Games: products, leaderboards, checks in the draft.
- `PROJECT_DOCS.md` — architecture, module contracts, build and test.

Build: see `PROJECT_DOCS.md` §5. UI/SFX/palette/font/planet-texture assets are generated with
`node tools/gen_assets.js`; the seamless sky sphere, planets and rings are authored in Blender with
`tools/blender/gen_models.py` (headless or via the live Blender MCP) and validated by
`node tools/check_models.js`.

Web builds: `python tools/build.py bridge --zip` (Playgama Bridge v2.5.0: Yandex Games, CrazyGames, VK) and
`python tools/build.py poki --zip` (Poki SDK). The script pins the portal libraries itself and does not touch `game.project`.
