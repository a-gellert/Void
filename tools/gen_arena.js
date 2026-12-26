#!/usr/bin/env node
// Arena landmarks and sky pieces, built without Blender:
//   node tools/gen_arena.js && node tools/check_models.js
// Colliders that belong to these shapes are in modules/arena_layout.lua (SHAPES).
const { Prop, HULL, SHADE, DARK, DEEP, LIGHT, ACC, ACC2, WHITE, GLOW, LAMP, CORE } = require("./prop_builder");

const TAU = Math.PI * 2;
const STONE = [2, 4], STONE2 = [5, 4];
function rng(seed) {
  let s = seed;
  return () => (s = (s * 16807) % 2147483647) / 2147483647;
}
const lerp = (a, b, t) => a + (b - a) * t;

// Solar array: 52 x 21 m sail that stands in the XY plane.
function solar() {
  const m = new Prop();
  m.lathe([[0, -13], [0.5, -12.6, LAMP], [0.7, -11, DARK], [0.9, -3.4, HULL], [2.2, -2.6, SHADE], [2.2, 2.6, k => (k % 2 ? LIGHT : ACC)], [0.9, 3.4, SHADE], [0.7, 11, HULL], [0.5, 12.6, DARK], [0, 13, LAMP]], 8);
  m.box([0, 0, 0], [26, 0.45, 0.45], LIGHT);
  for (const s of [-1, 1]) {
    for (const [x, w] of [[8.7, 5.2], [20.1, 5.2]]) {
      m.box([s * x, 0, 0], [w + 0.35, 10.5, 0.22], LIGHT);
      for (const y of [-7.2, -2.4, 2.4, 7.2]) for (const f of [-1, 1]) m.box([s * x, y * 0.98, f * 0.26], [w, 2.1, 0.10], ACC2);
      m.box([s * x, 10.75, 0], [w + 0.35, 0.22, 0.42], GLOW);
      m.box([s * x, -10.75, 0], [w + 0.35, 0.22, 0.42], GLOW);
    }
    m.box([s * 14.4, 0, 0], [0.5, 11.6, 0.6], ACC);
    m.box([s * 26.0, 0, 0], [0.4, 11.6, 0.6], ACC);
    m.box([s * 26.0, 12.0, 0], [0.5, 0.5, 0.5], LAMP);
    m.box([s * 26.0, -12.0, 0], [0.5, 0.5, 0.5], LAMP);
  }
  return m.exportGltf("assets/models/solar_array.gltf", "solar_array"), m;
}

