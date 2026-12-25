extends RefCounted
## Footer vocabulary shared by the browser, arena and lesson cards.
## Layout coordinates are in the same 1280 x 720 space as the HUD.

const TV := preload("res://scripts/ui/tv_layout.gd")
const Glyphs := preload("res://scripts/input/pad_glyphs.gd")
const Router := preload("res://scripts/input/pad_router.gd")
const ROWS := {
	&"quick": [["confirm", "Start Match"], ["cancel", "Back"]],
	&"host": [["confirm", "Play"], ["cancel", "Leave"]],
	&"party": [["confirm", "Join / Play"], ["cancel", "Leave"], ["players", "Done"]],
	&"again": [["details", "Details"], ["confirm", "Select"], ["cancel", "Back to menu"]],
	&"select": [["confirm", "Select"], ["cancel", "Back"]],
	&"main": [["players", "Players"], ["options", "Options"], ["confirm", "Select"], ["cancel", "Back"]],
	&"main_quick": [["next", "Quick Match"], ["players", "Players"], ["options", "Options"], ["confirm", "Select"], ["cancel", "Back"]],
	&"rules": [["confirm", "Accept"], ["cancel", "Cancel"]],
	&"editor": [["previous", "Previous"], ["next", "Next"], ["confirm", "Select"], ["cancel", "Back"], ["rewards", "Rewards"]],
	&"slots": [["preset", "Preset"], ["confirm", "Select"], ["cancel", "Back"]],
	&"rewards": [["cancel", "Exit"]],
	&"pause": [["confirm", "Select"]],
	&"settings": [["confirm", "Change"], ["cancel", "Back"]],
	&"identify": [["confirm", "Identify"], ["cancel", "Back"]],
	&"controls": [["previous", "Previous"], ["next", "Next"], ["cancel", "Exit"]],
	&"results": [["details", "Details"], ["confirm", "Ok"]],
	&"ok": [["confirm", "Ok"]],
	&"page": [["cancel", "Back"], ["confirm", "Ok"]],
	&"lesson": [["confirm", "Ok"], ["cancel", "Back"]],
	&"players": [["confirm", "Join"], ["cancel", "Leave"], ["done", "Done"]],
	&"done": [["done", "Done"]],
	&"slot": [["confirm", "Join"], ["cancel", "Leave"]],
	&"combat": [["jump", "Jump"], ["guard", "Guard"]],
	&"join": [["confirm", "to join"]],
	&"disconnect": [["confirm", "Select"]],
}
# Controller button, keyboard cap. These are menu shortcuts, separate from
# the combat action occupying the same physical button.
const SHORTCUTS := {
	"previous": [&"l1", &"previous"], "next": [&"r1", &"next"],
	"rewards": [&"west", &"rewards"], "preset": [&"north", &"preset"],
	"players": [&"north", &"preset"], "options": [&"west", &"tab"],
	"done": [&"start", &"tab"], "details": [&"north", &"preset"],
	"review": [&"select", &"tab"], "lightning": [&"l1", &"previous"],
	"fly": [&"l3", &"next"], "solo_slam": [&"r3", &"solo_slam"],
	"meditate": [&"dpad_down", &"meditate"], "pause": [&"start", &"pause_key"],
}


## Only shared controls and genuinely vacant slots follow the last input.
static func kind_for(pads: Router, seat := -1) -> StringName:
	if seat >= 0:
		var kind := pads.remembered_kind(seat)
		if not kind.is_empty():
			return kind
	return pads.prompt_kind


static func button(pads: Router, action: StringName, seat := -1) -> StringName:
	var kind := kind_for(pads, seat)
	var keys := kind == &"keyboard"
	if keys and seat == 1 and action in [&"jump", &"guard"]:
		return &"p2_jump" if action == &"jump" else &"p2_guard"
	if SHORTCUTS.has(action):
		return SHORTCUTS[action][int(keys)]
	if pads.swap_confirm_back and not keys:
		if action == &"confirm":
			return &"east"
		if action == &"cancel":
			return &"south"
	return Glyphs.action_button(kind, action)


static func row(pads: Router, screen: StringName, seat := -1) -> Array:
	var items := []
	for entry in ROWS[screen]:
		items.append([button(pads, entry[0], seat), entry[1]])
	return items


static func claim_text(pads: Router) -> String:
	if pads.claim_cancelled:
		return "Player %d’s seat is still reserved." % (pads.claim_seat + 1)
	return "Player %d, press any button on your controller." % (pads.claim_seat + 1)


static func claim_controls(pads: Router) -> Array:
	var seat := pads.claim_seat
	if pads.claim_cancelled:
		return [[button(pads, &"confirm", seat), "Try again"]]
	var items := []
	if pads.claim_seats().size() > 1:
		items.append([&"dpad_left", ""])
		items.append([&"dpad_right", "Change player"])
	items.append([button(pads, &"cancel", seat), "Cancel"])
	return items


static func draw(canvas: Control, pads: Router, screen: StringName, center: Vector2,
		height := float(TV.PROMPT), max_width := 1160.0, seat := -1) -> void:
	TV.prompt(canvas, kind_for(pads, seat), row(pads, screen, seat), center, max_width, maxf(height, TV.PROMPT))


static func controls(pads: Router, solo: bool) -> Array:
	var items := Glyphs.controls_text(pads.prompt_kind)
	items[9][0] = button(pads, "pause")
	if solo:
		items[2][1] = "Block"
		items[7] = [button(pads, "solo_slam"), "Slam"]
		items[8] = [button(pads, "fly"), "Firefly"]
	return items
