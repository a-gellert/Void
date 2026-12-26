#!/usr/bin/env node
// Ship-style HUD art: hull plates, slanted gauge cells, ability buttons for the three ship
// classes, an icon per module and ship portraits rendered from the glTF models.
//   node tools/gen_hud.js          (also runs as part of tools/gen_assets.js)
// Sprites are greyscale: the HUD tints them with the equipped skin and ability colours.
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");
const { writePng } = require("./png");

const ROOT = path.resolve(__dirname, "..");
const SHIPS = ["wasp", "falcon", "bastion", "phantom", "raptor", "aegis"];
const MODULES = ["microwarp", "emp", "cloak", "overdrive", "swarm", "nanorepair", "energydome", "repairdrone", "pulse"];
const NAMES = [
  "hud_plate", "hud_plate_line", "hud_seg", "hud_seg_bg",
  "btn_light", "rim_light", "btn_mid", "rim_mid", "btn_heavy", "rim_heavy",
  "stick_ring", "stick_cap", "icon_repair", "icon_power", "icon_brake", "icon_gift", "icon_trophy", "icon_ad", "icon_cart", "icon_upgrade", "icon_guns", "icon_streak", "icon_check",
  ...MODULES.map(m => "mod_" + m), ...SHIPS.map(s => "ship_" + s),
];

const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
const mix = (a, b, t) => a + (b - a) * t;

// paint(x, y) -> [luminance or [r,g,b], alpha]; averaged over n x n samples per pixel.
function sprite(name, w, h, paint, n = 3) {
  const px = Buffer.alloc(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    let r = 0, g = 0, b = 0, a = 0;
    for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
      const [c, al] = paint(x + (i + 0.5) / n, y + (j + 0.5) / n);
      const k = clamp(al), t = Array.isArray(c) ? c : [c, c, c];
      r += clamp(t[0]) * k; g += clamp(t[1]) * k; b += clamp(t[2]) * k; a += k;
    }
    const o = (y * w + x) * 4;
    if (a > 0) { px[o] = Math.round(r / a * 255); px[o + 1] = Math.round(g / a * 255); px[o + 2] = Math.round(b / a * 255); }
    px[o + 3] = Math.round(a / (n * n) * 255);
  }
  writePng(`assets/ui/${name}.png`, w, h, px);
}

// ---------------------------------------------------------------- distances (negative inside)
const box = (x, y, hw, hh) => Math.max(Math.abs(x) - hw, Math.abs(y) - hh);
// Box with cut corners: tl, tr, br, bl.
function chamfer(x, y, hw, hh, c) {
  let d = box(x, y, hw, hh);
  const cut = (sx, sy, k) => (sx * x + sy * y - (hw + hh - k)) / Math.SQRT2;
  d = Math.max(d, cut(-1, -1, c[0]), cut(1, -1, c[1]), cut(1, 1, c[2]), cut(-1, 1, c[3]));
  return d;
}
function polygon(x, y, n, r, phase) {
  const a = Math.atan2(y, x) - phase, s = (Math.PI * 2) / n;
  return Math.hypot(x, y) * Math.cos(((a % s) + s * 1.5) % s - s / 2) - r;
}
function seg(x, y, ax, ay, bx, by, w) {
  const dx = bx - ax, dy = by - ay, t = clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy || 1));
  return Math.hypot(x - ax - dx * t, y - ay - dy * t) - w / 2;
}
function poly(x, y, pts) {
  let d = Infinity, inside = false;
  for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    const [ax, ay] = pts[j], [bx, by] = pts[i];
    d = Math.min(d, seg(x, y, ax, ay, bx, by, 0));
    if ((ay > y) !== (by > y) && x < ((bx - ax) * (y - ay)) / (by - ay) + ax) inside = !inside;
  }
  return inside ? -d : d;
}
const ring = (x, y, r, w) => Math.abs(Math.hypot(x, y) - r) - w / 2;
const arc = (x, y, r, w, a0, a1) => {
  let a = Math.atan2(y, x); while (a < a0) a += Math.PI * 2;
  if (a <= a1) return ring(x, y, r, w);
  return Math.min(Math.hypot(x - Math.cos(a0) * r, y - Math.sin(a0) * r), Math.hypot(x - Math.cos(a1) * r, y - Math.sin(a1) * r)) - w / 2;
};

