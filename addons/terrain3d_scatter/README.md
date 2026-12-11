# Terrain3D Scatter

Procedural object scattering, terrain shaping, roads and rivers for [Terrain3D](https://github.com/TokisanGames/Terrain3D) in Godot 4.

Terrain3D Scatter is a native GDExtension (C++). It reads Terrain3D's height and control maps directly (no raycasts),
generates instances per 32 m cell on worker threads, and writes them into Terrain3D's own instancer storage. The
results are culled, LOD'd and saved with the terrain like hand-painted instances, so an exported game needs no scatter
node at run time. Dense layers such as grass can instead be streamed around the camera, so they cost the same memory
at any area size.

**Features**

- Rule-based layers: density, slope, height, texture and noise filters, scale/rotation/tilt variation, priorities.
- Overlap rules between layers: hard and soft avoid, attract ("branches only under trees").
- Automatic LODs: simplified levels and baked impostors for every mesh, with switch distances from screen error.
- Natural placement: clumps, many small and few large plants, shade under canopies, wet hollows and dry ridges,
  sunny and shady slopes, forest edges (all off by default).
- Scatter areas, each with its own profile, with live updates as you edit, sculpt or paint, plus a low-density preview
  while dragging.
- Streaming of dense layers: generated in the cells around the camera instead of stored, with the same placement.
- Fast incremental updates: shared per-layer results, unchanged cells left untouched, nearest cells first.
- Non-destructive sculpting with Terrain3D's tools and brushes, on layers you can move, weaken, invert or delete.
- Non-destructive terrain changes: mounds, flattening and ground paint around objects (including leaf litter shaped like
  each tree's crown); protect areas.
- Roads and rivers: carved channels, texture painting, generated road and water meshes, a river water shader,
  2D flow simulation, automatic river shaping and river networks (simulation and shaping are experimental).
- Streaming collision for scattered instances, without scene nodes.
- Full editor integration: viewport outline and path editing, mesh and texture pickers, presets, warnings, undo.

## Requirements

| | |
|---|---|
| Godot | 4.7 or later (tested with 4.7.2 and 4.8-rc1) |
| Terrain3D | 1.1.0 (tested) |
| Platforms | Windows x86_64, Linux x86_64 (no prebuilt macOS library) |
| Renderer | Forward+ or Mobile for the river water shader; everything else works with any renderer |

## Installation

1. Install Terrain3D.
2. Download `terrain3d_scatter-<version>.zip` from the [Releases](../../releases) page.
3. Copy `addons/terrain3d_scatter` from the archive into your project's `addons/` folder, next to `terrain_3d`.
4. Restart the Godot editor.

The editor plugin registers itself when the extension loads; there is nothing to enable under
**Project Settings > Plugins**.

> **Note:** the GitHub *Code > Download ZIP* archive contains source code only and will not load in Godot. Use a
> release archive, or build from source (see [Building from source](#building-from-source)).

## Quick start

1. Add a `TerrainScatter` node to a scene that contains a Terrain3D node. A new node configures itself in one undoable
   step:
   - `terrain_path` points at the first Terrain3D node;
   - a 10 m circular Scatter `TerrainArea` is placed where the editor camera looks at the terrain, and selected;
   - the area gets a starter profile with three layers: **Trees**, **Rocks** (avoid the trees) and **Grass** (dense,
     avoids both). Meshes are matched by name (tree/pine/oak…, rock/stone…, grass…); unmatched layers take the next
     unused mesh.
2. Adjust the layers in the area's profile, or pick another preset (see [Layers](#layers)). Every Scatter area you add
   later gets a new starter profile of its own.
3. With `auto_update` on (default), the result updates live as you edit settings, move volumes or sculpt.
   Press **Scatter all** in the toolbar to regenerate everything.
4. Save the Terrain3D data. The instances are stored in the terrain's region data; the game needs no scatter node
   unless you want generation at run time (`scatter_on_ready`).

Existing scenes are never reconfigured. To start over on an existing node, press `reset_to_defaults_now`
(re-detects the terrain and resets the node's settings; areas and their profiles are kept).

> **Mesh ownership:** every Terrain3D mesh ID used by a layer is owned by the scatter. Its instances are rewritten on
> each scatter, so do not hand-paint those IDs. Hand-painted instances are detected and protected, see
> [Undo and hand-painted instances](#undo-and-hand-painted-instances).

## Concepts

| Node / resource | Purpose |
|---|---|
| `TerrainScatter` | The scatter node. Links a Terrain3D node to its areas, runs the generator and the streaming, owns undo, terrain changes and the scatter record. Its inspector lists its areas and paths. |
| `ScatterProfile` | A list of `ScatterLayer`s, in placement order. Assigned to Scatter and Patch areas; several areas can share one. |
| `ScatterLayer` | One kind of object: meshes, density, filters, transform variation, overlap rules, terrain influence, collision. |
| `TerrainArea` | A closed outline: scatters its profile inside, cuts a hole, replaces layers with a patch, protects the terrain, or is sculpted and painted (called `ScatterVolume` in older versions). |
| `TerrainPath` | A road or river: carves and paints the terrain, keeps objects away, builds a road or water mesh (called `ScatterPath` in older versions). |
| `TerrainCollider` | Streams physics collision for instances around the player (called `ScatterCollider` in older versions). |

See `addons/terrain3d_scatter/example_setup.gd` for building a profile from a script. Every property has a tooltip in
the inspector and an entry in Godot's built-in help.

## Areas

> Called `ScatterVolume` in older versions. Old scenes load unchanged; **Convert old nodes** (Scatter toolbar, or the
> node's inspector) swaps the nodes when you like, as one undo step. An area is also called a volume below.

Add `TerrainArea` nodes as children of the `TerrainScatter` node. A volume belongs to the nearest `TerrainScatter`
above it in the scene tree; set `scatter_node` to assign it to another node, or to keep it elsewhere in the scene.

- **New areas and paths** are placed where the 3D view looks at the terrain (below the camera when it looks past it).
- **No Scatter areas:** nothing is scattered. To cover the whole terrain, draw a Scatter area around it.
- **`mode` Scatter:** scatters the area's `profile` inside the outline. Every Scatter area has its own profile slot; a
  new area added in the editor gets a new starter profile (one undo step), and an area without a profile scatters
  nothing and shows a warning. Areas can share a profile: they then scatter the same layers, and editing it changes all
  of them (use **Make Unique** in the inspector to split one off). `edge_falloff` (metres) thins density toward the
  border.
- **`mode` Hole:** cuts a hole into scatter volumes (clearings, building plots). Hard edge.
- **`mode` Protect terrain:** no `TerrainScatter` changes the ground inside it (terrain changes, paths); `feather` fades
  the protection in over a few metres. It still scatters inside unless `also_block_scatter` is on.

- **Only some layers:** a Hole or Protect terrain area affects every layer by default. Turn `affect_all_layers` off and
  tick the layers it should affect: a Hole then removes only those, and Protect terrain holds back only their mounds and
  ground paint (with `also_block_scatter`, it also removes only those). Paths are always kept out of Protect terrain.
- **`mode` Patch:** replaces the layers under it with its own `profile`, cross-fading over `edge_falloff`. Choose the
  replaced layers with `affect_all_layers` / `affected_layers`; without a profile the patch only removes them.
- **`mode` Paint** (called Sculpt in 0.3.0): shapes and paints the terrain, see [Painting](#painting).

Only cells under a volume are processed, so cost follows the volume's area, not the terrain's. Moving or reshaping a
volume re-scatters only its old and new footprint. Overlapping volumes are merged per cell and may share mesh IDs.
Overlap rules apply within one profile, not between volumes with different profiles.

### Editing the outline

Select a volume to edit its outline in the 3D viewport. The outline is drawn on the terrain: green for scatter, red
for holes, purple for patches, blue for protect, orange for paint, grey when disabled. A live instance estimate is
shown under the shape.

Outlines of areas and paths are shown only for what is selected: the area or path itself, every area and path of a
selected `TerrainScatter`, and the branches of a selected river. **Outlines** in the 3D view's menu bar shows all of
them (remembered in the editor settings). An outline that is hidden cannot be clicked; select the area in the Scene
dock or from the `TerrainScatter` inspector's area list.

| Action | How |
|---|---|
| Move a point | Drag it (it follows the terrain) |
| Add a point | Shift+click near an edge |
| Delete a point | Select it, then Delete or Backspace (mouse over the 3D view), or **Delete point** (a volume keeps at least 3 points) |
| Smooth / sharp point | Double-click, or **Make smooth / Make sharp** |
| Bend the curve | Drag the yellow tangent knobs of the selected smooth point |
| Move the shape | Drag the centre cross |
| Resize | Drag the diamond, or Ctrl+wheel over the shape |
| Reset to circle | Radius field + **Reset to circle** in the Outline tools panel, or `shape_radius` + `reset_shape_now` |
| Cancel a drag | Esc or right-click |

Every edit is one undo step. The **Outline tools** panel floats at the bottom left of the 3D view while a volume is
selected; click its header to collapse it, and hover it for the mouse shortcuts. **Edit outline** turns the viewport
editor off.

Points sit `surface_offset` above the terrain and are re-draped automatically when you sculpt under the volume or move
it; `drape_now` does it on demand. Draping changes heights only and never re-scatters. Keep volumes upright (no tilt).

## Layers

A profile's `layers` inspector is a sortable list; the top row is placed first. Each row has an enabled toggle,
**Isolate**, the name, a summary (meshes, density, warnings), **Edit**, and a menu with Move up/down, Duplicate and
Remove. Drag rows to reorder them (priorities are rewritten for you) and drop `ScatterLayer` `.tres` files to insert
them. Every action is one undo step.

- **Presets:** Meadow, Forest, Rocky Slope, Desert, Beach. A preset replaces the layers with 4–5 layers in a sensible
  order and matches meshes by name. Scripts: `ScatterProfile.get_preset_names()`, `make_preset_layers()`,
  `apply_preset()`.
- **Isolate** shows only the isolated layers (the others are cleared until you turn it off). It is not saved and does
  nothing in a running game; turn it off before saving the terrain.
- **Mesh and texture pickers:** `mesh_ids`, `allowed_textures` and `forbidden_textures` are thumbnail grids of the
  terrain's assets. Several meshes on one layer are random variants; `variant_weights` sets their relative frequency.
- **Inline warnings** appear above the field that causes them: no mesh, unknown IDs, inverted ranges, conflicting
  texture lists, unreachable noise thresholds, invalid overlap rules.

Layer settings are grouped into **Placement**, **Transform**, **Clumps**, **Light**, **Moisture**, **Edges**,
**Filters**, **Terrain**, **Collision** and **Overlap**.
Filters include slope, height, texture (ID and weight) and noise masks. Dense layers such as grass should enable
`use_exclusion_raster`.

### Slope and height fades

Four optional curves in **Filters** give soft transitions instead of hard limits:

- `slope_density_curve` / `slope_scale_curve`: density and scale multiplier by slope (X = 0–90°, value 0–1).
- `height_density_curve` / `height_scale_curve`: the same by world height, over `height_curve_from`–`height_curve_to`.

Curves only thin out and shrink. Combine them with the hard limits (`slope_min/max_degrees`, `height_min/max`), for
example a hard cut-off at 45° and a fade from 10° to 40°. Placement is deterministic: lowering a curve removes
instances without moving the others.

### Variants from one scene

To use several models laid out side by side in one file (for example `rocks.glb`):

1. Set the layer's `variant_source` to the scene and press **Import variants**.
2. Each direct child of the scene root that contains a mesh becomes a Terrain3D mesh asset, saved as
   `<scene>_variants/<child>.scn`, and is added to `mesh_ids`. Children named `_something` are skipped; meshes named
   `…_LOD0`–`…_LOD3` become LODs; collision shapes are copied.
3. After editing the source, import again: variants are rebuilt in place (same IDs). For removed children you are asked
   whether to remove their mesh assets and instances.

Baking is needed because Terrain3D uses only each MeshInstance3D's mesh (not its transform) and treats several meshes
in one scene as LODs. The import is not undoable; the generated files are ordinary scenes.

### Natural placement

Real plants are not spread evenly: they grow in groups, by size, in light or shade, wet or dry ground, and thicker at
a forest's edge. Each of these is a layer setting that is **off by default**, so a layer is placed exactly as before
until you turn one on. Turn them on one at a time and dial them in.

| Group | Setting | What it does |
|---|---|---|
| Clumps | `clump_amount` | Share of plants that grow in clumps (0 = off, 1 = only in clumps). The number of plants stays about the same: they move into the clumps. |
| | `clump_radius`, `clump_spacing` | Size of a clump and the average distance between clump centres (m). |
| | `clump_size_random`, `clump_falloff` | Each clump is between `clump_radius` × (1 − size random) and `clump_radius`; 0 falloff = even inside, 1 = dense middle, thin edge. |
| | `clump_center_scale` | Plants in a clump's middle are up to this much bigger (0.5 = +50 %), like a parent with its offspring. |
| | `clump_shape_noise` | Irregular outlines: stretched and lobed instead of round (0 = round). |
| | `clump_count_random` | The number of plants varies per clump: many sparse, a few packed (0 = all about the same). |
| Transform | `scale_skew` | Many small and few large instances instead of sizes spread evenly between `scale_min` and `scale_max`. |
| | `slope_orientation` | Turn instances down the slope or across it (logs, debris). `yaw_random` spreads around that direction. |
| Placement | `spacing_by_size` | Small instances may stand closer than `min_spacing`; the larger of two decides. |
| Light | `canopy_radius` | Set on trees: they shade the layers placed after them within this radius (grows with scale). |
| | `light`, `light_strength` | **Sun**: thins out under canopies (grass, flowers). **Shade**: only under canopies (ferns, moss). |
| | `slope_facing`, `slope_facing_strength`, `sun_azimuth_degrees` | Prefer slopes facing the sun or facing away. 180° = sun in the south (northern hemisphere). Flat ground suits both. |
| Moisture | `moisture`, `moisture_strength`, `moisture_range` | **Wet**: hollows, gullies and river banks. **Dry**: ridges and knolls. Worked out from the terrain's shape within `moisture_range` and from rivers. |
| Edges | `edge_preference`, `edge_band`, `edge_strength` | **Near the edge** of the area (a shrub belt) or **Away from the edge** (big trees thin out toward it), within `edge_band` of the area's outline. Only inside areas. |
| | `edge_lean_degrees` | Instances near the outline lean outward, toward the open side. |

Example forest: trees with `canopy_radius` about their crown radius, `scale_skew` 0.5 and `edge_preference` **Away from
the edge**; ferns with clumps (`clump_amount` 0.8, radius 2.5 m, spacing 9 m), `light` **Shade** and `moisture`
**Wet**; grass with `light` **Sun** and light clumping (0.4); shrubs **Near the edge**.

Notes:
- Shade only comes from layers placed before this one (higher priority), like overlap rules.
- With `min_spacing`, clumps can only get as tight as the spacing allows; lower it or use `spacing_by_size`.
- Clumps make scattering a dense layer slower (about 2x for grass in a test scene): more candidates are tested.
- Fewer of a large layer leaves room for the layers that avoid it: making ferns shade-loving can multiply the grass.

### Automatic LODs and impostors

You don't have to make LODs for your models. Select a layer, open its **LOD** group and press **Generate LODs**. For
every mesh of the layer this makes:

- **Simplified levels** with Godot's mesh simplifier, each about half the triangles of the one before
  (`lod_mesh_levels`).
- **An impostor** as the last level: a card that always faces the camera and shows the object as baked from
  `lod_impostor_views` × `lod_impostor_views` directions (albedo and normals, so it is lit and casts shadows like the
  mesh). It is what makes distant trees and foliage cheap; simplification can't reduce leaf cards.
- **Switch distances** worked out from screen error: each level switches in where it is at most `lod_pixel_error`
  pixels off (1 = practically invisible). Levels the impostor beats are left out, and nothing is drawn further than
  the mesh asset was before. Set `lod_impostor_distance` to choose where the impostor starts.

Everything is saved next to the model, in `<scene folder>/<scene name>_lods/`, and the Terrain3D mesh asset is
pointed at it. Its own scene and LOD settings are kept: **Remove** puts them back, and generating again starts from
the original model. Collision shapes of the original scene come along. The toast lists each mesh's chain, for example
`rock: 13381 -> 6689 (55 m) -> impostor (60 m)`.

Notes:
- The full-detail model is LOD0 and is never simplified: up close you see exactly your model, so you can afford more
  detail there.
- The distances grow with the layer's `scale_max` (a bigger instance shows its error further away). Large trees at
  1 px may get their impostor only beyond the view distance; raise `lod_pixel_error` or set `lod_impostor_distance`.
- The impostor doesn't move with wind shaders and looks flat up close; impostors are for the distance.
- An asset with a `material_override` gets no impostor (the override would replace its material).
- Each impostor uses two textures of about 3 MB each (12 views × 128 px, compressed).

### Streaming dense layers

Terrain3D keeps every stored instance in video memory, however far away. A dense layer over a large area (millions of
grass blades) can fill the graphics card even though only the instances near the camera are drawn. Turn on
`stream_near_camera` (Placement group) for such layers:

- The layer is no longer stored in Terrain3D (turning it on clears its stored instances). Instead, the 32 m cells
  within its mesh's last LOD range (plus fade margin) of the camera are generated on worker threads and drawn directly,
  and cells behind you are freed. Memory stays the same at any area size.
- Placement is unchanged: the same areas, rules, paths, clumps and positions. LOD ranges, fade margin, shadows,
  materials and visibility layers still come from the Terrain3D mesh asset.
- It works in the editor (around the editor camera) and in the game. `TerrainScatter.get_stream_stats()` reports the
  streamed cells, instances and radius.
- Editing a streamed layer updates only the stream, without re-scattering the stored layers, unless a stored layer
  depends on it through its rules.
- Streamed layers have no collision, make no terrain changes or ground paint, and are not counted in instance totals.
  Other layers can still avoid them. The streaming radius is limited to 512 m.

Use it for grass, small plants and ground debris; keep trees, rocks and anything with collision stored.

## Overlap rules

A layer can react only to layers placed before it (higher in the list, i.e. higher `priority`). Rules can also target
layers of an earlier `TerrainScatter` node, listed as `<node>/<layer>`. Rules only see instances the scatter places,
not hand-painted ones.

### Avoid

Example: no grass inside rocks.

1. Place the rock layer above the grass layer.
2. Give the rock layer a footprint: `footprint_radius`, or enable `footprint_from_mesh` to use the mesh bounds.
3. On the grass layer, add an `avoid` rule and pick the rock layer in `layer_name`.
4. Set `distance`: `0` = footprints just touch, positive = extra gap, negative = allowed overlap.

Footprints scale with each instance.

### Soft avoid

Set the avoid rule's `mode` to **Soft** to make grass smaller and sparser near rocks instead of stopping at a line:

- `hard_core`: distance from the footprint edge with no instances at all;
- `falloff_distance`: distance over which the effect fades out;
- `scale_at_edge`, `density_at_edge`: size and density at the edge (0.3 = 30 %);
- `falloff_curve`: optional fade shape.

`only_mesh_ids` limits a rule to some of the target's meshes; `ignore_soft_rules` on a layer turns its soft rules into
hard ones. Several soft rules multiply.

### Attract

Example: fallen branches only under trees. On the branch layer, add an `attract` rule targeting the tree layer.

- `max_distance` / `min_distance`: the ring around the target's footprint where instances may appear.
- `only_near` (default on): the layer appears only near targets. Off: it appears everywhere, `strength` times denser near targets.
- `softness` or `falloff_curve`: how the effect fades toward `max_distance`.
- `orient`, `inherit_scale`, `scale_with_target`: align and scale instances relative to their nearest target.

## Terrain changes

Layers and paths can modify the terrain. Changes are non-destructive: each `TerrainScatter` stores only the height it
added and the pixels it painted (`scatter_terrain_delta_<id>.dat`, `scatter_terrain_paint_<id>.dat` and `scatter_terrain_color_<id>.dat` next to the
terrain data), so moving, editing or deleting the source takes its changes back out exactly, while your own sculpting
and painting are kept.

### Mounds, flattening and sinking

Set a layer's `terrain_influence` (Terrain group) to a `ScatterTerrainInfluence`:

- `type`: **Mound** (raise), **Flatten** (level to the object's base; `height` is the strength), **Sink** (lower inside the outline).
- `shape`: **Object outline** (follows the mesh's ground-level outline) or **Circle** (uses the footprint).
- `height`, `offset`, `falloff`, `profile_curve`: size and profile, scaled with each instance.
- **Randomness:** `height_random`, `size_random`, `noise_amount`, `noise_scale`, `bumpiness`.
- `instance_position`: bed the object in, or stand it **On top** of its mound.

Layers placed later stand on, lean with and filter by the modified terrain.

### Ground paint

Set a layer's `ground_paint` to a `ScatterGroundPaint` to paint up to four textures (with `texture_weights`) around
each instance using Terrain3D's overlay, in noisy patches, fading over `falloff`. `clear_other_paint` keeps other
layers' paint away from the object. Later layers with `see_ground_paint` can filter on the painted textures. Painted
pixels leave Terrain3D's autoshader and return to it when the paint is removed.

- `shape`: **Object outline** (the mesh at ground level), **Circle** (the footprint) or **Crown** (the whole mesh seen
  from above, such as a tree's crown), turned and scaled with each instance.
- `offset`, `falloff`, `strength`: full strength up to `offset` beyond the shape, fading out over `falloff`. A negative
  offset keeps full strength only inside the shape.
- `noise_amount`, `noise_scale`, `blend_noise`, `mix_scale`: ragged edges, patchy strength and the mix of textures.
- `overlap`: **Strongest** (the strongest instance wins) or **Add up** (overlapping instances add up to `strength`).

Example, leaf litter under trees: on the tree layer, `shape` **Crown**, `offset` -1.5 m, `falloff` 2 m, `overlap`
**Add up**, and a leaf texture. The litter is full near the trunk, thins toward the crown's edge and forms a continuous
floor where crowns meet. Give the grass layer `see_ground_paint` and the leaf texture in `forbidden_textures` to keep
grass off it.

Ground paint is written into the terrain's control map when the layer is scattered, so it has no cost at run time.
Terrain3D stores one overlay texture per terrain vertex, so edges are as fine as hand painting.

### Managing changes

In the **Terrain changes** group of the `TerrainScatter` node:

- `terrain_changes` off removes all of this node's changes.
- `bake_terrain_changes_now` makes the current terrain permanent and forgets the record (undoable).

Terrain changes are made in the editor only; a running game uses the terrain as saved.

## Painting

Set an area's `mode` to **Paint** and paint inside it with Terrain3D's tools and brushes. Nothing is written into your
terrain for good: the area stores its brush strokes and replays them on the ground under it. Use this instead of
Terrain3D's own sculpting near roads and rivers. Hand sculpting over a path is measured against the carved ground and
leaves a ridge or dent when the path goes; a paint area lies under the paths, so removing either leaves the other intact.

- **Tools** (top of the area's inspector): Raise, Lower, Smooth, Height, Slope, Paint texture, Spray texture, Autoshader,
  Color, Wetness, Holes, Navigation. Brushes are the images in `addons/terrain_3d/brushes`, plus those of your own folder
  (Editor Settings: `terrain3d_scatter/sculpt/extra_brush_folder`).
- **In the viewport:** left-drag paints, one undo step per stroke; hold still to build up.

| Key | |
|---|---|
| Ctrl | Reverse: Raise/Lower; paint tools take off |
| Shift | Smooth, with any height tool |
| Alt+click | Pick the height, texture, colour or wetness |
| `[` `]` | Brush size |
| R / H / S | Raise / Height / Slope |
| Esc, right-click | Drop the running stroke |
| Esc, with no stroke running | Leave paint mode |

- **Amount** (-2 to 2) scales everything the area does to the heights: 0.5 half, 0 off, -1 upside down.
- **Slope:** pick point A and B and paint between them, or turn on **Draw** and drag from end to end.
- **Fill:** one operation over the whole outline without painting, optionally shaped by a brush image.
- **`apply_order`:** Before paths (default): paths carve the area's ground and their textures cover its paint. After paths:
  the area shapes what a path carved, and its textures cover the path's. (A road or water **mesh** still lies on top.)
- **`clip_to_outline`, `feather`:** keep strokes inside the outline with a soft edge. Moving the node, or the outline by
  its centre handle, moves the strokes too. **Paint terrain** and **Edit outline** at the top of the inspector switch
  the mouse between painting and outline editing.
- **Fit outline** draws the outline around the strokes. **Collapse strokes** turns them into one stored layer: quick to
  update, but it no longer follows changes under it.
- **`add_regions`** adds missing Terrain3D regions; **Remove empty added regions** on the TerrainScatter removes unused ones.
- Protect areas do not block sculpting unless `respect_protect` is on. `terrain_changes` off hides all of it, and
  **Bake terrain changes** makes it permanent.

Within a node the order is: paint areas (Scene dock order), paths, paint areas set to After paths, objects and mounds.

## Roads and rivers

Add a `TerrainPath` as a child of the `TerrainScatter` node. It starts as a 20 m line. Choose `path_mode`:

- **Road:** flat, follows the smoothed terrain.
- **River:** carved channel (`depth` 1.5 m), flows downhill from the first point (the spring) to the last (the mouth),
  with a stepped bed (see below).

Set `width`, `shoulder_width`, and optionally `bank_curve` (cross-section) and `width_curve` (width along the path).

### Editing a path

| Action | How |
|---|---|
| Move a point / the whole path | Drag the point / the centre |
| Add a point | Shift+click near the line; Shift+click past an end extends the path |
| Extend the path, or branch it | Alt+drag a point: an end point extends the path, any other point starts a branch. Esc or right-click cancels |
| Delete a point | Select it, then Delete or Backspace (mouse over the 3D view; a path keeps at least 2) |
| Bend | Drag a yellow handle; Shift+drag tilts it, Ctrl+drag puts it on the ground |
| Point height | Drag the green arrow knob above the point, or Alt+wheel (Shift: 1 m steps) |
| Move along one axis (paths) | Drag an axis arrow: X (red) and Z (blue) on the selected point, X / Y (green) / Z on each of its handles. Shift: fine |
| Point width | Drag the round knob on the edge, or Ctrl+wheel (Shift: 1 m steps) |

The **Path tools** at the top of the path's inspector (collapsible; a volume has **Outline tools** there) are grouped as follows:

- **Shape:** Edit outline, Smooth all, Reverse, Reset to circle.
- **Point** (the selected point): handle type, Step (rivers; a Fall point also shows Fall, Pool deep, Pool long),
  Delete point, Height + To ground, Width ±, Depth ±.
- **River:** Simulate river, Add branch, followed by the last simulation's result and the bank check. A running
  simulation shows its progress in the 3D view and the toolbar, with Cancel, like scattering.

Handle types: **Auto** (smooth, follows neighbouring points; the default), **Aligned** (your handles, kept in line),
**Free** (independent sides), **Sharp** (a corner). Double-click a point to toggle Sharp/Auto.

**Height:** `height_mode` **Follow terrain smoothed** averages the terrain over `smoothing_length`; **Follow curve**
uses each point's own height (ramps, embankments, cuttings). Editing a point's height switches to Follow curve.

**Width:** each point has a width offset (`point_width_offsets`), blended to its neighbours.

**Curling**: two octaves of world-space curl noise
(`curl_1_amount`/`curl_1_tiling`, `curl_2_amount`/`curl_2_tiling`) distort the whole road or river. Each bank is pushed
sideways by the flow where it lies, so the path meanders and wide ones get swirling banks of changing width. Amount is
the largest sideways move in metres (0 = off), tiling the size of the swirls. The ends stay put.

**Banks on steep ground:** `max_cut` limits how deep the path cuts below the terrain, `bank_angle` lays cut and fill
slopes back to a natural angle, and `steep_narrowing` narrows the path on steep stretches.

**Stepped bed (rivers):** real rivers are almost flat along their reaches. Where the land falls faster they don't
run down it as one steep ramp: they collect the drop into steps and waterfalls with calm pools between them ("pool and
drop"; step-pool streams have steps 2–4 channel widths apart). With `bed_steps` on (off by default), the
carve keeps every reach at most `step_reach_slope` steep (1 %) and puts the remaining drop into falls up to
`step_max_height` (1.5 m), with a plunge pool below each (`step_pool_depth`). `step_min_height` and `step_spacing`
give medium slopes many small steps rather than a few tall ones. Follow terrain steps the smoothed ground, Follow
curve steps your points' heights. Gentle rivers (under
`step_reach_slope`) are left as they are. Falls show in the viewport as cyan arrows with their height.

Per point, **Step** in the Path tools panel picks:
- **Auto:** falls wherever the drop needs them.
- **Fall here:** a waterfall at this point, with three settings of its own beside the Step list:
  - **Fall:** its height in metres (starts at `step_max_height`). The bed drops exactly this much. The lip stays on
    the ground and only the stretch just below is cut lower, at `step_reach_slope`, until it meets the ground again.
    On a 10 % slope a 1 m fall changes about 10 m of bed below it. On gentle ground the same fall needs a much longer
    cut, so put falls where the ground drops. The automatic falls around it stay as they were.
  - **Pool deep:** extra depth of its plunge pool (0 = none). It starts at `step_pool_depth` × the height.
  - **Pool long:** how far the pool reaches downstream. It starts at ¾ of the river's width there.
- **No fall:** no fall within half the distance to either neighbouring point. The bed follows the slope there as a
  rapid or chute.

**Direction:** chevrons along the centre line show the direction of travel or flow; rivers label their spring and
mouth. **Reverse** flips the path with its per-point data.

### Paint and scattering

- `center_textures` and `shoulder_textures` paint the path; `center_falloff`, `edge_noise`, `edge_noise_scale`,
  `blend_noise`, `paint_strength`, `shoulder_strength` and `mix_scale` control the blend.
- Rivers wet the terrain where the water is (`bank_wetness`, on by default): the bed and a band of the banks above
  the water line get darker and glossier, more around rapids and the spray of falls, fading back to dry. The line
  follows the simulated water once the river is simulated. `wet_band_height` sets the band's height (0 = automatic).
- Layers keep off paths by default (`clearance`, `edge_density`, `edge_scale` on the path). A layer's `path_rule`
  can instead place it **only on paths** (pebbles in a river bed) or **near paths** within `path_distance` (reeds).

Paths apply in Scene dock order; where two overlap, the later one wins (a road over a river makes a ford). Moving or
deleting a path restores the terrain and textures. `get_cross_section_at(offset)` is available for tools that build
kerbs, bridges and similar.

### Road and water meshes

Set `mesh_type` to **Road surface** or **Water surface**. The mesh is built from the carved terrain after each scatter
run and saved with the scene.

- Road: a ribbon over the flat width (`mesh_extra_width`, `mesh_offset`).
- Water: a surface `water_level` above the bed, reaching under the banks.
- `mesh_material`: empty uses a grey road material or the bundled river shader
  (`addons/terrain3d_scatter/materials/river_water.tres`).
- `mesh_spacing`, `mesh_cross_segments`, `uv_scale`: resolution and UVs (UV.x across, UV.y along; UV2 in metres;
  vertex alpha fades to the edges). `rebuild_mesh_now` rebuilds manually.

The river shader provides depth-based absorption, refraction, Fresnel reflection, flowing waves, foam, caustics, foam that streaks and tears with the current,
rapids on steep stretches and waterfalls on very steep ones. Each river can look different through its **Water**
group, passed as instance uniforms so all rivers share one material: `preset` (Clear stream, Turquoise, Green river,
Dark forest creek, Muddy, or Custom), `flow_direction`, and multipliers for flow speed, waves, foam, rapids,
refraction, reflectivity, caustics and shore softness.

Rivers that follow the terrain keep its cliffs (`keep_cliffs`) and on a side slope sit as low as their downhill edge
(`seat_low`). `water_displacement` makes the water use the ground as Terrain3D's displacement draws it.

### River simulation

> [!WARNING]
> **Experimental.** River simulation is still being developed. Results can vary with the terrain and settings, and its behaviour, settings and
> saved data may change between versions. Check the result before relying on it, and keep the river's undo history
> or a backup of the scene until you are happy with it.

Press **Simulate river** (or `sim_simulate_now`) to run a 2D simulation of the carved channel in the background. The
water mesh is then built from it: pools, fast water on slopes, currents that cross pools and eddy behind rocks,
hydraulic jumps, and foam that forms where the flow breaks and drifts downstream.

The solver (shallow water with full momentum, second-order finite volume) runs as compute shaders, or on the CPU when
there is no GPU compute. The bed's roughness follows its slope (Jarrett 1984: steep streams are rough), and once the
outflow matches the inflow the mean of the next 20 s is kept. Water is never drawn up a bank above the river's level.

- `sim_quality`: Draft, Normal or High (cells across the river); `sim_resolution` sets the cell size instead.
- `sim_roughness`: 0 works it out from the slope; `sim_corridor`, `sim_max_time`, `sim_source_width`, `sim_smoothing_*`,
  `sim_match_path_height`, `sim_remove_outside`, `sim_limit_climb`, `sim_solver`: rarely needed, see their tooltips.
- `sim_discharge`: inflow at the spring in m³/s (0 = derived from the channel size).
- `sim_live_preview`, `sim_live_speed`, `sim_start_dry`: watch the water while it simulates, how fast, and whether it
  floods in from the spring.
- `sim_obstacle_group`, `sim_obstacle_dilation`: meshes the water flows around. The water around them is simulated again
  with cells of about 0.25 m after the main run ("Refining around obstacles"; not with `sim_quality` Draft).
- `water_debug_view` shows flow, speed, depth, foam or steepness. `sim_resimulate_on_change` simulates again by itself.
- Overflow is marked in red in the viewport and reported as a warning.
- When the path or terrain changes, the result is marked out of date; `sim_resimulate_on_change` re-runs it
  automatically. `sim_clear_now` returns to the fixed-level water.
- Simulating and clearing are undo steps. The simulation never changes the terrain.

**Live interaction:** in the running game and in the editor's 3D view, nodes in the group `river_interact` push the water around: waves around a
player standing in the current, a wake when they move, a ring when they jump in. Select the player, open the **Node** dock,
**Groups**, add `river_interact`; there is nothing else to set. Collision shapes are used (the visible meshes if there
are none; open meshes work, still or moving). `live_group` changes the group, `live_strength` 0 turns it off for a river. `live_obstacle_strength` (0.25) sets how much the rocks of `sim_obstacle_group` stir it, separately from characters (0 = calm water at still rocks). Works on simulated and fixed-level
water. `live_in_editor` (on) shows it in the editor too. `live_radius` is how far around the camera it reaches in every direction, `live_distance` how far ahead of it. It only changes how the water looks: it doesn't push the
player, and bodies in the group don't change the simulated flow. Rocks in `sim_obstacle_group` do (when simulating), and
they get moving waves and foam as well.

**Sound:** the **Sound** group of a river with a water mesh has slots for looped `sound_calm`, `sound_rapids` and
`sound_fall`, and for `sound_splash`, `sound_wade` and `sound_exit` (empty slots play nothing). The river sounds like a
line: calm and rapids each play from their loudest stretch for the listener and slide along the river as you move, and
the three loudest falls play at their foot. Calm, rapids and falls come from the water's depth and slope (simulated or
fixed-level), nothing to mark by hand. Bodies in `live_group` splash when they fall in (louder the harder and bigger),
wade while they move or the current runs past them, and drip when they climb out; the signals `water_entered` and
`water_exited` and the method `get_water_at(position)` (level, depth, current) are there for your own scripts.
`sound_volume_db`, `sound_bus`; `sound_in_editor` (off) plays them in the editor too. Loops must be imported with
looping on; an `AudioStreamRandomizer` in the splash slot varies each splash.

To shape it by hand:
- **Per kind** (Calm, Rapids, Falls, Interaction subgroups): a volume, a **range** (silent beyond) and a **size** (full
  loudness within; larger carries further). 0 keeps the automatic value.
- **Placement:** `sound_height` above the water, `sound_bank_offset` toward a bank, `sound_follow_speed` (how fast calm
  and rapids slide along with you).
- **Per point:** select a river point and pick **Sound: Auto / Calm / Rapids / Fall / Silent** in the path panel (half
  way to the neighbouring points). Fall puts a waterfall's sound at the stretch's lowest point.
- **Markers:** **Add sound marker** puts a `RiverSoundMarker` on the water at the selected point; move it with the move
  gizmo. It plays the river's sound of its `kind` (or its own `stream`) with its own `volume_db`, `range` and `size`;
  its circles in the viewport show the size (bright) and range (faint). Silent stretches plus markers give full manual
  control.

**Bank check:** while a river with a water mesh is selected, each point shows its freeboard (the water's distance
below the lower bank): green, yellow under 15 cm, red when it spills. Select a red point and use **Widen +x m**, or
**Fix all spills** for every point at once. Alternatives: more `depth`, lowering the stretch, or less `sim_discharge`.
Without a simulation, **Lower water level to fit** adjusts `water_level`.

Per point, **Depth ±** deepens (pool) or shallows (riffle) the channel without changing the water level, and **Speed**
sets how fast fixed-level water runs there.

### River networks

> [!WARNING]
> **Experimental** when simulated: networks use the experimental river simulation (see above).

Where two rivers overlap, their channels merge. Press **Add branch** to add a tributary that joins the river at the
selected point, or Alt+drag one out of any point between the ends; any river placed under another river in
the Scene dock is a branch. (Alt+drag on a road pulls out a side road with the same settings.)

Branches join cleanly without a simulation:
- **Bed:** over its last stretch (about two channel widths plus the main river's width), the branch's bed eases onto
  the main river's bed. There is no step down into the main channel and no trench dug into the main bed.
- **Water:** near the junction, the branch's level eases into the main river's level. Inside the main river's water it
  runs a few cm under the main surface, which hides it, so no edge or seam shows.
- **Backwater:** where the branch's bed lies below the main level, the main water backs up into it.

Simulated, a network is simulated as one and rendered as a single water mesh by the main river. Separate rivers (not branches) are simulated together only where their water can meet: their channels plus `sim_corridor` each come within reach of each other. Rivers that are merely near each other, or whose banks and shoulders overlap, simulate on their own.

## Several TerrainScatter nodes

Several `TerrainScatter` nodes can work on one terrain. They form a stack, applied in Scene dock order (top first);
each builds on the terrain and instances of the nodes above it.

- **Shared meshes:** nodes may use the same mesh IDs. Each node merges the others' instances of shared meshes into
  the cells it writes, so the result does not depend on update order. **Clear all** leaves shared meshes alone.
- **Rules across nodes:** avoid and attract rules can target `<node>/<layer>` of an earlier node. When an earlier node
  re-scatters, dependent nodes below it update the same cells.
- With more than one node, the status shows the position in the stack, and the `TerrainScatter` inspector lists the
  stack with select buttons and pause toggles.
- Rules that target `<node>/<layer>` use the node name: re-pick the target after renaming an earlier node.

## Collision

Terrain3D renders instances on the GPU, without collision. `TerrainCollider` reads the instance transforms stored in
Terrain3D (scattered and hand-painted) and creates static bodies directly on the physics server for the cells around
the player, without scene nodes.

1. Add a `TerrainCollider` as a child of the `TerrainScatter` node.
2. Give solid layers a `collision` shape (rocks: convex or box; trees: capsule). Leave grass without.
3. For hand-painted meshes, add a `ScatterCollisionEntry` to the collider's `shapes`.
4. Set `follow_target` to the player (empty = active camera) and match the player's collision mask to `collision_layer`.
5. Enable `debug_draw` (and `run_in_editor`) to see the shapes.

Streamed layers (`stream_near_camera`) are not stored and get no collision.

`shape_type` **From scene** copies every enabled `CollisionShape3D` from the mesh asset's scene (or `scene`), including
concave shapes. The collider rebuilds after each scatter run; press `rebuild_now` after hand-painting or editing shapes.
Instances with similar scale share a physics shape (`scale_step`).

## Editor tools

**Toolbar** (under the 3D viewport while a `TerrainScatter`, volume or path is selected): **Pause updates**,
**Scatter all**, status, progress bar, **Cancel** (scatter runs and river simulations), and a warning count (hover for
the list). **Outlines** in the 3D view's menu bar shows the outlines of all areas and paths.

**Status and warnings:** the `TerrainScatter` inspector shows the status, progress and all current warnings, and lists
its areas and paths with their mode and profile (shared profiles and areas without one are marked); click one to
select it. A progress overlay appears in the 3D view during a run, and one for each river simulation; nodes with
problems show a warning icon in the Scene dock.

**Live updates:**

- `auto_update` re-scatters affected cells when settings, volumes or the terrain change. A change during a run
  restarts only the affected cells.
- `preview_while_dragging` generates at `preview_density` while you drag sliders or handles, then redoes the cells at
  full density after `preview_settle_seconds`.
- `pause_updates` holds all automatic updates and applies them once when turned off.
- `debug_log` prints update triggers and run statistics: time spent building snapshots, generating and writing, cells
  left unchanged, and the layer cache's use.

Scripts can use `get_progress_done_cells()`, `get_progress_total_cells()`, `cancel_run()`, `is_preview_active()`,
`get_stream_stats()`, `make_starter_profile()` and the `scatter_cancelled` signal.

### Update performance

Updates are incremental, and the results are identical to a full regeneration:

- **Layer cache:** each layer's instances per cell are kept, keyed by a hash of everything they depend on (the
  terrain, the area, paths, and the settings of that layer and every layer before it). Editing a layer reuses the
  layers placed before it instead of placing them again. The cache is limited to about 3 million instances.
- **Unchanged cells are not rewritten:** a cell whose new instances equal the stored ones is skipped, with no
  Terrain3D update and no undo entry.
- **One snapshot per run:** the terrain and settings are read once per run, not once per batch. Batches grow while
  they finish within a frame.
- **Nearest first:** cells closest to the camera are generated first.
- **Clumps:** clump centres are evaluated once per cell and per 2 m tile, and most rejected candidates are discarded
  before the clump field is evaluated.

Changes to streamed layers update only the stream (see [Streaming dense layers](#streaming-dense-layers)).

## Undo and hand-painted instances

**Undo (editor only):** Scatter all, Cancel and Clear all are single undo steps, including their terrain changes.
Live updates are not recorded separately: undo the setting you changed and the update follows. Memory is limited by
`undo_memory_mb` (default 256 MB; 16 steps at most).

**Scatter record:** the scatter remembers how many instances it wrote into each cell of each owned mesh ID
(`scatter_record_<node id>.txt` in the Terrain3D data directory; keep it with the terrain data). A cell whose content
the record does not explain is treated as hand-painted:

- **Scatter all** asks before overwriting such cells. Scripts can call `scatter_all_overwriting()` to skip the question.
- Live updates never overwrite them; they are skipped with a warning.
- **Clear all** removes all instances of owned mesh IDs, including hand-painted ones (undoable).

With a record, Scatter all also clears cells that no volume covers any more.

**Deleting a `TerrainScatter`** in the editor removes everything it placed and changed (`clear_on_delete`, on by
default); undo restores it. Nodes freed from a script are not cleaned up: call `clear_all()` first.

## Upgrading from earlier builds

- **Profiles moved to the areas.** `TerrainScatter.profile` and `whole_terrain_without_volumes` are no longer shown
  or saved. When a scene from an earlier build is opened (or run), the node's profile is given to every Scatter area
  without one (the same resource, shared), and `whole_terrain_without_volumes` becomes a Scatter area named
  **WholeTerrain** over every terrain region, without edge falloff. Placement does not change and nothing is
  re-scattered. In the editor the scene is marked as modified; save it to keep the new layout. Scripts that set
  `TerrainScatter.profile` still work: the profile is moved to the areas the same way.
- **Outlines** of areas and paths are hidden unless selected; turn on **Outlines** in the 3D view's menu bar to see
  them all.

- **Missing scatter record:** the first Scatter all after updating treats existing instances as hand-painted and asks
  once to overwrite them.
- **Mirrored instance transforms** (inside-out shading) from older builds stay in the region data until rewritten:
  run Scatter all once.
- `TerrainArea` is no longer a `Path3D`; its `curve` property is unchanged and old scenes load as before. Volumes
  with `negative = true` load as `mode` Hole.
- Paths created before handle support start with sharp points; use **Smooth all**.
- Bank limits (`max_cut`, `bank_angle`) are on by default and apply to existing paths on their next update.
- **Stepped bed:** off by default, for new and existing rivers. Turn on `bed_steps` where you want it. A river saved
  with it on keeps it.
- **Fall points** now make a fall of exactly their own height, instead of collecting the drop down to the next
  point. Existing Fall points start at `step_max_height`; set **Fall** in the Path tools panel for a taller or
  smaller one.
- **Shape river and point pins are removed.** Rivers it already shaped keep their points, widths and depths.
  Saved Shape river settings and pins are ignored when the scene loads, and disappear the next time it is saved.
- **River simulation physics changed** (Manning friction, Froude limit, whitewater by Froude
  number). Existing simulated water stays as it is and is marked out of date. Press **Simulate again** for the new
  result: water is fuller on falls and steep stretches. On gentle stretches it is shallower and faster than the old
  simulation's ponded water.
- **Nodes renamed:** `ScatterPath` is `TerrainPath`, `ScatterCollider` is `TerrainCollider`. Old scenes load unchanged;
  **Convert old nodes** (Scatter toolbar) swaps them, as one undo step. Scripts that create the new nodes, or test
  `is ScatterPath` on converted ones, need the new names; `convert_to_area()` is now `convert_node()`.
- The `*_now` properties are inspector buttons. Scripts that set them (`set("scatter_all_now", true)`) must call the
  method instead: `scatter_all()`, `clear_all()`, `start_simulation()`, `rebuild_surface_mesh()`, and so on.

## Limitations

- **Experimental features:** river simulation and simulated river networks are still being developed.
  Expect rough results on some terrain, and changes to their settings, behaviour and saved data in later versions.
- Instances are written through Terrain3D's Variant-based instance API; very dense cells cost main-thread time
  (budgeted per frame by `apply_budget_ms`). Use `stream_near_camera` for very dense layers.
- Streamed layers have no collision, terrain changes or ground paint, and do not use Terrain3D's shadow impostor LOD.
- The Terrain3D node must be at the world origin.
- Terrain changes and simulation run in the editor only; exported games use the saved result.

## Building from source

Required only to modify the C++ code. You need Git, Python 3 with SCons (`pip install scons`) and a C++17 compiler
(GCC or Clang on Linux, MSVC on Windows).

```sh
git clone --recursive <repository-url>
cd terrain3d_scatter
# platform = linux | windows
scons platform=linux target=template_debug   api_version=4.7
scons platform=linux target=template_release api_version=4.7
```

godot-cpp is a Git submodule pinned to a tested commit. In an existing clone without it, run
`git submodule update --init`. The libraries are written to `project/addons/terrain3d_scatter/bin/`; copy
`project/addons/terrain3d_scatter` into a project to use it.

Unit tests for the engine-independent core:

```sh
g++ -O2 -std=c++17 -pthread tests/core_test.cpp -o tests/core_test && ./tests/core_test
```

Inspector tooltips and help pages are generated from `doc_classes/*.xml` at build time; edit the XML, not
`src/gen/doc_data.gen.cpp`.

### Releases

`.github/workflows/build.yml` builds Windows and Linux (debug and release), runs the unit tests and packages
`addons/terrain3d_scatter` on every push; the archive is available as a workflow artifact. Pushing a tag such as
`v1.0.0` attaches it to a draft GitHub Release; add the release notes there and publish it.

### Source layout

| Path | Contents |
|---|---|
| `src/terrain_scatter.*` | The `TerrainScatter` node: snapshots, threading, Terrain3D write-back, terrain changes |
| `src/terrain_sculpt.cpp`, `src/sculpt_editor.*`, `src/sculpt_brushes.*` | Paint areas: evaluation, viewport painting and panel, brush images |
| `src/terrain_area.*`, `src/terrain_path.*` | Areas, paths, mesh building, simulation driver |
| `src/scatter_stream.cpp` | Streaming of `stream_near_camera` layers around the camera |
| `src/scatter_resources.*`, `src/scatter_presets.cpp` | Profiles, layers, rules and presets |
| `src/scatter_lod.*`, `project/addons/terrain3d_scatter/materials/impostor.gdshader` | Generate LODs: simplified levels, impostor baking and its shader |
| `src/terrain_collider.*` | Streaming collision |
| `src/scatter_editor_plugin.*`, `src/scatter_outline_editor.*` | Editor plugin, toolbar, viewport outline and path editing |
| `src/scatter_inspector.*`, `src/scatter_status.*` | Inspector plugins, status, warnings |
| `src/core/` | Engine-independent generator, record, outline geometry, river simulation and shaping (unit-tested) |
| `doc_classes/` | Class reference (tooltips and help) |
| `tests/core_test.cpp` | Unit tests |
| `project/addons/terrain3d_scatter/` | The addon as installed in a project |

## License

MIT. See [LICENSE](LICENSE). Release history and notes are on the [Releases](../../releases) page.