// City tower: 66 m from the spire to the engine under the foundation.
function tower() {
  const m = new Prop();
  const block = (y, h, w, cell) => m.box([0, y, 0], [w, h, w], cell, 0, 0, { top: SHADE, bottom: DARK });
  block(-16, 9.5, 7.2, HULL);
  block(2.5, 9.0, 5.8, LIGHT);
  block(17.5, 6.0, 4.2, HULL);
  for (const [y, w] of [[-6.2, 7.7], [11.8, 6.2], [23.8, 4.6]]) m.box([0, y, 0], [w, 0.55, w], ACC);
  m.box([0, -25.8, 0], [7.8, 0.5, 7.8], GLOW);
  // Corner fins and balconies break the box silhouette.
  for (const a of [-1, 1]) for (const b of [-1, 1]) {
    m.box([a * 7.2, -13.5, b * 7.2], [0.8, 11.0, 0.8], DARK);
    m.box([a * 5.8, 4.0, b * 5.8], [0.55, 8.6, 0.55], ACC2);
    m.box([a * 7.2, -2.0, b * 7.2], [0.45, 0.45, 0.45], LAMP);
  }
  // Signs: tall neon blades on two faces, a screen on the third.
  m.box([0, 3.5, 6.7], [1.1, 7.0, 0.55], GLOW);
  m.box([0, 3.5, 6.2], [1.6, 7.6, 0.5], DEEP);
  m.box([6.7, -13.0, 0], [0.55, 6.4, 1.2], LAMP);
  m.box([6.4, -13.0, 0], [0.9, 7.0, 1.8], DEEP);
  m.box([-7.6, -14.0, 0], [0.35, 3.4, 5.0], GLOW);
  m.box([-7.4, -14.0, 0], [0.4, 3.9, 5.5], DEEP);
  // Landing pad.
  m.box([0, -5.0, -10.0], [4.6, 0.45, 3.6], LIGHT, 0, 0, { bottom: DARK });
  m.box([0, -4.5, -10.0], [2.6, 0.12, 2.0], ACC);
  for (const s of [-1, 1]) m.box([s * 4.2, -4.2, -13.2], [0.28, 0.28, 0.28], LAMP);
  m.lathe([[4.6, 24.3], [3.2, 26.0, SHADE], [1.4, 27.2, LIGHT], [0.45, 28.0, DARK], [0.25, 34.0, LIGHT], [0, 35.0, LAMP]], 8, Math.PI / 8);
  m.lathe([[0, -34.0], [1.6, -33.2, CORE], [2.6, -31.4, GLOW], [4.8, -28.6, DARK], [7.4, -26.3, SHADE]], 8, Math.PI / 8);
  return m.exportGltf("assets/models/city_tower.gltf", "city_tower"), m;
}

// Cargo barge: nose to -Z, 28 m long.
function cargo() {
  const m = new Prop();
  m.box([0, 0, 0.5], [0.8, 0.8, 12.6], DARK);
  m.box([0, 0.4, -12.2], [2.4, 1.9, 2.4], HULL, 0, 0, { top: LIGHT, bottom: SHADE });
  m.box([0, 1.2, -14.4], [1.7, 0.7, 0.5], GLOW);
  m.box([0, 2.7, -11.6], [1.5, 0.5, 1.2], ACC);
  const colors = [ACC, WHITE, ACC2];
  for (let i = 0; i < 3; i++) {
    const z = -5.6 + i * 6.6;
    for (const s of [-1, 1]) {
      m.box([s * 2.05, 0, z], [1.85, 2.3, 2.95], colors[(i + (s > 0 ? 1 : 0)) % 3]);
      for (const dz of [-1.9, 0, 1.9]) m.box([s * 3.95, 0, z + dz], [0.12, 2.1, 0.28], DEEP);
      m.box([s * 2.05, 2.42, z], [1.2, 0.10, 0.35], LAMP);
    }
  }
  for (const s of [-1, 1]) {
    m.box([s * 1.9, 0, 13.4], [1.25, 1.35, 1.5], SHADE);
    m.box([s * 1.9, 0, 15.0], [0.95, 1.0, 0.25], GLOW);
  }
  return m.exportGltf("assets/models/cargo_barge.gltf", "cargo_barge"), m;
}

