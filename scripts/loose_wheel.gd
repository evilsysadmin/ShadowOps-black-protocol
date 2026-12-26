extends "res://scripts/docks.gd"
# LOOSE WHEEL: the pier again, for the foreman's saloon outside the admin block.

# Beside its near front wheel.
const SPOT := Vector3(-43.75, 0.55, 13.6)

func _init() -> void:
	job_id = "loose_wheel"
	objective_at = SPOT
