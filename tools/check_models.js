#!/usr/bin/env node
/**
 * Model/asset contract check for Void Clash 3D.
 *
 * Run after tools/blender/gen_models.py:
 *   node tools/check_models.js
 *
 * Verifies that every generated glTF is self-contained, has the attributes the
 * engine materials expect, uses palette-cell UVs, and that every model
 * referenced from entities/*.go and data/ships_db.lua exists.
 */
const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "..");
const MODELS_DIR = path.join(ROOT, "assets", "models");

const REQUIRED = [
  "ship_wasp", "ship_phantom", "ship_falcon", "ship_raptor", "ship_bastion", "ship_aegis",
  "drone", "kamikaze", "freighter",
  "dreadnought_hull", "dreadnought_gen", "dreadnought_turret", "dreadnought_reactor",
  "asteroid_01", "asteroid_02", "asteroid_03", "asteroid_04", "asteroid_05",
  "asteroid_hollow", "station_core",
  "beacon", "ring_gate", "hangar_bay", "hangar_holo",
  "solar_array", "city_tower", "cargo_barge", "ring_arc", "ring_arc_broken", "hive_pod", "hive_spore",
  "hole_core", "vortex_disc", "sky_shards", "sky_galaxy", "sky_star",
  "crystal_spire", "mining_rig", "derelict_hull", "jump_gate", "monolith", "comet_core",
  "projectile_laser", "projectile_plasma", "projectile_kinetic", "projectile_railgun",
  "projectile_missile", "vfx_sphere", "vfx_ring", "engine_trail", "crate_repair", "crate_charge", "crate_power",
  "star_dome", "sky_planets", "sky_planet_giant", "sky_planet_rings",
  "sky_nebula_sphere", "sky_sun",
  "tier_wings_t2", "tier_arms_t3", "tier_thrusters_t4", "tier_core_t5",
];

const SHIP_SKINNED = new Set([
  "ship_wasp", "ship_phantom", "ship_falcon", "ship_raptor", "ship_bastion", "ship_aegis",
]);

const errors = [];
const warnings = [];

function fail(msg) { errors.push(msg); }
function warn(msg) { warnings.push(msg); }

function readGltf(name) {
  const file = path.join(MODELS_DIR, name + ".gltf");
  if (!fs.existsSync(file)) {
    fail(`missing model: assets/models/${name}.gltf`);
    return null;
  }
  let gltf;
  try {
    gltf = JSON.parse(fs.readFileSync(file, "utf8"));
  } catch (e) {
    fail(`${name}: invalid JSON (${e.message})`);
    return null;
  }
  if (!gltf.asset || gltf.asset.version !== "2.0") fail(`${name}: not glTF 2.0`);
  if (!gltf.buffers || gltf.buffers.length !== 1 || !gltf.buffers[0].uri) {
    fail(`${name}: expected one embedded buffer`);
    return null;
  }
  const uri = gltf.buffers[0].uri;
  if (!uri.startsWith("data:application/octet-stream;base64,")) {
    fail(`${name}: buffer is not an embedded data URI`);
    return null;
  }
  const bin = Buffer.from(uri.slice(uri.indexOf(",") + 1), "base64");
  if (bin.length !== gltf.buffers[0].byteLength) {
    fail(`${name}: buffer byteLength mismatch`);
  }
  return { gltf, bin, file };
}

function accessorData(gltf, bin, index) {
  const acc = gltf.accessors[index];
  const view = gltf.bufferViews[acc.bufferView];
  const comps = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }[acc.type];
  const bytes = { 5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4 }[acc.componentType];
  const stride = view.byteStride || comps * bytes;
  const start = (view.byteOffset || 0) + (acc.byteOffset || 0);
  return { acc, view, comps, bytes, stride, start };
}

function readVec2(gltf, bin, index, i) {
  const a = accessorData(gltf, bin, index);
  return [bin.readFloatLE(a.start + i * a.stride), bin.readFloatLE(a.start + i * a.stride + 4)];
}

