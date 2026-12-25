extends Control
## Overhead health bars for any number of Solo Challenge opponents (GAP-200) and
## the name-free player group (GAP-188). All sizes are 1280 x 720 design pixels.
##
## Each frame, give sync_enemies() the FULL opponent list. An id that is absent,
## or has hp_ratio 0, fades out. screen_pos is the overhead anchor in viewport
## pixels (Camera3D.unproject_position). The bar is centred on it.

const TV := preload("res://scripts/ui/tv_layout.gd")
const TRIM := preload("res://scenes/ui/details.png")
const TYPE := preload("res://scenes/ui/start.png")
const BASE := Vector2(1280, 720)

# Measured on research/spec/frames/ui/21-challenge-hud.jpg (two enemy bars).
const BAR_SIZE := Vector2(60, 10)
# No reference boss bar is on record. This is a modest enlargement.
const BOSS_SIZE := Vector2(84, 12)
const BORDER := 2.0
const EDGE := Color("220000")
const FILL := Color("d72241")
const SHINE := Color("e5385a")
const TRAIL := Color("7c1224")

const MAX_ENEMIES := 16
const MAX_ENTRIES := 32  # Live bars plus bars that still fade.
const DRAIN_HOLD := .25
const DRAIN_SPEED := 1.75  # Same rate as the player gauge in combat_hud.gd.
const KO_DRAIN_HOLD := .1
const KO_HOLD := .35
const KO_FADE := .35
const STACK_GAP := 3.0
const SETTLE := .05  # Time constant when a lifted bar comes back down.
const ANCHOR_MIN := Vector2(40, 60)
const ANCHOR_MAX := Vector2(1240, 664)

# Name-free group, frame 21: pointer 102,30; gauge 134,29; orbs from 153,68.
const SLOT_PITCH := 307.0
const POINTER_SRC := Rect2(5, 53, 30, 24)
const SLOT_COLORS := [Color("09ff00"), Color("0018ff"), Color("fff807"), Color("e00000")]
const HEALTH_STOPS := [0.0, .15, .514, .72, .85, 1.0]
const HEALTH_COLORS := ["ed1506", "ed1506", "ffa01f", "ffc01a", "ffd711", "fff90c"]

var _bars := {}  # id -> Dictionary


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size == Vector2.ZERO:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func sync_enemies(enemies: Array[Dictionary]) -> void:
	var seen := {}
	for enemy in enemies:
		var id: Variant = enemy.get("id")
		if id == null or (seen.size() >= MAX_ENEMIES and not seen.has(id)):
			continue
		seen[id] = true
		var bar: Dictionary = _bars.get(id, {})
		var raw := float(enemy.get("hp_ratio", 0.0))
		var hp: float = clampf(raw, 0, 1) if is_finite(raw) else bar.get("hp", 0.0)
		if bar.is_empty() or (bar.ko and hp > 0):
			if hp <= 0:
				continue  # Dead before the first sighting: nothing to fade.
			bar = {"id": id, "hp": hp, "trail": hp, "hold": 0.0, "ko": false,
					"ko_age": 0.0, "lift": 0.0, "placed": false, "anchor": Vector2.ZERO,
					"visible": false, "boss": false}
			_bars.erase(id)
			_bars[id] = bar
		var screen: Variant = enemy.get("screen_pos")
		var usable: bool = screen is Vector2 and screen.is_finite()
		if usable:
			bar.anchor = _to_design(screen).clamp(ANCHOR_MIN, ANCHOR_MAX)
		bar.visible = usable and bool(enemy.get("visible", true))
		bar.boss = bool(enemy.get("is_boss", false))
		if not bar.ko:
			if hp < bar.hp:
				bar.hold = DRAIN_HOLD
			bar.hp = hp
			bar.trail = maxf(bar.trail, hp)  # Healing fills at once.
			if hp <= 0:
				_knock_out(bar)
	for id: Variant in _bars:
		if not seen.has(id) and not _bars[id].ko:
			_knock_out(_bars[id])
	for id: Variant in _bars.keys():
		if _bars.size() <= MAX_ENTRIES:
			break
		if _bars[id].ko:
			_bars.erase(id)
	_layout(0.0)
	queue_redraw()


