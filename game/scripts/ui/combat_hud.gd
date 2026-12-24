extends Control
## Draw over the match. Player numbers are 1..4. Health is a fraction, Chi is 0..5.

const Overlay := preload("res://scripts/ui/controller_overlay.gd")
const Prompts := preload("res://scripts/ui/controller_prompts.gd")
const Glyphs := Prompts.Glyphs
@onready var pads: Prompts.Router = get_node("/root/Pads")
var controller: Overlay
var identifying := -1
const BASE := Vector2(1280, 720)
const TYPE := preload("res://scenes/ui/start.png")
const TRIM := preload("res://scenes/ui/details.png")
const ORBS := [[121, 151, 180, 210, 239], [428, 458, 487, 517, 546],
		[736, 765, 795, 824, 853], [1043, 1073, 1102, 1131, 1161]]
const POINTERS := [69, 376, 683, 990]
const BANNERS := {"Go!": Rect2(0, 40, 74, 70), "FIGHT!": Rect2(0, 120, 142, 70), "KO": Rect2(0, 200, 67, 70)}

@export_range(1, 4) var player_count := 4
@export var show_start := true
@export var timer_at_top := false
@export var countdown := false
@export var seconds_left := 179.0

var health := PackedFloat32Array([1, 1, 1, 1])
var displayed_health := health.duplicate()
var chi := PackedFloat32Array([1, 1, 1, 1])
var scores := PackedInt32Array([0, 0, 0, 0])
var teams: Array[int] = []
var external_clock := false
var compact_strip := false
var hide_timer := false
var survival_bar := false
var survival_fill := 0.0
var survival_counter := 0
var enemy_health := -1.0
var result := -1
var _result_age := 0.0
var _aperture: GradientTexture2D
var banner := ""
var _banner_age := 0.0
var _pulse := 0.0
var _hint_seconds := 4.0
var _bold := FontVariation.new()
var _markers := {}
var _marker_layout := {}
var _taunt_ticks := {}
var _combo_popups: Array[Dictionary] = []


func _ready() -> void:
	Prompts.TV.fit(self)
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = .46
	_bold.spacing_glyph = 2
	pads.prompts_changed.connect(queue_redraw)
	var host := get_node_or_null("../..")
	if host and "_pause" in host:
		controller = Overlay.new()
		add_child(controller)
		host.ready.connect(controller.bind.bind(host), CONNECT_ONE_SHOT)
	if show_start:
		show_banner("Go!")


func set_health(player: int, fraction: float) -> void:
	if player in range(1, 5) and is_finite(fraction):
		health[player - 1] = clampf(fraction, 0, 1)
		# Healing and respawns refill immediately. Damage leaves a darker trailing edge.
		displayed_health[player - 1] = maxf(health[player - 1], displayed_health[player - 1])


func set_chi(player: int, orbs: float) -> void:
	if player in range(1, 5) and is_finite(orbs):
		chi[player - 1] = clampf(orbs, 0, 5)


func set_score(player: int, score: int) -> void:
	if player in range(1, 5):
		scores[player - 1] = maxi(score, 0)


func set_timer(seconds: float) -> void:
	if is_finite(seconds):
		seconds_left = clampf(seconds, 0, 5999)


func timer_text() -> String:
	var total := floori(seconds_left)
	return "%02d:%02d" % [floori(total / 60.0), total % 60]


func show_banner(text: String = "Go!") -> void:
	if text == "GO!":
		text = "Go!"
	if BANNERS.has(text):
		banner = text
		_banner_age = 0


## Pass the pointer center in local Control coordinates or null to hide it.
func set_marker(player: int, center: Variant) -> void:
	if center == null:
		_markers.erase(player)
	elif player in range(1, 5) and center is Vector2 and center.is_finite():
		_markers[player] = center


func show_combo_name(label: String, screen_pos: Vector2) -> void:
	if label.is_empty() or not screen_pos.is_finite():
		return
	var design := (screen_pos / size * BASE).clamp(Vector2(140, 120), Vector2(1140, 620))
	_combo_popups.append({text = label + "!", pos = design, age = 0.0})
	if _combo_popups.size() > 6:
		_combo_popups.pop_front()
	queue_redraw()


func track_taunt(player: int, move: StringName, tick: float, dt: float) -> void:
	if move == &"taunt":
		_taunt_ticks[player] = tick
	elif move == &"" and dt > 0 and _taunt_ticks.get(player, 0) >= 55 and _taunt_ticks[player] < 70:
		_taunt_ticks[player] += dt * 60
	else:
		_taunt_ticks.erase(player)


