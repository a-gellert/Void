// Deterministic four-plane sky box carrying the soft nebula texture.
// The painted nebula is a background element, not a Blender-authored prop, so
// it lives in its own tiny generator instead of the ship/environment pipeline.
// Run: node tools/gen_nebula_box.js
const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "..");
const OUT = path.join(ROOT, "assets/models/sky_nebula_box.gltf");
const D = 980;   // plane distance
const S = 1100;  // half-extent of each plane

const planes = [
  { n: [0, 0, 1], pts: [[-S, -S, -D], [S, -S, -D], [S, S, -D], [-S, S, -D]] },
  { n: [0, 0, -1], pts: [[S, -S, D], [-S, -S, D], [-S, S, D], [S, S, D]] },
  { n: [1, 0, 0], pts: [[-D, -S, S], [-D, -S, -S], [-D, S, -S], [-D, S, S]] },
  { n: [-1, 0, 0], pts: [[D, -S, -S], [D, -S, S], [D, S, S], [D, S, -S]] },
];

const positions = [];
const normals = [];
const uvs = [];
const indices = [];
let vi = 0;
for (const p of planes) {
  for (let i = 0; i < 4; i++) {
    positions.push(...p.pts[i]);
    normals.push(...p.n);
  }
  // Inset by one pixel so the shared asset checker can reject off-texture UVs.
  uvs.push(0.01, 0.01, 0.99, 0.01, 0.99, 0.99, 0.01, 0.99);
  indices.push(vi, vi + 1, vi + 2, vi, vi + 2, vi + 3);
  vi += 4;
}

const f32 = (arr) => {
  const b = Buffer.alloc(arr.length * 4);
  arr.forEach((v, i) => b.writeFloatLE(v, i * 4));
  return b;
};
const u16 = (arr) => {
  const b = Buffer.alloc(arr.length * 2);
  arr.forEach((v, i) => b.writeUInt16LE(v, i * 2));
  return b;
};

const posBuf = f32(positions);
const normBuf = f32(normals);
const uvBuf = f32(uvs);
const idxBuf = u16(indices);
const total = posBuf.length + normBuf.length + uvBuf.length + idxBuf.length;
const bin = Buffer.concat([posBuf, normBuf, uvBuf, idxBuf]);

const gltf = {
  asset: { version: "2.0", generator: "Void Clash nebula sky box" },
  scene: 0,
  scenes: [{ nodes: [0] }],
  nodes: [{ mesh: 0, name: "sky_nebula_box" }],
  meshes: [{
    name: "sky_nebula_box",
    primitives: [{
      attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 },
      indices: 3,
      material: 0,
    }],
  }],
  materials: [{ name: "default", doubleSided: true }],
  accessors: [
    { bufferView: 0, componentType: 5126, count: 16, type: "VEC3", min: [-S, -S, -S], max: [S, S, S] },
    { bufferView: 1, componentType: 5126, count: 16, type: "VEC3" },
    { bufferView: 2, componentType: 5126, count: 16, type: "VEC2" },
    { bufferView: 3, componentType: 5123, count: 24, type: "SCALAR" },
  ],
  bufferViews: [
    { buffer: 0, byteOffset: 0, byteLength: posBuf.length, target: 34962 },
    { buffer: 0, byteOffset: posBuf.length, byteLength: normBuf.length, target: 34962 },
    { buffer: 0, byteOffset: posBuf.length + normBuf.length, byteLength: uvBuf.length, target: 34962 },
    { buffer: 0, byteOffset: posBuf.length + normBuf.length + uvBuf.length, byteLength: idxBuf.length, target: 34963 },
  ],
  buffers: [{ byteLength: total, uri: "data:application/octet-stream;base64," + bin.toString("base64") }],
};

fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, JSON.stringify(gltf, null, 2));
console.log("Generated assets/models/sky_nebula_box.gltf");
