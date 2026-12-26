# VOID CLASH — Game Design & Content

> Living document. Update it whenever content, balance or controls change.
> Technical architecture lives in `PROJECT_DOCS.md`.

## 1. Pitch

Casual 3D arcade space combat for the browser (Poki / CrazyGames / Yandex Games). Team dogfights,
objectives and boss raids in short 2–4 minute sorties, inspired by session space shooters. Original
setting, ships, names and art; generated low-poly assets.

**Core loop:** choose a ship → sortie (2–4 min) → stars + credits + parts + XP → upgrade ship / buy hull / swap modules →
next mission. A daily reward and a weekly league bring the pilot back. Contracts give a side goal across all modes.

**Setting:** you are a rookie pilot of the Frontier Guard. The Rust Syndicate pirates raid the Kepler
outskirts; behind them stands the Void Armada with its dreadnoughts. Four sectors lead to the Void Core.

**Visual language:** arcade cel-shaded sci-fi with instant readability. Player = cobalt/white/cyan,
allies = teal/arctic, enemies = crimson/graphite, targets = gold, danger = neon red. Space is saturated
violet/magenta nebula with a giant ringed planet, not black. Ships and rocks use a 3-step light ramp,
dark-blue ink contour and cyan rim; the HUD is dark navy glass with cyan/gold bevels, gold timer brackets
and a circular skill fan. The hangar is a panoramic dock with a holographic launch pad.

## 2. Controls

| Action | Mouse + keyboard | Touch | Gamepad |
|---|---|---|---|
| Steer | Mouse-aim: move the mouse, the ship turns to the reticle (click captures the cursor) | Floating stick under the left thumb; swipe on the right half for fine aim | Left stick |
| Fire | Hold LMB (auto-fire on lock, toggle in settings) | Auto-fire while an enemy is in the ring; the FIRE button works too | RT |
| Guided missile | RMB / F / R (needs a lock) | MSL | Y / RB |
| Boost (energy) | Hold Shift or W | Hold BOOST, or double-tap to latch it | LT |
| Brake (tighter turns) | Hold S | Automatic in hard turns | LB |
| Strafe | A / D | — | — |
| Evade roll | Space or double-tap A/D (breaks missile locks) | EVADE | A |
| Switch target | C / Middle Mouse | Tap the enemy | D-pad Left/Right |
| Modules | Q / E or 1 / 2 | M1 / M2 | X / B |
| Scoreboard / pause | Tab / Esc, P | — / II | Back / Start |

Flight model:
- **Mouse-aim:** the reticle marks a world-space aim direction. Mouse movement rotates it
  (0.003 rad/px × sensitivity); the ship turns towards it on its own (angular speed ∝ remaining angle,
  capped at 0.8 × hull turn rate, smoothed by agility), so releasing the mouse means "fly straight there".
  The camera sits behind the ship along the aim. A small ring shows where the nose points right now.
  Aim is leashed to 70° from the nose and pitch-limited to ~58°; near the arena shell it follows the nose back.
  The cursor is captured (pointer lock) on the first click; losing the capture (Esc) pauses the game.
  Without capture, the cursor at a screen edge keeps turning (1.7 rad/s).
- **Stick / gamepad:** deflection rotates the aim at up to 2.3 rad/s (expo curve).
- **Aim assist:** while the player is not steering and a locked target sits within 7° of the aim, the aim
  drifts towards its lead point (1.6 /s). Auto-horizon, no manual roll.
- **Throttle:** cruise speed by default; boost ×1.65–1.8 drains energy (30/s, regen 22/s after 0.8 s);
  brake ×0.5 speed but ×1.35 turn rate; boosting turns ×0.8.
- **Evade:** 0.5 s burst (×2.3 speed) with a barrel roll, 5 s cooldown, drops every missile lock.
- **Aim:** whatever sits inside the reticle circle is soft-locked; shots lead the locked target.
  Without a lock, shots converge on the point under the reticle.
- **Asteroid bumps:** hitting an obstacle hard (> 22 m/s into the surface) costs ~2.5–5 % hull and speed.

Settings: sound, auto-fire, steering sensitivity (0.6–1.5×), invert Y, language (EN / RU / PT / TR), touch button size,
left-handed layout.

## 3. Ships