func _taunt_notes(player: int, center: Vector2) -> void:
	var tick: float = _taunt_ticks[player]
	var fade := smoothstep(0, 5, tick) * (1 - smoothstep(59, 70, tick))
	var kind := Prompts.kind_for(pads, player - 1)
	var key := &"dpad_up" if player_count == 1 else &"l3"
	if kind == &"keyboard":
		key = &"solo_taunt" if player_count == 1 else (&"p2_taunt" if player == 2 else &"taunt")
	Glyphs.draw(self, kind, key, center + Vector2(0, -29), 25, Color(1, .94, .48, fade))
	for i in 3:
		var age := fposmod(tick / 30 + i / 3.0, 1.0)
		var side := -1 if i % 2 else 1
		var at := center + Vector2(side * (23 + 12 * age), 11 - 40 * age)
		var alpha := fade * sin(PI * age)
		for outline in [true, false]:
			var color := Color("593210") if outline else Color("ffeb55")
			color.a = alpha
			var top := at + Vector2(5, -17)
			draw_circle(at, 7 if outline else 5, color, true, -1, true)
			draw_polyline(PackedVector2Array([at + Vector2(3, 0), top, top + Vector2(7, 5)]),
					color, 7 if outline else 3.5, true)


func _process(delta: float) -> void:
	_hint_seconds = maxf(0, _hint_seconds - delta)
	_pulse = fmod(_pulse + delta * 6, TAU)
	if result >= 0:
		_result_age += delta
	if countdown and not external_clock:
		set_timer(seconds_left - delta)
	for i in 4:
		displayed_health[i] = move_toward(displayed_health[i], health[i], delta * 1.75)
	if not banner.is_empty():
		_banner_age += delta
		if _banner_age >= 1.0:
			banner = ""
	for i in range(_combo_popups.size() - 1, -1, -1):
		_combo_popups[i].age += delta
		if _combo_popups[i].age >= 0.85:
			_combo_popups.remove_at(i)
	queue_redraw()


func show_result(winner: int) -> void:
	result = winner
	_result_age = 0.0
	if winner > 0:
		# Tight dark iris matching console 23-winner.jpg so the yellow-and-black
		# starburst reads cleanly without distracting edge scenery.
		_aperture = GradientTexture2D.new()
		_aperture.fill = GradientTexture2D.FILL_RADIAL
		_aperture.fill_from = Vector2(.5, .49)
		_aperture.fill_to = Vector2(1, .49)
		_aperture.gradient = Gradient.new()
		_aperture.gradient.offsets = PackedFloat32Array([.24, .44, .62, .80, 1])
		_aperture.gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, .18),
			Color(0, 0, 0, .52), Color(0, 0, 0, .86), Color(0, 0, 0, .97)])
	if controller and controller.offer_rematch:
		controller.show_choices()
	banner = ""
	queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / BASE)
	if result >= 0:
		_draw_result()
		return
	_layout_markers()
	var best := 0
	var leader := -1
	for i in player_count:
		if scores[i] > best:
			best = scores[i]
			leader = i
		elif scores[i] == best and (teams.is_empty() or leader < 0 or teams[i] != teams[leader]):
			leader = -1
	for i in player_count:
		_draw_player(i, leader == i or (leader >= 0 and not teams.is_empty() and teams[i] == teams[leader]))
	if survival_bar:
		_draw_survival_bar()
	if enemy_health > 0:
		_enemy_bar()
	if not hide_timer and (seconds_left >= 8 or seconds_left <= 0 or not countdown or fmod(seconds_left, 1.0) < .58):
		var digits := timer_text()
		for i in 5:
			_digit(digits[i], [599, 622, 641, 663, 686][i], 30 if timer_at_top else 674)
	if controller and controller.pause and not controller.solo:
		_draw_seat_prompts()
	if not banner.is_empty():
		_draw_banner()
	for pop in _combo_popups:
		var t: float = pop.age / 0.85
		var alpha := 1.0 - smoothstep(0.55, 1.0, t)
		var pos: Vector2 = pop.pos + Vector2(0, -48.0 * smoothstep(0.0, 1.0, t))
		draw_string_outline(_bold, pos - Vector2(140, 0), pop.text, HORIZONTAL_ALIGNMENT_CENTER, 280, 26, 6, Color(0.14, 0.05, 0.02, alpha))
		draw_string(_bold, pos - Vector2(140, 0), pop.text, HORIZONTAL_ALIGNMENT_CENTER, 280, 26, Color(1.0, 0.9, 0.25, alpha))


