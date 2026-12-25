extends Node3D
## Frozen capture for tools/render_shot.gd. VFX_CUE selects a trigger or
## tracked effect. VFX_FRAME is its zero-based age in 60 Hz frames.
## Example: VFX_CUE=ko VFX_FRAME=28, or VFX_CUE=firefly VFX_FRAME=18.
## A kind in FX.TRACKED gets a moving source. A kind in FX.TWO_POINT gets a
## start and an end: the two weapon trails follow a swing, and throw_trail
## and fire_trail follow a thrown object.

const FX := preload("res://scripts/vfx/combat_vfx.gd")
# Swing in one frame (10.8 rad/s). weapon_prop.gd leaves a staff trail above
# 6 rad/s and a nunchaku trail above 5 m/s at the free handle.
const SWING_STEP := 0.18
# The trail points of weapon_prop.gd, as distances from the swing centre: a
# staff cap, the centre of the free nunchaku handle and its far end.
const STAFF_CAP := 1.32
const WHIP_LINK := 0.75
const WHIP_TIP := 1.04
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
	var moving := cue in FX.TRACKED
	var swing: Node3D
	if cue in [&"staff_trail", &"whip_trail"]:
		# Stand-ins for the weapon: the held body, and the staff shape (the
		# source of the second cap) or the free handle (the nunchaku blur link).
		swing = Node3D.new()
		add_child(swing)
		swing.global_position = point
		var part := Node3D.new()
		part.name = "Collision" if cue == &"staff_trail" else "FreeHandle"
		swing.add_child(part)
		# track() draws a smear from the second point of a source. Give the
		# first point here, so that frame 0 shows the first smear.
		_track_swing(cue, point, swing, age + 1)
	if cue == &"lightning_arc":
		vfx.lightning_arc(point - Vector3.RIGHT, point + Vector3.RIGHT)
	elif not moving and cue not in FX.TWO_POINT:
		vfx.trigger(cue, point)
	for i in range(age + 1):
		if cue in [&"throw_trail", &"fire_trail"]:
			# A thrown object leaves one segment per frame.
			var from := point + Vector3.RIGHT * _thrown(i - 1, age) * FX.H
			var to := point + Vector3.RIGHT * _thrown(i, age) * FX.H
			if cue == &"throw_trail":
				vfx.throw_trail(from, to)
			else:
				vfx.fire_trail(from, to)
		elif swing:
			_track_swing(cue, point, swing, age - i)
		elif moving:
			var offset := Vector3.ZERO
			if cue == &"firefly":
				var lag := float(age - i)
				offset = Vector3(-0.058 * lag + 0.0014 * lag * lag, -0.094 * lag, 0)
			elif cue == &"lightning_ball":
				offset.x = _thrown(i, age)
			vfx.track(cue, point + offset * FX.H, self)
		vfx.advance(1.0 / 60)
	if vfx.mesh.get_surface_count() == 0:
		push_error("No visible effect for %s at frame %d" % [cue, age])


## Position of a thrown object on frame `i`, in units of H from the effect
## point. It moves right at 9 H per second (15.3 m/s; weapon_prop.gd throws
## a fish at 14.6 m/s and a pot at 16.75 m/s) and is 0.6 H past the point on
## the capture frame.
func _thrown(i: int, age: int) -> float:
	return 0.6 + (i - age) * 9.0 / 60


## One tick of a weapon swing about `centre`, `lag` frames before the capture.
func _track_swing(cue: StringName, centre: Vector3, swing: Node3D, lag: int) -> void:
	var arm := Vector3.RIGHT.rotated(Vector3.BACK, -SWING_STEP * lag)
	if cue == &"staff_trail":
		# The two caps. The blur of each cap points to the staff centre.
		vfx.track(cue, centre + arm * STAFF_CAP, swing)
		vfx.track(cue, centre - arm * STAFF_CAP, swing.get_node("Collision"))
	else:
		# The far end of the free handle. The blur points to the handle centre.
		var handle: Node3D = swing.get_node("FreeHandle")
		handle.global_position = centre + arm * WHIP_LINK
		vfx.track(cue, centre + arm * WHIP_TIP, swing)
