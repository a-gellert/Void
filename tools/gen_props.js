#!/usr/bin/env node
// Station and supply crates, built without Blender:
//   node tools/gen_props.js && node tools/check_models.js
// Surface roles are described in tools/prop_builder.js.
const { Prop, HULL, SHADE, DARK, DEEP, LIGHT, ACC, ACC2, WHITE, GLOW, LAMP, CORE } = require("./prop_builder");

// ---------------------------------------------------------------------------
// Station. Colliders stay as they were: core sphere, ring major 26 / minor 3.5 around Y.
// ---------------------------------------------------------------------------
function station() {
  const m = new Prop();
  const MODULES = 16;
  // Ring section, counter-clockwise: [offset from the ring line, y, role].
  const section = [
    [-2.9, -1.5, SHADE], [-1.6, -2.9, DARK], [1.7, -2.9, DARK], [3.3, -1.4, SHADE],
    [3.3, 1.4, LIGHT], [1.7, 2.9, HULL], [-1.6, 2.9, HULL], [-2.9, 1.5, HULL],
  ];
  const at = (i, k, t) => {
    const r = 26 + section[i][0] * k;
    return [Math.cos(t) * r, section[i][1] * k, Math.sin(t) * r];
  };
  const step = (Math.PI * 2) / MODULES;
  for (let n = 0; n < MODULES; n++) {
    const t0 = n * step, t1 = t0 + step * 0.36, t2 = t0 + step * 0.72, t3 = t0 + step;
    const marked = n % 4 === 0;
    const strip = (a, b, k, pick) => {
      const mid = (a + b) / 2, o = [Math.cos(mid) * 26, 0, Math.sin(mid) * 26];
      for (let i = 0; i < 8; i++) {
        const j = (i + 1) % 8;
        m.quadOut(at(i, k, a), at(i, k, b), at(j, k, b), at(j, k, a), o, pick(j));
      }
    };
    const role = j => (marked && (j === 5 || j === 7)) ? ACC : section[j][2];
    strip(t0, t1, 1, role);
    strip(t1, t2, 1, role);
    strip(t2, t3, 0.78, j => (j === 4 ? GLOW : DEEP));
    // Shoulders where a module meets the narrow collar.
    for (const [t, dir] of [[t0, 1], [t2, -1]]) {
      const c = [Math.cos(t + dir * 0.1) * 26, 0, Math.sin(t + dir * 0.1) * 26];
      for (let i = 0; i < 8; i++) {
        const j = (i + 1) % 8;
        m.quadOut(at(i, 1, t), at(j, 1, t), at(j, 0.78, t), at(i, 0.78, t), c, DARK);
      }
    }
    // Roof: skylight on plain modules, beacon mast on marked ones.
    const c = t1, x = Math.cos(c), z = Math.sin(c);
    if (marked) {
      m.box([x * 26, 3.3, z * 26], [1.5, 0.45, 1.5], WHITE, -c);
      m.box([x * 26, 4.6, z * 26], [0.16, 1.0, 0.16], DARK, -c);
      m.box([x * 26, 5.7, z * 26], [0.34, 0.34, 0.34], LAMP, -c);
      m.box([x * 26, -3.2, z * 26], [1.7, 0.4, 2.6], ACC2, -c);
    } else {
      m.box([x * 26, 2.95, z * 26], [0.95, 0.14, 2.1], n % 2 ? GLOW : LAMP, -c);
    }
  }
  // Spindle: reactor bell, docking deck, tower with an accent collar, command disc, glass dome.
  m.lathe([
    [0, -20.0], [2.4, -19.2, CORE], [3.4, -18.0, GLOW], [6.4, -15.2, DARK], [6.8, -14.2, ACC], [6.8, -12.8, ACC],
    [5.0, -11.8, DEEP], [5.0, -10.4, GLOW], [7.9, -9.4, DARK], [7.9, -3.4, k => (k % 4 === 0 ? SHADE : HULL)],
    [10.4, -2.0, SHADE], [10.6, 0.9, k => (k % 2 ? LIGHT : WHITE)], [9.2, 1.9, HULL], [7.4, 2.4, SHADE],
    [6.6, 9.0, k => (k % 4 === 2 ? LIGHT : HULL)], [7.2, 9.6, ACC], [7.2, 10.7, ACC], [5.2, 11.5, LIGHT], [5.2, 12.6, GLOW],
    [9.4, 13.9, DARK], [9.9, 14.9, k => (k % 4 === 0 ? ACC : LIGHT)], [8.9, 15.6, WHITE], [4.8, 16.1, HULL],
    [4.5, 17.5, GLOW], [3.2, 18.9, GLOW], [0, 19.6, CORE],
  ], 16, Math.PI / 16);
  // Spokes: box girder, light conduit, accent collars.
  for (let k = 0; k < 4; k++) {
    const a = Math.PI / 4 + (k * Math.PI) / 2, x = Math.cos(a), z = Math.sin(a), yaw = -a;
    m.box([x * 15.8, 0, z * 15.8], [7.6, 0.95, 1.15], HULL, yaw, 0, { bottom: DARK, top: LIGHT });
    m.box([x * 15.8, 1.1, z * 15.8], [7.2, 0.16, 0.30], GLOW, yaw);
    for (const r of [11.6, 15.6, 19.6]) m.box([x * r, 0, z * r], [0.5, 1.35, 1.6], r === 15.6 ? ACC : DARK, yaw);
    m.box([x * 22.6, 0, z * 22.6], [1.0, 1.7, 2.2], SHADE, yaw);
  }
  // Docking arms with clamps and guide lights, containers waiting on the deck.
  for (let k = 0; k < 4; k++) {
    const a = (k * Math.PI) / 2, x = Math.cos(a), z = Math.sin(a), yaw = -a, sx = -z, sz = x;
    m.box([x * 13.2, -0.4, z * 13.2], [3.4, 0.55, 0.9], LIGHT, yaw, 0, { bottom: DARK });
    for (const s of [-1, 1]) {
      m.box([x * 17.4 + sx * s * 1.5, -0.4, z * 17.4 + sz * s * 1.5], [1.5, 0.75, 0.32], ACC, yaw);
      m.box([x * 18.6 + sx * s * 1.5, 0.55, z * 18.6 + sz * s * 1.5], [0.22, 0.22, 0.22], LAMP, yaw);
    }
    m.box([x * 16.2, -0.4, z * 16.2], [0.55, 1.0, 1.9], DARK, yaw);
    const b = a + 0.42, bx = Math.cos(b), bz = Math.sin(b);
    m.box([bx * 9.2, 3.0, bz * 9.2], [0.9, 0.8, 1.5], k % 2 ? ACC2 : ACC, -b);
    m.box([Math.cos(b + 0.32) * 9.1, 2.9, Math.sin(b + 0.32) * 9.1], [0.8, 0.7, 1.1], WHITE, -b - 0.32);
  }
  // Solar wings under the command disc.
  for (const s of [-1, 1]) {
    m.box([s * 8.4, 12.1, 0], [3.4, 0.18, 0.28], LIGHT);
    for (const w of [-1, 1]) {
      m.box([s * 13.6, 12.1, w * 2.9], [3.4, 0.10, 2.3], DEEP, 0, w * 0.10, { top: DEEP });
      m.box([s * 13.6, 12.25, w * 0.5], [3.5, 0.12, 0.16], ACC);
      m.box([s * 13.6, 12.1 + 0.42, w * 5.2], [3.5, 0.14, 0.14], GLOW);
    }
  }
  // Masts and a dish on the command disc.
  for (const [a, h] of [[0.6, 2.6], [2.5, 3.6], [4.4, 2.1]]) {
    const x = Math.cos(a) * 7.6, z = Math.sin(a) * 7.6;
    m.box([x, 15.7 + h / 2, z], [0.13, h / 2, 0.13], DARK);
    m.box([x, 15.8 + h, z], [0.26, 0.26, 0.26], LAMP);
  }
  m.exportGltf("assets/models/station_core.gltf", "station_core");
  return m;
}