// ---------------------------------------------------------------- plates and gauges
function plates() {
  const S = 128, CUT = [30, 10, 30, 10];
  sprite("hud_plate", S, S, (x, y) => {
    const u = x - 64, v = y - 64, d = chamfer(u, v, 61, 61, CUT);
    if (d > 0) return [0, 0];
    let c = mix(0.74, 0.46, y / S);
    // Bevel: lit from the top left, a dark lower edge.
    if (d > -4) c = (u + v < 0) ? 1.0 : 0.26;
    else if (d > -6) c *= 0.72;
    // Seam and bolts of an armour plate.
    const inner = chamfer(u, v, 50, 50, [24, 8, 24, 8]);
    if (Math.abs(inner) < 0.9) c *= 0.62; else if (Math.abs(inner - 1.6) < 0.8) c *= 1.18;
    for (const [bx, by] of [[45, -45], [-45, 45]]) {
      const r = Math.hypot(u - bx, v - by);
      if (r < 3.6) c = r < 2.4 ? 0.95 : 0.30;
    }
    return [c, 1];
  });
  sprite("hud_plate_line", S, S, (x, y) => {
    const u = x - 64, v = y - 64, d = chamfer(u, v, 62, 62, CUT);
    const corner = (u < -26 && v < -26) || (u > 26 && v > 26);
    const w = corner ? 5.5 : 2.4;
    if (d <= 0 && d > -w) return [1, 1];
    return [1, d > 0 ? 0 : 0.10 * Math.exp((d + w) / 7)];
  });
  // Generic panel and its frame: the same cut corners, used by every menu.
  const P = [13, 5, 13, 5];
  sprite("panel_rounded", 64, 64, (x, y) => {
    const d = chamfer(x - 32, y - 32, 31, 31, P);
    if (d > 0) return [0, 0];
    return [mix(1.0, 0.80, y / 64) * (d > -1.5 && y > 32 ? 0.7 : 1), 1];
  });
  sprite("panel_frame", 64, 64, (x, y) => {
    const u = x - 32, v = y - 32, d = chamfer(u, v, 31, 31, P);
    const corner = (u < -18 && v < -18) || (u > 18 && v > 18);
    return [1, d <= 0 && d > (corner ? -3.4 : -1.9) ? 1 : 0];
  });
  // Gauge cell: slanted, brighter on top; the empty one is a dark socket with an outline.
  const cell = (x, y, g) => {
    const skew = (24 - y) * 0.36, u = x - 24 - skew + 0;
    return Math.max(Math.abs(u) - 15 + g, Math.abs(y - 24) - 20 + g);
  };
  sprite("hud_seg", 48, 48, (x, y) => {
    const d = cell(x, y, 0);
    if (d > 0) return [1, clamp(0.34 * Math.exp(-d / 2.2))];
    let c = mix(1.0, 0.72, y / 48);
    if (y < 11) c = 1.0; else if (y > 38) c *= 0.80;
    return [c, 1];
  });
  sprite("hud_seg_bg", 48, 48, (x, y) => {
    const d = cell(x, y, 0);
    if (d > 0) return [0, 0];
    return d > -2.6 ? [0.62, 0.9] : [0.16, 0.86];
  });
}

