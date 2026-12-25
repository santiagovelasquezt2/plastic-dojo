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
## Silver, Gold and Plastic unlocks by menu row (research/09c §1.2). An empty
## name is a reward that no capture or guide identifies.
const REWARDS := [
	["Master Bao Action Figure", "Master Bao Fishing Garb", "Master Bao's Finery"],
	["Blue Ninja Gear", "Master Kaito Black Outfit", "White Ninja Gear"],
	["Hero Shaolin Apprentice Gear", "", "Top Knot Hair"],
	["Hip Party Outfit", "", ""],
	["Master Ling Spring Dress", "", ""],
	["Master Master Mei Action Figure", "", ""],
	["Hero Cobra Style Gear", "", ""],
	["Master Sin Action Figure", "", "Lobster Torso"],
	["Frog Suit", "", "Lobster Head"],
]
const UNLOCK_COPY := "You unlocked the next challenge!"
## S 531-535 and 629-635 s: Results, this run's Statistics, then Retry or Quit to Menu.
enum Page { RESULTS, STATISTICS, AGAIN }
# 21-challenge-hud.jpg: the card runs off the lower-right safe area.
const TOAST := Rect2(736, 536, 530, 184)
const TOAST_IN := 0.3
const TOAST_HOLD := 3.0
const TOAST_OUT := 0.25
const TOAST_TRAVEL := 560.0
const PANEL_IN := 0.17
const REWARDS_HOLD := 0.8
const REVEAL := 0.25
# cO.498: the panel rides 60 px higher to seat four wells at 388,372,504,100.
const LIFT := 60.0
const WELLS := Rect2(388, 372, 504, 100)
const WELL_WIDTH := 112.0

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
## Menu row of the running challenge and the medal saved before this run.
var challenge := -1
var held := 0
var medal := 0:
	set(value):
		medal = value
		_announce()
var results := false:
	set(value):
		if value == results:
			return
		results = value
		page = Page.RESULTS
		# The finished arena is disabled. The result pages still animate,
		# though a tree pause holds them like any other screen.
		process_mode = Node.PROCESS_MODE_PAUSABLE if value else Node.PROCESS_MODE_INHERIT
		if value:
			# The wells take over from any card still on screen.
			toasts.clear()
			toast = {}
			if medal > 0 and controller:
				controller.feedback.victory(1)
var previous_best := 0
var page := Page.RESULTS:
	set(value):
		page = value
		page_age = 0.0
		queue_redraw()
var page_age := 0.0
var toast := {}
var toasts: Array[Dictionary] = []
var toast_age := 0.0
var _announced := 0
var _shift := Vector2.ZERO
var quit := false # cursor on Quit to Menu
var run_statistics := {}
var brief := 0 # challenge row whose objective card is up
## Two reference HUDs exist. The 2009 launch build (L, W, C, J) names the player and
## keeps the score under the pointer. The later build (S) has the fist bar instead.
var launch_strip := false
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
	tree_exiting.connect(return_seat)
	_bind_challenge()


# The owning challenge is not passed in, so read it from the ancestors.
func _bind_challenge() -> void:
	var node := get_parent()
	while node:
		if "mode" in node and "menu" in node:
			challenge = node.mode
			if node.menu and node.menu != self:
				held = node.menu.awards.get(challenge, 0)
			return
		if "lesson" in node:
			challenge = 0
		node = node.get_parent()


func _on_visibility_changed() -> void:
	if visible and menu:
		_bar_row = float(selection)


func _process(delta: float) -> void:
	super(delta)
	advance_toasts(delta)
	if results:
		page_age += delta
	if menu and is_visible_in_tree():
		var target := float(selection)
		if absf(target - _bar_row) > 0.002:
			_bar_row = lerpf(_bar_row, target, 1.0 - exp(-delta / 0.026))
			if absf(target - _bar_row) <= 0.002:
				_bar_row = target