func clear() -> void:
	_bars.clear()
	queue_redraw()


## Time-based, so 60 Hz and 120 Hz give the same picture.
func advance(delta: float) -> void:
	if delta <= 0 or _bars.is_empty():
		return
	for id: Variant in _bars.keys():
		var bar: Dictionary = _bars[id]
		# A step can cross the end of the hold. Drain only for the remainder.
		var drain := maxf(0, delta - bar.hold)
		bar.hold = maxf(0, bar.hold - delta)
		bar.trail = move_toward(bar.trail, bar.hp, drain * DRAIN_SPEED)
		if bar.ko:
			bar.ko_age += delta
			if bar.ko_age >= KO_HOLD + KO_FADE - .0001:
				_bars.erase(id)
	_layout(delta)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func bar_count() -> int:
	return _bars.size()


## What the next draw shows for one enemy. Empty if the bar is gone.
func bar_state(id: Variant) -> Dictionary:
	if not _bars.has(id):
		return {}
	var bar: Dictionary = _bars[id]
	var extent := BOSS_SIZE if bar.boss else BAR_SIZE
	var center: Vector2 = bar.anchor - Vector2(0, bar.lift)
	return {"rect": Rect2(center - extent * .5, extent), "hp": bar.hp, "trail": bar.trail,
			"alpha": _alpha(bar), "ko": bar.ko, "visible": bar.visible, "boss": bar.boss}


func _knock_out(bar: Dictionary) -> void:
	bar.ko = true
	bar.ko_age = 0.0
	bar.hp = 0.0
	bar.hold = minf(bar.hold, KO_DRAIN_HOLD) if bar.hold > 0 else KO_DRAIN_HOLD


func _alpha(bar: Dictionary) -> float:
	return 1.0 - clampf((bar.ko_age - KO_HOLD) / KO_FADE, 0, 1) if bar.ko else 1.0


func _to_design(screen: Vector2) -> Vector2:
	if not is_inside_tree() or size.x <= 0 or size.y <= 0:
		return screen
	return get_global_transform_with_canvas().affine_inverse() * screen * BASE / size


# The lowest enemy on screen keeps its anchor. Bars that collide with it move up.
# Bars that fade keep their last offset and do not push the live ones.
func _layout(delta: float) -> void:
	var order: Array = _bars.values().filter(
			func(bar: Dictionary) -> bool: return bar.visible and not bar.ko)
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(a.anchor.y, b.anchor.y):
			return a.anchor.y > b.anchor.y
		return str(a.id) < str(b.id))
	var placed: Array[Rect2] = []
	for bar: Dictionary in order:
		var extent := BOSS_SIZE if bar.boss else BAR_SIZE
		var rect := Rect2(bar.anchor - extent * .5, extent)
		var target := _free_y(rect, placed, -1)
		if target < 0:  # No room above: stack below instead.
			target = _free_y(rect, placed, 1)
		var lift := rect.position.y - target
		placed.append(Rect2(Vector2(rect.position.x, target), extent))
		if not bar.placed or absf(lift) >= absf(bar.lift):
			bar.lift = lift  # Move clear at once.
		else:
			bar.lift = lerpf(bar.lift, lift, 1.0 - exp(-delta / SETTLE))
		bar.placed = true


func _free_y(rect: Rect2, placed: Array[Rect2], direction: int) -> float:
	var moved := true
	while moved:
		moved = false
		for other in placed:
			if rect.grow(STACK_GAP * .5).intersects(other.grow(STACK_GAP * .5 - .001)):
				rect.position.y = (other.position.y - rect.size.y - STACK_GAP if direction < 0
						else other.end.y + STACK_GAP)
				moved = true
	return rect.position.y