Global durability multiplier ×1.5 (hull + shield) for every combat hull. Upgrades: 4 nodes (hull,
weapon, shield, engine) T1→T5; +15 % hull/shield/damage, +6 % speed, +5 % turn, +10 % energy per tier.
Costs per tier: 150 / 350 / 700 / 1250 credits and 0 / 2 / 5 / 9 parts.

| Hull | Role | Unlock | Price | Hull / Shield (base) | Weapon | Missiles | Modules |
|---|---|---|---|---|---|---|---|
| Wasp | Interceptor | Lv 1 | free | 90 / 60 | plasma 11×7.5/s, 210 m | 2 | Warp, EMP, Cloak |
| Falcon | Fighter | Lv 2 | 400 | 135 / 100 | kinetic 18×5.4/s, 240 m | 3 | Overdrive, Swarm, Nano |
| Bastion | Frigate | Lv 4 | 900 | 220 / 200 | railgun 62×1.4/s, 340 m | 2 | Dome, Repair, Pulse |
| Phantom | Interceptor | Lv 6 | 1800 | 85 / 70 | plasma 16×6.4/s, 220 m | 2 | Warp, EMP, Cloak |
| Raptor | Fighter | Lv 8 | 2600 | 165 / 115 | kinetic 23×4.8/s, 250 m | 4 | Overdrive, Swarm, Nano |
| Aegis | Frigate | Lv 10 | 3600 | 250 / 260 | railgun 82×1.25/s, 360 m | 3 | Dome, Repair, Pulse |

Damage types: plasma ×1.25 vs shield / ×0.8 vs hull; kinetic & missiles ×0.85 / ×1.25; railgun ×0.9 / ×1.2.
Shields regenerate 25 %/s after 3 s without damage (ion storm modifier halves it).

**Weapon-class signatures.** Each role fires a distinct projectile model, cadence, muzzle flash and impact:

| Class | Projectile | Muzzles / rhythm | Muzzle + impact |
|---|---|---|---|
| Interceptor | thin plasma needle, cyan/violet, hot white core | twin wingtip cannons, high rate | small quick bloom, cyan shield splash |
| Fighter | short kinetic tracer, amber/orange, hot ring | Falcon alternates upper/lower S-foil pairs; Raptor fires both wingtip cannons | warm spark burst, debris on hull hits |
| Frigate | long railgun lance, blue/green, segmented rings | Bastion single heavy barrel; Aegis twin alternating accelerators | stretched forward flash, screen shake, expanding triple shockwave |

Enemy-only: **pirate drone** (38 hull, weak plasma), **kamikaze drone** (rams, 55 blast damage, 14 m),
**freighter** (escort VIP, 1300 hull + 500 shield), **aces** (VIPER/Phantom, WARDEN/Aegis, MAULER/Raptor,
HEX/Wasp — ×2.5–3.5 hull, no respawn), **dreadnought** (3 generators → 4 turrets → reactor, Mk I–III).

Art direction: each hull has a unique space-opera silhouette (A-wing, TIE, X-wing, Y-wing, Star-Destroyer wedge,
Nebulon-B spine) with layered armour plates, vents, antennae, bridge windows, hangar frames and engine cowlings.
Asteroids come in rock, crystal, volcanic (glowing fissures) and ice-reef variants; the sky adds a ringed gas giant,
ice/red worlds, a distant sun, a dense galactic band and a soft tinted nebula per sector.

## 4. Modules (2 of 3 per hull, assigned in Hangar → Modules)

| Module | Role | Unlock | CD | Effect |
|---|---|---|---|---|
| Warp | Interceptor | Lv 1 | 8 s | 45 m jump forward, 0.45 s invulnerable, breaks missile locks |
| EMP | Interceptor | Lv 1 | 12 s | 34 m: strips enemy shields, blocks regen 3.5 s, 12 dmg |
| Cloak | Interceptor | Lv 5 | 16 s | 5 s unlockable; first shot +60 %; breaks on fire / missile |
| Overdrive | Fighter | Lv 1 | 11 s | +50 % fire rate for 5 s |
| Swarm | Fighter | Lv 1 | 10 s | 6 mini-missiles at up to 3 targets (15 dmg each) |
| Nano | Fighter | Lv 5 | 15 s | heal 45 % hull over 5 s |
| Dome | Frigate | Lv 1 | 13 s | −80 % damage taken for 3.5 s |
| Repair | Frigate | Lv 1 | 14 s | heal 35 % hull to self and the weakest ally in 45 m |
| Pulse | Frigate | Lv 7 | 16 s | 55 m: allies +60 % shield, enemies 30 dmg + knockback |

