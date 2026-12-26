// Low-poly glTF 2.0 mesh builder shared by gen_assets.js (legacy placeholders)
// and gen_props.js (station, supply crates). Flat normals, palette-cell UVs.
const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "..");

function cellUV(col, row) {
  return [(col + 0.5) / 16, (row + 0.5) / 16];
}

class MeshBuilder {
  constructor() {
    this.positions = [];
    this.normals = [];
    this.uvs = [];
    this.indices = [];
  }

  addTri(a, b, c, col, row) {
    const ux = c[0] - a[0], uy = c[1] - a[1], uz = c[2] - a[2];
    const vx = b[0] - a[0], vy = b[1] - a[1], vz = b[2] - a[2];
    // Right-handed outward normal: (b - a) x (c - a)
    let nx = vy * uz - vz * uy;
    let ny = vz * ux - vx * uz;
    let nz = vx * uy - vy * ux;
    const len = Math.hypot(nx, ny, nz) || 1;
    nx /= len; ny /= len; nz /= len;

    const [u, v] = cellUV(col, row);
    const base = this.positions.length / 3;
    for (const p of [a, b, c]) {
      this.positions.push(p[0], p[1], p[2]);
      this.normals.push(nx, ny, nz);
      this.uvs.push(u, v);
    }
    this.indices.push(base, base + 1, base + 2);
  }

  addQuad(a, b, c, d, col, row) {
    this.addTri(a, b, c, col, row);
    this.addTri(a, c, d, col, row);
  }

  addBox(cx, cy, cz, sx, sy, sz, col, row) {
    const hx = sx * 0.5, hy = sy * 0.5, hz = sz * 0.5;
    const p = [
      [cx - hx, cy - hy, cz + hz], // 0: front-bot-left
      [cx + hx, cy - hy, cz + hz], // 1: front-bot-right
      [cx + hx, cy + hy, cz + hz], // 2: front-top-right
      [cx - hx, cy + hy, cz + hz], // 3: front-top-left
      [cx - hx, cy - hy, cz - hz], // 4: back-bot-left
      [cx + hx, cy - hy, cz - hz], // 5: back-bot-right
      [cx + hx, cy + hy, cz - hz], // 6: back-top-right
      [cx - hx, cy + hy, cz - hz], // 7: back-top-left
    ];
    this.addQuad(p[0], p[1], p[2], p[3], col, row); // +Z
    this.addQuad(p[5], p[4], p[7], p[6], col, row); // -Z
    this.addQuad(p[1], p[5], p[6], p[2], col, row); // +X
    this.addQuad(p[4], p[0], p[3], p[7], col, row); // -X
    this.addQuad(p[3], p[2], p[6], p[7], col, row); // +Y
    this.addQuad(p[4], p[5], p[1], p[0], col, row); // -Y
  }

  // Tapered fuselage prism along Z (-Z is forward nose, +Z is rear engine)
  addWedge(cx, cy, cz, wFront, hFront, wBack, hBack, len, col, row) {
    const zF = cz - len * 0.5, zB = cz + len * 0.5;
    const f = [
      [cx - wFront, cy - hFront, zF],
      [cx + wFront, cy - hFront, zF],
      [cx + wFront, cy + hFront, zF],
      [cx - wFront, cy + hFront, zF],
    ];
    const b = [
      [cx - wBack, cy - hBack, zB],
      [cx + wBack, cy - hBack, zB],
      [cx + wBack, cy + hBack, zB],
      [cx - wBack, cy + hBack, zB],
    ];
    this.addQuad(f[3], f[2], f[1], f[0], col, row); // front (-Z)
    this.addQuad(b[0], b[1], b[2], b[3], col, row); // back (+Z)
    this.addQuad(f[1], b[1], b[2], f[2], col, row); // +X
    this.addQuad(b[0], f[0], f[3], b[3], col, row); // -X
    this.addQuad(f[3], f[2], b[2], b[3], col, row); // +Y
    this.addQuad(b[0], b[1], f[1], f[0], col, row); // -Y
  }

  addWing(xInner, xOuter, y, zFrontIn, zBackIn, zFrontOut, zBackOut, thick, col, row) {
    const t = thick * 0.5;
    // Top & bottom + edges
    const ti = [xInner, y + t, zFrontIn], to = [xOuter, y + t, zFrontOut];
    const bo = [xOuter, y + t, zBackOut], bi = [xInner, y + t, zBackIn];
    const ti2 = [xInner, y - t, zFrontIn], to2 = [xOuter, y - t, zFrontOut];
    const bo2 = [xOuter, y - t, zBackOut], bi2 = [xInner, y - t, zBackIn];
    if (xOuter > xInner) {
      this.addQuad(ti, bi, bo, to, col, row); // top
      this.addQuad(to2, bo2, bi2, ti2, col, row); // bottom
      this.addQuad(ti, to, to2, ti2, col, row); // leading
      this.addQuad(bo, bi, bi2, bo2, col, row); // trailing
      this.addQuad(to, bo, bo2, to2, col, row); // tip
    } else {
      this.addQuad(to, bo, bi, ti, col, row);
      this.addQuad(ti2, bi2, bo2, to2, col, row);
      this.addQuad(to, ti, ti2, to2, col, row);
      this.addQuad(bi, bo, bo2, bi2, col, row);
      this.addQuad(bo, to, to2, bo2, col, row);
    }
  }

