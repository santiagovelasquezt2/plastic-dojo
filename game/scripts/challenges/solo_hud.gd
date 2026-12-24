extends "res://scripts/ui/combat_hud.gd"
## Positions in the 1280 x 720 coordinate system of ui_hud.md, frames 13–16, 21 and 25.

const CHROME := preload("res://scenes/ui/multiplayer.png")
const OPTIONS := preload("res://scenes/ui/options.png")
const HIGHLIGHT := Rect2(0, 180, 283, 48)
const POINTER := Rect2(5, 53, 30, 24)
const HEALTH_FRAME := Rect2(3, 3, 152, 21)
const Brief := preload("res://scripts/challenges/solo_brief.gd")
const Progress := preload("res://scripts/challenges/solo_progress.gd")
const INK := Color("210a03")
const BERRY := Color("8e0034")
const METALS := [Color("af6a46"), Color("beb9d0"), Color("ffbe39"), Color("ff88a8")]
const NAMES := ["", "Bronze", "Silver", "Gold", "Plastic"]
const ROWS := ["Tutorial", "Survival", "Sharpshooter", "Capture the Fish", "Acrobatics",
	"King of the Hill", "Way of the Firefly", "Cleaning Up", "Kung Fu Juggling"]

var tutorial := false
var menu := false
var selection := 0:
	set(value):
		selection = value
		if not is_visible_in_tree():
			_bar_row = float(value)
var owner_device := -1
var _bar_row := 0.0
var records := {}
var statistics := {}
var awards := {}
var thresholds: Array = []
var medal := 0
var results := false:
	set(value):
		if value and not results and medal > 0 and controller:
			controller.feedback.victory(1)
		results = value
var previous_best := 0
enum Page { RESULTS, STATISTICS, AGAIN }
var page := Page.RESULTS
var quit := false # cursor on Quit to Menu
var run_statistics := {}
var unlocked_next := false
var brief := 0 # challenge row whose objective card is up
const NOTICE_SECONDS := 4.0 # estimate
const SCORE_SECONDS := 2.5 # goal to label off, Versus clip f7fM 78 s
var _notice := {}
var _score_left := 0.0
var title := ""
var lines: Array = []
var speech := false
var combo := 0
var combo_marker := 1
var combo_age := 0.0
var combo_anchor := Vector2.INF
var sparring_clock := false
var enemy_seats := 0
var lip := PackedVector2Array()


var _borrowed := -1
var _keyboard_owner := false


func _ready() -> void:
	super()
	_bar_row = float(selection)
	visibility_changed.connect(_on_visibility_changed)
	visibility_changed.connect(_restore_lobby)
	tree_exiting.connect(_restore_lobby.bind(true))


func _on_visibility_changed() -> void:
	if visible and menu:
		_bar_row = float(selection)


func _process(delta: float) -> void:
	super(delta)
	if menu and is_visible_in_tree():
		var target := float(selection)
		if absf(target - _bar_row) > 0.002:
			_bar_row = lerpf(_bar_row, target, 1.0 - exp(-delta / 0.026))
			if absf(target - _bar_row) <= 0.002:
				_bar_row = target


func _unhandled_input(event: InputEvent) -> void:
	if menu and is_visible_in_tree() and event is InputEventJoypadButton and pads.ui_action(event) == &"ui_accept":
		if owner_device >= 0 and event.device != owner_device:
			return
		_borrowed = pads.event_seat(event)
		if _borrowed > 0:
			_keyboard_owner = 0 in pads.keyboard_seats
			if _keyboard_owner:
				pads.leave(0)
			pads.swap_pad_slots(_borrowed)


func _restore_lobby(exiting := false) -> void:
	if _borrowed > 0 and (visible or exiting):
		if 0 in pads.keyboard_seats:
			pads.leave(0)
		pads.swap_pad_slots(_borrowed)
		_borrowed = -1
		if _keyboard_owner:
			pads.join_keyboard(0)