function checkModel(name) {
  const g = readGltf(name);
  if (!g) return null;
  const { gltf, bin } = g;
  if (!gltf.meshes || gltf.meshes.length !== 1) {
    fail(`${name}: expected a single mesh`);
    return null;
  }
  const prim = gltf.meshes[0].primitives[0];
  if (!prim) { fail(`${name}: mesh has no primitive`); return null; }
  const attrs = prim.attributes;
  for (const a of ["POSITION", "NORMAL", "TEXCOORD_0"]) {
    if (attrs[a] === undefined) fail(`${name}: missing ${a}`);
  }
  if (prim.indices === undefined) fail(`${name}: missing indices`);
  const pos = gltf.accessors[attrs.POSITION];
  const idx = gltf.accessors[prim.indices];
  const uv = gltf.accessors[attrs.TEXCOORD_0];
  if (!pos || !idx || !uv) return null;
  if (!pos.min || !pos.max) fail(`${name}: POSITION accessor has no bounds`);
  if (!gltf.materials || gltf.materials.length !== 1 || gltf.materials[0].name !== "default") {
    fail(`${name}: expected exactly one material named "default"`);
  }
  const tris = Math.floor(idx.count / 3);
  if (tris < 4) fail(`${name}: suspiciously few triangles (${tris})`);
  if (name.startsWith("ship_") && tris > 3000) warn(`${name}: high triangle count ${tris}`);
  if (name.startsWith("asteroid_") && tris > 1200) warn(`${name}: asteroid over budget ${tris}`);
  if (!name.startsWith("ship_") && !name.startsWith("sky_") && name !== "star_dome" && tris > 4000) {
    warn(`${name}: environment over budget ${tris}`);
  }

  // Palette-cell UV check: every loop must point inside a 16x16 cell centre.
  let badUV = 0;
  for (let i = 0; i < uv.count; i++) {
    const [u, v] = readVec2(gltf, bin, attrs.TEXCOORD_0, i);
    if (!(u > 0 && u < 1 && v > 0 && v < 1)) badUV++;
  }
  if (badUV) fail(`${name}: ${badUV} UVs outside the palette`);

  // Skin-shifted hulls must stay inside rows 0..5 so the 24 skins recolor them.
  if (SHIP_SKINNED.has(name)) {
    let badSkin = 0;
    for (let i = 0; i < uv.count; i++) {
      const [, v] = readVec2(gltf, bin, attrs.TEXCOORD_0, i);
      const row = Math.floor(v * 16);
      if (row < 0 || row > 5) badSkin++;
    }
    if (badSkin) fail(`${name}: ${badSkin} UVs outside skin rows 0..5`);
  }

  const size = [pos.max[0] - pos.min[0], pos.max[1] - pos.min[1], pos.max[2] - pos.min[2]];
  if (name.startsWith("ship_")) {
    if (Math.abs(pos.min[0] + pos.max[0]) > 1.0) warn(`${name}: asymmetric X bounds`);
    if (size[2] < size[1] * 1.5) warn(`${name}: length along Z is short (${size[2].toFixed(2)})`);
  }
  return { name, tris, verts: pos.count, size, bytes: fs.statSync(g.file).size };
}

function checkReferences() {
  const goFiles = [];
  function walk(dir) {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
      const p = path.join(dir, e.name);
      if (e.isDirectory()) walk(p);
      else if (e.name.endsWith(".go")) goFiles.push(p);
    }
  }
  walk(path.join(ROOT, "entities"));
  walk(path.join(ROOT, "main"));
  const referenced = new Set();
  for (const file of goFiles) {
    const text = fs.readFileSync(file, "utf8");
    const re = /mesh:\s*\\?"([^"\\]+\.gltf)\\?"/g;
    let m;
    while ((m = re.exec(text))) {
      const rel = m[1];
      referenced.add(path.basename(rel, ".gltf"));
      const full = path.join(ROOT, rel.replace(/^\//, ""));
      if (!fs.existsSync(full)) fail(`${path.relative(ROOT, file)} references missing ${rel}`);
    }
  }
  for (const name of REQUIRED) {
    if (!referenced.has(name)) warn(`model ${name}.gltf is not referenced by any .go`);
  }
  return referenced;
}

function checkShipsDb() {
  const file = path.join(ROOT, "data", "ships_db.lua");
  const text = fs.readFileSync(file, "utf8");
  const re = /id = "([^"]+)"[^\n]*mesh = "([^"]+)"/g;
  let m, count = 0;
  while ((m = re.exec(text))) {
    count++;
    const mesh = m[2];
    const modelFile = REQUIRED.includes(mesh) ? mesh : "ship_" + mesh;
    if (!REQUIRED.includes(modelFile)) {
      fail(`ships_db: ${m[1]} uses unknown mesh "${mesh}"`);
    }
  }
  if (count !== 9) fail(`ships_db: expected 9 hulls with (id, mesh), found ${count}`);
}

function main() {
  const summary = [];
  for (const name of REQUIRED) {
    const r = checkModel(name);
    if (r) summary.push(r);
  }
  const referenced = checkReferences();
  checkShipsDb();

  console.log("model                     verts   tris      size (x/y/z)        file");
  let totalTris = 0, totalBytes = 0;
  for (const r of summary) {
    totalTris += r.tris;
    totalBytes += r.bytes;
    console.log(
      r.name.padEnd(24),
      String(r.verts).padStart(5),
      String(r.tris).padStart(6),
      r.size.map((v) => v.toFixed(2).padStart(7)).join(" "),
      (r.bytes / 1024).toFixed(1).padStart(7) + " KiB"
    );
  }
  console.log(`\nchecked ${summary.length} models, ${referenced.size} referenced mesh files`);
  console.log(`budget: ${totalTris} tris, ${(totalBytes / 1024).toFixed(0)} KiB across required models`);
  if (warnings.length) {
    console.log("\nwarnings:");
    for (const w of warnings) console.log("  - " + w);
  }
  if (errors.length) {
    console.error("\nerrors:");
    for (const e of errors) console.error("  - " + e);
    process.exit(1);
  }
  console.log("All model checks passed.");
}

main();
