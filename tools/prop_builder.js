// Shapes and surface roles shared by gen_props.js (station, crates) and gen_arena.js (landmarks).
// Palette row 9 is a surface role for space_station.fp, not a colour:
//   0 shade, 1 hull, 2 dark hull, 3 recess, 4 light hull, 5 accent, 6 dark accent, 7 bright hull.
// Row 14 is light: 0 theme glow, 3 accent lamp, 6 white.
const { MeshBuilder } = require("./mesh_builder");

const HULL = [1, 9], SHADE = [0, 9], DARK = [2, 9], DEEP = [3, 9], LIGHT = [4, 9], ACC = [5, 9], ACC2 = [6, 9], WHITE = [7, 9];
const GLOW = [0, 14], LAMP = [3, 14], CORE = [6, 14];

class Prop extends MeshBuilder {
  // Triangle facing away from `o` (a point inside the convex part).
  out(a, b, c, o, cell) {
    const u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], v = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
    const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    if (Math.hypot(...n) < 1e-7) return;
    const m = [0, 1, 2].map(i => (a[i] + b[i] + c[i]) / 3 - o[i]);
    if (n[0] * m[0] + n[1] * m[1] + n[2] * m[2] < 0) [b, c] = [c, b];
    this.addTri(a, b, c, cell[0], cell[1]);
  }

  quadOut(a, b, c, d, o, cell) {
    this.out(a, b, c, o, cell);
    this.out(a, c, d, o, cell);
  }

  // Box centred at c with half sizes h, turned by `yaw` around Y, then `tilt` around its own X axis.
  box(c, h, cell, yaw = 0, tilt = 0, faces = {}) {
    const cy = Math.cos(yaw), sy = Math.sin(yaw), ct = Math.cos(tilt), st = Math.sin(tilt);
    const at = (x, y, z) => {
      const y1 = y * ct - z * st, z1 = y * st + z * ct;
      return [c[0] + x * cy + z1 * sy, c[1] + y1, c[2] - x * sy + z1 * cy];
    };
    const p = [];
    for (const x of [-1, 1]) for (const y of [-1, 1]) for (const z of [-1, 1]) p.push(at(x * h[0], y * h[1], z * h[2]));
    const q = (i, j, k, l, name) => this.quadOut(p[i], p[j], p[k], p[l], c, faces[name] || cell);
    q(0, 1, 3, 2, "side"); q(4, 5, 7, 6, "side");
    q(0, 1, 5, 4, "bottom"); q(2, 3, 7, 6, "top");
    q(0, 2, 6, 4, "side"); q(1, 3, 7, 5, "side");
  }

  // Surface of revolution around Y. rows: [r, y, cell of the strip that ends here].
  lathe(rows, seg, phase = 0) {
    for (let i = 1; i < rows.length; i++) {
      const [r0, y0] = rows[i - 1], [r1, y1, cell] = rows[i];
      // Reference point: the strip normal has to look away from the inside of the profile.
      const dr = r1 - r0, dy = y1 - y0;
      for (let k = 0; k < seg; k++) {
        const a = phase + (k / seg) * Math.PI * 2, b = phase + ((k + 1) / seg) * Math.PI * 2, m = (a + b) / 2;
        const at = (r, y, t) => [Math.cos(t) * r, y, Math.sin(t) * r];
        const mid = at((r0 + r1) / 2, (y0 + y1) / 2, m), len = Math.hypot(dr, dy) || 1;
        const o = [mid[0] - Math.cos(m) * dy / len, mid[1] + dr / len, mid[2] - Math.sin(m) * dy / len];
        const c = typeof cell === "function" ? cell(k) : cell;
        this.quadOut(at(r0, y0, a), at(r0, y0, b), at(r1, y1, b), at(r1, y1, a), o, c);
      }
    }
  }

  // Extruded polygon: pts in the plane (u, v), pushed from w0 to w1; `place` maps (u, v, w) to space.
  prism(pts, w0, w1, place, cell) {
    const cx = pts.reduce((s, p) => s + p[0], 0) / pts.length, cy = pts.reduce((s, p) => s + p[1], 0) / pts.length;
    const inside = place(cx, cy, (w0 + w1) / 2);
    for (let i = 1; i + 1 < pts.length; i++) this.out(place(...pts[0], w1), place(...pts[i], w1), place(...pts[i + 1], w1), place(cx, cy, w0), cell);
    for (let i = 0; i < pts.length; i++) {
      const p = pts[i], q = pts[(i + 1) % pts.length];
      this.quadOut(place(...p, w0), place(...q, w0), place(...q, w1), place(...p, w1), inside, cell);
    }
  }
}

module.exports = { Prop, HULL, SHADE, DARK, DEEP, LIGHT, ACC, ACC2, WHITE, GLOW, LAMP, CORE };
