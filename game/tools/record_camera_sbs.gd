extends SceneTree
## Live-ArenaCamera recorder for the reference-vs-ours camera comparison.
## Unlike record_gameplay_sbs.gd the camera is never scripted: every shot is a
## real Jolt scenario (heavy-kick launch, lateral throw, jump, bot brawl) that
## the production ArenaCamera tracks on its own. Each physics tick logs
## `[CAM] tick cx cy cz fov` plus fighter pelvis positions so
## game/tools/feel_camera_sbs.py can plot ours against the reference trace.
##
## Usage (visual):  play.sh --fixed-fps 60 --write-movie X.avi --quit-after N
##                    --script res://tools/record_camera_sbs.gd -- SHOT
## Usage (headless trace): same without --write-movie.
## SHOT is one of launch, throw, jump, brawl4.

const MATCH := preload("res://scenes/matches/glade_match.tscn")
const Arena := preload("res://scripts/matches/glade_match.gd")
const HitTier := ActiveRagdollFighter.HitTier

var arena: Arena
var shot := ""
var p1: ActiveRagdollFighter
var p2: ActiveRagdollFighter
var tick := 0
var hz := 60


func _initialize() -> void:
	root.size = Vector2i(640, 360)
	_setup.call_deferred()


func _setup() -> void:
	var args := OS.get_cmdline_user_args()
	shot = args[0] if args.size() > 0 else "launch"
	hz = Engine.physics_ticks_per_second
	seed(42)
	arena = MATCH.instantiate()
	arena.mode_name = "Deathmatch"
	if shot == "brawl4":
		arena.player_count = 4
		arena.bot_seed = 7
		arena.bot_seats.assign([0, 1, 2, 3])
		arena.bot_difficulty.assign([3, 3, 3, 3])
	root.add_child(arena)
	await physics_frame
	arena.camera.hold_opening = false
	if shot != "brawl4":
		p1 = arena.fighters[0]
		p2 = arena.fighters[1]
	physics_frame.connect(_drive)


func _t() -> float:
	return float(tick) / float(hz)


func _drive() -> void:
	var t := _t()
	match shot:
		"launch":
			_drive_launch(t)
		"throw":
			_drive_throw(t)
		"jump":
			_drive_jump(t)
	_log()
	tick += 1


func _gap() -> float:
	return p2.pelvis.global_position.x - p1.pelvis.global_position.x


# P1 closes to melee range, then lands a heavy kick that sends P2 across the
# stage. The reference Glade take (5bfIZyc1oE0) frames the same exchange.
func _drive_launch(t: float) -> void:
	if t < 0.4:
		return
	if absf(_gap()) > 1.15 and not p2.knocked_down and t < 4.0:
		p1.set_move(signf(_gap()), true)
		return
	p1.set_move(0)
	if p2.knocked_down:
		# One launch per take so the trace shows a single clean response.
		_launched_once = true
	if not p2.knocked_down and not _fired:
		_fired = true
		_hit_t = t
	var side := signf(_gap())
	if absf(_gap()) < 1.6 and not p2.knocked_down:
		# Let the fighter's own strike resolve: the heavy kick launches P2.
		p1.facing = int(side)
		if fmod(t - _hit_t, 0.55) < 0.02 and not _launched_once:
			p1.press(&"heavy_kick", Vector2(side, 0.0))


var _fired := false
var _launched_once := false
var _hit_t := 0.0
var _grabbed := false


# P1 grabs P2 at close range and throws them toward the far wall.
func _drive_throw(t: float) -> void:
	if t < 1.0:
		return
	if absf(_gap()) > 0.95 and not _grabbed and t < 4.0:
		p1.set_move(signf(_gap()), false)
		return
	p1.set_move(0)
	if not _grabbed:
		_grabbed = true
		_hit_t = t
		p1.press(&"grab", Vector2(signf(_gap()), 0))
	if _grabbed and t > _hit_t + 0.9 and not _fired:
		_fired = true
		p1.press(&"throw", Vector2(signf(_gap()) if absf(_gap()) > 0.1 else -1.0, .45))


# P1 jumps on the spot while P2 stands 2 m away (jump-tracking lag).
func _drive_jump(t: float) -> void:
	if t < 1.5:
		return
	if not _fired:
		_fired = true
		_hit_t = t
		p1.press(&"jump", Vector2(0, 1))


func _log() -> void:
	var c := arena.camera.global_position
	var line := "[CAM] %d %.4f %.4f %.4f %.2f" % [tick, c.x, c.y, c.z, arena.camera.fov]
	for f: ActiveRagdollFighter in arena.fighters:
		var p := f.pelvis.global_position
		line += " %.3f,%.3f,%d,%d" % [p.x, p.y, int(f.grounded), int(f.knocked_down)]
	print(line)
	var cam := arena.camera
	print("[DBG] %d zf=%.3f cz=%.3f lb=%.2f db=%.2f fx=%.3f fy=%.3f cy=%.3f" % [
			tick, cam._zoom_focus, cam._center.z, cam._launch_blend, cam._duel_blend,
			cam._focus.x, cam._focus.y, cam._center.y])
