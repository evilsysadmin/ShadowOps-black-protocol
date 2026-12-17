# Level maps

A level's static scenery is data. `data/maps/<level>.json` places things;
`data/tiles/<library>.json` defines the reusable tiles and the colour palette.
`scripts/level_map.gd` reads both and builds the scene. The hotel is the first
level on this format; the other levels are still built in code.

## Map file

| Key | Meaning |
| --- | --- |
| `tiles` | Path of the tile library |
| `place` | List of entries, built in order |
| `spawn`, `training_target`, `guards`, `civilians`, `floor_inlay` | Read by the level script (`hotel.gd`) |

## Entries

Every entry has `at` (`[x, y, z]`, metres) and exactly one of:

| Key | Makes |
| --- | --- |
| `"tile": "name"` | All the parts of that tile, offset by `at` |
| `"box": [w, h, d]` | Bevelled box. Collides unless `"solid": false` |
| `"lamp": {"range", "energy"}` | Omni light |
| `"sign": "TEXT"` (+ `size`) | Wall lettering |
| `"cylinder"`, `"leaf"` | Plant pieces |

Optional on any entry: `repeat` (`{"count", "step"}`), `mirror_x` (adds the
twin across x = 0), `shadows` (lamps). On parts: `color`, `glow`, `art`
(render-only, under the art layer), `group`, `tag`, `name`, `tilt_x`, `hidden`.

An unknown tile or colour is reported as an error, and the regression suite
validates every file in `data/maps`.

Exporting the game needs `*.json` in the preset's include filter.
