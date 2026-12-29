# Level maps

A level's static scenery is data. `data/maps/<level>.json` places things;
`data/tiles/<library>.json` defines the reusable tiles and the colour palette.
`scripts/level_map.gd` reads both and builds the scene. The hotel is the first
level on this format. The casino is authored entirely as data with its own tile
library (`tools/build_casino_map.py` regenerates both files). Pier Nine works the same way, but `tools/build_docks_map.py` is stale: it no longer reproduces `data/maps/docks.json` (it drops the side objectives and about 270 parts), so edit the committed map and `data/tiles/docks.json` directly and never rerun it over them. Salt Villa is the same kind of data: `tools/build_villa_map.py` writes `data/maps/villa.json` and `data/tiles/villa.json` whole, borrowing furniture from the other libraries, so change the script and rerun it (do not run the wall tools over its output). Saint's Eve works the same way: `tools/build_old_town.py` writes `data/maps/old_town.json` and `data/tiles/old_town.json` whole and audits every patrol, stroll, supply and cupboard against the footprints it placed. Archive and Relay take walls, floors, furniture, extra
guards and optional jobs from their map files; their fine detail, lighting and
first guards are still in code.

## Map file

| Key | Meaning |
| --- | --- |
| `tiles` | Path of the tile library |
| `place` | List of entries, built in order |
| `spawn`, `training_target`, `guards`, `civilians`, `floor_inlay`, `concrete` | Read by the level script |
| `cameras` | CCTV: `name`, `at`, `yaw`, `phase`. Built by `LevelMap.cameras` (beam only, no spotlight) |
| `interiors` | Boxes `[x0, z0, x1, z1]` where it does not rain: roaming rain (`scripts/roaming_rain.gd`) stops there |

## Entries

Every entry has `at` (`[x, y, z]`, metres) and exactly one of:

| Key | Makes |
| --- | --- |
| `"tile": "name"` | All the parts of that tile, offset by `at` |
| `"box": [w, h, d]` | Bevelled box. Collides unless `"solid": false` |
| `"lamp": {"range", "energy"}` | Omni light |
| `"sign": "TEXT"` (+ `size`, `turn`) | Wall lettering |
| `"cylinder"` (+ `turn`), `"leaf"` | Round pieces: stems, wheels, puddles |
| `"lathe"`: `[[radius, height], ...]` (+ `segments`) | A turned shape swept round the vertical axis: lamp posts, stools, pedestals, bowls. Smooth on gentle bends, crisp where the profile turns sharply; end on radius 0 to close it. Render-only (pair with a `"hidden": true` box for collision) |
| `"foliage": [w, h, d]` (+ `"form": "cone"`) | A clump of leaf cards as one mesh. Render-only: pair it with a hidden box to collide |

Optional on any entry: `repeat` (`{"count", "step"}`), `mirror_x` (adds the
twin across x = 0), `shadows` (lamps). On parts: `color`, `glow`, `art`
(render-only, under the art layer), `group`, `tag`, `name`, `tilt_x`, `hidden`.

Boxes no wider than 6 m that share a material are fused per 6 m square of floor
before drawing; colliders are untouched. On light graphics, render-only parts
are fused per 12 m square, and thin strips up to 10 m long join them. A box with
a `tag` or `name` is never fused, so give one to anything the game moves or looks
up.

An unknown tile or colour is reported as an error, and the regression suite
validates every file in `data/maps`.

Exporting the game needs `*.json` in the preset's include filter.

## Cover

A solid box at waist height (top 0.76 to 1.55 m, 0.9 m or wider) is cover
without saying so. Long thin runs (over 3.5 m and under 0.45 m thick: sills,
fences, quay edges) are not, so nobody is sent over them. `"group": "low_cover"`
still marks anything else.

## Optional jobs

`side_objectives` lists extra jobs for a level. Each has a checklist `label`,
the `action` shown in the prompt, the point `at` where its lit tag sits, and the
`seconds` the agent has to stand still next to it.

## Doors and keys

`doors` lists real, sliding doors standing in wall openings: `at`, `width`,
`turn` (0 for a wall along x, 90 along z), `label`, optional `lock: "key"` with
a `key` id, and `leaf` / `trim` colours. A closed door blocks the way, sight and
shots; guards have keys and open them in passing. The agent opens one with E; a
locked one opens with the key, or by holding E, still, for a few seconds.
A guard entry may carry `keys: [{"id", "label"}]`: they are on the body when
searched, and last one job. Doors sit on physics layer 8, which only the agent
collides with, so the guard navigation grid ignores them.

