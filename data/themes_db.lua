-- Visual themes per campaign sector. Each sector gets a distinct deep-space
-- gradient, nebula colour, sun tint, planet-limb atmosphere and speed dust.
--  * kepler  — Sector 1 Kepler Verge: deep blue-teal.
--  * ion     — Sector 2 Asteroid Rift: cold indigo with icy crystal light.
--  * crimson — Sector 3 Nebula Core: saturated purple-magenta ion storm.
--  * void    — Sector 4 Void Core: anxious amber-orange dreadnought graveyard.
--  * abyss    — Nexus: alien violet precursor sky.
--  * magma    — Caldera: volcanic red-orange ash.
--  * glacier  — Glacier: pale cyan ice haze.
--  * rust     — Drydock: amber-brown industrial dusk.
--  * ringworld — Ringworld: deep blue planetary ring with a gas giant.
-- rock / rock2 are the two rock strata, glow colours crystals, veins and rims;
-- hull and accent paint stations, rigs, gates, towers and wrecks of the arena.
-- nebula2 is the second cloud colour (4th number — strength), clouds = { repeats around, height
-- stretch, shift, contrast }, sky lists the sky pieces: planets, planet_giant, planet_rings, sun,
-- shards (broken planet), galaxy = colour, star = colour of a close sun. sky_tilt = { x, z } radians.
return {
    -- Kepler is the "ordinary arena" look from the art bible: deep violet space
    -- with a saturated magenta nebula and a huge ringed planet.
    kepler = {
        clear = { 0.055, 0.035, 0.140 }, stars = { 1.0, 0.94, 1.0, 1.0 },
        dust = { 0.55, 0.96, 1.0 }, nebula = { 0.68, 0.20, 0.60 }, nebula_alpha = 0.62,
        planet = { 0.95, 0.55, 0.95 }, sun = { 1.50, 1.20, 0.90 }, sky_rot = 0.10,
        rock = { 0.78, 0.44, 0.34 }, rock2 = { 0.44, 0.27, 0.52 }, glow = { 0.22, 0.95, 1.00 },
        hull = { 0.82, 0.86, 0.97 }, accent = { 1.00, 0.55, 0.16 },
        nebula2 = { 0.16, 0.50, 0.95, 0.55 }, clouds = { 1, 1.0, 0.00, 1.1 },
    },
    -- Ion: cold indigo with an electric blue cloud bank (hangar backdrop).
    ion = {
        clear = { 0.030, 0.040, 0.130 }, stars = { 0.90, 0.95, 1.0, 1.0 },
        dust = { 0.60, 0.82, 1.0 }, nebula = { 0.34, 0.48, 1.0 }, nebula_alpha = 0.58,
        planet = { 0.55, 0.74, 1.0 }, sun = { 1.25, 1.32, 1.55 }, sky_rot = 0.20,
        rock = { 0.36, 0.50, 0.82 }, rock2 = { 0.60, 0.36, 0.74 }, glow = { 1.00, 0.48, 0.86 },
        hull = { 0.80, 0.85, 0.98 }, accent = { 1.00, 0.74, 0.20 },
        nebula2 = { 0.92, 0.36, 0.88, 0.70 }, clouds = { 2, 1.3, 0.30, 1.3 }, sky_tilt = { 0.10, -0.35 },
        sky = { planets = true, sun = true, galaxy = { 0.75, 0.85, 1.0 } },
    },
    crimson = {
        clear = { 0.095, 0.018, 0.085 }, stars = { 1.0, 0.82, 0.95, 1.0 },
        dust = { 1.0, 0.55, 0.85 }, nebula = { 0.98, 0.22, 0.62 }, nebula_alpha = 0.68,
        planet = { 1.0, 0.36, 0.82 }, sun = { 1.68, 0.88, 1.22 }, sky_rot = -0.10,
        rock = { 0.78, 0.32, 0.36 }, rock2 = { 0.38, 0.22, 0.48 }, glow = { 1.00, 0.74, 0.26 },
        hull = { 0.92, 0.82, 0.88 }, accent = { 0.20, 0.90, 0.95 },
        nebula2 = { 1.00, 0.52, 0.22, 0.75 }, clouds = { 1, 0.7, 0.62, 1.4 }, sky_tilt = { -0.12, 0.55 },
        sky = { planet_giant = true, sun = true },
    },
    -- Fire-amber dreadnought sky from the boss reference.
    void = {
        clear = { 0.110, 0.045, 0.020 }, stars = { 1.0, 0.86, 0.68, 1.0 },
        dust = { 1.0, 0.68, 0.30 }, nebula = { 1.0, 0.46, 0.12 }, nebula_alpha = 0.66,
        planet = { 1.0, 0.60, 0.24 }, sun = { 1.80, 1.08, 0.56 }, sky_rot = 0.12,
        rock = { 0.56, 0.38, 0.36 }, rock2 = { 0.84, 0.52, 0.26 }, glow = { 1.00, 0.52, 0.12 },
        hull = { 0.86, 0.80, 0.74 }, accent = { 0.25, 0.85, 1.00 },
        nebula2 = { 0.50, 0.08, 0.24, 0.80 }, clouds = { 2, 0.8, 0.10, 1.4 },
        sky = { shards = true, sun = true },
    },
    -- Location themes for the wider arena roster.
    cryo = {
        clear = { 0.028, 0.058, 0.135 }, stars = { 0.88, 0.96, 1.0, 1.0 },
        dust = { 0.66, 0.92, 1.0 }, nebula = { 0.34, 0.72, 1.0 }, nebula_alpha = 0.56,
        planet = { 0.58, 0.88, 1.0 }, sun = { 1.22, 1.38, 1.60 }, sky_rot = 0.18,
        rock = { 0.52, 0.74, 0.94 }, rock2 = { 0.34, 0.44, 0.80 }, glow = { 0.45, 0.96, 1.00 },
        hull = { 0.86, 0.93, 1.00 }, accent = { 1.00, 0.50, 0.25 },
        nebula2 = { 0.62, 0.40, 1.00, 0.70 }, clouds = { 1, 1.6, 0.44, 1.3 }, sky_tilt = { 0.05, -0.8 },
        sky = { galaxy = { 0.80, 0.95, 1.0 }, planets = true, sun = true },
    },
    ember = {
        clear = { 0.105, 0.040, 0.016 }, stars = { 1.0, 0.84, 0.64, 1.0 },
        dust = { 1.0, 0.64, 0.28 }, nebula = { 1.0, 0.38, 0.08 }, nebula_alpha = 0.62,
        planet = { 1.0, 0.54, 0.20 }, sun = { 1.72, 0.98, 0.46 }, sky_rot = 0.08,
        rock = { 0.52, 0.32, 0.32 }, rock2 = { 0.82, 0.44, 0.22 }, glow = { 1.00, 0.44, 0.10 },
        hull = { 0.88, 0.80, 0.72 }, accent = { 0.28, 0.85, 1.00 },
        nebula2 = { 0.86, 0.10, 0.26, 0.70 }, clouds = { 2, 1.0, 0.75, 1.2 }, sky_tilt = { 0.16, 0.85 },
    },
    miasma = {
        clear = { 0.024, 0.085, 0.055 }, stars = { 0.78, 1.0, 0.86, 1.0 },
        dust = { 0.54, 1.0, 0.66 }, nebula = { 0.20, 0.96, 0.46 }, nebula_alpha = 0.54,
        planet = { 0.42, 0.94, 0.56 }, sun = { 1.12, 1.52, 1.02 }, sky_rot = 0.22,
        rock = { 0.42, 0.60, 0.36 }, rock2 = { 0.28, 0.42, 0.54 }, glow = { 0.64, 1.00, 0.30 },
        hull = { 0.80, 0.90, 0.82 }, accent = { 1.00, 0.62, 0.20 },
        nebula2 = { 0.10, 0.42, 0.62, 0.80 }, clouds = { 3, 0.9, 0.50, 1.5 },
        sky = { planets = true, shards = true, sun = true },
    },
    abyss = {
        clear = { 0.060, 0.020, 0.115 }, stars = { 0.92, 0.78, 1.0, 1.0 },
        dust = { 0.72, 0.52, 1.0 }, nebula = { 0.64, 0.20, 1.0 }, nebula_alpha = 0.62,
        planet = { 0.74, 0.42, 1.0 }, sun = { 1.40, 0.82, 1.76 }, sky_rot = 0.15,
        rock = { 0.50, 0.35, 0.78 }, rock2 = { 0.30, 0.30, 0.62 }, glow = { 0.94, 0.44, 1.00 },
        hull = { 0.84, 0.80, 0.98 }, accent = { 0.30, 1.00, 0.85 },
        nebula2 = { 0.12, 0.80, 0.90, 0.55 }, clouds = { 1, 0.6, 0.20, 1.5 },
        sky = { galaxy = { 0.95, 0.75, 1.0 }, sun = true },
    },
    -- Second wave of location themes: volcanic, frozen, industrial and
    -- planetary-ring palettes for the expanded arena roster.
    magma = {
        clear = { 0.120, 0.028, 0.010 }, stars = { 1.0, 0.76, 0.60, 1.0 },
        dust = { 1.0, 0.54, 0.18 }, nebula = { 1.0, 0.22, 0.04 }, nebula_alpha = 0.64,
        planet = { 1.0, 0.44, 0.12 }, sun = { 1.82, 0.88, 0.32 }, sky_rot = -0.05,
        rock = { 0.44, 0.28, 0.32 }, rock2 = { 0.72, 0.32, 0.22 }, glow = { 1.00, 0.36, 0.06 },
        hull = { 0.86, 0.76, 0.72 }, accent = { 1.00, 0.80, 0.25 },
        nebula2 = { 0.55, 0.05, 0.18, 0.80 }, clouds = { 2, 1.2, 0.35, 1.3 },
        sky = { star = { 1.0, 0.62, 0.26 }, star_edge = { 0.95, 0.16, 0.05 } },
    },
    glacier = {
        clear = { 0.020, 0.062, 0.115 }, stars = { 0.86, 0.96, 1.0, 1.0 },
        dust = { 0.62, 0.92, 1.0 }, nebula = { 0.26, 0.68, 1.0 }, nebula_alpha = 0.48,
        planet = { 0.50, 0.86, 1.0 }, sun = { 1.14, 1.38, 1.62 }, sky_rot = 0.25,
        rock = { 0.62, 0.82, 0.95 }, rock2 = { 0.36, 0.56, 0.84 }, glow = { 0.35, 1.00, 0.90 },
        hull = { 0.90, 0.95, 1.00 }, accent = { 1.00, 0.42, 0.42 },
        nebula2 = { 0.42, 0.98, 0.78, 0.65 }, clouds = { 1, 2.2, 0.85, 1.4 }, sky_tilt = { 0.12, -0.6 },
    },
    rust = {
        clear = { 0.085, 0.052, 0.028 }, stars = { 1.0, 0.86, 0.64, 1.0 },
        dust = { 0.94, 0.68, 0.34 }, nebula = { 0.72, 0.38, 0.16 }, nebula_alpha = 0.50,
        planet = { 0.82, 0.56, 0.32 }, sun = { 1.48, 1.04, 0.56 }, sky_rot = 0.10,
        rock = { 0.78, 0.48, 0.28 }, rock2 = { 0.48, 0.38, 0.42 }, glow = { 1.00, 0.80, 0.25 },
        hull = { 0.90, 0.82, 0.70 }, accent = { 0.25, 0.90, 0.85 },
        nebula2 = { 0.26, 0.42, 0.46, 0.75 }, clouds = { 2, 0.7, 0.55, 1.3 }, sky_tilt = { -0.05, 0.3 },
        sky = { shards = true, planets = true, sun = true },
    },
    ringworld = {
        clear = { 0.024, 0.040, 0.110 }, stars = { 0.90, 0.95, 1.0, 1.0 },
        dust = { 0.58, 0.76, 1.0 }, nebula = { 0.30, 0.40, 0.98 }, nebula_alpha = 0.46,
        planet = { 0.76, 0.84, 1.0 }, sun = { 1.30, 1.22, 1.08 }, sky_rot = 0.00,
        rock = { 0.60, 0.58, 0.82 }, rock2 = { 0.84, 0.68, 0.50 }, glow = { 0.45, 0.76, 1.00 },
        hull = { 0.88, 0.90, 1.00 }, accent = { 1.00, 0.66, 0.25 },
        nebula2 = { 0.88, 0.55, 0.34, 0.50 }, clouds = { 1, 1.9, 0.12, 1.2 }, sky_tilt = { 0.0, 0.12 },
    },
    citadel = {
        clear = { 0.018, 0.080, 0.070 }, stars = { 0.86, 1.0, 0.94, 1.0 },
        dust = { 0.50, 1.0, 0.82 }, nebula = { 0.14, 0.94, 0.70 }, nebula_alpha = 0.52,
        planet = { 0.38, 0.95, 0.80 }, sun = { 1.54, 1.40, 0.86 }, sky_rot = 0.28,
        rock = { 0.30, 0.58, 0.58 }, rock2 = { 0.58, 0.64, 0.44 }, glow = { 0.30, 1.00, 0.75 },
        hull = { 0.82, 0.94, 0.90 }, accent = { 1.00, 0.78, 0.30 },
        nebula2 = { 0.95, 0.80, 0.30, 0.50 }, clouds = { 1, 0.8, 0.70, 1.4 }, sky_tilt = { 0.1, 0.2 },
        sky = { galaxy = { 1.0, 0.95, 0.70 }, planet_giant = true, sun = true },
    },
    maelstrom = {
        clear = { 0.060, 0.026, 0.130 }, stars = { 0.94, 0.86, 1.0, 1.0 },
        dust = { 0.58, 0.94, 1.0 }, nebula = { 0.32, 0.76, 1.0 }, nebula_alpha = 0.58,
        planet = { 0.90, 0.44, 1.0 }, sun = { 1.24, 1.46, 1.72 }, sky_rot = 0.16,
        rock = { 0.42, 0.48, 0.86 }, rock2 = { 0.74, 0.40, 0.82 }, glow = { 0.35, 0.95, 1.00 },
        hull = { 0.86, 0.86, 1.00 }, accent = { 1.00, 0.50, 0.75 },
        nebula2 = { 0.80, 0.22, 0.95, 0.90 }, clouds = { 2, 0.5, 0.40, 1.7 },
        sky = { sun = true },
    },
    -- Third wave: six arenas with their own rules.
    -- Canyon: orange walls under a turquoise sky.
    canyon = {
        clear = { 0.016, 0.070, 0.115 }, stars = { 0.90, 1.0, 1.0, 1.0 },
        dust = { 1.0, 0.80, 0.52 }, nebula = { 0.14, 0.62, 0.74 }, nebula_alpha = 0.56,
        planet = { 1.0, 0.72, 0.50 }, sun = { 1.70, 1.30, 0.82 }, sky_rot = 0.45,
        rock = { 0.70, 0.31, 0.20 }, rock2 = { 0.80, 0.48, 0.27 }, glow = { 0.20, 1.00, 0.86 },
        hull = { 0.94, 0.86, 0.74 }, accent = { 0.10, 0.70, 0.80 },
        nebula2 = { 1.00, 0.46, 0.30, 0.70 }, clouds = { 1, 1.1, 0.27, 1.4 }, sky_tilt = { -0.10, 0.25 },
        sky = { planet_giant = true, planets = true, sun = true },
    },
    -- Helios: solar farm right next to its star.
    helios = {
        clear = { 0.130, 0.062, 0.018 }, stars = { 1.0, 0.94, 0.80, 0.8 },
        dust = { 1.0, 0.86, 0.48 }, nebula = { 1.0, 0.66, 0.20 }, nebula_alpha = 0.60,
        planet = { 1.0, 0.80, 0.50 }, sun = { 1.90, 1.50, 0.90 }, sky_rot = 0.0,
        rock = { 0.66, 0.46, 0.40 }, rock2 = { 0.92, 0.70, 0.46 }, glow = { 1.00, 0.78, 0.22 },
        hull = { 0.98, 0.95, 0.90 }, accent = { 0.12, 0.42, 1.00 },
        nebula2 = { 0.96, 0.24, 0.30, 0.70 }, clouds = { 1, 0.8, 0.05, 1.2 },
        sky = { star = { 1.0, 0.90, 0.58 }, star_edge = { 1.0, 0.46, 0.10 } },
    },
    -- Hive: living pods, violet flesh and acid light.
    hive = {
        clear = { 0.048, 0.016, 0.066 }, stars = { 0.96, 0.90, 1.0, 1.0 },
        dust = { 0.76, 1.0, 0.36 }, nebula = { 0.52, 0.14, 0.60 }, nebula_alpha = 0.62,
        planet = { 0.72, 1.0, 0.40 }, sun = { 1.26, 1.50, 0.90 }, sky_rot = -0.6,
        rock = { 0.62, 0.24, 0.50 }, rock2 = { 0.36, 0.18, 0.46 }, glow = { 0.74, 1.00, 0.18 },
        hull = { 0.80, 0.72, 0.84 }, accent = { 0.74, 1.00, 0.18 },
        nebula2 = { 0.36, 0.86, 0.16, 0.75 }, clouds = { 3, 0.7, 0.15, 1.6 }, sky_tilt = { 0.14, -0.4 },
        sky = { planets = true, sun = true },
    },
    -- Neon port: night city, pink signs, cyan windows.
    port = {
        clear = { 0.022, 0.018, 0.090 }, stars = { 0.92, 0.90, 1.0, 1.0 },
        dust = { 1.0, 0.46, 0.90 }, nebula = { 0.86, 0.12, 0.66 }, nebula_alpha = 0.62,
        planet = { 1.0, 0.42, 0.86 }, sun = { 1.40, 1.00, 1.50 }, sky_rot = 0.16,
        rock = { 0.36, 0.34, 0.66 }, rock2 = { 0.56, 0.30, 0.62 }, glow = { 0.10, 0.96, 1.00 },
        hull = { 0.46, 0.50, 0.78 }, accent = { 1.00, 0.18, 0.62 },
        nebula2 = { 0.08, 0.52, 1.00, 0.85 }, clouds = { 1, 2.0, 0.33, 1.4 }, sky_tilt = { 0.02, -0.2 },
        sky = { planet_giant = true, planet_rings = true, sun = true },
    },
    -- Event horizon: almost black, everything is lit by the burning disc.
    horizon = {
        clear = { 0.012, 0.010, 0.032 }, stars = { 1.0, 0.96, 0.92, 1.0 },
        dust = { 1.0, 0.74, 0.40 }, nebula = { 0.24, 0.20, 0.56 }, nebula_alpha = 0.46,
        planet = { 0.60, 0.60, 0.90 }, sun = { 1.50, 1.20, 0.90 }, sky_rot = 0.9,
        rock = { 0.36, 0.40, 0.62 }, rock2 = { 0.62, 0.40, 0.40 }, glow = { 1.00, 0.66, 0.24 },
        hull = { 0.80, 0.80, 0.90 }, accent = { 1.00, 0.55, 0.18 },
        nebula2 = { 0.86, 0.30, 0.14, 0.55 }, clouds = { 1, 0.5, 0.52, 1.7 }, sky_tilt = { 0.0, -0.5 },
        sky = { galaxy = { 0.80, 0.86, 1.0 } },
    },
    -- Broken ring: a white habitat above a green world.
    titan = {
        clear = { 0.018, 0.050, 0.108 }, stars = { 0.92, 1.0, 1.0, 1.0 },
        dust = { 0.66, 1.0, 0.86 }, nebula = { 0.26, 0.56, 0.96 }, nebula_alpha = 0.52,
        planet = { 0.42, 1.0, 0.74 }, sun = { 1.56, 1.44, 1.20 }, sky_rot = -0.25,
        rock = { 0.62, 0.66, 0.74 }, rock2 = { 0.44, 0.60, 0.50 }, glow = { 0.36, 1.00, 0.66 },
        hull = { 0.96, 0.97, 0.94 }, accent = { 1.00, 0.36, 0.20 },
        nebula2 = { 0.96, 0.86, 0.60, 0.55 }, clouds = { 2, 1.5, 0.66, 1.3 }, sky_tilt = { 0.18, 0.1 },
        sky = { planet_giant = true, sun = true },
    },
}
