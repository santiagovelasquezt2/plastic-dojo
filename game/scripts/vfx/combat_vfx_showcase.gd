extends Node3D
## Frozen capture for tools/render_shot.gd. VFX_CUE selects a trigger or
## tracked effect. VFX_FRAME is its zero-based age in 60 Hz frames.
## Example: VFX_CUE=ko VFX_FRAME=28, or VFX_CUE=firefly VFX_FRAME=18.

const FX := preload("res://scripts/vfx/combat_vfx.gd")
@onready var vfx: FX = $CombatVFX


func _ready() -> void:
	var cue := StringName(OS.get_environment("VFX_CUE"))
	if cue == &"":
		cue = &"hit"
	var age := 4
	if OS.has_environment("VFX_FRAME"):
		age = clampi(OS.get_environment("VFX_FRAME").to_int(), 0, 180)
	vfx.set_physics_process(false)
	vfx.audio.volume_db = -60
	var camera: Camera3D = $Glade/Camera3D
	camera.position = Vector3(0, 0.66, 3.57)
	var point := Vector3.UP * FX.H * 0.66
	if cue in [&"slam", &"dust"]:
		point = Vector3.ZERO
	if cue == &"ko":
		camera.position = Vector3(0, 1.25, 8.7)
		point = Vector3.UP * FX.H * 1.25
	var moving := cue in [&"charge", &"palm", &"lightning_ball", &"chi_aura", &"firefly"]
	if cue == &"lightning_arc":
		vfx.lightning_arc(point - Vector3.RIGHT, point + Vector3.RIGHT)
	elif not moving:
		vfx.trigger(cue, point)
	for i in range(age + 1):
		if moving:
			var offset := Vector3.ZERO
			if cue == &"firefly":
				offset = Vector3(0.6, 0.28, 0) + Vector3(0.91, 0.41, 0) * (i - age) * 7.0 / 60
			elif cue == &"lightning_ball":
				offset.x = 0.6 + (i - age) * 9.0 / 60
			vfx.track(cue, point + offset * FX.H, self)
		vfx.advance(1.0 / 60)
	if vfx.mesh.get_surface_count() == 0:
		push_error("No visible effect for %s at frame %d" % [cue, age])