## S 02:49: a fist earned in play slides a card in at the lower right.
func announce(row: int, tier: int, unlocks: bool) -> void:
	_notice = {title = "Challenge %d: %s" % [row + 1, NAMES[tier]], tier = tier, left = NOTICE_SECONDS,
		text = "You unlocked the next challenge!" if unlocks else "You've earned the Fists of %s!" % NAMES[tier]}


## S 02:49: "Score!" under the chi orbs after a fish.
func call_score() -> void:
	_score_left = SCORE_SECONDS


func _physics_process(dt: float) -> void:
	_score_left = maxf(0, _score_left - dt)
	if not _notice.is_empty():
		_notice.left -= dt
		if _notice.left <= 0:
			_notice = {}
	if combo_anchor.is_finite() and combo > 0:
		combo_age += dt
	elif combo_marker != 1 and combo > 0:
		combo_age += dt
		if combo_age >= .68:
			combo = 0


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / BASE)
	if menu:
		_menu()
		return
	if brief:
		_objective()
		return
	if tutorial:
		if not speech:
			_layout_markers()
			_draw_player(0, false)
	if not tutorial or not speech:
		if not lip.is_empty():
			var a := get_transform().affine_inverse() * lip[0] * BASE / size
			var b := get_transform().affine_inverse() * lip[1] * BASE / size
			var d := Vector2(0, 21)
			var rim := PackedVector2Array([a, b, b + d, a + d, a])
			var glow := Color("9954ff").lerp(Color("66e8fd"), (sin(_pulse) + 1) * .5)
			for width in [18, 10, 5]:
				draw_polyline(rim, Color(glow, .2), width, true)
			draw_polyline(rim, glow.lightened(.5), 3, true)
	if not tutorial:
		_solo_strip()
		_progress(380, 31, scores[0])
		for i in str(scores[0]).length():
			_digit(str(scores[0])[i], 929 + 17 * i, 40)
	if not tutorial or sparring_clock:
		_enemy_bar()
		if seconds_left >= 8 or seconds_left <= 0 or fmod(seconds_left, 1.0) < 0.58:
			for i in 5:
				_digit(timer_text()[i], [599, 622, 641, 663, 686][i], 674)
	if not _combo_badges.is_empty():
		_draw_combo_badges()
	if combo > 0 and _markers.has(combo_marker):
		var pos: Vector2 = Prompts.TV.projected(self, _markers[combo_marker]).clamp(Vector2(40, 80), Vector2(1150, 664)) - Vector2(0, 38)
		var target_popup := combo_marker != 1
		if combo_anchor.is_finite():
			pos = Prompts.TV.projected(self, combo_anchor) + combo_badge_offset(combo_age)
			pos.y = maxf(46.0, pos.y)
		elif tutorial:
			if target_popup:
				pos += Vector2(36, 8) + combo_badge_offset(combo_age)
			else:
				pos += Vector2(-38, -6)
			pos.y = maxf(46.0, pos.y)
		var badge_age := combo_age if (combo_anchor.is_finite() or target_popup) else 0.14
		var badge_size := COMBO_FONT_SIZE if target_popup else 42
		draw_combo_badge(pos, combo, badge_age, badge_size,
				combo_badge_alpha(combo_age) if (combo_anchor.is_finite() or target_popup) else 1.0)
	if _score_left > 0:
		_heading("Score!", Vector2(206, 104), 41, Color.WHITE)
	if not _notice.is_empty() and not results:
		_panel(Rect2(737, 537, 530, 180))
		_heading_left(_notice.title, Vector2(769, 567), 34)
		_fist(Vector2(811, 638), _notice.tier, 2.4)
		draw_multiline_string(_bold, Vector2(878, 634), _notice.text, 0, 360, Prompts.TV.BODY, -1, INK)
	if results:
		match page:
			Page.RESULTS: _results()
			Page.STATISTICS: _run_statistics()
			Page.AGAIN: _again()
	elif not title.is_empty():
		_lesson()


