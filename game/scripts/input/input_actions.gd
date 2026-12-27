extends RefCounted
## Physical bindings live here. All gameplay vectors use world XY (up is positive).

const SEATS := 4
const INNER := 0.20
const INNER_BY_KIND := {&"playstation": 0.22, &"xbox": 0.18}
const OUTER := 0.95
const MOVE_POWER := 1.5
const AIM_POWER := 1.05
# Vector2 precision keeps equality at the walk / light attack boundary.
const THRESHOLDS := Vector2(0.85, 0.55)
const SWEEP_HEAVY := 0.75
const TRIGGER_PRESS := 0.5
const TRIGGER_RELEASE := 0.35
const MENU_PRESS := 0.55
const MENU_RELEASE := 0.35
# Curved LS x walk hysteresis (controls-design A). Curved 0.24 is raw ~0.50,
# the prototype dragNeededToWalk; below it LS drives posture instead.
const C_WALK_ON := 0.24
const C_WALK_OFF := 0.16
# A run begins at THRESHOLDS.x and lasts down to this curved LS x: level at raw ~0.71,
# or 56 degrees up at the rim. Below it a run would be slower than a walk can be
# (Fighter.WALK / Fighter.RUN). With one threshold for both, the noise of a stick held
# at 0.85 changed the gait up to 45 times in 40 frames, and full tilt more than 32
# degrees up was a walk, so nobody could aim a rising attack (33 degrees) from a run.
const C_RUN_OFF := 0.5625

const BUTTONS := {
	JOY_BUTTON_A: &"jump", JOY_BUTTON_X: &"punch", JOY_BUTTON_Y: &"kick",
	JOY_BUTTON_B: &"guard", JOY_BUTTON_RIGHT_SHOULDER: &"grab",
	JOY_BUTTON_LEFT_SHOULDER: &"firefly", JOY_BUTTON_LEFT_STICK: &"taunt",
	JOY_BUTTON_RIGHT_STICK: &"heavy", JOY_BUTTON_START: &"pause",
	JOY_BUTTON_BACK: &"bot_toggle", JOY_BUTTON_GUIDE: &"guide",
	JOY_BUTTON_TOUCHPAD: &"touchpad", JOY_BUTTON_MISC1: &"capture",
	JOY_BUTTON_DPAD_LEFT: &"move_left", JOY_BUTTON_DPAD_RIGHT: &"move_right",
	JOY_BUTTON_DPAD_DOWN: &"move_down", JOY_BUTTON_DPAD_UP: &"move_up",
}
const KEYS := [
	{KEY_A: &"move_left", KEY_D: &"move_right", KEY_S: &"move_down", KEY_W: &"jump",
		KEY_F: &"punch", KEY_G: &"kick", KEY_H: &"grab", KEY_R: &"guard", KEY_T: &"firefly",
		KEY_C: &"heavy_punch", KEY_V: &"heavy_kick", KEY_E: &"pose", KEY_SHIFT: &"run",
		KEY_Q: &"taunt", KEY_Z: &"lightning_ball", KEY_Y: &"slam", KEY_X: &"meditate",
		KEY_ESCAPE: &"pause", KEY_B: &"bot_toggle", KEY_QUOTELEFT: &"pose_alt",
		KEY_3: &"sweep_left", KEY_4: &"sweep_down", KEY_5: &"sweep_up", KEY_6: &"sweep_right"},
	{KEY_LEFT: &"move_left", KEY_RIGHT: &"move_right", KEY_DOWN: &"move_down", KEY_UP: &"jump",
		KEY_J: &"punch", KEY_K: &"kick", KEY_L: &"grab", KEY_I: &"guard", KEY_O: &"firefly",
		KEY_N: &"heavy_punch", KEY_M: &"heavy_kick", KEY_U: &"pose", KEY_PERIOD: &"run", KEY_P: &"taunt",
		KEY_SEMICOLON: &"lightning_ball", KEY_SLASH: &"slam", KEY_COMMA: &"meditate",
		KEY_7: &"sweep_left", KEY_8: &"sweep_down", KEY_9: &"sweep_up", KEY_0: &"sweep_right"},
]
const MODIFIED := {&"punch": &"pad_punch", &"kick": &"pad_kick", &"guard": &"slam",
	&"firefly": &"lightning_ball", &"taunt": &"meditate"}
