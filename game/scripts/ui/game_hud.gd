class_name GameHUD
extends Control

var _camera: Camera3D = null
var _snapshot: Dictionary = {}
var _lag_hp: Dictionary = {}
var _popups: Array[Dictionary] = []
var _status_text: String = ""
var _status_timer: float = 0.0
var _font: Font = null
var _backing := StyleBoxFlat.new()
const INK := Color("25182a")
const PAPER := Color("fff3cf")


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_backing.bg_color = Color("231929f5")
	_backing.border_color = Color("ffdf9e")
	_backing.set_border_width_all(2)
	_backing.set_corner_radius_all(12)
	_backing.shadow_color = Color("30172acc")
	_backing.shadow_size = 2
	_backing.shadow_offset = Vector2(0, 4)


func set_camera(cam: Camera3D) -> void:
	_camera = cam


func apply_snapshot(snapshot: Dictionary) -> void:
	if not bool(snapshot.get("active", false)):
		_popups.clear()
		_lag_hp.clear()
		_status_text = ""
	if snapshot.get("mode", "") == "drill" and snapshot.get("active", false):
		_status_text = snapshot.get("hint", "")
		_status_timer = 0.3
	_snapshot = snapshot
	var panels: Array = snapshot.get("panels", [])
	for p in panels:
		var pid: int = int(p.get("player_id", 0))
		var hp: float = float(p.get("hp", 100.0))
		if not _lag_hp.has(pid):
			_lag_hp[pid] = hp
	queue_redraw()


func add_combo_popup(world_pos: Vector3, combo_count: int, color: Color) -> void:
	_popups.append({
		"world_pos": world_pos,
		"text": "%dx!" % combo_count,
		"color": color,
		"age": 0.0,
		"duration": 1.05,
	})


func show_status(text: String) -> void:
	_status_text = text
	_status_timer = 2.2
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return

	var panels: Array = _snapshot.get("panels", [])
	for p in panels:
		var pid: int = int(p.get("player_id", 0))
		var target_hp: float = float(p.get("hp", 100.0))
		var cur_lag: float = float(_lag_hp.get(pid, target_hp))
		if cur_lag > target_hp:
			_lag_hp[pid] = maxf(target_hp, cur_lag - delta * 34.0)
		else:
			_lag_hp[pid] = target_hp

	var kept: Array[Dictionary] = []
	for pop in _popups:
		pop["age"] = float(pop["age"]) + delta
		if float(pop["age"]) < float(pop["duration"]):
			kept.append(pop)
	_popups = kept

	if _status_timer > 0.0:
		_status_timer = maxf(0.0, _status_timer - delta)
		if _status_timer <= 0.0:
			_status_text = ""

	queue_redraw()


func _draw() -> void:
	if not bool(_snapshot.get("active", false)):
		return

	var size_v := get_rect().size
	var panels: Array = _snapshot.get("panels", [])
	_draw_player_panels(size_v, panels)
	_draw_overhead_markers(panels)
	_draw_combo_popups()

	if String(_snapshot.get("mode", "")) == "sandbox":
		_draw_sandbox_strip(size_v)
	else:
		_draw_timer(size_v)

	if not _status_text.is_empty():
		_draw_status_banner(size_v)


