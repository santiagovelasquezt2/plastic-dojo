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
	# Match the contact-plane scale of the 720p takes without rotating the
	# camera or altering the world-space effect geometry.
	var pixels_per_height := 0.0
	match cue:
		&"hit", &"kick", &"punch":
			pixels_per_height = 245.0 - minf(age, 15) * 3.0
			# Center the impact over the flat part of the lane so the
			# foreground catches the flare. Clear the birds beside the tree.
			point = Vector3(-0.63, 0.412, 0)
		&"charge":
			pixels_per_height = 243.0
			point = Vector3(-0.56, 1.09, 0)
		&"firefly":
			pixels_per_height = 103.0
			# Keep the trail on the trunk, clear of the sky between branches.
			point = Vector3(0.14, 3.92, 0)
		&"guard", &"block":
			$Glade.free()
			var stage := preload("res://scenes/stages/ninja_hideout.tscn").instantiate()
			add_child(stage)
			camera = stage.get_node("Camera3D")
			camera.make_current()
			point = Vector3(3.1, 1.92, 2.5)
			pixels_per_height = 275.0
	if pixels_per_height > 0:
		var focal := 360.0 / tan(deg_to_rad(camera.fov * 0.5))
		camera.global_position = point + Vector3.BACK * FX.H * (focal / pixels_per_height + 0.14)
	var moving := cue in [&"guard", &"charge", &"palm", &"lightning_ball", &"chi_aura", &"firefly"]
	if cue == &"lightning_arc":
		vfx.lightning_arc(point - Vector3.RIGHT, point + Vector3.RIGHT)
	elif not moving:
		vfx.trigger(cue, point)
	for i in range(age + 1):
		if moving:
			var offset := Vector3.ZERO
			if cue == &"firefly":
				var lag := float(age - i)
				offset = Vector3(-0.058 * lag + 0.0014 * lag * lag, -0.094 * lag, 0)
			elif cue == &"lightning_ball":
				offset.x = 0.6 + (i - age) * 9.0 / 60
			vfx.track(cue, point + offset * FX.H, self)
		vfx.advance(1.0 / 60)
	if vfx.mesh.get_surface_count() == 0:
		push_error("No visible effect for %s at frame %d" % [cue, age])
