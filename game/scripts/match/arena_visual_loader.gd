class_name ArenaVisualLoader
extends Node3D

const ARENA_GLB_PATH := "res://assets/models/arena/lantern_cliff_courtyard.glb"
const ARENA_ENV_PATH := "res://scenes/arena/arena_environment.tres"


func _ready() -> void:
	_try_load_arena_glb()
	_try_apply_environment()


func _try_load_arena_glb() -> void:
	if not ResourceLoader.exists(ARENA_GLB_PATH):
		return
	var packed := load(ARENA_GLB_PATH) as PackedScene
	if packed == null:
		return
	var visual_instance := packed.instantiate()
	if visual_instance == null:
		return
	visual_instance.name = "ArenaModel"
	add_child(visual_instance)
	for beam in get_node("Collision").get_children():
		if beam.is_in_group("swing_beam"):
			var charm := preload("res://scripts/match/beam_charm.gd").new()
			charm.position = Vector3(0, -0.12, -0.84)
			beam.add_child(charm)

	var fallback := get_node_or_null("FallbackVisuals") as Node3D
	if fallback != null:
		fallback.visible = false


func _try_apply_environment() -> void:
	if not ResourceLoader.exists(ARENA_ENV_PATH):
		return
	var env := load(ARENA_ENV_PATH) as Environment
	if env == null:
		return
	var world_env := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null:
		world_env.environment = env