func _draw_player_panels(view_size: Vector2, panels: Array) -> void:
	var count := panels.size()
	if count == 0:
		return

	var panel_w := 356.0
	var panel_h := 98.0
	var gap := 26.0
	var total_w := float(count) * panel_w + float(maxi(0, count - 1)) * gap
	var start_x := (view_size.x - total_w) * 0.5
	var top_y := roundf(view_size.y * 0.05) + 6.0

	for i in range(count):
		var p: Dictionary = panels[i]
		var px := start_x + float(i) * (panel_w + gap)
		var rect := Rect2(px, top_y, panel_w, panel_h)
		var p_color: Color = Color(p.get("color", Color.WHITE))
		var pid: int = int(p.get("player_id", i))
		var label_str: String = String(p.get("label", "P%d" % (i + 1)))
		var is_ai: bool = bool(p.get("is_ai", false))
		var hp: float = clampf(float(p.get("hp", 100.0)), 0.0, 100.0)
		var max_hp: float = maxf(1.0, float(p.get("max_hp", 100.0)))
		var lag_hp: float = clampf(float(_lag_hp.get(pid, hp)), hp, max_hp)
		var chi_val: float = clampf(float(p.get("chi", 0.0)), 0.0, 5.0)
		var score_val: int = int(p.get("score", 0))
		var is_leader: bool = bool(p.get("is_leader", false))

		draw_style_box(_backing, rect)
		var tag := "%s (CPU)" % label_str if is_ai else label_str
		var paired: bool = _snapshot.get("pairs", false)
		if paired:
			tag = ("RED  " if p.team == 0 else "BLUE  ") + tag
			draw_rect(Rect2(px + 14, top_y + 36, panel_w - 28, 4), p_color)
		draw_string(_font, Vector2(px + 16, top_y + 30), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, p_color.lightened(0.25))
		var show_score := not paired or i == 0 or i == count - 1
		if show_score:
			draw_string(_font, Vector2(px + 14, top_y + 31), str(score_val), HORIZONTAL_ALIGNMENT_RIGHT, panel_w - 30, 28, PAPER)
		if is_leader and show_score:
			var score_width := _font.get_string_size(str(score_val), HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
			_draw_crown(Vector2(px + panel_w - 40 - score_width, top_y + 21))

		# White-bordered HP bar with lagging dark damage bar and yellow->orange->red fill.
		var bar_rect := Rect2(px + 14.0, top_y + 40.0, panel_w - 28.0, 18.0)
		draw_rect(bar_rect, Color(0.14, 0.11, 0.10, 0.95), true)

		var lag_ratio := lag_hp / max_hp
		if lag_ratio > 0.001:
			draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * lag_ratio, bar_rect.size.y)), Color(0.45, 0.12, 0.08, 0.92), true)

		var hp_ratio := hp / max_hp
		if hp_ratio > 0.001:
			var hp_col := _hp_color(hp_ratio)
			draw_rect(Rect2(bar_rect.position, Vector2(bar_rect.size.x * hp_ratio, bar_rect.size.y)), hp_col, true)

		draw_rect(bar_rect, Color(0.98, 0.98, 0.98, 1.0), false, 2.0)

		# 5 circular Chi orb slots.
		var orb_y := top_y + 77.0
		var orb_r := 9.5
		for orb_idx in range(5):
			var ox := px + 26.0 + float(orb_idx) * 28.0
			var fill_amount := clampf(chi_val - float(orb_idx), 0.0, 1.0)
			draw_circle(Vector2(ox, orb_y), orb_r, Color(0.08, 0.14, 0.24, 0.88))
			if fill_amount > 0.02:
				var orb_col := Color(0.24, 0.72, 1.0, 1.0) if fill_amount >= 0.99 else Color(0.18, 0.50, 0.86, 0.85)
				draw_circle(Vector2(ox, orb_y), (orb_r - 1.5) * sqrt(fill_amount), orb_col)
				if fill_amount > 0.65:
					draw_circle(Vector2(ox - 2.5, orb_y - 3), 2.2, Color("cdf6ff"), true, -1, true)
			draw_arc(Vector2(ox, orb_y), orb_r, 0.0, TAU, 20, Color(0.95, 0.97, 1.0, 0.92), 1.8, true)


func _draw_crown(center: Vector2) -> void:
	var pts := PackedVector2Array([
		center + Vector2(-12.0, 7.0),
		center + Vector2(-14.0, -5.0),
		center + Vector2(-6.0, 0.0),
		center + Vector2(0.0, -9.0),
		center + Vector2(6.0, 0.0),
		center + Vector2(14.0, -5.0),
		center + Vector2(12.0, 7.0),
	])
	draw_colored_polygon(pts, Color(0.99, 0.80, 0.16, 1.0))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[4], pts[5], pts[6], pts[0]]), Color(0.28, 0.16, 0.02, 1.0), 1.6, true)