func _stamp(texture: Texture2D, src: Rect2, center: Vector2, factor := 1.0, tint := Color.WHITE) -> void:
	var extent := src.size * factor
	draw_texture_rect_region(texture, Rect2(center - extent * .5, extent), src, tint)


func _digit(ch: String, x: int, y: int) -> void:
	var index := 10 if ch == ":" else ch.to_int()
	var width := 10 if index == 10 else (13 if index == 1 else 17)
	# Keep odd-sized digit cells aligned with pixels at the 720p design size.
	var glyph := Rect2(24 * index, 0, width, 18 if index == 10 else 25)
	var origin := (Vector2(x, y) - glyph.size * .5).round()
	draw_texture_rect_region(TYPE, Rect2(origin, glyph.size), glyph)


# Place the closest free column beside a crowded head. Work in 720p design
# units so changing the window scale does not change the seat ordering.
func _layout_markers() -> void:
	_marker_layout.clear()
	for i in player_count:
		var player := i + 1
		if not _markers.has(player):
			continue
		var point: Vector2 = Prompts.TV.projected(self, _markers[player])
		if player_count > 1:
			point = point.clamp(Vector2(40, 134), Vector2(1240, 664))
			point.x = _free_column(point)
		_marker_layout[player] = point


func _free_column(point: Vector2) -> float:
	# A nearest free position is either the requested one or one marker
	# width from an occupied centre, including stacks at either edge.
	var occupied: Array[float] = []
	var candidates: Array[float] = [point.x]
	for placed: Vector2 in _marker_layout.values():
		if absf(placed.y - point.y) < 46:
			occupied.append(placed.x)
			candidates.append(placed.x - 34)
			candidates.append(placed.x + 34)
	var best := INF
	for x in candidates:
		if x < 40 or x > 1240 or absf(x - point.x) >= absf(best - point.x):
			continue
		var free := true
		for other in occupied:
			if absf(other - x) < 32:
				free = false
				break
		if free:
			best = x
	return best


func _draw_player(i: int, leading: bool) -> void:
	var x: int = POINTERS[i]
	var pointer := Rect2(5 + 40 * i, 53, 30, 24)
	if compact_strip:
		_stamp(TRIM, pointer, Vector2(x + 14, 41), 1.7 if identifying == i else 1.0)
		if _marker_layout.has(i + 1):
			var center: Vector2 = _marker_layout[i + 1]
			_stamp(TRIM, pointer, center, .94, Color(1, 1, 1, .84))
		_stamp(TRIM, Rect2(0, 0, 158, 27), Vector2(x + 111, 39.5), 1.0)
		draw_set_transform(Vector2(0, -14.5) * size / BASE, 0, size / BASE)
		var bar_color := _health_color(health[i])
		if displayed_health[i] > health[i]:
			_fill(x + 39, displayed_health[i], bar_color.darkened(.28))
		_fill(x + 39, health[i], bar_color)
		draw_set_transform(Vector2.ZERO, 0, size / BASE)
		for j in 5:
			_draw_orb(Vector2(ORBS[i][j], 68), clampf(chi[i] - j, 0, 1))
		return
	var name_pos := Vector2(x + 35, 36)
	var label := "Player %d" % (i + 1)
	var body := 23 if pads.overscan == 0 else Prompts.TV.BODY
	draw_string(_bold, name_pos + Vector2(1, 2), label, HORIZONTAL_ALIGNMENT_LEFT, -1, body, Color(0.12, 0.06, 0.02, .47))
	draw_string(_bold, name_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, body, Color.WHITE)
	if not teams.is_empty():
		var red := teams[i] == 0
		var side := "Red" if red else "Blue"
		var ink := Color("ff5148") if red else Color("5e9dff")
		draw_string_outline(_bold, name_pos + Vector2(116, 0), side, HORIZONTAL_ALIGNMENT_LEFT, -1, Prompts.TV.BODY, 4, Color.BLACK)
		draw_string(_bold, name_pos + Vector2(116, 0), side, HORIZONTAL_ALIGNMENT_LEFT, -1, Prompts.TV.BODY, ink)
	if leading:
		_stamp(TRIM, Rect2(235, 23, 80, 80), Vector2(x + 14, 40))
	_stamp(TRIM, pointer, Vector2(x + 14, 55.5), 1.7 if identifying == i else 1.0)
	if _marker_layout.has(i + 1):
		var center: Vector2 = _marker_layout[i + 1]
		_stamp(TRIM, pointer, center, .94, Color(1, 1, 1, .84))
		if _taunt_ticks.has(i + 1):
			_taunt_notes(i + 1, center)
	_stamp(TRIM, Rect2(0, 0, 158, 27), Vector2(x + 111, 54), 1.0)
	var color := _health_color(health[i])
	if displayed_health[i] > health[i]:
		_fill(x + 39, displayed_health[i], color.darkened(.28))
	_fill(x + 39, health[i], color)
	var digits := str(scores[i])
	for j in digits.length():
		_digit(digits[j], x + 22 - 17 * (digits.length() - 1 - j), 84)
	for j in 5:
		_draw_orb(Vector2(ORBS[i][j], 83), clampf(chi[i] - j, 0, 1))


