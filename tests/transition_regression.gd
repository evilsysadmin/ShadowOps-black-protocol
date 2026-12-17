extends Node
# Runs the real scene changes: into a level, then a retry after a failure.
# Needs the isolated smoke runner, like the campaign regression.

func _ready() -> void:
	var root := OS.get_environment("BLACK_PROTOCOL_SMOKE_ROOT")
	var save_path := ProjectSettings.globalize_path("user://campaign.cfg").simplify_path()
	if root.is_empty() or not save_path.begins_with(root.simplify_path() + "/"):
		printerr("Transition regression requires the isolated smoke runner.")
		get_tree().quit(2)
		return
	# This scene is replaced by the first change, so the driver lives on the root.
	var driver := Node.new()
	driver.set_script(load("res://tests/transition_driver.gd"))
	get_tree().root.add_child.call_deferred(driver)
