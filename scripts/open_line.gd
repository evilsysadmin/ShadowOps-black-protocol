extends "res://scripts/archive.gd"
# OPEN LINE: the archive again, to leave something behind rather than take it.

# Under the near edge of the table in the reading room.
const SPOT := Vector3(11.4, 0.95, -3.7)

func _init() -> void:
	job_id = "open_line"
	objective_at = SPOT