  addSphere(cx, cy, cz, radius, segU, segV, col, row, noiseSeed = 0) {
    const pts = [];
    for (let iv = 0; iv <= segV; iv++) {
      const phi = (iv / segV) * Math.PI;
      const ring = [];
      for (let iu = 0; iu < segU; iu++) {
        const theta = (iu / segU) * Math.PI * 2;
        let r = radius;
        if (noiseSeed !== 0) {
          const n = Math.sin(theta * 3 + noiseSeed) * Math.cos(phi * 2 + noiseSeed * 1.7);
          r *= 1.0 + 0.22 * n;
        }
        ring.push([
          cx + r * Math.sin(phi) * Math.cos(theta),
          cy + r * Math.cos(phi),
          cz + r * Math.sin(phi) * Math.sin(theta),
        ]);
      }
      pts.push(ring);
    }
    for (let iv = 0; iv < segV; iv++) {
      for (let iu = 0; iu < segU; iu++) {
        const inx = (iu + 1) % segU;
        const a = pts[iv][iu], b = pts[iv][inx];
        const c = pts[iv + 1][inx], d = pts[iv + 1][iu];
        if (iv > 0) this.addTri(a, b, c, col, row);
        if (iv < segV - 1) this.addTri(a, c, d, col, row);
      }
    }
  }

  addTorus(cx, cy, cz, majorR, minorR, segMaj, segMin, col, row) {
    const rings = [];
    for (let i = 0; i < segMaj; i++) {
      const a = (i / segMaj) * Math.PI * 2;
      const cosA = Math.cos(a), sinA = Math.sin(a);
      const ring = [];
      for (let j = 0; j < segMin; j++) {
        const b = (j / segMin) * Math.PI * 2;
        const r = majorR + minorR * Math.cos(b);
        ring.push([
          cx + r * cosA,
          cy + minorR * Math.sin(b),
          cz + r * sinA,
        ]);
      }
      rings.push(ring);
    }
    for (let i = 0; i < segMaj; i++) {
      const ni = (i + 1) % segMaj;
      for (let j = 0; j < segMin; j++) {
        const nj = (j + 1) % segMin;
        this.addQuad(rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj], col, row);
      }
    }
  }

  exportGltf(relPath, name) {
    const posF32 = new Float32Array(this.positions);
    const normF32 = new Float32Array(this.normals);
    const uvF32 = new Float32Array(this.uvs);
    const idxU16 = new Uint16Array(this.indices);

    let min = [Infinity, Infinity, Infinity];
    let max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < posF32.length; i += 3) {
      for (let k = 0; k < 3; k++) {
        if (posF32[i + k] < min[k]) min[k] = posF32[i + k];
        if (posF32[i + k] > max[k]) max[k] = posF32[i + k];
      }
    }

    const posBuf = Buffer.from(posF32.buffer);
    const normBuf = Buffer.from(normF32.buffer);
    const uvBuf = Buffer.from(uvF32.buffer);
    const idxBuf = Buffer.from(idxU16.buffer);
    const pad = (idxBuf.length % 4 === 0) ? Buffer.alloc(0) : Buffer.alloc(4 - (idxBuf.length % 4));
    const bin = Buffer.concat([posBuf, normBuf, uvBuf, idxBuf, pad]);

    const gltf = {
      asset: { version: "2.0", generator: "VoidClash3D-Gen" },
      scene: 0,
      scenes: [{ nodes: [0] }],
      nodes: [{ name, mesh: 0 }],
      meshes: [{
        name,
        primitives: [{
          attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 },
          indices: 3,
          material: 0,
          mode: 4,
        }],
      }],
      materials: [{ name: "default" }],
      buffers: [{
        uri: "data:application/octet-stream;base64," + bin.toString("base64"),
        byteLength: bin.length,
      }],
      bufferViews: [
        { buffer: 0, byteOffset: 0, byteLength: posBuf.length, target: 34962 },
        { buffer: 0, byteOffset: posBuf.length, byteLength: normBuf.length, target: 34962 },
        { buffer: 0, byteOffset: posBuf.length + normBuf.length, byteLength: uvBuf.length, target: 34962 },
        { buffer: 0, byteOffset: posBuf.length + normBuf.length + uvBuf.length, byteLength: idxBuf.length, target: 34963 },
      ],
      accessors: [
        { bufferView: 0, componentType: 5126, count: posF32.length / 3, type: "VEC3", min, max },
        { bufferView: 1, componentType: 5126, count: normF32.length / 3, type: "VEC3" },
        { bufferView: 2, componentType: 5126, count: uvF32.length / 2, type: "VEC2" },
        { bufferView: 3, componentType: 5123, count: idxU16.length, type: "SCALAR" },
      ],
    };

    const full = path.join(ROOT, relPath);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, JSON.stringify(gltf), "utf8");
  }
}

module.exports = { MeshBuilder, cellUV };
