class_name ComboTree
extends RefCounted
## Reference Plastic Dojo (console) 6-combo prefix tree over Punch (P / Square)
## and Kick (K / Triangle), plus footage-measured buffer constants (CB-1, CB-3).
##
## Reference cadence measured in research/motion/combo_strings/study.md and local
## reference strips (8KPS4mBRsH4: 18/20 F60, KYnpr34hca0: 22/16/20 F60,
## rACwTMDssIE: 17/20 F60). Mean inter-contact gap: ~19 F60 (~317 ms).
## Recoil/replant lead-in before next drive: 4-6 F60 (8KPS4mBRsH4 f5448->5451,
## f5458->5460).

## Input history ring size in entries (~1 s at 60 Hz).
const BUFFER_CAPACITY := 60
## Pre-link acceptance window measured from reference recoil/replant lead-in (F60).
const PRE_WINDOW_F60 := 6.0
## Post-move chain window shortened from 11 F60 to match reference beat (F60).
const POST_WINDOW_F60 := 6.0
## Pressing >= 3 attack inputs inside one ~18-22 F60 link (> ~9 Hz) counts as
## mashing and breaks the string, matching Bahamut's "連打容易斷招" rule.
## Two inputs still allow deliberate last-press-wins branch correction (P -> K).
const MASH_MAX_PRESSES_PER_LINK := 3
## Two or more expired premature presses before the pre-window also break it.
const MASH_MAX_EXPIRED_EARLY := 2

const NAMES: Array[String] = [
	"Plastic Fist",
	"Plastic Ram",
	"Back Kick",
	"Lob Kick",
	"Side Kick",
	"Uppercut",
]


class CancelEdge extends Resource:
	var button: StringName
	var target_id: StringName
	var link_end: int
	var pre_window: float
	var post_window: float
	var requires_hit: bool

	static func make(p_button: StringName, p_target: StringName, p_link_end: int,
			p_pre := PRE_WINDOW_F60, p_post := POST_WINDOW_F60, p_hit := true) -> CancelEdge:
		var e := CancelEdge.new()
		e.button = p_button
		e.target_id = p_target
		e.link_end = p_link_end
		e.pre_window = p_pre
		e.post_window = p_post
		e.requires_hit = p_hit
		return e


class MoveData extends Resource:
	var id: StringName
	var display_name: String = ""
	var button: StringName
	var step: int = 0
	var is_finisher: bool = false
	var rear: bool = false
	var clip_tick: int = 0
	var startup: int = 5
	var active: int = 8
	var duration: int = 20
	var damage: int = 6
	## Launch vector in units of H (1.70 m): x = away from attacker, y = up.
	var launch: Vector2 = Vector2(1.6, 1.28)
	## Matches ActiveRagdollFighter.HitTier: 0=LIGHT, 1=HEAVY_STAGGER, 2=LAUNCH.
	var tier: int = 0
	var finisher_style: StringName = &""
	var edges: Dictionary[StringName, CancelEdge] = {}

	func window() -> Vector3i:
		return Vector3i(startup, active, maxi(0, duration - startup - active))

	func edge_for(p_button: StringName) -> CancelEdge:
		return edges.get(p_button, null)


static var _nodes: Dictionary[StringName, MoveData] = {}


static func _make_node(id: StringName, button: StringName, step: int, rear: bool,
		clip_tick: int, startup: int, active: int, duration: int, damage: int,
		launch: Vector2, tier: int, display_name := "", style: StringName = &"") -> MoveData:
	var m := MoveData.new()
	m.id = id
	m.button = button
	m.step = step
	m.rear = rear
	m.clip_tick = clip_tick
	m.startup = startup
	m.active = active
	m.duration = duration
	m.damage = damage
	m.launch = launch
	m.tier = tier
	m.display_name = display_name
	m.is_finisher = not display_name.is_empty()
	m.finisher_style = style
	return m


static func nodes() -> Dictionary[StringName, MoveData]:
	if not _nodes.is_empty():
		return _nodes
	# Punch-led branch (launchers / high air payoffs).
	var p := _make_node(&"P", &"punch", 0, false, 0, 5, 8, 22, 6, Vector2(1.6, 1.28), 0)
	var pp := _make_node(&"PP", &"punch", 1, true, 24, 2, 8, 20, 6, Vector2(1.9, 1.35), 1)
	var pk := _make_node(&"PK", &"kick", 1, true, 137, 4, 8, 32, 12, Vector2(2.0, 6.8), 2,
		"Lob Kick", &"lob_kick")
	var ppp := _make_node(&"PPP", &"punch", 2, false, 42, 4, 8, 35, 12, Vector2(2.4, 6.4), 2,
		"Uppercut", &"uppercut")
	var ppk := _make_node(&"PPK", &"kick", 2, false, 137, 3, 10, 33, 12, Vector2(5.8, 5.2), 2,
		"Side Kick", &"side_kick")

	# Kick-led branch (knock-away / push-back enders).
	var k := _make_node(&"K", &"kick", 0, false, 77, 7, 4, 20, 8, Vector2(1.8, 1.15), 0)
	var kp := _make_node(&"KP", &"punch", 1, true, 24, 4, 8, 28, 12, Vector2(5.2, 2.2), 2,
		"Plastic Fist", &"plastic_fist")
	var kk := _make_node(&"KK", &"kick", 1, true, 97, 5, 10, 20, 8, Vector2(2.4, 1.2), 1)
	var kkp := _make_node(&"KKP", &"punch", 2, false, 42, 5, 9, 34, 14, Vector2(6.8, 2.6), 2,
		"Plastic Ram", &"plastic_ram")
	var kkk := _make_node(&"KKK", &"kick", 2, false, 117, 3, 10, 33, 12, Vector2(5.4, 3.6), 2,
		"Back Kick", &"back_kick")

	# Cancel edges (measured reference 16-22 F60 inter-contact cadence).
	p.edges[&"punch"] = CancelEdge.make(&"punch", &"PP", 22)
	p.edges[&"kick"] = CancelEdge.make(&"kick", &"PK", 16)
	pp.edges[&"punch"] = CancelEdge.make(&"punch", &"PPP", 20)
	pp.edges[&"kick"] = CancelEdge.make(&"kick", &"PPK", 20)

	k.edges[&"punch"] = CancelEdge.make(&"punch", &"KP", 20)
	k.edges[&"kick"] = CancelEdge.make(&"kick", &"KK", 20)
	kk.edges[&"punch"] = CancelEdge.make(&"punch", &"KKP", 20)
	kk.edges[&"kick"] = CancelEdge.make(&"kick", &"KKK", 20)

	for m: MoveData in [p, pp, pk, ppp, ppk, k, kp, kk, kkp, kkk]:
		_nodes[m.id] = m
	return _nodes


static func get_move(id: StringName) -> MoveData:
	return nodes().get(id, null)


static func opener(button: StringName) -> MoveData:
	return get_move(&"K" if button == &"kick" else &"P")


static func max_link_end(node: MoveData) -> int:
	if node == null or node.edges.is_empty():
		return 0
	var best := 0
	for e: CancelEdge in node.edges.values():
		best = maxi(best, e.link_end)
	return best