Universal: guided missile (40 dmg, recharge 8 s per charge, needs lock), evade, boost.

**Kill streak.** Three kills with no more than 12 s between them light a burst: +40 % fire rate for 5 s, +1.5 s per kill
while it burns, 8 s at most. Death resets the chain (`modules/streak.lua`).

**Choosing a ship.** Every sortie starts from the pre-flight screen: six ships with a one-line fighting style and four bars, upgrades
of the chosen ship, and the arena in a skirmish. After the first battle the pilot takes Falcon or Bastion for free. A ship that is
not owned can be flown once for a rewarded video, at the tier of the pilot's own ship.

## 5. Modes

| Mode | Win | Lose | Notes |
|---|---|---|---|
| Training (tutorial) | 3 steps done | timer | free-flight intro → shoot dummies → missile → live drones |
| Drone Sweep | destroy N drones | timer | max M alive, allies help |
| Gate Run | all gates in order | timer | gates refill 35 energy; optional harassing drones |
| Team Battle | team reaches kill target | enemy reaches it / timer (tie = win) | pilots respawn |
| Domination | 100 points | enemy 100 / timer | 3 beacons, 0.5 pt/s per held beacon, capture 16 %/s per pilot |
| Survival | clear all waves | station destroyed | waves: 3+2n drones, kamikazes from wave 2, pilots from wave 3; skirmish = endless (5+ waves = win) |
| Escort | freighter reaches the end | freighter destroyed / timer | waves every 22–26 s near the route |
| Ace Hunt | all aces down | timer | aces never respawn, escorts do |
| Dreadnought Raid | reactor destroyed | timer | dome until generators die; telegraphed salvos; Mk II/III add drones |
| Convoy Intercept | all enemy freighters destroyed | freighter escapes / timer | armored Syndicate cargo ships along escort path |
| Anomaly Hold | 100 points | enemy 100 / timer | shifting Rift Anomaly (+25% fire rate, +60% energy regen) |

**Crates** drift in space: **repair** (+40 % hull), **charge** (shield, energy, cooldowns, missiles) and **overcharge** (+35 % damage & fire
rate for 10 s). Every arena has 2–4 fixed crates and 6 scattered ones that return after 26 s. Wrecks drop more: drones 16 %, pilots 42 %,
aces always; a battered pilot is offered repairs more often. A crate from a wreck lives 16 s. A ship that does not need a crate leaves it.

**Battle locations (20).** Every arena has its own shape, sky, beacon triangle, escort route and race loop. Seven of them change the
rules of the fight; the rule is told on screen at the start. In modes with a route (race, convoy, intercept, training) nothing moves or bursts.

| Location | Id | Shape and landmarks | What is special |
|---|---|---|---|
| Kepler Station | rift | ring station, solar panels, big hollow asteroid | training and classic fights |
| Stone River | belt | a dense river of rocks through open space | cover on the river, speed beside it |
| Islands | nebula | clusters of rocks with gaps between them | jumps from island to island |
| Crystal Groves | crystal | groves of ice spires | narrow lanes |
| Foundry | foundry | mining rigs, barges | moving cover |
| Ship Graveyard | graveyard | broken hulls and ring fragments | long hull corridors |
| Gate Crossroads | nexus | four jump gates, monoliths | gates throw the ship forward |
| Caldera | caldera | crater rim over a lava lake | **lava** burns the hull near the surface and lifts the ship |
| Ice Tunnel | glacier | a tube of ice | fast race line inside |
| Shipyard | drydock | hulls between dock ribs | long cover lanes |
| Planet Ring | ring | thin flat ring of rocks | flat and fast |
| Citadel | citadel | rocks and gates around the fortress | orbiting rocks |
| Maelstrom | maelstrom | funnel with a calm eye | **storm** carries ships around: with the flow is faster |
| Red Canyon | canyon | two walls of rock with gates | fast inside, hidden outside |
| Solar Farm | helios | solar arrays beside a star | **energy** returns 1.5× faster |
| Hive | hive | living pods and spores | **spores** burst when shot (78 dmg, 34 m) and set off their neighbours |
| Neon Port | port | towers and lanes of barges | **traffic** moves through the streets |
| Black Hole | horizon | accretion disc, orbiting rocks | **gravity** pulls in, the core burns; kills by the hole go to the last attacker |
| Broken Ring | titan | wrecked ringworld around a station | shuttles, big arcs of cover |
| Wreck | wreck | dreadnought boneyard | boss raids only |