func _draw_overhead_markers(panels: Array) -> void:
	if _camera == null:
		return
	var occupied: Array[Vector2] = []
	var faces: Array[Vector2] = []
	var radii: Array[float] = []
	var tips: Array[Vector2] = []
	var players: Array[Dictionary] = []
	for p in panels:
		if not bool(p.get("is_alive", true)):
			continue
		# Stats update at 20 Hz. Sample the interpolated head on every rendered frame.
		var fighter: Variant = p.get("fighter")
		var head_pos: Vector3 = p.get("head_pos", Vector3.ZERO)
		if is_instance_valid(fighter) and fighter.has_method("get_head_position"):
			head_pos = fighter.get_head_position()
		if _camera.is_position_behind(head_pos):
			continue
		var face := head_pos - Vector3.UP * 0.37
		var projected := _camera.unproject_position(face)
		faces.append(projected)
		radii.append(projected.distance_to(_camera.unproject_position(face + Vector3.RIGHT * 0.20)))
		tips.append(_camera.unproject_position(head_pos).round() + Vector2.UP * 8)
		players.append(p)
	for i in players.size():
		var p := players[i]
		var tip := tips[i]
		var col: Color = p.get("color", Color.WHITE)
		var center := _marker_center(tip, occupied, faces, radii)
		occupied.append(center)
		var direction := (tip - center).normalized()
		var tangent := direction.orthogonal() * 12
		var base := center + direction * 10
		draw_colored_polygon(PackedVector2Array([base - tangent, base + tangent, center + direction * 26]), INK)
		draw_circle(center, 20, INK, true, -1, true)
		draw_circle(center, 16, col.lightened(0.28), true, -1, true)
		var number := str(int(p.get("player_id", 0)) + 1)
		draw_string(_font, center + Vector2(-16, 8), number, HORIZONTAL_ALIGNMENT_CENTER, 32, 23, INK)


func _marker_center(tip: Vector2, occupied: Array[Vector2],
		faces: Array[Vector2] = [], radii: Array[float] = []) -> Vector2:
	# Place in player order so two coincident heads never exchange identities.
	# Check either side of each occupied tag, keeping the pointer inside overscan.
	var inset := size * 0.05
	var top := 136 if _status_text.is_empty() else 194
	var desired := (tip + Vector2.UP * 26).clamp(inset + Vector2(28, top), size - inset - Vector2(28, 100))
	var best := desired
	var distance := INF
	var candidates := [desired.x]
	for other in occupied:
		candidates.append(other.x - 46)
		candidates.append(other.x + 46)
	# Include both ends of the horizontal interval blocked by each face.
	# The arrow may point sideways, so reserve its entire 26 px radius.
	for i in faces.size():
		var radius := radii[i] + 27.0
		var dy := absf(faces[i].y - desired.y)
		if dy < radius:
			var dx := sqrt(radius * radius - dy * dy)
			candidates.append(faces[i].x - dx)
			candidates.append(faces[i].x + dx)
	for x: float in candidates:
		if x < inset.x + 28 or x > size.x - inset.x - 28:
			continue
		var candidate := Vector2(x, desired.y)
		var free := true
		for other in occupied:
			if candidate.distance_squared_to(other) < 45 * 45:
				free = false
				break
		for i in faces.size():
			if candidate.distance_to(faces[i]) < radii[i] + 26.0:
				free = false
				break
		if free and absf(x - desired.x) < distance:
			best = candidate
			distance = absf(x - desired.x)
	return best