## A run is played from seat 0. Lend it to the selecting pad until the menu is back.
func lend_seat(seat: int) -> void:
	if seat <= 0 or _borrowed > 0:
		return
	_borrowed = seat
	_keyboard_owner = 0 in pads.keyboard_seats
	if _keyboard_owner:
		pads.leave(0)
	pads.swap_pad_slots(seat)


func return_seat() -> void:
	if _borrowed > 0:
		if 0 in pads.keyboard_seats:
			pads.leave(0)
		pads.swap_pad_slots(_borrowed)
		_borrowed = -1
		if _keyboard_owner:
			pads.join_keyboard(0)


## S 02:49: a fist earned in play slides a card in at the lower right. It never takes input or stops the clock.
func push_toast(heading: String, copy: String, tier: int, reward := "") -> void:
	toasts.append({"title": heading, "copy": copy, "tier": clampi(tier, 1, 4), "reward": reward})
	if toast.is_empty():
		_next_toast()


func _announce() -> void:
	if menu or results or challenge < 0 or challenge >= ROWS.size():
		return
	for tier in range(maxi(held, _announced) + 1, mini(medal, 4) + 1):
		_announced = tier
		var heading := "Tutorial: %s" % NAMES[tier] if challenge == 0 \
				else "Challenge %d: %s" % [challenge + 1, NAMES[tier]]
		var reward := reward_name(tier)
		var copy := reward
		if tier == 1:
			if challenge == ROWS.size() - 1:
				copy = "You've earned the Fists of Bronze!"
			else:
				copy = UNLOCK_COPY
		elif reward.is_empty():
			copy = "%s Reward" % NAMES[tier]
		push_toast(heading, copy, tier, reward)


func _next_toast() -> void:
	toast = {} if toasts.is_empty() else toasts.pop_front()
	toast_age = 0.0


func advance_toasts(delta: float) -> void:
	if toast.is_empty():
		return
	toast_age += delta
	if toast_age >= TOAST_IN + TOAST_HOLD + TOAST_OUT:
		_next_toast()


## Horizontal distance of the card from its resting place.
func toast_offset() -> float:
	if toast_age < TOAST_IN:
		return TOAST_TRAVEL * pow(1.0 - toast_age / TOAST_IN, 3)
	var out := clampf((toast_age - TOAST_IN - TOAST_HOLD) / TOAST_OUT, 0, 1)
	return TOAST_TRAVEL * out * out * out


func reward_name(tier: int) -> String:
	if tier < 2 or tier > 4 or challenge < 0 or challenge >= REWARDS.size():
		return ""
	return REWARDS[challenge][tier - 2]


## State of the well for tier 1..4: &"new", &"owned" or &"locked".
func well_state(tier: int) -> StringName:
	if tier <= held:
		return &"owned"
	return &"new" if tier <= medal else &"locked"


## True once Statistics has lifted to make room for the wells. S 631 and 1053 s
## (Bronze) and 533 s (nothing) show no wells, so they need a reward to show.
func rewards_open() -> bool:
	return results and page == Page.STATISTICS and page_age >= REWARDS_HOLD and won_reward()


func won_reward() -> bool:
	return medal > maxi(held, 1)


func _physics_process(dt: float) -> void:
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
	if results: # S 531-535 s: no strip, clock or pointer around the pages.
		match page:
			Page.RESULTS: _results()
			Page.STATISTICS: _run_statistics()
			Page.AGAIN: _again()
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
		if launch_strip:
			_layout_markers()
			_draw_player(0, false, 32)
		else:
			_solo_strip()
			_progress(380, 31, scores[0])
			_score_digits(0, 909 + 20 * str(ceili(_shown_scores[0])).length(), 40)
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
	if _score_left[0] > 0 and not launch_strip:
		_heading("Score!", Vector2(206, 104), 41, Color.WHITE)
	if not title.is_empty():
		_lesson()
	if not toast.is_empty():
		_draw_toast()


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
	_stamp(TRIM, POINTER, Vector2(115, 41))
	if _markers.has(1):
		_stamp(TRIM, POINTER, Prompts.TV.projected(self, _markers[1]))
	_stamp(TRIM, HEALTH_FRAME, Vector2(210, 39))
	draw_set_transform(Vector2(0, -15) * size / BASE, 0, size / BASE)
	_fill(138, displayed_health[0], _health_color(health[0]).darkened(0.28))
	_fill(138, health[0], _health_color(health[0]))
	for j in 5:
		_draw_orb(Vector2(ORBS[0][j] + 32, 83), clampf(chi[0] - j, 0, 1))
	draw_set_transform(Vector2.ZERO, 0, size / BASE)