// ---------------------------------------------------------------- ability buttons
const SHAPES = {
  // Interceptor: a swept hexagon with blade notches. Fighter: a flat hexagon with side intakes.
  // Frigate: a riveted octagon with a thick armour ring.
  light: (x, y, r) => Math.max(polygon(x, y, 6, r * 0.90, 0), -seg(x, y, -r * 1.02, -r * 0.30, -r * 1.02, r * 0.02, r * 0.20), -seg(x, y, r * 1.02, -r * 0.02, r * 1.02, r * 0.30, r * 0.20)),
  mid: (x, y, r) => Math.max(polygon(x, y, 6, r * 0.90, Math.PI / 6), -seg(x, y, -r * 0.16, -r * 1.0, r * 0.16, -r * 1.0, r * 0.20), -seg(x, y, -r * 0.16, r * 1.0, r * 0.16, r * 1.0, r * 0.20)),
  heavy: (x, y, r) => polygon(x, y, 8, r * 0.93, Math.PI / 8),
};
function buttons() {
  const S = 192, R = 92;
  for (const [name, shape] of Object.entries(SHAPES)) {
    const thick = { light: 11, mid: 13, heavy: 17 }[name];
    sprite("btn_" + name, S, S, (x, y) => {
      const u = x - 96, v = y - 96, d = shape(u, v, R);
      if (d > 0) return [0, 0];
      const k = -d;
      if (k < 3) return [0.10, 1];
      if (k < thick + 4) {
        // Metal ring: bevel by the edge direction.
        const e = 0.6, nx = shape(u + e, v, R) - d, ny = shape(u, v + e, R) - d, l = Math.hypot(nx, ny) || 1;
        const lit = clamp(0.5 - (nx * 0.45 + ny * 0.89) / l * 0.5);
        let c = mix(0.26, 0.98, lit);
        if (k < 5.5) c = Math.min(1, c * 1.25);
        const a = Math.atan2(v, u);
        if (name === "heavy") for (let i = 0; i < 8; i++) {
          const t = i * Math.PI / 4, br = R * 0.90, q = Math.hypot(u - Math.cos(t) * br, v - Math.sin(t) * br);
          if (q < 4.6) c = q < 3 ? 0.95 : 0.12;
        }
        else if (Math.abs(((a / (Math.PI / 3)) % 1 + 1) % 1 - 0.5) < 0.018) c *= 0.45;
        return [c, 1];
      }
      // Face: dark glass with a soft light from above and thin scan lines.
      const g = clamp((60 - v) / 150);
      let c = mix(0.09, 0.30, g * g);
      if (k < thick + 8) c = 0.05;
      if (Math.floor(y / 5) % 2) c *= 0.90;
      return [c, 0.94];
    });
    sprite("rim_" + name, S, S, (x, y) => {
      const u = x - 96, v = y - 96, k = -shape(u, v, R) - (thick + 5.5);
      if (Math.abs(k) < 2.6) return [1, 1];
      if (k > 0) return [1, 0.42 * Math.exp(-k / 9)];
      return [1, 0.30 * Math.exp(k / 2.2)];
    });
  }
  sprite("stick_ring", 256, 256, (x, y) => {
    const u = x - 128, v = y - 128, r = Math.hypot(u, v), a = Math.atan2(v, u);
    if (r > 126) return [1, 0];
    let al = 0.10 + 0.10 * (r / 126);
    if (Math.abs(r - 120) < 3) al = 0.75;
    const t = ((a / (Math.PI / 12)) % 1 + 1) % 1;
    if (r > 106 && r < 115 && (t < 0.07 || t > 0.93)) al = 0.55;
    // Arrow heads on the four axes.
    for (const [ax, ay] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const along = u * ax + v * ay, side = Math.abs(u * ay - v * ax);
      if (along > 84 && along < 100 && side < (100 - along) * 0.95) al = 0.85;
    }
    return [1, al];
  });
  sprite("stick_cap", 128, 128, (x, y) => {
    const u = x - 64, v = y - 64, d = polygon(u, v, 8, 58, Math.PI / 8);
    if (d > 0) return [0, 0];
    const lit = clamp(0.5 - (u * 0.4 + v * 0.9) / 124);
    if (d > -4) return [mix(0.4, 1, lit), 1];
    if (d > -14) return [mix(0.95, 0.35, lit), 1];
    const r = Math.hypot(u, v);
    let c = mix(0.42, 0.72, lit);
    if (Math.abs(r - 22) < 2) c = 1; else if (r < 8) c = 1;
    return [c, 1];
  });
}

