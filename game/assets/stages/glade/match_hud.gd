extends "res://scripts/ui/combat_hud.gd"

var _glade := false


func _ready() -> void:
	super()
	_glade = get_node_or_null("../../Glade") != null
	if _glade:
		self_modulate.a = .94


# The opening in [05] shows scores and markers before the clock appears.
func _digit(ch: String, x: int, y: int) -> void:
	if _glade and y != 84 and seconds_left > get_node("../..").seconds - 1.0:
		return
	super(ch, x, y)


func _stamp(texture: Texture2D, src: Rect2, center: Vector2, factor := 1.0, tint := Color.WHITE) -> void:
	if _glade and texture == TRIM and src.size == Vector2(30, 24):
		# Use the same centre and tracking as the shared atlas pointers.
		var green := src.position.x == 5
		var peak := Color("81ff66") if green else Color("697dff")
		var base := Color("09be00") if green else Color("080ac0")
		var corners := PackedVector2Array([Vector2(-13, -9), Vector2(13, -9), Vector2(0, 10)])
		var frame := Transform2D(0, Vector2.ONE * factor, 0, center)
		draw_polygon(frame * corners, PackedColorArray([Color("a7a097"), Color("e2d9cb"),
				Color("57535c")]))
		frame = frame.scaled_local(Vector2(.83, .80))
		draw_polygon(frame * corners, PackedColorArray([peak.lerp(base, .5) * tint, peak * tint, base * tint]))
		draw_line(frame * corners[0], frame * corners[1], Color(1, .98, .89, .64), 1.2, true)
		return
	super(texture, src, center, factor, tint)


func _health_color(amount: float) -> Color:
	var color := super(amount)
	return color.lerp(Color("ffdf10"), .76 * smoothstep(.87, 1.0, amount)) if _glade else color


func _fill(x: float, amount: float, color: Color) -> void:
	super(x, amount, color)
	if _glade and amount > 0:
		draw_line(Vector2(x, 59), Vector2(x + 144 * amount, 59), Color(.59, .32, 0, .28), 2)
		draw_line(Vector2(x, 49), Vector2(x + 144 * amount, 49), Color(1, 1, .9, .24), 2)


func _draw_orb(center: Vector2, charge: float) -> void:
	super(center, charge)
	if _glade and charge >= 1:
		draw_arc(center, 9.1, 0, TAU, 32, Color(.87, .92, 1, .84), 1.35, true)