`windows` lists climbable windows on solid walls: `at` ([x, z] on the wall's centre line), `turn` (0 for a wall along x, 90 for one along z), `outside` (1 or -1: which way along the other axis is the open air), `half` (half the wall's thickness) and `label`. Both sides need 0.9 m of clear floor.

## Growing a hand-made level

`tools/compound_kit.py` adds a walled compound around a level authored by hand
(`tools/extend_hotel.py` does it for the hotel). What a script adds carries
`"ext": true`; list entries that are plain arrays (supplies, stashes) are
counted in `base_counts`. Running the script strips its own work first, so it
can be repeated safely. It audits every post, patrol, civilian, supply and
stash against the footprints it placed.

## Surfaces

A palette key picks a hand-authored texture from `assets/textures/` (see
`SURFACE_OF` in `scripts/surface_kit.gd`: wood, brick, paving, marble, carpet, ...),
or set `"surface": "<name>"` on a palette entry. The PNGs are built by
`tools/build_surface_textures.py` (RGB neutral albedo that the palette colour tints,
A = height, normal map derived at load). Furniture and fixtures are rewritten by
`tools/dress_props.py`; both tools are idempotent.

Floor slabs using the `lawn` palette key get the turf texture and grow grass tufts
(`scripts/ground_dressing.gd`); paths laid on top of them and interiors stay bare.

## Iterating on the look

1. Edit a recipe (`tools/build_surface_textures.py` for textures, `tools/dress_props.py` for fixtures and furniture, `tools/add_wall_detail.py` / `tools/add_interior_trim.py` for walls) and rerun it. Run the wall tools and `tools/vary_cars.py` (spreads the saloon paint variants `sedan`, `sedan_b`..`e` over the placed cars) after the map builders.
2. Look at it: `bash scripts/scene-shot.sh "casino|-3,0.1,8|0|floor;docks|-60,0.1,24|90|pier" /tmp/shots` takes engine screenshots from where the agent would stand (position, yaw, name per shot; software GL).
3. `bash scripts/smoke.sh` before committing.

## Performance

`bash scripts/perf-probe.sh "hotel;casino"` prints node, mesh, light and draw-call
counts per level (software GL, so read the counts, not the milliseconds). Big opaque
solid boxes (walls and slabs, not hidden, glowing, tagged or named) are gathered
into `Occluders_*` nodes by `level_map.gd`, so the renderer skips rooms behind walls:
hotel from the spawn went from about 4,500 to 2,300 draw calls. A box that must not
hide things (glass, a door that opens) needs `"hidden"`, `"tag"`, `"name"` or `"group"`.

The browser has no occlusion culling (Godot's web templates are built without it), so
there `scripts/sight_culling.gd` does it from the same boxes: squares of floor that no
line from the camera or the agent's head reaches are not drawn. It skips people,
cameras, rain and anything with a cull margin; a new script that moves its node across
a level belongs in `SightCulling.ALIVE`. Set `SightCulling.forced` to try it natively.
People are judged one by one by the same test (guards, civilians and contract
targets, found by their groups, so reinforcements too): only their solid meshes are
left out, never a torch beam or a speech bubble.

A browser also builds each shader the first time something uses it, stopping the
picture while it does. `scripts/shader_warmup.gd` draws the whole site under the
loading curtain instead: every square of floor, lit four ways, with hidden things
shown and stand-ins for the effects, vehicles and responders that arrive later. A new
kind of effect or visitor that is created during a job belongs in `add_stand_ins`.

Character meshes carry LODs (`CharacterVisual.with_lods`, meshoptimizer through
`ImporterMesh.generate_lods`), so figures far from the camera cost a fraction of the
triangles; the Compatibility renderer honours them. Keep new authored or merged
character meshes going through it. Prop cylinders are built lean in `level_map.gd`
(12 to 32 sides, one ring) rather than with the engine default of 64 sides, and lamps
fade out beyond 34 m from the camera. Fused solids stay at 6 m: wider ones push meshes
past the 16-light limit that the smoke test checks, on full and light graphics.