// ---------------------------------------------------------------------------
// Supply crates: the same armoured box, a different sign on every face.
// ---------------------------------------------------------------------------
const SIGNS = {
  // Repair: plus.
  crate_repair: [
    [[-0.22, -0.66], [0.22, -0.66], [0.22, 0.66], [-0.22, 0.66]],
    [[-0.66, -0.22], [-0.22, -0.22], [-0.22, 0.22], [-0.66, 0.22]],
    [[0.22, -0.22], [0.66, -0.22], [0.66, 0.22], [0.22, 0.22]],
  ],
  // Charge: lightning bolt.
  crate_charge: [
    [[0.26, 0.74], [-0.46, -0.08], [0.02, -0.08], [0.16, 0.14]],
    [[-0.26, -0.74], [0.46, 0.08], [-0.02, 0.08], [-0.16, -0.14]],
  ],
  // Overcharge: two chevrons up.
  crate_power: [
    [[-0.60, 0.02], [0, 0.62], [0, 0.26], [-0.60, -0.34]], [[0.60, 0.02], [0, 0.62], [0, 0.26], [0.60, -0.34]],
    [[-0.60, -0.50], [0, 0.10], [0, -0.26], [-0.60, -0.86]], [[0.60, -0.50], [0, 0.10], [0, -0.26], [0.60, -0.86]],
  ],
};

function crate(name) {
  const m = new Prop(), H = 1.25;
  m.box([0, 0, 0], [H * 0.90, H * 0.90, H * 0.90], DEEP);
  const S = [-1, 1];
  for (const a of S) for (const b of S) {
    m.box([a * H, b * H, 0], [0.17, 0.17, H * 0.72], ACC);
    m.box([a * H, 0, b * H], [0.17, H * 0.72, 0.17], ACC);
    m.box([0, a * H, b * H], [H * 0.72, 0.17, 0.17], ACC);
    for (const c of S) m.box([a * H, b * H, c * H], [0.34, 0.34, 0.34], LIGHT);
  }
  const faces = [
    (u, v, w) => [u, v, w], (u, v, w) => [-u, v, -w], (u, v, w) => [w, v, -u],
    (u, v, w) => [-w, v, u], (u, v, w) => [u, w, -v], (u, v, w) => [u, -w, v],
  ];
  for (const f of faces) {
    m.prism([[-0.92, -0.92], [0.92, -0.92], [0.92, 0.92], [-0.92, 0.92]], H * 0.88, H * 0.98, f, DARK);
    for (const p of SIGNS[name]) m.prism(p, H * 0.97, H * 1.09, f, GLOW);
  }
  m.exportGltf(`assets/models/${name}.gltf`, name);
  return m;
}

const report = (n, m) => console.log(n, m.indices.length / 3, "tris");
report("station_core", station());
for (const n of Object.keys(SIGNS)) report(n, crate(n));
