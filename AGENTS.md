# Black Protocol

Independent third-person espionage RPG; not ShadowOps Tactical. Original story and assets. Godot 4 Compatibility for web feasibility. Keep systems modular and commits small. Build a playable vertical slice before adding extensive menus or content. Use actual engine screenshots for visual validation; label concept art separately. Every push to main exports the Web build and is delivered to protected staging by shadowops-infra; a newer push supersedes an older one. Keep the delivery credentials and publishing logic in Infra, not here. Never commit secrets or large binary assets. Test movement, collision, camera, and mission state in Godot before calling a feature validated. Missions must offer more than one way through and never block on a skill: whatever a skill opens (a lock, a terminal) can also be had another way, such as a key or code that a guard carries.

Use `bash scripts/smoke.sh` as the local startup gate when Godot is available. Report explicitly when it cannot be run. Avoid names that collide with GDScript global functions.

## Player update notes

Every player-visible change must add a short Spanish entry to `tools/web_smoke/player-release-journal.mjs`: new stable ID, kind and plain text, at most 12 recent entries. Describe what the player notices, not commits, internal details or credentials. The exact Web export stamps the journal and the protected Infra receipt binds the optional file. Do not deploy the export with notes until the Infra private-R2 contract admits it.

For a real internal-only change, use a single PR body line `Player notes: none - <concrete reason>`. CI checks the exact PR diff before exporting the game.