func _enemy_bar() -> void:
	for seat in range(2, 5):
		# enemy_health is the single sparring partner. Drills with several
		# opponents fill health[] through arena._update_player instead.
		var fill: float = health[seat - 1] if enemy_seats > 0 else enemy_health
		if seat > maxi(2, enemy_seats + 1) or not _markers.has(seat) or fill <= 0:
			continue
		var pos: Vector2 = Prompts.TV.projected(self, _markers[seat]) - Vector2(30, 0)
		draw_rect(Rect2(pos, Vector2(60, 11)), Color("230f12"))
		draw_rect(Rect2(pos + Vector2(3, 3), Vector2(54 * fill, 5)), Color("e31730"))


func _solo_strip() -> void:
	_stamp(TRIM, POINTER, Vector2(115, 41), 1.7 if identifying == 0 else 1.0)
	if _markers.has(1):
		_stamp(TRIM, POINTER, Prompts.TV.projected(self, _markers[1]))
		if hill_holder == 0:
			_holder_crown(Prompts.TV.projected(self, _markers[1]))
	_stamp(TRIM, HEALTH_FRAME, Vector2(210, 39))
	draw_set_transform(Vector2(0, -15) * size / BASE, 0, size / BASE)
	_fill(138, displayed_health[0], _health_color(health[0]).darkened(0.28))
	_fill(138, health[0], _health_color(health[0]))
	for j in 5:
		_draw_orb(Vector2(ORBS[0][j] + 32, 83), clampf(chi[0] - j, 0, 1))
	draw_set_transform(Vector2.ZERO, 0, size / BASE)


func _fist(center: Vector2, tier: int, scale_factor := 1.0) -> void:
	var metal: Color = METALS[tier - 1]
	for i in 5:
		var knuckle := center + Vector2(-9 + i * 6, -5 + i) * scale_factor
		if i == 4:
			knuckle = center + Vector2(-4, 6) * scale_factor
		var r := (8.0 if i == 4 else 6.5 - i * 0.4) * scale_factor
		draw_circle(knuckle, r + scale_factor, Color.WHITE, true, -1, true)
		draw_circle(knuckle, r, metal.darkened(.66), true, -1, true)
		draw_circle(knuckle - Vector2(0, r * .25), r * .73, metal, true, -1, true)
		draw_circle(knuckle - Vector2(r * .2, r * .54), r * .33, metal.lightened(.76))


func _progress(x: int, y: int, points: int) -> void:
	if thresholds.is_empty():
		return
	var last := mini(medal, 3)
	var limit: int = thresholds[last]
	draw_rect(Rect2(x, y, 518, 17), Color("fffbd1"))
	draw_rect(Rect2(x + 2, y + 2, 514, 13), Color("fb941a"))
	draw_rect(Rect2(x + 2, y + 2, 514 * minf(1, float(points) / limit), 13), Color("3065d0"))
	draw_rect(Rect2(x + 2, y + 2, 514, 4), Color(1, 1, 1, .38))
	for i in last + 1:
		_fist(Vector2(x + 2 + 514.0 * thresholds[i] / limit, y + 8), i + 1)


func _panel(rect: Rect2, tail := false, tail_left := false) -> void:
	for i in 3:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(19 - i * 4)
		box.bg_color = [Color("a4803cac"), Color("fff9b1e0"), Color("f9bd1ff0")][i]
		if i == 2:
			box.bg_color = Color("eba21b82")
		draw_style_box(box, rect.grow(-6 * i))
		if tail:
			var x := rect.end.x - i * 6
			draw_colored_polygon(PackedVector2Array([Vector2(x, 151 + i * 4),
				Vector2(947 - 11 * i, 192), Vector2(x, 233 - i * 4)]), box.bg_color)
		if tail_left:
			var x := rect.position.x + i * 6
			draw_colored_polygon(PackedVector2Array([Vector2(x, 151 + i * 4),
				Vector2(333 + 11 * i, 192), Vector2(x, 233 - i * 4)]), box.bg_color)
	var face := rect.grow(-13)
	for i in 96:
		var tint := Color("fff737").lerp(Color("c47c11"), pow(i / 96.0, 1.8))
		tint.a = 0.94 - i * 0.005
		draw_rect(Rect2(face.position + Vector2(0, i * face.size.y / 96), Vector2(face.size.x, face.size.y / 96 + .25)), tint)


