# Void Clash

Casual 3D arcade space combat for the web, built with Defold 1.14 for Poki / CrazyGames / Yandex Games.

Model previews: `docs/model_previews/` (ships, environment, hero sheet, in-game screenshot).

- 24-mission campaign in 4 sectors (team battles, beacon domination, survival, escort, gate runs, ace hunts,
  dreadnought raids), quick skirmish battles, pilot levels, contracts.
- 12 battle locations with unique Blender landmarks and skies: rift station, asteroid belt, nebula, dreadnought
  wreck, crystal reef, mining foundry, capital-ship graveyard, precursor jump-gate nexus, volcanic caldera,
  frozen glacier, capital-ship drydock and a thin planetary ringworld.
- 6 ships in 3 roles (unique Blender-authored hulls in classic space-opera archetypes), 4 upgrade nodes, 9 role modules, guided missiles, cosmetics.
- Class-specific weapons and effects: plasma needles for interceptors, alternating kinetic tracers for fighters, heavy
  railgun lances with recoil and shockwaves for frigates; additive energy, brighter trails and new volcanic/ice asteroids.
- Ringed gas giant, ice/red worlds, distant sun, galactic star band and soft nebula in every arena.
- Mouse + keyboard, touch (multi-touch stick + buttons) and gamepad. EN / RU / PT / TR.

Docs:
- `docs/GAME_DESIGN.md` — controls, ships, modules, modes, campaign, economy.
- `docs/RELEASE_PLAN.md` — release roadmap, task breakdown and platform checklist.
- `docs/STORE_METADATA.md` — store descriptions, metadata and asset specs for Yandex Games, Poki, CrazyGames.
- `docs/SUBMISSION_CHECKLIST.md` — platform moderation requirements and step-by-step submission guide.
- `PROJECT_DOCS.md` — architecture, module contracts, build and test.

Build: see `PROJECT_DOCS.md` §5. UI/SFX/palette/font assets are generated with `node tools/gen_assets.js`;
the layered nebula skybox with `node tools/gen_nebula_box.js`; 3D models are authored in Blender with
`tools/blender/gen_models.py` and validated by `node tools/check_models.js`.

Web portals: the project uses the Playgama Bridge extension (`bridge-defold` v2.4.0) with a Poki-SDK
compatibility proxy; lock the dependency version in `game.project` before release.