func _draw() -> void:
	if _bars.is_empty():
		return
	draw_set_transform(Vector2.ZERO, 0, size / BASE)
	for id: Variant in _bars:
		var state := bar_state(id)
		if not state.visible or state.alpha <= 0:
			continue
		var rect: Rect2 = state.rect
		var inner := rect.grow(-BORDER)
		var fade: float = state.alpha
		draw_rect(rect.grow(1), Color(EDGE, .35 * fade))  # Soft video-like edge.
		draw_rect(rect, Color(EDGE, .85 * fade))
		if state.trail > state.hp:
			draw_rect(Rect2(inner.position, Vector2(inner.size.x * state.trail, inner.size.y)),
					Color(TRAIL, fade))
		if state.hp > 0:
			var width: float = inner.size.x * state.hp
			draw_rect(Rect2(inner.position, Vector2(width, inner.size.y)), Color(FILL, fade))
			draw_rect(Rect2(inner.position + Vector2(0, 1), Vector2(width, 2)), Color(SHINE, fade))


static func health_color(amount: float) -> Color:
	for i in range(1, HEALTH_STOPS.size()):
		if amount <= HEALTH_STOPS[i]:
			return Color(HEALTH_COLORS[i - 1]).lerp(Color(HEALTH_COLORS[i]),
					inverse_lerp(HEALTH_STOPS[i - 1], HEALTH_STOPS[i], amount))
	return Color(HEALTH_COLORS[-1])


## Layout of one reference name-free group: triangle, health bar, five chi orbs.
## slot_index is 0..3. It never contains a "Player N" label.
static func format_minimal_hud_slot(slot_index: int, hp_ratio: float, chi_orbs: float,
		show_score_digit := false) -> Dictionary:
	var slot := clampi(slot_index, 0, 3)
	var hp := clampf(hp_ratio, 0, 1) if is_finite(hp_ratio) else 0.0
	var chi := clampf(chi_orbs, 0, 5) if is_finite(chi_orbs) else 0.0
	var shift := Vector2(SLOT_PITCH * slot, 0)
	var orbs: Array[Dictionary] = []
	for i in 5:
		orbs.append({"center": Vector2([153, 183, 212, 242, 271][i], 68) + shift,
				"charge": clampf(chi - i, 0, 1)})
	return {
		"slot": slot,
		"label": "",
		"pointer_center": Vector2(115, 41) + shift,
		"pointer_color": SLOT_COLORS[slot],
		"frame_center": Vector2(210, 39) + shift,
		"health_rect": Rect2(Vector2(138, 31) + shift, Vector2(144 * hp, 15)),
		"health_color": health_color(hp),
		"hp_ratio": hp,
		"orbs": orbs,
		"show_score_digit": show_score_digit,
		"score_center": Vector2(115, 69) + shift,
	}


## Draw a formatted group. Call from a _draw() that uses design coordinates.
static func draw_minimal_hud_slot(canvas: CanvasItem, data: Dictionary, score := 0) -> void:
	var stamp := func(src: Rect2, center: Vector2, factor := 1.0) -> void:
		canvas.draw_texture_rect_region(TRIM,
				Rect2(center - src.size * factor * .5, src.size * factor), src)
	stamp.call(Rect2(POINTER_SRC.position + Vector2(40 * data.slot, 0), POINTER_SRC.size),
			data.pointer_center)
	stamp.call(Rect2(0, 0, 158, 27), data.frame_center + Vector2(0, .5))
	var fill: Rect2 = data.health_rect
	if fill.size.x > 0:
		canvas.draw_texture_rect_region(TRIM, fill,
				Rect2(3, 31, fill.size.x, fill.size.y), data.health_color)
		canvas.draw_line(fill.position + Vector2(0, 2), fill.position + Vector2(fill.size.x, 2),
				Color(1, 1, 1, .22), 1)
	for orb: Dictionary in data.orbs:
		if orb.charge < 1:
			stamp.call(Rect2(178, 58, 12, 12), orb.center)
		if orb.charge > 0:
			stamp.call(Rect2(192, 43, 40, 40), orb.center, lerpf(.22, 1, orb.charge))
	if data.show_score_digit:
		var digits := str(maxi(score, 0))
		for i in digits.length():
			var index := digits[i].to_int()
			var glyph := Rect2(24 * index, 0, 13 if index == 1 else 17, 25)
			var at: Vector2 = data.score_center + Vector2(-17 * (digits.length() - 1 - i), 0)
			canvas.draw_texture_rect_region(TYPE, Rect2((at - glyph.size * .5).round(), glyph.size), glyph)