## A clenched fist from the front, drawn by hand to the look of S 629 s: thumb upper
## left, four finger rolls stacked to its right, dark gaps, a white sticker edge. 78 px
## wide on the card, 26 over the bar. [darkness, corners], back to front, one unit
## being half the width; the corners are rounded off by _curve.
const FIST := [
	[.93, [-.70, -.62, -.30, -.80, .30, -.70, .74, -.42, .82, .10, .62, .62, .30, .84, -.12, .78, -.46, .52, -.72, .10]],
	[.38, [-.62, -.16, -.86, -.02, -.95, .20, -.80, .42, -.52, .54, -.50, .20]],
	[.5, [-.38, .52, -.12, .60, .22, .64, .60, .52, .66, .68, .46, .86, .10, .90, -.22, .76]],
	[.3, [-.34, .26, -.08, .34, .34, .32, .78, .16, .84, .32, .62, .50, .14, .58, -.24, .48]],
	[.16, [-.28, .00, .10, -.04, .52, -.22, .88, -.26, .96, -.08, .72, .08, .22, .24, -.20, .24]],
	[.0, [-.06, -.62, .10, -.80, .46, -.78, .82, -.58, .86, -.38, .56, -.22, .16, -.10, -.06, -.18]],
	[.0, [-.74, -.50, -.64, -.84, -.36, -.96, -.10, -.82, -.04, -.50, -.08, -.18, -.28, -.08, -.48, -.20, -.60, -.42, -.68, -.18]],
]
static var _fist_shapes: Array = []


## Closed Catmull-Rom curve through the corners.
static func _curve(flat: Array) -> PackedVector2Array:
	var count := flat.size() / 2
	var at := func(i: int) -> Vector2:
		i = posmod(i, count)
		return Vector2(flat[i * 2], flat[i * 2 + 1])
	var line := PackedVector2Array()
	for i in count:
		for step in 5:
			line.append(at.call(i).cubic_interpolate(at.call(i + 1), at.call(i - 1), at.call(i + 2), step / 5.0))
	return line


func _fist(center: Vector2, tier: int, scale_factor := 1.0) -> void:
	if _fist_shapes.is_empty():
		for part: Array in FIST:
			_fist_shapes.append(_curve(part[1]))
	var metal: Color = METALS[tier - 1]
	var light := metal.lightened(.74)
	var dark := metal.darkened(.84)
	var unit := 13.0 * scale_factor
	var place := Transform2D(0, Vector2.ONE * unit, 0, center)
	for line: PackedVector2Array in _fist_shapes:
		var edge: PackedVector2Array = place * line
		edge.append(edge[0])
		draw_polyline(edge, Color.WHITE, 1.6 + 1.7 * scale_factor, true)
	for i in FIST.size():
		var line: PackedVector2Array = _fist_shapes[i]
		var top := INF
		var bottom := -INF
		for point in line:
			top = minf(top, point.y)
			bottom = maxf(bottom, point.y)
		var shades := PackedColorArray()
		for point in line:
			# Lit from the upper left: each roll is pale on top and falls into shade.
			var fall := clampf((point.y - top) / (bottom - top) + point.x * .12, 0, 1)
			var shade := light.lerp(metal, smoothstep(.05, .6, fall)).lerp(dark, .85 * smoothstep(.5, 1.05, fall))
			shades.append(shade.lerp(dark, FIST[i][0]))
		var face: PackedVector2Array = place * line
		draw_polygon(face, shades)
		face.append(face[0])
		draw_polyline(face, Color(dark, .8), maxf(.6, .35 * scale_factor), true)