// ---------------------------------------------------------------- icons (white, 96 x 96)
function icons() {
  const icon = (name, dist) => sprite(name, 96, 96, (x, y) => {
    const d = dist(x - 48, y - 48);
    return [1, Array.isArray(d) ? d[1] * clamp(0.5 - d[0]) : clamp(0.5 - d)];
  }, 3);
  const any = (...d) => Math.min(...d);
  const pair = (solid, soft, al = 0.45) => (solid < 0.5 ? solid : (soft < 0.5 ? [soft, al] : 9));
  const plus = (x, y, r, w) => any(box(x, y, r, w), box(x, y, w, r));

  icon("icon_repair", (x, y) => plus(x, y, 32, 11));
  icon("icon_power", (x, y) => any(...[-20, 4].map(o => poly(x, y, [[-30, o + 22], [0, o - 10], [30, o + 22], [30, o + 36], [0, o + 6], [-30, o + 36]]))));
  icon("icon_brake", (x, y) => any(box(x + 13, y, 7, 27), box(x - 13, y, 7, 27)));
  icon("icon_gift", (x, y) => any(Math.max(box(x, y - 16, 28, 18), -box(x, y - 16, 4, 30)), Math.max(box(x, y + 9, 34, 7), -box(x, y + 9, 4, 30)), ring(x + 12, y + 25, 9, 6), ring(x - 12, y + 25, 9, 6)));
  icon("icon_trophy", (x, y) => any(poly(x, y, [[-22, -34], [22, -34], [18, -4], [6, 10], [-6, 10], [-18, -4]]), box(x, y - 18, 4, 10), box(x, y - 32, 18, 5), arc(x + 24, y + 20, 11, 5, Math.PI * 0.5, Math.PI * 1.5), arc(x - 24, y + 20, 11, 5, -Math.PI * 0.5, Math.PI * 0.5)));
  icon("icon_ad", (x, y) => pair(any(Math.abs(chamfer(x, y, 36, 26, [8, 8, 8, 8])) - 3.5, poly(x, y, [[-10, -14], [16, 0], [-10, 14]])), 9));
  icon("icon_cart", (x, y) => any(seg(x, y, -38, -26, -26, -26, 7), seg(x, y, -26, -26, -16, 12, 7), poly(x, y, [[-22, -16], [36, -16], [28, 10], [-15, 10]]), Math.hypot(x + 10, y - 27) - 7, Math.hypot(x - 22, y - 27) - 7));
  icon("icon_upgrade", (x, y) => any(poly(x, y, [[0, -36], [30, -4], [13, -4], [13, 14], [-13, 14], [-13, -4], [-30, -4]]), box(x, y - 28, 13, 5)));

  // Twin bolts through a sight ring; a flame for the kill streak.
  icon("icon_guns", (x, y) => any(Math.max(ring(x, y, 31, 6), 7 - Math.min(Math.abs(x), Math.abs(y))), box(x + 9, y, 4.5, 17), box(x - 9, y, 4.5, 17), box(Math.abs(x) - 38, y, 5, 3), box(x, Math.abs(y) - 38, 3, 5)));
  icon("icon_streak", (x, y) => {
    const body = poly(x, y, [[2, -42], [12, -22], [21, -12], [28, 6], [26, 22], [15, 36], [0, 41], [-15, 36], [-26, 22], [-27, 6], [-19, -8], [-13, 0], [-8, -10], [-6, -26]]);
    const core = poly(x, y, [[2, 2], [11, 14], [12, 25], [6, 33], [-3, 34], [-11, 27], [-11, 16], [-4, 12]]);
    return Math.max(body, -core);
  });
  icon("icon_check", (x, y) => any(seg(x, y, -30, 4, -9, 26, 13), seg(x, y, -9, 26, 31, -22, 13)));
  icon("mod_microwarp", (x, y) => pair(any(seg(x, y, -4, -24, 18, 0, 9), seg(x, y, 18, 0, -4, 24, 9)), any(seg(x, y, -30, -24, -8, 0, 8), seg(x, y, -8, 0, -30, 24, 8), seg(x, y, 34, -28, 34, 28, 6))));
  icon("mod_emp", (x, y) => pair(poly(x, y, [[6, -26], [-15, 5], [-1, 5], [-6, 26], [15, -5], [1, -5]]), any(...[0, 1, 2, 3].map(i => arc(x, y, 36, 6, i * Math.PI / 2 + 0.2, i * Math.PI / 2 + 1.2))), 0.8));
  icon("mod_cloak", (x, y) => {
    // An eye crossed out.
    const lens = Math.max(Math.hypot(x, y - 26) - 46, Math.hypot(x, y + 26) - 46);
    return any(Math.max(any(Math.abs(lens) - 3.5, Math.hypot(x, y) - 10), -seg(x, y, -30, 30, 30, -30, 16)), seg(x, y, -28, 28, 28, -28, 6.5));
  });
  icon("mod_overdrive", (x, y) => any(...[-24, 0, 24].map((o, i) => poly(x, y, [[o - 7, 34], [o - 7, -14 - (i === 1 ? 12 : 0)], [o, -26 - (i === 1 ? 12 : 0)], [o + 7, -14 - (i === 1 ? 12 : 0)], [o + 7, 34]])), Math.max(box(x, y - 14, 34, 3), 0)));
  icon("mod_swarm", (x, y) => any(...[[-20, 12, -0.45], [0, -8, 0], [20, 12, 0.45]].map(([ox, oy, a]) => {
    const c = Math.cos(a), s = Math.sin(a), u = (x - ox) * c + (y - oy) * s, v = -(x - ox) * s + (y - oy) * c;
    return any(poly(u, v, [[0, -26], [7, -12], [7, 12], [-7, 12], [-7, -12]]), poly(u, v, [[-13, 18], [0, 8], [13, 18], [0, 14]]));
  })));
  icon("mod_nanorepair", (x, y) => pair(plus(x, y, 17, 6), any(...[0, 1, 2, 3, 4, 5].map(i => polygon(x - Math.cos(i * Math.PI / 3) * 32, y - Math.sin(i * Math.PI / 3) * 32, 6, 9, 0))), 0.85));
  icon("mod_energydome", (x, y) => pair(any(arc(x, y - 16, 34, 7, Math.PI, Math.PI * 2), box(x, y - 20, 38, 4)), any(arc(x, y - 16, 21, 5, Math.PI, Math.PI * 2), seg(x, y, -24, 30, -28, 38, 5), seg(x, y, 24, 30, 28, 38, 5)), 0.7));
  icon("mod_repairdrone", (x, y) => pair(any(Math.max(polygon(x, y, 6, 20, 0), -plus(x, y, 11, 4)), seg(x, y, -20, -8, -36, -24, 6), seg(x, y, 20, -8, 36, -24, 6)), any(box(x + 36, y + 28, 11, 3), box(x - 36, y + 28, 11, 3), seg(x, y, -10, 24, -10, 36, 5), seg(x, y, 10, 24, 10, 36, 5)), 0.85));
  icon("mod_pulse", (x, y) => pair(any(Math.hypot(x, y) - 9, ring(x, y, 21, 6)), ring(x, y, 36, 5), 0.6));
}