func _heading(text: String, center: Vector2, height := 36, color := BERRY) -> void:
	var width := _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	draw_set_transform(center * size / BASE, 0, size / BASE * Vector2(.66, 1))
	var origin := Vector2(-width * .5, height * .34)
	var edge := Color.WHITE if color == BERRY else INK
	draw_string_outline(_bold, origin + Vector2(2, 2), text, 0, -1, height, 5, edge)
	draw_string(_bold, origin, text, 0, -1, height, color)
	draw_set_transform(Vector2.ZERO, 0, size / BASE)


func _heading_left(text: String, at: Vector2, height: int) -> void:
	_heading(text, at + Vector2(_bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x * .33, 0), height)


func _lesson() -> void:
	var center := 626 if speech else 640
	_panel(Rect2(374, 42, 504 if speech else 532, 632), speech)
	_heading(title, Vector2(center, 103))
	for i in lines.size():
		var origin := Vector2(416, 151 + 43 * i)
		if lines[i] is Array:
			var entry: Array = lines[i]
			var item := [Prompts.button(pads, entry[0]), entry[1]]
			var w := Prompts.TV.prompt_rect(pads.prompt_kind, [item], Vector2.ZERO, 442).size.x
			Prompts.TV.prompt(self, pads.prompt_kind, [item], origin + Vector2(w * .5, 14), 442)
		else:
			draw_string(_bold, origin + Vector2(0, 22), lines[i], 0, -1, Prompts.TV.BODY, INK)
	Prompts.draw(self, pads, &"lesson", Vector2(center, 630), Prompts.TV.PROMPT, 411)


func _results() -> void:
	draw_rect(Prompts.TV.BLEED, Color(0, 0, 0, .35))
	_panel(Rect2(268, 90, 744, 540))
	_heading("Results", Vector2(640, 146), 43)
	if not tutorial:
		_heading("Score", Vector2(504, 205), 32, Color.WHITE)
		_heading("Highscore", Vector2(527, 265), 32, Color.WHITE)
		for i in 2:
			var digits := str(scores[0] if i == 0 else maxi(scores[0], previous_best))
			for j in digits.length():
				_digit(digits[j], 772 + j * 18, 210 + i * 56)
		_progress(380, 532, scores[0])
	if medal:
		draw_string(_bold, Vector2(270, 332), "You've earned the Fists of %s!" % NAMES[medal], 1, 740, Prompts.TV.BODY, INK)
		_fist(Vector2(640, 403), medal, 3)
	if unlocked_next:
		draw_string(_bold, Vector2(270, 476), "You unlocked the next challenge!", 1, 740, Prompts.TV.BODY, INK)
	Prompts.draw(self, pads, &"ok", Vector2(860, 591))


## S 630 s. This run's counts, not the best run's.
func _run_statistics() -> void:
	draw_rect(Prompts.TV.BLEED, Color(0, 0, 0, .35))
	_panel(Rect2(268, 90, 744, 540))
	_heading("Statistics", Vector2(640, 160), 43)
	var y := 244
	for label: String in run_statistics:
		draw_string(_bold, Vector2(358, y), label + ":", 0, -1, Prompts.TV.BODY, INK)
		var digits := str(run_statistics[label])
		for j in digits.length():
			_digit(digits[j], 878 - 18 * (digits.length() - 1 - j), y - 8)
		y += 43
	Prompts.draw(self, pads, &"lesson", Vector2(790, 591))