// One twelfth of a habitat ring. Ring line radius 10 in the XY plane, the piece is centred on +X.
// `broken` leaves torn beams on both ends.
function arc(name, broken) {
  const m = new Prop(), N = 3, HALF = Math.PI / 12;
  const at = (r, z, t) => [Math.cos(t) * r, Math.sin(t) * r, z];
  // Cross-section, counter-clockwise: [r, z, role of the strip that ends here].
  const sec = [[9.30, -1.25, SHADE], [9.55, -1.45, ACC2], [10.35, -1.45, LIGHT], [10.70, -1.05, HULL], [10.70, 1.05, HULL], [10.35, 1.45, HULL], [9.55, 1.45, LIGHT], [9.30, 1.25, ACC2]];
  const end = broken ? HALF * 0.72 : HALF;
  for (let n = 0; n < N; n++) {
    const a = lerp(-end, end, n / N), b = lerp(-end, end, (n + 1) / N), mid = (a + b) / 2, o = at(10, 0, mid);
    for (let i = 0; i < 8; i++) {
      const j = (i + 1) % 8, cell = i === 7 ? (n === 1 ? GLOW : DARK) : sec[j][2];
      m.quadOut(at(sec[i][0], sec[i][1], a), at(sec[i][0], sec[i][1], b), at(sec[j][0], sec[j][1], b), at(sec[j][0], sec[j][1], a), o, cell);
    }
    // Outer spine: machinery boxes and guide lights.
    m.box(at(10.86, 0, mid), [0.24, 0.62, 0.55], n === 1 ? ACC : DARK, 0, 0);
    for (const s of [-1, 1]) m.box(at(10.0, s * 1.52, mid), [0.10, 0.34, 0.07], n === 1 ? LAMP : GLOW);
  }
  for (const [t, d] of [[-end, 1], [end, -1]]) {
    const c = at(10, 0, t + d * 0.05);
    for (let i = 1; i < 7; i++) m.out(at(sec[0][0], sec[0][1], t), at(sec[i][0], sec[i][1], t), at(sec[i + 1][0], sec[i + 1][1], t), c, broken ? DEEP : ACC);
    if (broken) {
      const r = rng(77 + Math.round(t * 1000));
      for (let i = 0; i < 7; i++) {
        const len = 0.25 + r() * 0.65, tt = t - d * len * 0.05;
        m.box(at(9.45 + r() * 1.1, (r() * 2 - 1) * 1.2, tt), [0.07 + r() * 0.08, len * 0.55, 0.07 + r() * 0.08], i % 3 ? DARK : LAMP);
      }
    }
  }
  return m.exportGltf(`assets/models/${name}.gltf`, name), m;
}

// Hive pod: a ribbed bulb with glowing cells and feelers.
function pod() {
  const m = new Prop(), SEG = 12, r = rng(4711);
  const rows = [[0, -1.35], [0.16, -1.05], [0.46, -0.86], [0.82, -0.52], [1.0, -0.06], [0.93, 0.36], [0.66, 0.74], [0.34, 0.96], [0.20, 1.16], [0, 1.42]];
  const rib = k => (k % 2 ? 1.0 : 0.86);
  const at = (i, k) => {
    const a = (k / SEG) * TAU, w = rows[i][0] * rib(((k % SEG) + SEG) % SEG);
    return [Math.cos(a) * w, rows[i][1], Math.sin(a) * w];
  };
  for (let i = 0; i + 1 < rows.length; i++) for (let k = 0; k < SEG; k++) {
    const a = at(i, k), b = at(i, k + 1), c = at(i + 1, k + 1), d = at(i + 1, k), o = [0, (rows[i][1] + rows[i + 1][1]) / 2, 0];
    m.quadOut(a, b, c, d, o, (i + k) % 2 ? STONE : STONE2);
    // A glowing cell sits on every third panel of the belt.
    if (i >= 2 && i <= 5 && (k + i * 2) % 3 === 0) {
      const mid = [0, 1, 2].map(q => (a[q] + b[q] + c[q] + d[q]) / 4), n = Math.hypot(mid[0], mid[2]) || 1, s = 0.62;
      const up = p => [lerp(mid[0], p[0], s) + mid[0] / n * 0.035, lerp(mid[1], p[1], s), lerp(mid[2], p[2], s) + mid[2] / n * 0.035];
      m.quadOut(up(a), up(b), up(c), up(d), o, GLOW);
    }
  }
  for (let i = 0; i < 9; i++) {
    const a = r() * TAU, y = -0.7 + r() * 1.3, w = 0.72 - Math.abs(y) * 0.25, len = 0.35 + r() * 0.5, lift = (r() - 0.35) * 0.5;
    const base = [Math.cos(a) * w, y, Math.sin(a) * w], tip = [Math.cos(a) * (w + len), y + lift, Math.sin(a) * (w + len)];
    const s = [-Math.sin(a) * 0.09, 0, Math.cos(a) * 0.09];
    const p = [[base[0] + s[0], y, base[2] + s[2]], [base[0] - s[0], y, base[2] - s[2]], [base[0], y + 0.15, base[2]], [base[0], y - 0.12, base[2]]];
    for (const [u, v] of [[0, 2], [2, 1], [1, 3], [3, 0]]) m.out(p[u], p[v], tip, base, i % 3 ? STONE : GLOW);
  }
  return m.exportGltf("assets/models/hive_pod.gltf", "hive_pod"), m;
}

