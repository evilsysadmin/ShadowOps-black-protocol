extends "res://scripts/archive.gd"
# A side job off the board, on this ground.

const JobSite = preload("res://scripts/job_site.gd")

func _init() -> void:
	JobSite.dress(self)

func populate() -> void:
	JobSite.populate(self)
