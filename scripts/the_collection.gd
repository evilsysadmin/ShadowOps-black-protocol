extends "res://scripts/opener.gd"

const Operations = preload("res://scripts/operation_catalog.gd")

func operation() -> String:
	return Operations.COLLECTION

func map_path() -> String:
	return "res://data/maps/garage.json"