func _progress(x: int, y: int, points: int) -> void:
	if thresholds.is_empty():
		return
	var last := mini(medal, 3)
	_meter(x, y, points, 0, thresholds.slice(0, last + 1), 1)


## Results fill towards Gold with all three fists marked: 930 of 12500 is 7 %
## (S 531 s), 3522 of 10500 a third (S 1049 s). From Gold on the bar runs from
## Gold to Plastic (rACwTMDssIE 232 s).
func _result_meter(x: int, y: int, points: int) -> void:
	if thresholds.is_empty():
		return
	if medal >= 3:
		_meter(x, y, points, thresholds[2], thresholds.slice(2, 4), 3, true)
	else:
		_meter(x, y, points, 0, thresholds.slice(0, 3), 1, true)


func _meter(x: int, y: int, points: int, from: int, marks: Array, first_tier: int, raised := false) -> void:
	var span := float(marks[-1] - from)
	draw_rect(Rect2(x, y, 518, 17), Color("fffbd1"))
	draw_rect(Rect2(x + 2, y + 2, 514, 13), Color("fb941a"))
	draw_rect(Rect2(x + 2, y + 2, 514 * clampf((points - from) / span, 0, 1), 13), Color("3065d0"))
	draw_rect(Rect2(x + 2, y + 2, 514, 4), Color(1, 1, 1, .38))
	for i in marks.size():
		var at := Vector2(x + 2 + 514.0 * (marks[i] - from) / span, y + 8)
		if raised: # S 531 and 629 s: on the card the fists stand over the bar, each on a tick.
			draw_rect(Rect2(at + Vector2(-1.5, -16), Vector2(3, 29)), Color("fffbd1"))
			at.y -= 37
		_fist(at, first_tier + i)


## Down the face, read at x 320 in 4FBm7. The lesson and objective cards let the stage
## through towards the foot (428 s). The result pages do not: Results and Statistics
## have an orange band at the foot (628.2 s), Retry runs from yellow to orange (535 s).
const RESULT_FACE := [[0.0, "ffe53b"], [.15, "fad734"], [.27, "fbd32f"], [.84, "fcd22b"], [.865, "f9ad1a"],
	[.88, "f79810"], [.9, "f4a00d"], [.92, "f7ad0d"], [.95, "f6c10a"], [.975, "fccf11"], [1.0, "fad224"]]
const AGAIN_FACE := [[0.0, "fad40e"], [.2, "fad107"], [.4, "fac40b"], [.6, "f8b715"], [.8, "f9b21e"], [1.0, "f9ae1b"]]


func _panel(rect: Rect2, tail := false, tail_left := false, stops := []) -> void:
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
	if not stops.is_empty():
		_solid_face(face, stops)
		return
	for i in 96:
		var tint := Color("fff737").lerp(Color("c47c11"), pow(i / 96.0, 1.8))
		tint.a = 0.94 - i * 0.005
		draw_rect(Rect2(face.position + Vector2(0, i * face.size.y / 96), Vector2(face.size.x, face.size.y / 96 + .25)), tint)


func _solid_face(face: Rect2, stops: Array) -> void:
	# The orange band thins out at the sides.
	var side := [face.position.x, face.position.x + 48, face.end.x - 48, face.end.x]
	for i in stops.size() - 1:
		var y := [face.position.y + face.size.y * stops[i][0], face.position.y + face.size.y * stops[i + 1][0]]
		for k in 3:
			var edge := [Color(stops[i][1]), Color(stops[i + 1][1])]
			var colors := PackedColorArray([edge[0], edge[0], edge[1], edge[1]])
			if stops == RESULT_FACE:
				var plain := Color("fcd22b")
				for corner: int in [[0, 3], [], [1, 2]][k]:
					if stops[i + int(corner > 1)][0] > .84:
						colors[corner] = plain
			draw_polygon(PackedVector2Array([Vector2(side[k], y[0]), Vector2(side[k + 1], y[0]),
					Vector2(side[k + 1], y[1]), Vector2(side[k], y[1])]), colors)


