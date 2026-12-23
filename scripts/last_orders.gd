extends "res://scripts/casino.gd"
# LAST ORDERS: the Gilded Lily again, on the night its collector is marked. The
# house is the same; what is added is one man, his evening and his bodyguard.

const ContractTarget = preload("res://scripts/contract_target.gd")

# His evening, round and round. Each stop says where he stands and looks, and
# where he wants his man meanwhile: beside him at the bar, at the door for the
# lounge, well back with his eyes elsewhere at the pool and on the phone.
const ROUTINE := [
	{"at": Vector3(33.0, 0.05, -10.6), "face": Vector3(34.8, 1.0, -12.2), "seconds": 28.0, "act": "drink", "line": "Same again.", "guard_at": Vector3(30.8, 0.05, -10.2), "guard_face": Vector3(30.0, 1.0, 4.0)},
	{"at": Vector3(-16.0, 0.05, 6.0), "face": Vector3(-18.2, 1.0, 2.35), "seconds": 24.0, "act": "", "line": "Deal me out, I'm only watching.", "guard_at": Vector3(-16.0, 0.05, -1.6), "guard_face": Vector3(-16.0, 1.0, -9.0)},
	{"at": Vector3(-44.1, 0.05, -8.1), "face": Vector3(-56.0, 1.0, -8.1), "seconds": 34.0, "act": "smoke", "line": "Give me five minutes. Alone.", "guard_at": Vector3(-25.0, 0.05, 6.5), "guard_face": Vector3(-12.0, 1.0, 6.5)},
	{"at": Vector3(-30.0, 0.05, -24.0), "face": Vector3(-30.0, 1.0, -38.0), "seconds": 26.0, "act": "call", "line": "No, tonight. All of it, tonight.", "guard_at": Vector3(-24.0, 0.05, -17.0), "guard_face": Vector3(-14.0, 1.0, -17.0)},
]
# The driver's door of his limousine in the forecourt, where he bolts to.
const CAR := Vector3(18.7, 0.05, 21.0)
const LOOK := Color(0.74, 0.70, 0.58)

func _init() -> void:
	job_id = "last_orders"
	# There is nothing to pick up: the marker rides above the man himself.
	objective_at = ROUTINE[0]["at"]

func populate() -> void:
	var escort := LevelMap.guard({"name": "GuardEscort", "kind": "heavy", "rank": "veteran", "at": [30.8, 0.05, -10.2], "patrol": [[30.8, -10.2]]})
	escort.set_meta("escort", true)
	add_child(escort)
	var target := StaticBody3D.new()
	target.name = "NicoFerrant"
	target.set_script(ContractTarget)
	target.position = ROUTINE[0]["at"]
	target.set("uniform", LOOK)
	target.set("trousers", LOOK.darkened(0.12))
	target.set("look", "collector")
	target.set("greeting", "")
	target.set("routine", ROUTINE)
	target.set("car", CAR)
	target.set("escort", escort)
	add_child(target)