Note: jump gates are real tori — you can fly through the aperture or clip the ring. Crystal spires, rigs,
hulls, monoliths and comets are solid sphere colliders; derelict hulls use several spheres along the keel.

## 6. Campaign (4 sectors × 6 missions = 24 missions, 72 stars)

Sector unlock: previous sector finale cleared **and** 10 / 24 / 38 total stars for sectors 2 / 3 / 4.
Missions unlock in order. Star 1 = win; stars 2–3 from the mission rules.

| # | Mission | Mode | Layout | Diff | Bot tier | Stars 2 / 3 |
|---|---|---|---|---|---|---|
| 1-1 | First Flight | tutorial | rift | 1 | 1 | ≤200 s / no deaths |
| 1-2 | Drone Sweep | hunt 12 | rift | 1 | 1 | ≤1 death / ≤150 s |
| 1-3 | Belt Run | race 12 | belt | 1 | 1 | ≤80 s / ≤64 s |
| 1-4 | First Blood | TDM 3v3 →10 | helios | 2 | 1 | 4+ kills / ≤1 death |
| 1-5 | Hold the Line | survival 3 | rift | 2 | 1 | station 50 % / 80 % |
| 1-6 | The Viper | ace ×1 | belt | 3 | 2 | ≤140 s / ≤1 death |
| 2-1 | Rift Control | domination 4v4 | canyon | 3 | 2 | 5+ kills / ≤2 deaths |
| 2-2 | Cargo Run | escort | port | 3 | 2 | freighter 50 % / 80 % |
| 2-3 | Ion Slalom | race 12 + drones | glacier | 3 | 2 | ≤90 s / ≤74 s |
| 2-4 | Siege of Ion Station | survival 5 | crystal | 4 | 2 | station 40 % / ≤1 death |
| 2-5 | Belt Brawl | TDM 4v4 →12 | foundry | 4 | 2 | 5+ kills / ≤1 death |
| 2-6 | Leviathan | boss Mk I | wreck | 4 | 2 | ≤140 s / ≤1 death |
| 3-1 | Storm Convoy | escort, ion storm | drydock | 5 | 3 | freighter 45 % / 75 % |
| 3-2 | Twin Fangs | ace ×2 | hive | 5 | 3 | ≤170 s / ≤1 death |
| 3-3 | Crimson Hold | domination 5v5 | caldera | 6 | 3 | 6+ kills / ≤2 deaths |
| 3-4 | Last Bastion | survival 6, ion storm | graveyard | 6 | 3 | station 40 % / 70 % |
| 3-5 | Red Line | race 16 + drones | titan | 6 | 3 | ≤108 s / ≤92 s |
| 3-6 | Dreadnought Mk II | boss Mk II | wreck | 6 | 3 | ≤160 s / ≤1 death |
| 4-1 | Void Vanguard | TDM 5v5 →15 | ring | 7 | 4 | 6+ kills / ≤2 deaths |
| 4-2 | Lifeline | escort + kamikazes | citadel | 7 | 4 | freighter 40 % / 70 % |
| 4-3 | Core Defense | survival 7 | nexus | 8 | 4 | station 35 % / ≤2 deaths |
| 4-4 | Eclipse | domination 5v5, weak shields | horizon | 8 | 4 | 6+ kills / ≤2 deaths |
| 4-5 | Ace Gauntlet | ace ×3 | maelstrom | 9 | 5 | ≤220 s / ≤2 deaths |
| 4-6 | Void Leviathan | boss Mk III | wreck | 9 | 5 | ≤190 s / ≤2 deaths |

Every arena brings its own sky (`data/themes_db.lua`, 20 themes); a mission can override it.

**Skirmish** (quick battles, scale with pilot level): Team Battle (Lv 1), Domination (Lv 2),
Endless Survival (Lv 3), Dreadnought (Lv 5, Mk grows every 8 levels). Arenas go in turn by default (19 of them, 13 with a
station for Survival), or the pilot picks one before the sortie.