func _draw_survival_bar() -> void:
	draw_rect(Rect2(380, 31, 518, 17), Color("fffbd1"))
	draw_rect(Rect2(382, 33, 514, 13), Color("fb941a"))
	draw_rect(Rect2(382, 33, 514 * clampf(survival_fill, 0, 1), 13), Color("3065d0"))
	draw_rect(Rect2(382, 33, 514, 4), Color(1, 1, 1, .38))
	var fist_center := Vector2(896, 39)
	var bronze := Color("af6a46")
	for i in 5:
		var knuckle := fist_center + Vector2(-9 + i * 6, -5 + i)
		if i == 4:
			knuckle = fist_center + Vector2(-4, 6)
		var r := 8.0 if i == 4 else 6.5 - i * 0.4
		draw_circle(knuckle, r + 1.0, Color.WHITE, true, -1, true)
		draw_circle(knuckle, r, bronze.darkened(.66), true, -1, true)
		draw_circle(knuckle - Vector2(0, r * .25), r * .73, bronze, true, -1, true)
		draw_circle(knuckle - Vector2(r * .2, r * .54), r * .33, bronze.lightened(.76))
	var digits := str(survival_counter)
	for i in digits.length():
		_digit(digits[i], 929 + 17 * i, 40)


func _enemy_bar() -> void:
	if _markers.has(2) and enemy_health > 0:
		var pos: Vector2 = Prompts.TV.projected(self, _markers[2]) - Vector2(30, 0)
		draw_rect(Rect2(pos, Vector2(60, 11)), Color("230f12"))
		draw_rect(Rect2(pos + Vector2(3, 3), Vector2(54 * clampf(enemy_health, 0, 1), 5)), Color("e31730"))


func _health_color(amount: float) -> Color:
	# Interpolate the capture samples. The actual game thresholds are unknown.
	var stops := [0.0, .15, .514, .72, .85, 1.0]
	var colors := ["ed1506", "ed1506", "ffa01f", "ffc01a", "ffd711", "fff90c"]
	for i in range(1, stops.size()):
		if amount <= stops[i]:
			return Color(colors[i - 1]).lerp(Color(colors[i]), inverse_lerp(stops[i - 1], stops[i], amount))
	return Color("fff90c")


func _fill(x: float, amount: float, color: Color) -> void:
	if amount <= 0:
		return
	var width := 144 * amount
	draw_texture_rect_region(TRIM, Rect2(x, 46, width, 15), Rect2(3, 31, width, 15), color)
	draw_line(Vector2(x, 48), Vector2(x + width, 48), Color(1, 1, 1, .22), 1)


func _draw_orb(center: Vector2, charge: float) -> void:
	if charge < 1:
		_stamp(TRIM, Rect2(178, 58, 12, 12), center)
	if charge > 0:
		var glow := (sin(_pulse) + 1) * .5
		var radius := lerpf(.22, 1, charge) * (1 + .05 * glow)
		_stamp(TRIM, Rect2(192, 43, 40, 40), center, radius, Color(1, 1, 1, .85 + .15 * glow))


func _draw_banner() -> void:
	var opacity := 1.0 - smoothstep(.66, .99, _banner_age)
	var scale_in := smoothstep(0, .16, _banner_age)
	if scale_in <= 0:
		return
	draw_set_transform(Vector2(638, 357) * size / BASE, _banner_age * .27, size / BASE)
	_stamp(TYPE, Rect2(160, 40, 288, 288), Vector2.ZERO, scale_in, Color(1, 1, 1, opacity))
	if _banner_age < .81:
		draw_set_transform(Vector2.ZERO, 0, size / BASE)
		_stamp(TYPE, BANNERS[banner], Vector2(633, 355), scale_in,
				Color(1, 1, 1, .9 * (1 - smoothstep(.67, .81, _banner_age))))


