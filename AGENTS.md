# Black Protocol

Independent third-person espionage RPG; not ShadowOps Tactical. Original story and assets. Godot 4 Compatibility for web feasibility. Keep systems modular and commits small. Build a playable vertical slice before adding extensive menus or content. Use actual engine screenshots for visual validation; label concept art separately. Every push to main exports the Web build and is delivered to protected staging by shadowops-infra; a newer push supersedes an older one. Keep the delivery credentials and publishing logic in Infra, not here. Never commit secrets or large binary assets. Test movement, collision, camera, and mission state in Godot before calling a feature validated.

Use `bash scripts/smoke.sh` as the local startup gate when Godot is available. Report explicitly when it cannot be run. Avoid names that collide with GDScript global functions.
