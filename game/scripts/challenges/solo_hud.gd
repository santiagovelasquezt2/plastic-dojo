extends "res://scripts/ui/combat_hud.gd"
## Positions in the 1280 x 720 coordinate system of ui_hud.md, frames 13–16, 21 and 25.

const CHROME := preload("res://scenes/ui/multiplayer.png")
const OPTIONS := preload("res://scenes/ui/options.png")
const HIGHLIGHT := Rect2(0, 180, 283, 48)
const POINTER := Rect2(5, 53, 30, 24)
const HEALTH_FRAME := Rect2(3, 3, 152, 21)
const IMPLEMENTED := [0, 1, 2, 4]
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
## Post-match pages: Results, then Statistics, then Statistics with the wells.
enum Page { FINISHED, DETAILS, REWARDS }
# 21-challenge-hud.jpg: the card runs off the lower-right safe area.
const TOAST := Rect2(736, 536, 530, 184)
const TOAST_IN := 0.3
const TOAST_HOLD := 3.0
const TOAST_OUT := 0.25
const TOAST_TRAVEL := 560.0
const PANEL_IN := 0.17
const DETAILS_HOLD := 0.8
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
		page = Page.FINISHED
		page_age = 0.0
		# The finished arena is disabled. The result pages still animate and
		# take input, though a tree pause holds them like any other screen.
		process_mode = Node.PROCESS_MODE_PAUSABLE if value else Node.PROCESS_MODE_INHERIT
		if value:
			# The wells take over from any card still on screen.
			toasts.clear()
			toast = {}
			if medal > 0 and controller:
				controller.feedback.victory(1)
var page := Page.FINISHED
var page_age := 0.0
var toast := {}
var toasts: Array[Dictionary] = []
var toast_age := 0.0
var throws := 0
var platforms := 0
var _announced := 0
var _host: Node
var _seen_shot: Object
var _seen_combo := 0
var _shift := Vector2.ZERO
var previous_best := 0
var title := ""
var lines: Array = []
var speech := false
var combo := 0
var combo_marker := 1
var combo_age := 0.0
var combo_anchor := Vector2.INF
var sparring_clock := false
var lip := PackedVector2Array()


var _borrowed := -1
var _keyboard_owner := false


func _ready() -> void:
	super()
	_bar_row = float(selection)
	visibility_changed.connect(_on_visibility_changed)
	visibility_changed.connect(_restore_lobby)
	tree_exiting.connect(_restore_lobby.bind(true))
	_bind_challenge()


# The owning challenge is not passed in, so read it from the ancestors.
func _bind_challenge() -> void:
	var node := get_parent()
	while node:
		if "mode" in node and "menu" in node:
			_host = node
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
		if page == Page.DETAILS and page_age >= DETAILS_HOLD:
			show_page(Page.REWARDS)
	if menu and is_visible_in_tree():
		var target := float(selection)
		if absf(target - _bar_row) > 0.002:
			_bar_row = lerpf(_bar_row, target, 1.0 - exp(-delta / 0.026))
			if absf(target - _bar_row) <= 0.002:
				_bar_row = target


func _unhandled_input(event: InputEvent) -> void:
	if results and not menu and is_visible_in_tree():
		_results_input(event)
		return
	if menu and is_visible_in_tree() and event is InputEventJoypadButton and pads.ui_action(event) == &"ui_accept":
		if owner_device >= 0 and event.device != owner_device:
			return
		_borrowed = pads.event_seat(event)
		if _borrowed > 0:
			_keyboard_owner = 0 in pads.keyboard_seats
			if _keyboard_owner:
				pads.leave(0)
			pads.swap_pad_slots(_borrowed)


# Runs ahead of the owner's handler. An unconsumed confirm leaves the run.
func _results_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var move := pads.solo_command(event, true)
	# Home is a shared keyboard shortcut with no seat. Pads must be Player 1.
	var owner := event is InputEventKey or pads.event_seat(event) == 0
	var details := page == Page.FINISHED and owner \
			and pads.ui_action(event, pads.swap_confirm_back, true) == &"ui_preset"
	var confirm := move in [&"ok", &"jump", &"guard"]
	# A medal walks on through Statistics. A run without one has no reward
	# to show, so Ok leaves and Details stays optional.
	if details or (confirm and page == Page.FINISHED and medal > 0):
		show_page(Page.DETAILS)
	elif confirm and page == Page.DETAILS:
		show_page(Page.REWARDS)
	else:
		return
	VoiceBank.cue(&"post.stats")
	get_viewport().set_input_as_handled()


func show_page(next: Page) -> void:
	page = next
	page_age = 0.0
	queue_redraw()


## Queue the lower-right card. It never takes input or stops the clock.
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


## Label and value pairs for the Statistics page.
func details_rows() -> Array:
	var rows := []
	if challenge == 0:
		return rows
	rows.append(["Score", str(scores[0])])
	if _host:
		match challenge:
			1:
				rows.append(["Enemies Defeated", str(_host.defeats)])
				rows.append(["Lightning Ball Hits", str(_host._lightning_hits)])
				rows.append(["Firefly Hits", str(_host._firefly_hits)])
			2:
				var total := 0
				for i in 3:
					var count: int = _host._hits[i]
					total += count
					rows.append([["Large", "Medium", "Small"][i] + " Targets", str(count)])
				rows.append(["Hits / Throws", "%d / %d" % [total, throws]])
			4:
				rows.append(["Platforms Grabbed", str(platforms)])
		rows.append(["Longest Combo", str(_host.longest_combo)])
	rows.append(["Time Remaining", timer_text()])
	return rows