// Spore: a glowing seed in a cage of thorns. Bursts when shot.
function spore() {
  const m = new Prop(), g = (1 + Math.sqrt(5)) / 2, L = Math.hypot(1, g);
  const v = [];
  for (const a of [-1, 1]) for (const b of [-g, g]) v.push([0, a, b], [a, b, 0], [b, 0, a]);
  const p = v.map(q => q.map(x => x / L));
  const near = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]) < 1.1;
  for (let i = 0; i < 12; i++) for (let j = i + 1; j < 12; j++) for (let k = j + 1; k < 12; k++) {
    if (!near(p[i], p[j]) || !near(p[j], p[k]) || !near(p[i], p[k])) continue;
    const c = [0, 1, 2].map(q => (p[i][q] + p[j][q] + p[k][q]) / 3), s = 0.66;
    const f = [p[i], p[j], p[k]].map(q => q.map(x => x * 0.80));
    m.out(...f, [0, 0, 0], GLOW);
    const rim = f.map(q => q.map((x, n) => lerp(c[n] * 0.80, x, s) * 1.02));
    for (let e = 0; e < 3; e++) m.quadOut(f[e], f[(e + 1) % 3], rim[(e + 1) % 3], rim[e], [0, 0, 0], STONE);
  }
  for (const q of p) {
    const u = Math.abs(q[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0];
    const a = [q[1] * u[2] - q[2] * u[1], q[2] * u[0] - q[0] * u[2], q[0] * u[1] - q[1] * u[0]], n = Math.hypot(...a);
    const s = a.map(x => x / n), t = [q[1] * s[2] - q[2] * s[1], q[2] * s[0] - q[0] * s[2], q[0] * s[1] - q[1] * s[0]];
    const ring = [0, 1, 2].map(i => { const w = i / 3 * TAU; return q.map((x, k) => x * 0.72 + (s[k] * Math.cos(w) + t[k] * Math.sin(w)) * 0.17); });
    for (let i = 0; i < 3; i++) m.out(ring[i], ring[(i + 1) % 3], q.map(x => x * 1.42), q.map(x => x * 0.7), i ? STONE : STONE2);
  }
  return m.exportGltf("assets/models/hive_spore.gltf", "hive_spore"), m;
}

// Event horizon: a plain ball, everything else is drawn by space_hole.fp.
function hole() {
  const m = new Prop();
  m.addSphere(0, 0, 0, 1, 28, 18, 0, 9);
  return m.exportGltf("assets/models/hole_core.gltf", "hole_core"), m;
}

// Flat disc in XZ for space_vortex.fp (accretion disc, storm eye, lava lake).
function disc(name, place) {
  const m = new Prop(), N = 48;
  for (let k = 0; k < N; k++) {
    const a = (k / N) * TAU, b = ((k + 1) / N) * TAU;
    m.addTri(place(0, 0), place(Math.cos(b), Math.sin(b)), place(Math.cos(a), Math.sin(a)), 0, 9);
    // UV carries the position on the unit disc: the shader draws everything from it.
    const uv = t => [0.5 + Math.cos(t) * 0.4995, 0.5 + Math.sin(t) * 0.4995];
    m.uvs.splice(-6, 6, 0.5, 0.5, ...uv(b), ...uv(a));
  }
  return m.exportGltf(`assets/models/${name}.gltf`, name), m;
}

