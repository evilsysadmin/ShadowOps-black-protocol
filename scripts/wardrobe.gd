extends Node3D
# Spare staff jackets on a rail. Changing into one is free and takes a moment;
# it opens the rooms a waiter has business in (the map's "service" rectangles).

const Disguise = preload("res://scripts/disguise.gd")
const REACH := 1.7

# Set by the level: the map's "wardrobe" block.
var plan: Dictionary = {}

func rail() -> Vector3:
	var at: Array = plan.get("at", [0, 0, 0])
	return Vector3(at[0], at[1], at[2])

# What E would do here, and does it when asked.
func offer(player: Node3D, asked: bool) -> String:
	if plan.is_empty() or str((player.get("disguise") as Dictionary).get("kind", "")) == "waiter":
		return ""
	var gap := player.global_position - rail()
	if Vector2(gap.x, gap.z).length() > REACH:
		return ""
	if asked:
		player.call("wear_uniform", Disguise.waiter())
		return ""
	return "[E] Put on a waiter's jacket"