// ---------------------------------------------------------------- ship portraits
function readPng(file) {
  const b = fs.readFileSync(file), w = b.readUInt32BE(16), h = b.readUInt32BE(20), idat = [];
  for (let o = 8; o < b.length;) {
    const n = b.readUInt32BE(o), t = b.toString("latin1", o + 4, o + 8);
    if (t === "IDAT") idat.push(b.subarray(o + 8, o + 8 + n));
    o += 12 + n;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)), out = Buffer.alloc(w * h * 4), st = w * 4;
  for (let y = 0; y < h; y++) {
    const f = raw[y * (st + 1)];
    if (f !== 0) throw new Error("palette PNG: unexpected filter " + f);
    raw.copy(out, y * st, y * (st + 1) + 1, y * (st + 1) + 1 + st);
  }
  return { w, h, px: out };
}

function shipIcons() {
  const pal = readPng(path.join(ROOT, "assets/textures/palette_256.png"));
  const skin = { wasp: 1, falcon: 4, bastion: 12, phantom: 8, raptor: 18, aegis: 7 };
  const W = 256, H = 176, K = 3;
  for (const id of SHIPS) {
    const g = JSON.parse(fs.readFileSync(path.join(ROOT, `assets/models/ship_${id}.gltf`)));
    const bin = Buffer.from(g.buffers[0].uri.split(",")[1], "base64"), p = g.meshes[0].primitives[0];
    const acc = i => {
      const c = g.accessors[i], v = g.bufferViews[c.bufferView], n = { SCALAR: 1, VEC2: 2, VEC3: 3 }[c.type];
      const size = { 5121: 1, 5123: 2, 5125: 4, 5126: 4 }[c.componentType], step = v.byteStride || n * size, o = (v.byteOffset || 0) + (c.byteOffset || 0);
      const get = { 5121: "readUInt8", 5123: "readUInt16LE", 5125: "readUInt32LE", 5126: "readFloatLE" }[c.componentType];
      return { count: c.count, at: (k, j) => bin[get](o + k * step + j * size) };
    };
    const pos = acc(p.attributes.POSITION), uv = acc(p.attributes.TEXCOORD_0), idx = acc(p.indices);
    // Three-quarter view: nose to the right and slightly towards the viewer.
    const yaw = -2.18, pitch = 0.52, cy = Math.cos(yaw), sy = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch);
    const view = [];
    let x0 = 9e9, x1 = -9e9, y0 = 9e9, y1 = -9e9;
    for (let i = 0; i < pos.count; i++) {
      const x = pos.at(i, 0), y = pos.at(i, 1), z = pos.at(i, 2);
      const a = x * cy + z * sy, b = -x * sy + z * cy;
      const q = [a, y * cp - b * sp, y * sp + b * cp];
      view.push(q);
      x0 = Math.min(x0, q[0]); x1 = Math.max(x1, q[0]); y0 = Math.min(y0, q[1]); y1 = Math.max(y1, q[1]);
    }
    const w = W * K, h = H * K, k = Math.min((w - 14 * K) / (x1 - x0), (h - 14 * K) / (y1 - y0));
    const zb = new Float32Array(w * h).fill(-1e9), col = new Float32Array(w * h * 3);
    const off = skin[id] - 1, su = (off % 4) * 64, sv = Math.floor(off / 4) * 16;
    const light = [0.35, 0.80, 0.49];
    for (let t = 0; t < idx.count; t += 3) {
      const id3 = [idx.at(t, 0), idx.at(t + 1, 0), idx.at(t + 2, 0)], v = id3.map(i => view[i]);
      const e1 = [0, 1, 2].map(j => v[1][j] - v[0][j]), e2 = [0, 1, 2].map(j => v[2][j] - v[0][j]);
      let n = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]];
      const l = Math.hypot(...n); if (l < 1e-9 || n[2] <= 0) continue;
      n = n.map(q => q / l);
      const px = Math.min(255, Math.floor(uv.at(id3[0], 0) * 256) + su), py = Math.floor(uv.at(id3[0], 1) * 256);
      const row = Math.floor(py / 16), cell = Math.floor(px / 16) % 4, o = ((row < 6 ? py + sv : py) * 256 + (row < 6 ? px : px - su)) * 4;
      const base = [pal.px[o] / 255, pal.px[o + 1] / 255, pal.px[o + 2] / 255];
      const ndl = n[0] * light[0] + n[1] * light[1] + n[2] * light[2];
      const glow = row >= 14 || (row < 6 && cell === 3);
      const s = glow ? 1.15 : (ndl > 0.62 ? 1.12 : (ndl > 0.18 ? 0.88 : 0.56));
      const c = base.map((q, j) => clamp(q * s + (glow ? 0.08 : (ndl > 0.62 ? 0.08 : [0.02, 0.02, 0.06][j]))));
      const P = v.map(q => [(q[0] - (x0 + x1) / 2) * k + w / 2, h / 2 - (q[1] - (y0 + y1) / 2) * k, q[2]]);
      const ar = (P[1][0] - P[0][0]) * (P[2][1] - P[0][1]) - (P[2][0] - P[0][0]) * (P[1][1] - P[0][1]);
      if (Math.abs(ar) < 1e-6) continue;
      for (let y = Math.max(0, Math.floor(Math.min(P[0][1], P[1][1], P[2][1]))); y <= Math.min(h - 1, Math.ceil(Math.max(P[0][1], P[1][1], P[2][1]))); y++)
        for (let x = Math.max(0, Math.floor(Math.min(P[0][0], P[1][0], P[2][0]))); x <= Math.min(w - 1, Math.ceil(Math.max(P[0][0], P[1][0], P[2][0]))); x++) {
          const fx = x + 0.5, fy = y + 0.5;
          const b1 = ((fx - P[0][0]) * (P[2][1] - P[0][1]) - (P[2][0] - P[0][0]) * (fy - P[0][1])) / ar;
          const b2 = ((P[1][0] - P[0][0]) * (fy - P[0][1]) - (fx - P[0][0]) * (P[1][1] - P[0][1])) / ar;
          if (b1 < 0 || b2 < 0 || b1 + b2 > 1) continue;
          const z = P[0][2] + b1 * (P[1][2] - P[0][2]) + b2 * (P[2][2] - P[0][2]), q = y * w + x;
          if (z <= zb[q]) continue;
          zb[q] = z; col[q * 3] = c[0]; col[q * 3 + 1] = c[1]; col[q * 3 + 2] = c[2];
        }
    }
    // Dark contour around the silhouette, then down to the sprite size.
    const O = 2 * K, solid = q => zb[q] > -1e8, px = Buffer.alloc(W * H * 4);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      let r = 0, gr = 0, b = 0, a = 0;
      for (let j = 0; j < K; j++) for (let i = 0; i < K; i++) {
        const fx = x * K + i, fy = y * K + j, q = fy * w + fx;
        if (solid(q)) { r += col[q * 3]; gr += col[q * 3 + 1]; b += col[q * 3 + 2]; a++; continue; }
        let near = false;
        for (let dy = -O; dy <= O && !near; dy += K) for (let dx = -O; dx <= O && !near; dx += K) {
          const nx = fx + dx, ny = fy + dy;
          if (nx >= 0 && ny >= 0 && nx < w && ny < h && dx * dx + dy * dy <= O * O && solid(ny * w + nx)) near = true;
        }
        if (near) { r += 0.02; gr += 0.03; b += 0.09; a++; }
      }
      const o = (y * W + x) * 4;
      if (a) { px[o] = r / a * 255; px[o + 1] = gr / a * 255; px[o + 2] = b / a * 255; px[o + 3] = a / (K * K) * 255; }
    }
    writePng(`assets/ui/ship_${id}.png`, W, H, px);
  }
}

function generate() { plates(); buttons(); icons(); shipIcons(); }

module.exports = { NAMES, generate };
if (require.main === module) { generate(); console.log("HUD art:", NAMES.length, "sprites"); }
