extends RefCounted
## Footer vocabulary shared by the browser, arena and lesson cards.
## Layout coordinates are in the same 1280 x 720 space as the HUD.

const TV := preload("res://scripts/ui/tv_layout.gd")
const Glyphs := preload("res://scripts/input/pad_glyphs.gd")
const Router := preload("res://scripts/input/pad_router.gd")
const Renderer := preload("res://scripts/ui/pad_prompt_renderer.gd")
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
	prompt(canvas, kind_for(pads, seat), row(pads, screen, seat), center, max_width, maxf(height, TV.PROMPT))


## The rendered badge for a button, or null where the shared vector glyphs stay:
## unknown and Switch pads, sticks, d-pad, triggers, Create and arrow keys.
static func badge(kind: StringName, button: StringName, size: float) -> Texture2D:
	# Twice the layout size covers the 1080p and 1440p canvas stretch.
	var pixels := roundi(size * 2.0)
	if kind == &"keyboard":
		if String(button).begins_with("dpad"):
			return null
		return Renderer.key_texture(Glyphs.label(kind, button), pixels)
	if kind not in Renderer.FAMILIES or button not in Renderer.BUTTONS:
		return null
	return Renderer.glyph_texture(kind, button, pixels)


## Same arguments as PadGlyphs.draw. The badge stays inside that glyph's slot,
## so every existing footer keeps its layout.
static func glyph(canvas: CanvasItem, kind: StringName, button: StringName, center: Vector2,
		size: float, tint := Color.WHITE) -> void:
	if size <= 0.0 or tint.a <= 0.0:
		return
	var texture := badge(kind, button, size)
	if texture == null:
		Glyphs.draw(canvas, kind, button, center, size, tint)
		return
	var extent := texture.get_size()
	extent *= minf(size / extent.y, Glyphs.glyph_width(kind, button, size) / extent.x)
	canvas.draw_texture_rect(texture, Rect2(center - extent * 0.5, extent), false, tint)


## TV.prompt with rendered badges. Rows are measured by PadGlyphs.prompt_row.
static func prompt(canvas: Control, kind: StringName, items: Array, center: Vector2,
		width := 1160.0, height := float(TV.PROMPT)) -> void:
	var rect := TV.prompt_rect(kind, items, center, width, height)
	var natural := Glyphs.prompt_row(null, kind, items, Vector2.ZERO, height).size.x
	var origin := rect.position
	if natural > width:
		# Keep letter height even for the longest keyboard legends.
		canvas.draw_set_transform(rect.position * canvas.size / TV.BASE, 0,
				canvas.size / TV.BASE * Vector2(width / natural, 1))
		origin = Vector2.ZERO
	var pixels := maxi(1, roundi(height * 0.66))
	for i in items.size():
		var button: StringName = items[i][0]
		var text: String = items[i][1]
		var x := origin.x
		if i > 0:
			x += Glyphs.prompt_row(null, kind, items.slice(0, i), Vector2.ZERO, height).size.x \
					+ height * 0.82
		var slot := Glyphs.glyph_width(kind, button, height)
		var y := origin.y + height * 0.5
		glyph(canvas, kind, button, Vector2(x + slot * 0.5, y), height)
		if not text.is_empty():
			var baseline := Vector2(x + slot + height * 0.32, y + pixels * 0.36).round()
			canvas.draw_string(Glyphs._font(), baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					pixels, Glyphs._INK)
	if natural > width:
		canvas.draw_set_transform(Vector2.ZERO, 0, canvas.size / TV.BASE)


static func controls(pads: Router, solo: bool) -> Array:
	var items := Glyphs.controls_text(pads.prompt_kind)
	items[9][0] = button(pads, "pause")
	if solo:
		items[2][1] = "Block"
		items[7] = [button(pads, "solo_slam"), "Slam"]
		items[8] = [button(pads, "fly"), "Firefly"]
	return items