## S 535 s. The focused line is orange.
func _again() -> void:
	draw_rect(Prompts.TV.BLEED, Color(0, 0, 0, .35))
	_panel(Rect2(340, 460, 600, 162))
	_heading("Retry", Vector2(640, 501), 40, Color.WHITE if quit else Color("f08a1c"))
	_heading("Quit to Menu", Vector2(640, 573), 40, Color("f08a1c") if quit else Color.WHITE)


## S 428 s. The pointer leads to the host.
func _objective() -> void:
	var card: Dictionary = Brief.CARDS[brief]
	var left: bool = card.side < 0
	var x := 404.0 if left else 376.0
	_panel(Rect2(x, 44, 500, 628), not left, left)
	Brief.picture(self, brief, Vector2(x + 250, 186))
	_heading("Challenge Objective", Vector2(x + 250, 316), 41)
	draw_multiline_string(_bold, Vector2(x + 48, 388), card.text, 0, 412, 21, -1, INK)
	Prompts.draw(self, pads, &"ok", Vector2(x + 418, 631))


func get_canvas_scale() -> Transform2D:
	return Transform2D(0, size / BASE, 0, Vector2.ZERO)


func _draw_figure_sunburst(center: Vector2, radius: float) -> void:
	var rays := 24
	var inner := Color(1.0, 0.99, 0.72, 0.62)
	for i in rays:
		var a0 := float(i) * TAU / rays
		var a1 := a0 + TAU / (rays * 2.0)
		var p1 := center + Vector2.from_angle(a0) * radius
		var p2 := center + Vector2.from_angle(a1) * radius
		var outer := Color(1.0, 0.96, 0.55, 0.0)
		draw_polygon(PackedVector2Array([center, p1, p2]), PackedColorArray([inner, outer, outer]))


func _menu() -> void:
	# Keep the common shell and logo. Extend a clean strip of the molded
	# inset over the multiplayer lists, title and center preview opening.
	draw_rect(Prompts.TV.BLEED, Color.WHITE)
	draw_texture(CHROME, Vector2.ZERO)
	draw_texture_rect_region(CHROME, Rect2(535, 25, 210, 68), Rect2(300, 25, 210, 68))
	draw_texture_rect_region(CHROME, Rect2(60, 115, 1160, 490), Rect2(66, 115, 4, 490))
	_draw_figure_sunburst(Vector2(311, 276), 245.0)
	draw_texture_rect($Figures.get_texture(), Rect2(130, 127, 356, 290), false)
	_heading("Challenges", Vector2(635, 60), 40)
	draw_string(_bold, Vector2(548, 147), "Start any available Challenge of your choice:", 0, -1, Prompts.TV.BODY, INK)
	draw_texture_rect_region(OPTIONS, Rect2(565, 167 + 44 * _bar_row, 520, 47), HIGHLIGHT)
	var inset := StyleBoxFlat.new()
	inset.set_corner_radius_all(15)
	inset.set_border_width_all(3)
	inset.border_color = Color(1, 1, .7, .4)
	inset.bg_color = Color(.7, .35, 0, .09)
	draw_style_box(inset, Rect2(76, 424, 474, 166))
	var stats: Dictionary = statistics.get(selection, {})
	var line := 458
	for label in stats:
		draw_string(_bold, Vector2(98, line), label, 0, -1, Prompts.TV.BODY, INK)
		draw_string(_bold, Vector2(408, line), str(stats[label]), 2, 115, Prompts.TV.BODY, INK)
		line += 36
	for i in ROWS.size():
		var y := 189 + 44 * i
		var tint := Color.WHITE if Progress.unlocked(i, awards) else Color("bba886")
		var width := _bold.get_string_size(ROWS[i], 0, -1, 32).x * .66
		_heading(ROWS[i], Vector2(580 + width / 2, y), 32, tint)
		if i > 0:
			var digits := str(records.get(i, 0))
			for j in digits.length():
				_digit(digits[j], 1063 - 18 * (digits.length() - j - 1), y)
		for j in awards.get(i, 0):
			_fist(Vector2(1106 + 32 * j, y), j + 1)
	Prompts.draw(self, pads, &"select", Vector2(886, 674))
