extends RefCounted
# Try any job without touching the game being played: its files are copied aside
# first and put back on the way out, even if the tab was closed in between.

const SaveSlots = preload("res://scripts/save_slots.gd")
const BACKUP := "user://practice_backup/"
# Written once the copy is whole; without it there is nothing to put back.
const MARKER := "user://practice_backup/marker"

static var active := false

static func pending() -> bool:
	return FileAccess.file_exists(MARKER)

static func begin() -> bool:
	if not end() or not SaveSlots.mirror("user://", BACKUP):
		return false
	var marker := FileAccess.open(MARKER, FileAccess.WRITE)
	if marker == null:
		return false
	marker.close()
	active = true
	return true

# Safe to call at any time: with nothing set aside it does nothing.
static func end() -> bool:
	if pending():
		if not SaveSlots.mirror(BACKUP, "user://") or DirAccess.remove_absolute(MARKER) != OK:
			return false
		SaveSlots.reload()
	active = false
	return true