## 7. Progression & economy

- **Pilot level 1–30.** XP to next level = 200 + 100 × level. Level-up reward: 100 × level credits + 1–2 parts.
- **Mission reward:** credits 120 + 35 × diff, parts 1 + diff/3, XP 100 + 25 × diff; +10 cr / +8 XP per kill,
  +50 cr per new star; first clear doubles credits and adds 1 part. Loss: 35 % credits, 40 % XP.
- **Skirmish reward:** win 150 cr / 2 parts / 120 XP, loss 70 / 1 / 60, +15 cr +10 XP per kill, +25 cr per survived wave.
- **Contracts:** 3 active, re-rolled on claim (kills, wins, missile kills, stars, beacons, drones, gates, damage, modules).
- **Cosmetics:** 24 hull paints, 12 engine trails; craft random (2 parts) or chosen (paint 4, trail 3).
- **Shop (real money, looks only):** 4 animated paints (Prism, Magma, Aurora, Gold), 3 animated trails (Rainbow, Inferno, Pulse) and a
  pack of all seven. The shop is hidden where the portal has no payments. Suggested prices are in `docs/RELEASE_YANDEX.md`.
- **Daily reward:** 7 days, 100 → 800 credits and up to 5 parts. A full week in a row adds 25 % to the next one, up to +100 %.
  A missed day starts the calendar over. A video doubles the reward.
- **Weekly league:** kills since Monday 00:00 UTC. Goals 15 / 40 / 80 / 150 kills give 200 / 400 / 700 / 1200 credits and 1 / 2 / 4 / 8 parts.
  Four divisions by pilot level (1–4, 5–9, 10–17, 18–30) are separate leaderboards, so rivals are real players of a close level.
  Goals work for guests and without leaderboards too.
- **Ads:** a fullscreen ad after a battle, from the second battle on, at least 130 s apart. Rewarded: a ship for one sortie,
  2× battle reward, 2× daily reward, +1 tier for one battle, random paint or trail.
- **Bots:** difficulty 1–10 sets aim error, fire cone, reaction, damage ×0.42–0.82, hull ×0.85–1.2, missiles (≥3),
  retreat to repairs (≥5); bot ship tier comes from the mission. Behaviour stays human: reaction delay on a new
  target, sloppy aim that settles, burst fire, slower module decisions and imperfect turn rate (below the player's
  on low difficulties).

## 8. Playtime estimate (why 1+ hour)

- Campaign: 24 missions × ~3 min average + ~25 % retries ≈ **85–95 min** for a first clear.
- Three-starring all missions roughly doubles that; star gates (10 / 24 / 38) push some replays.
- Hangar: 6 hulls × 16 upgrade steps (≈ 9 800 credits + 64 parts per hull) — far beyond the campaign income,
  so skirmish and contracts stay useful after the story.

## 9. Changelog (design)

- **2026-12-25 — Colour, new arenas, reasons to return:**
  - Six new arenas (Red Canyon, Solar Farm, Hive, Neon Port, Black Hole, Broken Ring); the old ones got new shapes and skies.
  - Coloured, lit asteroids and stations; HUD plates, gauges and ability buttons in the style of the ships.
  - Kill-streak burst, scattered crates, ship and arena choice before a sortie, a free second ship.
  - Touch controls reworked. Shop, daily reward, weekly league, a ship for one sortie by video.

- **2026-12-05 — Art-bible pass: arcade cel-shaded sci-fi:**
  - Team/role color coding is now explicit: player cobalt/white/cyan, allies teal/arctic, enemies crimson/graphite,
    objectives gold, danger neon red. Enemy bot skins are drawn from the crimson/graphite set, ally skins from
    cobalt/teal/white.
  - Skies use saturated violet/magenta nebula themes and a ~2.4× larger ringed gas giant as the landmark;
    the boss arena uses the fire-amber theme from the reference.
  - The hangar menu gains a panoramic circular dock, a dark glass holographic launch pad with cyan rings,
    a three-quarter hero camera, round paint/trail swatches, gold upgrade/PLAY buttons and a gold timer bracket
    in battle. The circular skill fan is now part of the desktop HUD as well.
  - Asteroid rocks carry glowing cyan crystal veins; all ships, rocks and landmarks use the new 3-step cel shading
    and ink contour for instant silhouette readability.