const HELD := [&"guard", &"grab", &"lightning_ball", &"meditate"]
# For how long a press waits for a busy body, in 60 Hz frames. No footage shows the
# buttons, so reference has no number for this. Ours is long enough for a press made a
# little early and too short for a move that nobody expects any more.
const PRESS_MEMORY := 8.0
const COMBAT := [&"jump", &"punch", &"kick", &"grab", &"guard", &"firefly", &"heavy_punch", &"heavy_kick", &"taunt",
	&"lightning_ball", &"slam", &"meditate"]
const SOLO_KEYS := {KEY_ENTER: &"ok", KEY_SPACE: &"jump", KEY_ESCAPE: &"back", KEY_TAB: &"review",
	KEY_Z: &"taunt", KEY_Q: &"lightning_ball", KEY_E: &"firefly", KEY_C: &"slam", KEY_M: &"meditate"}
# The tutorial explicitly teaches L1 Lightning Ball, L3 Firefly and R3 Slam.
const SOLO_PAD := {&"pause": &"back", &"bot_toggle": &"review", &"firefly": &"lightning_ball",
	&"taunt": &"firefly", &"heavy": &"slam", &"move_down": &"meditate", &"move_up": &"taunt"}
const UI_BUTTONS := {&"move_up": &"ui_up", &"move_down": &"ui_down", &"move_left": &"ui_left",
	&"move_right": &"ui_right", &"kick": &"ui_preset", &"punch": &"ui_rewards",
	&"firefly": &"ui_previous", &"grab": &"ui_next"}
const UI_KEYS := {KEY_HOME: &"ui_preset", KEY_R: &"ui_rewards", KEY_Q: &"ui_previous", KEY_E: &"ui_next"}
const DIRECTIONS := [&"left", &"right", &"down", &"up"]


static func key(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode else event.keycode


static func inner_radius(kind: StringName, preset := 0) -> float:
	return INNER_BY_KIND.get(kind, INNER) + [0.0, .08, -.08][preset]


static func curve(stick: Vector2, kind: StringName, power: float, preset := 0) -> Vector2:
	var inner := inner_radius(kind, preset)
	var radius := stick.length()
	if radius <= inner or is_equal_approx(radius, inner):
		return Vector2.ZERO
	return stick / radius * pow(minf(1, (radius - inner) / (OUTER - inner)), power)


## Walk/posture split on the already-curved LS x. Returns x unchanged while
## walking, else 0. The caller keeps walking = (result != 0) per seat.
## Digital input (|x| = 1) always walks.
static func walk_axis(x_curved: float, walking: bool) -> float:
	var x := absf(x_curved)
	if x >= C_WALK_ON or (walking and x >= C_WALK_OFF):
		return x_curved
	return 0.0


static func direction(held: Dictionary) -> Vector2:
	return Vector2(int(held.has(&"move_right")) - int(held.has(&"move_left")),
		int(held.has(&"move_up")) - int(held.has(&"move_down")))


## The keyboard stand-in for the right stick.
static func sweep_direction(held: Dictionary) -> Vector2:
	return Vector2(int(held.has(&"sweep_right")) - int(held.has(&"sweep_left")),
		int(held.has(&"sweep_up")) - int(held.has(&"sweep_down")))


static func action_name(seat: int, action: StringName) -> StringName:
	return StringName("p%d_%s" % [seat + 1, action])


static func register() -> void:
	# Expose post-merge strengths, including the first press that claims a seat.
	# Binding raw all-device events here would leak a pad across all four seats.
	var actions := BUTTONS.values() + KEYS[0].values()
	for suffix in DIRECTIONS:
		actions.append("aim_" + suffix)
	for seat in SEATS:
		for action in actions:
			var id := action_name(seat, action)
			if not InputMap.has_action(id):
				InputMap.add_action(id, 0.0)


static func configure_menu(swap: bool) -> void:
	for action in [&"ui_accept", &"ui_cancel"]:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				InputMap.action_erase_event(action, event)
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = JOY_BUTTON_B if (action == &"ui_accept") == swap else JOY_BUTTON_A
		InputMap.action_add_event(action, button)
