components {
  id: "main"
  component: "/main/main.script"
}
embedded_components {
  id: "hangar_bay"
  type: "model"
  data: "mesh: \"/assets/models/hangar_bay.gltf\"\nname: \"hangar_bay\"\nmaterials {\n  name: \"default\"\n  material: \"/assets/materials/space_palette.material\"\n  textures {\n    sampler: \"tex0\"\n    texture: \"/assets/textures/palette_256.png\"\n  }\n}\n"
}
embedded_components {
  id: "hangar_holo"
  type: "model"
  data: "mesh: \"/assets/models/hangar_holo.gltf\"\nname: \"hangar_holo\"\nmaterials {\n  name: \"default\"\n  material: \"/assets/materials/space_emissive.material\"\n  textures {\n    sampler: \"tex0\"\n    texture: \"/assets/textures/palette_256.png\"\n  }\n}\n"
}