func _restore_lobby(exiting := false) -> void:
	if _borrowed > 0 and (visible or exiting):
		if 0 in pads.keyboard_seats:
			pads.leave(0)
		pads.swap_pad_slots(_borrowed)
		_borrowed = -1
		if _keyboard_owner:
			pads.join_keyboard(0)


# Count what the challenge does not total itself.
func _count_run() -> void:
	if not _host or menu or results:
		return
	var shot: Variant = _host.get(&"_shot")
	if is_instance_valid(shot) and shot != _seen_shot:
		_seen_shot = shot
		throws += 1
	var streak: int = _host.combo
	if streak > _seen_combo:
		platforms += streak - _seen_combo
	_seen_combo = streak


func _physics_process(dt: float) -> void:
	_count_run()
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
		if tutorial:
			if combo_anchor.is_finite():
				pos = Prompts.TV.projected(self, combo_anchor) + combo_badge_offset(combo_age)
			elif target_popup:
				pos += Vector2(36, 8) + combo_badge_offset(combo_age)
			else:
				pos += Vector2(-38, -6)
			pos.y = maxf(46.0, pos.y)
		var badge_age := combo_age if (combo_anchor.is_finite() or target_popup) else 0.14
		var badge_size := COMBO_FONT_SIZE if target_popup else 42
		draw_combo_badge(pos, combo, badge_age, badge_size,
				combo_badge_alpha(combo_age) if (combo_anchor.is_finite() or target_popup) else 1.0)
	if results:
		_results()
	elif not title.is_empty():
		_lesson()
	if not toast.is_empty():
		_draw_toast()


func _enemy_bar() -> void:
	if _markers.has(2) and enemy_health > 0:
		var pos: Vector2 = Prompts.TV.projected(self, _markers[2]) - Vector2(30, 0)
		draw_rect(Rect2(pos, Vector2(60, 11)), Color("230f12"))
		draw_rect(Rect2(pos + Vector2(3, 3), Vector2(54 * enemy_health, 5)), Color("e31730"))


func _solo_strip() -> void:
	_stamp(TRIM, POINTER, Vector2(115, 41), 1.7 if identifying == 0 else 1.0)
	if _markers.has(1):
		_stamp(TRIM, POINTER, Prompts.TV.projected(self, _markers[1]))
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


func _panel(rect: Rect2, tail := false) -> void:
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
	var face := rect.grow(-13)
	for i in 96:
		var tint := Color("fff737").lerp(Color("c47c11"), pow(i / 96.0, 1.8))
		tint.a = 0.94 - i * 0.005
		draw_rect(Rect2(face.position + Vector2(0, i * face.size.y / 96), Vector2(face.size.x, face.size.y / 96 + .25)), tint)


func _heading(text: String, center: Vector2, height := 36, color := BERRY) -> void:
	var width := _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	draw_set_transform((center + _shift) * size / BASE, 0, size / BASE * Vector2(.66, 1))
	var origin := Vector2(-width * .5, height * .34)
	var edge := Color.WHITE if color == BERRY else INK
	draw_string_outline(_bold, origin + Vector2(2, 2), text, 0, -1, height, 5, edge)
	draw_string(_bold, origin, text, 0, -1, height, color)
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


func _results() -> void:
	draw_rect(Prompts.TV.BLEED, Color(0, 0, 0, .35))
	if page == Page.FINISHED:
		# The card drops in from above.
		_shift.y = -630.0 * pow(1.0 - clampf(page_age / PANEL_IN, 0, 1), 3)
	elif page == Page.REWARDS:
		_shift.y = -LIFT * smoothstep(0, REVEAL, page_age)
	draw_set_transform(_shift * size / BASE, 0, size / BASE)
	_panel(Rect2(268, 90, 744, 540))
	if page == Page.FINISHED:
		_finished()
	else:
		_statistics()
	_shift = Vector2.ZERO
	draw_set_transform(Vector2.ZERO, 0, size / BASE)


func _finished() -> void:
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
		_fist(Vector2(640, 396), medal, 3)
		if held == 0 and challenge >= 0 and challenge < ROWS.size() - 1:
			draw_string(_bold, Vector2(270, 476), UNLOCK_COPY, 1, 740, Prompts.TV.BODY, INK)
	Prompts.draw(self, pads, &"results", Vector2(770, 591))


func _statistics() -> void:
	_heading("Statistics", Vector2(640, 143), 43)
	var rows := details_rows()
	for i in rows.size():
		var y := 201 + 31 * i
		draw_string(_bold, Vector2(360, y), rows[i][0], 0, -1, Prompts.TV.BODY, INK)
		draw_string(_bold, Vector2(720, y), rows[i][1], 2, 200, Prompts.TV.BODY, INK)
	if page == Page.REWARDS:
		_wells()
	Prompts.draw(self, pads, &"ok", Vector2(816, 591))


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
	for i in won.size():
		# Up to three names share the strip under the wells.
		var width := 700.0 / won.size()
		var font_size := 22
		while font_size > 12 and _bold.get_string_size(won[i], 0, -1, font_size).x > width - 8:
			font_size -= 1
		draw_string(_bold, Vector2(290 + width * i, 556), won[i], 1, width, font_size, INK)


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
		var tint := Color.WHITE if i in IMPLEMENTED else Color("bba886")
		var width := _bold.get_string_size(ROWS[i], 0, -1, 32).x * .66
		_heading(ROWS[i], Vector2(580 + width / 2, y), 32, tint)
		if i > 0:
			var digits := str(records.get(i, 0))
			for j in digits.length():
				_digit(digits[j], 1063 - 18 * (digits.length() - j - 1), y)
		for j in awards.get(i, 0):
			_fist(Vector2(1106 + 32 * j, y), j + 1)
	Prompts.draw(self, pads, &"select", Vector2(886, 674))