func _draw_timer(view_size: Vector2) -> void:
	var secs := int(ceil(maxf(0.0, float(_snapshot.get("time_remaining", 0.0)))))
	var time_text := "%02d:%02d" % [secs / 60, secs % 60]
	var text_col := Color("ff6242") if secs <= 15 else PAPER
	var width := _font.get_string_size(time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	var origin := Vector2(roundf((view_size.x - width) * 0.5), view_size.y * 0.95 - 24)
	draw_style_box(_backing, Rect2(origin - Vector2(22, 46), Vector2(width + 44, 60)))
	var mode: String = MatchManager.MODE_NAMES.get(_snapshot.get("mode", ""), "")
	if not mode.is_empty():
		var span := _font.get_string_size(mode, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		_draw_outlined_text(Vector2((view_size.x - span) / 2, origin.y - 54), mode, 24, PAPER)
	draw_string(_font, origin, time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, text_col)


func _draw_combo_popups() -> void:
	if _camera == null:
		return
	for pop in _popups:
		var world_pos: Vector3 = pop["world_pos"]
		if _camera.is_position_behind(world_pos):
			continue
		var age: float = float(pop["age"])
		var dur: float = float(pop["duration"])
		var t := clampf(age / dur, 0.0, 1.0)
		var screen_pos := _camera.unproject_position(world_pos) + Vector2(0.0, -54.0 * t)
		var width := _font.get_string_size(String(pop["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x
		screen_pos = screen_pos.clamp(size * 0.05 + Vector2(8, 156), size * 0.95 - Vector2(width + 8, 82))
		var col: Color = pop["color"]
		col.a = 1.0 - t * t
		_draw_outlined_text(screen_pos, String(pop["text"]), 38, col)


func _draw_sandbox_strip(view_size: Vector2) -> void:
	var keys := ["1", "2", "3", "4", "5", "R", "Esc"]
	var hints := ["Staff", "Nunchaku", "Shuriken", "Drop crate", "AI level", "Reset", "Pause"]
	var width := 156.0
	var advances: Array[float] = []
	for i in hints.size():
		var advance := _font.get_string_size(keys[i] + "  " + hints[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 24
		advances.append(advance)
		width += advance
	var origin := Vector2(roundf((view_size.x - width) * 0.5), view_size.y * 0.95 - 64)
	draw_style_box(_backing, Rect2(origin, Vector2(width, 56)))
	draw_string(_font, origin + Vector2(20, 36), "Sandbox", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffd051"))
	draw_line(origin + Vector2(138, 13), origin + Vector2(138, 43), Color("887468"), 2)
	var pen := origin + Vector2(156, 35)
	for i in hints.size():
		draw_string(_font, pen, keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("ffd051"))
		var offset := _font.get_string_size(keys[i] + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(_font, pen + Vector2.RIGHT * offset, hints[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, PAPER)
		pen.x += advances[i]


func _draw_status_banner(view_size: Vector2) -> void:
	var bw := _font.get_string_size(_status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 48
	var bh := 46.0
	var bx := (view_size.x - bw) * 0.5
	var by := view_size.y * 0.05 + 116.0
	draw_rect(Rect2(bx, by, bw, bh), Color(0.11, 0.08, 0.06, 0.88), true)
	draw_rect(Rect2(bx, by, bw, bh), Color(1.0, 0.84, 0.30, 0.95), false, 2.0)
	_draw_outlined_text(Vector2(bx + 24.0, by + 30.0), _status_text, 22, Color(1.0, 0.95, 0.78, 1.0))


func _hp_color(ratio: float) -> Color:
	if ratio >= 0.5:
		var t := (1.0 - ratio) * 2.0
		return Color(0.96, 0.84, 0.16, 1.0).lerp(Color(0.96, 0.52, 0.14, 1.0), t)
	var t2 := (0.5 - ratio) * 2.0
	return Color(0.96, 0.52, 0.14, 1.0).lerp(Color(0.88, 0.18, 0.14, 1.0), t2)


func _draw_outlined_text(pos: Vector2, text: String, font_size: int, color: Color) -> void:
	if _font == null:
		return
	draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(INK, color.a))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