# The result panel slides, and headings set their own transform.
func _heading(text: String, center: Vector2, height := 36, color := BERRY) -> void:
	super(text, center + _shift, height, color)
	draw_set_transform(_shift * size / BASE, 0, size / BASE)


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


func _result_panel() -> void:
	draw_rect(Prompts.TV.BLEED, Color(0, 0, 0, .35))
	if page == Page.RESULTS:
		# The card drops in from above.
		_shift.y = -630.0 * pow(1.0 - clampf(page_age / PANEL_IN, 0, 1), 3)
	elif rewards_open():
		_shift.y = -LIFT * smoothstep(0, REVEAL, page_age - REWARDS_HOLD)
	draw_set_transform(_shift * size / BASE, 0, size / BASE)
	_panel(Rect2(268, 90, 744, 540), false, false, RESULT_FACE)


func _end_panel() -> void:
	_shift = Vector2.ZERO
	draw_set_transform(Vector2.ZERO, 0, size / BASE)


func _results() -> void:
	_result_panel()
	_heading("Results", Vector2(640, 146), 43)
	if not tutorial:
		_heading("Score", Vector2(484, 205), 32, Color.WHITE)
		_heading("Highscore", Vector2(507, 263), 32, Color.WHITE)
		for i in 2:
			var digits := str(scores[0] if i == 0 else maxi(scores[0], previous_best))
			for j in digits.length():
				_digit(digits[j], 772 + j * 19, 210 + i * 58)
		_result_meter(380, 532, scores[0])
	if medal:
		draw_string(_bold, Vector2(270, 332), "You've earned the Fists of %s!" % NAMES[medal], 1, 740, Prompts.TV.BODY, INK)
		_draw_figure_sunburst(Vector2(640, 403), 78)
		_fist(Vector2(640, 403), medal, 3)
		if held == 0 and challenge >= 0 and challenge < ROWS.size() - 1:
			draw_string(_bold, Vector2(270, 476), UNLOCK_COPY, 1, 740, Prompts.TV.BODY, INK)
	Prompts.draw(self, pads, &"ok", Vector2(860, 591))
	_end_panel()


## S 630 s. This run's counts, not the best run's.
func _run_statistics() -> void:
	_result_panel()
	_heading("Statistics", Vector2(640, 160), 43)
	var y := 244
	for label: String in run_statistics:
		draw_string(_bold, Vector2(358, y), label + ":", 0, -1, Prompts.TV.BODY, INK)
		var digits := str(run_statistics[label])
		for j in digits.length():
			_digit(digits[j], 878 - 18 * (digits.length() - 1 - j), y - 8)
		y += 43
	if rewards_open():
		_wells()
	Prompts.draw(self, pads, &"page", Vector2(790, 591))
	_end_panel()


func _wells() -> void:
	_heading("Rewards", Vector2(640, 415), 30)
	var won := PackedStringArray()
	for i in 4:
		var tier := i + 1
		var state := well_state(tier)
		# Wells are given in screen space. Undo the panel's lift.
		var step := (WELLS.size.x - WELL_WIDTH) / 3.0
		var well := Rect2(WELLS.position + Vector2(step * i, LIFT), Vector2(WELL_WIDTH, WELLS.size.y))
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(14)
		box.set_border_width_all(3)
		box.bg_color = Color("c9860f") if state == &"locked" else Color("fff7a8")
		box.border_color = Color(1, 1, .7, .7)
		if state == &"new":
			box.border_color = BERRY
			box.set_border_width_all(5)
			box.shadow_color = Color(1, 1, .8, .5 + .3 * sin(_pulse))
			box.shadow_size = 10
		draw_style_box(box, well)
		var middle := well.get_center() - Vector2(0, 10)
		if state == &"locked":
			_padlock(middle)
		else:
			_reward_icon(middle, tier, reward_name(tier))
		draw_string(_bold, Vector2(well.position.x, well.end.y - 6), NAMES[tier], 1, well.size.x, 18, INK)
		if state == &"new" and not reward_name(tier).is_empty():
			won.append(reward_name(tier))
	# One centred list: long names do not fit under a single well.
	var names := "  \u00b7  ".join(won)
	var font_size := 22
	while font_size > 12 and _bold.get_string_size(names, 0, -1, font_size).x > 700:
		font_size -= 1
	draw_string(_bold, Vector2(290, 556), names, 1, 700, font_size, INK)