- **2026-11-18 — Star Conflict-style arena expansion (12 locations):**
  - Added **Caldera** (volcanic mining caldera, magma sky), **Glacier** (frozen crystal canyon, icy sky),
    **Drydock** (capital-ship repair yard, rust sky) and **Ringworld** (thin planetary ring around a gas giant).
  - New `gen_ring_field` generator builds a navigable flat asteroid annulus; Caldera/Glacier/Drydock reuse the
    existing Blender landmark kit (rigs, crystals, derelict hulls, comets) in new compositions.
  - Campaign remap: 2-3 Ion Slalom → Glacier, 3-1 Storm Convoy → Drydock, 3-3 Crimson Hold → Caldera,
    4-1 Void Vanguard → Ringworld. Skirmish TDM/Domination rotate 11 arenas, Endless Survival 10.
  - Four new sky palettes (`magma`, `glacier`, `rust`, `ringworld`) with per-theme nebula opacity.

- **2026-11-15 — Visual overhaul, weapon-class identity, release polish:**
  - All six player hulls and the enemy ships received layered armour, panel lines, vents, bridge windows, hangar
    frames, engine cowlings, antennas and asymmetric sensor pods; triangle budgets stay low-poly.
  - Three projectile families with unique meshes, scale, cadence, muzzle flash and impacts: plasma needles
    (interceptors), kinetic tracers (fighters), railgun lances (frigates). Frigates add recoil shake and a
    triple-axis shockwave on impact.
  - Atmosphere pass: brighter engine plumes, two-lobe specular, cool fill light, stronger Fresnel rim, distance
    haze and a new volcanic/ice asteroid pair (45 models total).
  - Anti-overexposure pass: additive blending is limited to projectiles/missiles; sun, shields, explosions,
    beacons and pickups use normal alpha blending. Hit flashes, planet/nebula/trail brightness, VFX alpha and
    palette tone mapping were reduced so dense fights keep readable hull detail.
  - Zero-GC cleanup for VFX tints/scales and laser scaling; budget check reports total triangles and asset size.

- **2026-11-15 — Eight battle locations, new Blender landmarks, campaign remap:**
  - Arena roster doubled: Crystal Reef (cryo crystals), Foundry (ember mining rigs), Graveyard (miasma broken
    capital hulls), Nexus (abyss precursor gates + monoliths) join Rift, Belt, Nebula and Wreck.
  - 6 new Blender environment models with palette UVs: `crystal_spire`, `mining_rig`, `derelict_hull`,
    `jump_gate`, `monolith`, `comet_core`. Gates use torus collision, hulls use multi-sphere keel colliders.
  - Campaign missions 2-3/2-4 → Crystal, 2-5/3-3/4-2 → Foundry, 3-4/4-4 → Graveyard, 3-2/4-3 → Nexus.
    Skirmish TDM/Domination rotate 7 arenas, Endless Survival 6 station arenas.
  - Location themes (cryo/ember/miasma/abyss) add new sky palettes; missions and skirmish pick them up.

- **2026-11-14 — Arena scale & speed balance, enhanced VFX & shaders:**
  - `ARENA_RADIUS` extended from 250 m to 380 m (+52% radius, 3.5× volume) with wider spawns and asteroid belts; radar range updated to 390 m.
  - Ship cruise speeds balanced from 40–72 m/s down to 32–54 m/s (boost 50–97 m/s) with refined agility for readable, satisfying dogfights.
  - Enhanced shaders: Blinn-Phong specular glints from the sun, two-tone cosmic ambient, Fresnel contour rim lighting, glowing engine nozzles.
  - Multi-stage cinematic explosions with flying 3D debris sparks, dynamic hit sparks, forcefield Fresnel glow.
  - Infinite celestial depth with camera-following sky dome.

- **2026-11-13 — controls v2:** mouse-aim instead of cursor-offset rate steering (the old scheme kept the
  ship spinning while the cursor was off-centre); camera follows the aim; nose marker; pointer lock with
  auto-pause; edge push without capture; aim assist; softer asteroid bumps.
- **2026-11-13 — full rework:** campaign (24 missions), 9 modes, 6 hulls, 9 modules, pilot levels, contracts,
  new flight model (rate control, throttle/energy, brake, strafe, evade roll), guided missiles, radar, damage
  numbers, scoreboard, results with stars, 4 languages.
