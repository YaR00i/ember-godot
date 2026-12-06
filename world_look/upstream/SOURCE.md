# Third-party nature sources

- **GodotSSRWater** by marcelb, commit `391b2f9f9fc289c8ef0ccc2889cf53b5d3cfdaec`. `water.gdshader` is the unmodified upstream file and `material.tres` contains the scene's shader material and the four procedural textures. `island_water.gdshader` adds the existing Ember level and shore data, river direction, water profile and original bottom-light code. The upstream MIT notice is retained in `godot_ssr_water/LICENSE.md`. [Upstream](https://github.com/marcelb/GodotSSRWater/tree/391b2f9f9fc289c8ef0ccc2889cf53b5d3cfdaec)
- **Stylized Multimesh Grass Shader** by Malido, demo commit `13bb96e556b6b80ccdcb9fa42e116770ede8dcc8`. `grass_shader.gdshader` is the unmodified demo shader. `material.tres` keeps the demo gradient, noise and movement settings. `island_grass.gdshader` binds Terrain3D paint, a shared live player position and distance thinning while retaining the original lighting and motion formulas. The shader and code snippets are licensed under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The demo mesh was used only in the local original-look check. The island uses Ember-authored blade meshes. [Shader publication](https://godotshaders.com/shader/stylized-multimesh-grass-shader/) · [Demo source](https://github.com/Malidos/Grass-Shader-Example/tree/13bb96e556b6b80ccdcb9fa42e116770ede8dcc8)

The corrected island uses the same authored clump mesh at every distance.
Terrain3D owns world placement. The island shader fades distant clumps
independently using their stable world-space roots.
