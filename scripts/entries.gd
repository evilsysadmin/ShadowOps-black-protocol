extends RefCounted
# The ways into a site. The front is where his driver drops him and waits; a side
# way costs nothing, and the back way is only known to whoever bought the tip-off.
# The way out never moves: getting in near the work means walking back after it.

const SiteIntel = preload("res://scripts/site_intel.gd")
const MAIN := "main"

const SITES := {
	"hotel": [
		{"id": "side", "label": "West service yard", "at": Vector3(-59.8, 0.05, 8.0), "intel": false},
		{"id": "back", "label": "North loading bay", "at": Vector3(-1.0, 0.05, -48.6), "intel": true}],
	"casino": [
		{"id": "side", "label": "West alley", "at": Vector3(-59.8, 0.05, 54.9), "intel": false},
		{"id": "back", "label": "North yard", "at": Vector3(0.0, 0.05, -38.1), "intel": true}],
	"docks": [
		{"id": "side", "label": "East fence", "at": Vector3(30.1, 0.05, 42.0), "intel": false},
		{"id": "back", "label": "North-west quay", "at": Vector3(-58.1, 0.05, -48.3), "intel": true}],
	"villa": [
		{"id": "side", "label": "West garden wall", "at": Vector3(-53.2, 0.05, 30.1), "intel": false},
		{"id": "back", "label": "East orchard", "at": Vector3(51.8, 0.05, -44.4), "intel": true}],
	"embassy": [
		{"id": "side", "label": "West lawn", "at": Vector3(-48.6, 0.05, -10.1), "intel": false},
		{"id": "back", "label": "Back garden gate", "at": Vector3(30.1, 0.05, -61.6), "intel": true}],
	"old_town": [
		{"id": "side", "label": "West lane", "at": Vector3(-45.1, 0.05, -8.0), "intel": false},
		{"id": "back", "label": "Behind the palazzo", "at": Vector3(45.1, 0.05, -52.8), "intel": true}],
}

# What was picked at the last briefing, and for which job.
static var chosen := MAIN
static var chosen_for := ""

static func site_of(map_path: String) -> String:
	return map_path.get_file().get_basename()

# Every way in to a site, the front first. Empty where there is only the one.
static func options(site: String) -> Array:
	if not SITES.has(site):
		return []
	return [{"id": MAIN, "label": "Front, where the car waits", "intel": false}] + SITES[site]

static func open(entry: Dictionary, operation: String) -> bool:
	return not bool(entry.get("intel", false)) or SiteIntel.has(operation)

static func choose(operation: String, id: String) -> void:
	chosen_for = operation
	chosen = id

# Where he starts: the way picked for this job if he may use it, else the front.
static func start(operation: String, site: String, front: Vector3) -> Vector3:
	if chosen_for != operation:
		return front
	for entry: Dictionary in options(site):
		if entry["id"] == chosen and entry.has("at") and open(entry, operation):
			return entry["at"]
	return front

# Which way he faces on arriving: toward the middle of the site.
static func heading(from: Vector3) -> float:
	return atan2(from.x, from.z)