# Winner text and name baselines from ui_hud [23].
func _draw_result() -> void:
	if result > 0 and _aperture:
		# Cover the whole 16:9 frame even when the HUD is inset for TV
		# overscan. Undo the safe-area scale so no raw sky shows at the left
		# and right edges, and stretch the radial aperture over the frame so
		# every edge receives the vignette instead of only the middle band.
		var inverse := Vector2.ONE / scale
		draw_set_transform(size * .5 * (Vector2.ONE - inverse), 0, size / BASE * inverse)
		draw_texture_rect(_aperture, Rect2(Vector2.ZERO, BASE), false)
		var bleed := Prompts.TV.BLEED
		draw_rect(Rect2(bleed.position.x, bleed.position.y, -bleed.position.x, bleed.size.y), Color(0, 0, 0, .97))
		draw_rect(Rect2(BASE.x, bleed.position.y, bleed.end.x - BASE.x, bleed.size.y), Color(0, 0, 0, .97))
		draw_set_transform(Vector2.ZERO, 0, size / BASE)
	var heading := "TIE!" if result == 0 else "WINNER!"
	var unit := size / BASE
	draw_set_transform(Vector2(640, 506) * unit, 0, unit * Vector2(.49, 1.06))
	var origin := Vector2(-200, 0)
	draw_string_outline(_bold, origin + Vector2(5, 4), heading, HORIZONTAL_ALIGNMENT_CENTER, 400, 54, 15, Color.BLACK)
	draw_string_outline(_bold, origin, heading, HORIZONTAL_ALIGNMENT_CENTER, 400, 54, 11, Color.WHITE)
	draw_string(_bold, origin, heading, HORIZONTAL_ALIGNMENT_CENTER, 400, 54, Color("d81856"))
	draw_set_transform(Vector2.ZERO, 0, unit)
	if result > 0:
		var player := "Player %d" % result
		if not teams.is_empty():
			player = "Red Team" if teams[result - 1] == 0 else "Blue Team"
		draw_string_outline(_bold, Vector2(440,543), player, HORIZONTAL_ALIGNMENT_CENTER, 400, Prompts.TV.BODY, 6, Color.BLACK)
		draw_string(_bold, Vector2(440,543), player, HORIZONTAL_ALIGNMENT_CENTER, 400, Prompts.TV.BODY, Color.WHITE)

	if (not controller or not controller.offer_rematch) and _result_age >= 1.5:
		_footer(&"results", Vector2(717, 633))


const SEAT_WIDTH := 222.0


func footer_bounds(screen: StringName, center: Vector2, press := false, seat := -1) -> Rect2:
	var kind := Prompts.kind_for(pads, seat)
	var width := SEAT_WIDTH if seat >= 0 else 1160.0
	var row := Prompts.TV.prompt_rect(kind, Prompts.row(pads, screen, seat), center, width)
	var rect := Rect2(center.x - row.size.x / 2 - 20, center.y - 26, row.size.x + 40, 52)
	if press:
		return rect.grow_side(SIDE_LEFT, 104)
	return rect.grow_individual(14, 0, 14, 0) if seat >= 0 else rect


func _draw_seat_prompts() -> void:
	var can_join := controller.can_join()
	var show_hints := pads.match_hints and _hint_seconds > 0
	if not can_join and not show_hints:
		return
	var shared := false
	for seat in player_count:
		var kind := pads.remembered_kind(seat)
		var center := Vector2(POINTERS[seat] + 110, 604 if can_join else 628)
		if seat in controller.arena.bot_seats:
			if can_join and kind.is_empty():
				shared = true
			elif can_join and not pads.disconnected(seat):
				_footer(&"join", center, false, seat)
		elif show_hints and not kind.is_empty() and not pads.disconnected(seat):
			_footer(&"combat", center, false, seat)
	if shared:
		_footer(&"join", Vector2(252, 667), true)


func _footer(screen: StringName, center: Vector2, press := false, seat := -1) -> void:
	var rect := footer_bounds(screen, center, press, seat)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(18)
	box.set_border_width_all(3)
	box.border_color = Color("fffcad")
	box.bg_color = Color("ffdc21ee")
	if seat >= 0:
		center.x += 14
	draw_style_box(box, rect)
	if press:
		draw_string(_bold, rect.position + Vector2(16, 34), "Press", 0, -1, 27, Color("210a03"))
	elif seat >= 0:
		_stamp(TRIM, Rect2(5 + 40 * seat, 53, 30, 24), rect.position + Vector2(24, 26), .86)
	Prompts.draw(self, pads, screen, center, Prompts.TV.PROMPT, SEAT_WIDTH if seat >= 0 else 1160, seat)
