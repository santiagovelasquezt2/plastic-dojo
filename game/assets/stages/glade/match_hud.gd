extends "res://scripts/ui/combat_hud.gd"

var _glade := false
var _bezel: StyleBoxFlat


func _ready() -> void:
	super()
	_glade = get_node_or_null("../../Glade") != null
	if _glade:
		_bezel = StyleBoxFlat.new()
		_bezel.draw_center = false
		_bezel.set_corner_radius_all(9)
		_bezel.set_border_width_all(2)
		_bezel.border_color = Color(.83, .78, .74, .61)
		_bold.variation_embolden = .36
		_bold.spacing_glyph = 1
		# Diffuse the atlas and glyph edges in texture pixels, keeping the
		# pointer facets crisp. Keep the label shadow over the bright sky.
		var filter := ShaderMaterial.new()
		filter.shader = Shader.new()
		filter.shader.code = """
shader_type canvas_item;
varying vec4 ink;
void vertex() {
	ink = COLOR;
}
void fragment() {
	vec2 d = TEXTURE_PIXEL_SIZE * .56;
	vec4 sample_color = texture(TEXTURE, UV) * .32;
	sample_color += .17 * (texture(TEXTURE, UV+d) + texture(TEXTURE, UV-d)
			+ texture(TEXTURE, UV+vec2(d.x,-d.y)) + texture(TEXTURE, UV+vec2(-d.x,d.y)));
	COLOR = ink * sample_color;
	if (ink.r < .15 && ink.a < .5) {
		COLOR.a *= 1.14;
	}
}
"""
		material = filter


# At 720p the name and health bar sit two pixels lower in Glade.
# Keep the tracked markers in camera coordinates and shift the score
# and chi row by only one pixel.
func _draw_player(i: int, leading: bool) -> void:
	if not _glade:
		super(i, leading)
		return
	var unit := size / BASE
	draw_set_transform(Vector2(0, 2 * unit.y), 0, unit)
	super(i, leading)
	draw_set_transform(Vector2.ZERO, 0, unit)


# The opening in [05] shows scores and markers before the clock appears.
func _digit(ch: String, x: int, y: int) -> void:
	if _glade and y != 84 and seconds_left > get_node("../..").seconds - 1.0:
		return
	if _glade and y == 84 and ch == "0":
		draw_texture_rect_region(TYPE, Rect2(x - 9, y - 13, 17, 24), Rect2(0, 0, 17, 25))
		return
	super(ch, x, y - 1 if _glade and y == 84 else y)


func _stamp(texture: Texture2D, src: Rect2, center: Vector2, factor := 1.0, tint := Color.WHITE) -> void:
	if _glade and player_count == 2 and texture == TRIM and src.size == Vector2(30, 24):
		# Use the same centre and tracking as the shared atlas pointers.
		if factor < 1:
			center.y -= 2
		var green := src.position.x == 5
		var peak := Color("59ff38") if green else Color("506cff")
		var base := Color("00ca02") if green else Color("060cb5")
		var rim := Color("28452a") if green else Color("232149")
		var corners := PackedVector2Array([Vector2(-13, -9), Vector2(13, -9), Vector2(0, 10)])
		var scale_factor := factor * (1.05 if factor < 1 else 1.0)
		var frame := Transform2D(0, Vector2.ONE * scale_factor, 0, center)
		draw_polygon(frame * corners, PackedColorArray([rim.lightened(.25), rim.lightened(.16), rim]))
		frame = frame.scaled_local(Vector2(.87, .86))
		var face := frame * corners
		draw_polygon(face, PackedColorArray([peak, peak.lerp(base, .35), base]))
		draw_polygon(PackedVector2Array([face[0], face[1], center + Vector2(-3, -3)]),
				PackedColorArray([peak.lightened(.48), peak.lightened(.12), peak]))
		draw_line(face[0], face[2], rim.lightened(.24), 1.1, true)
		return
	if _glade and texture == TRIM and src.size == Vector2(158, 27):
		tint = Color(.99, .95, .89, .95)
		draw_style_box(_bezel, Rect2(center - Vector2(77, 12), Vector2(154, 24)))
	if _glade and texture == TRIM and src.size == Vector2(40, 40):
		tint *= Color(.91, .92, .99, .9)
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
	if _glade:
		center.y -= 1
	super(center, charge)
	if _glade and charge >= 1:
		draw_arc(center, 9.1, 0, TAU, 32, Color(.89, .94, 1, .53), 1.65, true)