func _draw_toast() -> void:
	var at := TOAST.position + Vector2(toast_offset(), 0)
	_panel(Rect2(at, TOAST.size))
	var font_size := 34
	draw_set_transform((at + Vector2(32, 44)) * size / BASE, 0, size / BASE * Vector2(.66, 1))
	draw_string_outline(_bold, Vector2.ZERO, toast.title, 0, -1, font_size, 5, Color.WHITE)
	draw_string(_bold, Vector2.ZERO, toast.title, 0, -1, font_size, BERRY)
	draw_set_transform(Vector2.ZERO, 0, size / BASE)
	_reward_icon(at + Vector2(76, 101), toast.tier, toast.reward, 1.25)
	draw_multiline_string(_bold, at + Vector2(141, 90), toast.copy, 0, 350, Prompts.TV.BODY, 3, INK)


# A sticker of the unlock: a head, a jacket, or the fist when neither fits.
func _reward_icon(at: Vector2, tier: int, reward: String, factor := 1.0) -> void:
	if reward.is_empty():
		_fist(at, tier, 2.3 * factor)
		return
	var cloth := Color("34251f")
	for entry in [["Fishing", "6f6428"], ["Blue", "3057a8"], ["White", "e9e4da"], ["Spring", "5f9a48"],
			["Party", "b23a86"], ["Apprentice", "a96b32"], ["Cobra", "7a8a22"], ["Frog", "4f9b34"],
			["Lobster", "c4321f"]]:
		if entry[0] in reward:
			cloth = Color(entry[1])
	draw_set_transform((at + _shift) * size / BASE, 0, size / BASE * factor)
	if "Figure" in reward or "Head" in reward or "Hair" in reward:
		draw_circle(Vector2(0, 2), 25, Color.WHITE, true, -1, true)
		draw_circle(Vector2(0, 2), 22, Color("d9a066"), true, -1, true)
		draw_circle(Vector2(0, -20), 11, cloth, true, -1, true)
		for x in [-8, 8]:
			draw_circle(Vector2(x, 0), 3, INK, true, -1, true)
		if not "Hair" in reward:
			draw_colored_polygon(PackedVector2Array([Vector2(-12, 11), Vector2(12, 11), Vector2(0, 30)]), cloth)
	else:
		var jacket := PackedVector2Array([Vector2(-13, -27), Vector2(0, -18), Vector2(13, -27),
				Vector2(31, -13), Vector2(25, 9), Vector2(17, 5), Vector2(20, 28), Vector2(-20, 28),
				Vector2(-17, 5), Vector2(-25, 9), Vector2(-31, -13)])
		draw_colored_polygon(jacket, cloth)
		jacket.append(jacket[0])
		draw_polyline(jacket, Color.WHITE, 3, true)
		draw_line(Vector2(0, -18), Vector2(0, 28), cloth.lightened(.45), 3, true)
	draw_set_transform(_shift * size / BASE, 0, size / BASE)


func _padlock(at: Vector2) -> void:
	var metal := Color("7a4d08")
	draw_arc(at + Vector2(0, -6), 11, PI, TAU, 16, metal, 6, true)
	draw_rect(Rect2(at + Vector2(-17, -6), Vector2(34, 27)), metal)
	draw_circle(at + Vector2(0, 7), 4, Color("eeb12a"), true, -1, true)


## S 535 s. The focused line is orange.
func _again() -> void:
	draw_rect(Prompts.TV.BLEED, Color(0, 0, 0, .35))
	_panel(Rect2(340, 460, 600, 162), false, false, AGAIN_FACE)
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