// Broken planet for the sky: a ball cut into wedges that drift apart.
function shards() {
  const m = new Prop(), r = rng(90210), C = [-330, 215, -700], R = 118;
  const dirs = [];
  for (let i = 0; i < 9; i++) {
    const y = 1 - 2 * (i + 0.5) / 9, a = i * 2.39996, w = Math.sqrt(1 - y * y);
    dirs.push([Math.cos(a) * w, y, Math.sin(a) * w]);
  }
  const owner = p => { let b = 0, bd = -9; dirs.forEach((d, i) => { const v = d[0] * p[0] + d[1] * p[1] + d[2] * p[2]; if (v > bd) { bd = v; b = i; } }); return b; };
  const shift = dirs.map(() => 20 + r() * 58);
  const U = 22, V = 12;
  const pt = (i, j) => { const f = (j / V) * Math.PI, t = (i / U) * TAU; return [Math.sin(f) * Math.cos(t), Math.cos(f), Math.sin(f) * Math.sin(t)]; };
  const tris = [];
  for (let j = 0; j < V; j++) for (let i = 0; i < U; i++) {
    const a = pt(i, j), b = pt(i + 1, j), c = pt(i + 1, j + 1), d = pt(i, j + 1);
    if (j > 0) tris.push([a, b, c]);
    if (j < V - 1) tris.push([a, c, d]);
  }
  for (const t of tris) {
    const c = [0, 1, 2].map(q => (t[0][q] + t[1][q] + t[2][q]) / 3), k = owner(c), d = dirs[k], s = shift[k];
    const put = (p, w) => [0, 1, 2].map(q => C[q] + d[q] * s + p[q] * R * w);
    const o = put([0, 0, 0], 1);
    m.out(put(t[0], 1), put(t[1], 1), put(t[2], 1), o, STONE);
    // Inner wall of the wedge: the glowing mantle.
    const e = d.map(x => x * 0.34);
    for (let i = 0; i < 3; i++) {
      const p = t[i], q = t[(i + 1) % 3], out = [p[0] + q[0] - c[0] * 1, p[1] + q[1] - c[1] * 1, p[2] + q[2] - c[2] * 1];
      if (owner(out) === k) continue;
      m.out(put(p, 1), put(q, 1), put(e, 1), put(c, 0.8), GLOW);
    }
  }
  for (let i = 0; i < 26; i++) {
    const a = r() * TAU, y = r() * 2 - 1, w = Math.sqrt(1 - y * y), q = 140 + r() * 120, s = 3 + r() * 9;
    m.box([C[0] + Math.cos(a) * w * q, C[1] + y * q * 0.6, C[2] + Math.sin(a) * w * q * 0.5], [s, s * (0.5 + r() * 0.6), s * 0.8], i % 5 ? STONE2 : GLOW, r() * TAU, r() * TAU);
  }
  return m.exportGltf("assets/models/sky_shards.gltf", "sky_shards"), m;
}

// Sky discs: axis vectors u and v at centre c.
const sky = (c, u, v) => (x, y) => [0, 1, 2].map(i => c[i] + u[i] * x + v[i] * y);

const report = (n, m) => console.log(n, m.indices.length / 3, "tris");
report("solar_array", solar());
report("city_tower", tower());
report("cargo_barge", cargo());
report("ring_arc", arc("ring_arc", false));
report("ring_arc_broken", arc("ring_arc_broken", true));
report("hive_pod", pod());
report("hive_spore", spore());
report("hole_core", hole());
report("vortex_disc", disc("vortex_disc", (x, y) => [x, 0, y]));
report("sky_shards", shards());
report("sky_galaxy", disc("sky_galaxy", sky([-250, 210, -690], [330, 60, -120], [-70, 150, 150])));
report("sky_star", disc("sky_star", sky([-250, 130, -720], [430, 0, -149], [-24, 426, 68])));
