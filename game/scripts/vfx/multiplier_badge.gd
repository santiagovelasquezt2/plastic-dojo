extends Node3D
## The juggle multiplier: "1x" to "9x", "Yeah!", "Woah!" and a cyan "0x" for a reset.
## It is an object in the world, not a HUD label. It jumps out of the chest of one
## fighter, bodies in front hide it, and the panels and pointers draw over it.

# Metres and seconds in a world where a fighter stands 1.70 m tall. A plain toss,
# straight up and back down. No drift, no drag, no pop-in, no swell and no tilt.
const RISE_SPEED := 5.7
const GRAVITY := 8.1
const LIFETIME := 1.0
const FADE_START := .63
## From the contact to the award. Every reference contact allows 20 to 30 ms.
const DELAY := .025
const FLASH_TIME := .2
const FLASH_SPAN := 1.8
const DIGIT_HEIGHT := .34
const NUMERIC_CAP := 9

# The rest is in digit heights. The rim is inside the edge of a glyph, the line outside.
const RIM := .04
const LINE := .09
## Room for the bloom.
const MARGIN := 1.4
## From the middle of any digit to the middle of its x.
const X_OFFSET := .85
const WORD_SCALE := .86
const LETTER_GAP := .075
## Texture pixels.
const RASTER := 96.0
## Face top, middle and bottom, rim and line, all before the bloom.
const INK := ["99e900", "c39d00", "876f00", "a76c29", "2c00d8"]
const RESET_INK := ["00ac14", "00d46d", "0ce4db", "018290", "3a2b86"]
## The bloom: outline close by, face, outline far out.
const LIGHT := [Vector3(.52, .09, .46), Vector3(.8, .66, .56), Vector3(1.34, .36, 1.16)]
const RESET_LIGHT := [Vector3(.48, .06, .61), Vector3(.28, .63, .54), Vector3(.46, .74, 1.3)]
const MASK := ["00ff00", "00ff00", "00ff00", "00ff00", "ff0000"]

const LOOK := preload("res://scripts/vfx/multiplier_badge.gdshader")

# Drawn by hand. The reference pictures show no Y and no e, so these two borrow the
# stroke widths of the others. A contour is x, y, corner radius and so on, base 0,
# top 1, y up.
const GLYPHS := {
	"0": [[-.289, 0, .27, .289, 0, .27, .289, 1, .27, -.289, 1, .27],
		[-.042, .835, .04, .042, .835, .04, .042, .18, .04, -.042, .18, .04]],
	"1": [[-.052, 0, 0, .187, 0, 0, .187, 1, 0, .07, 1, 0, .015, .905, .08, -.236, .83, 0,
		-.236, .72, 0, -.052, .72, 0]],
	"2": [[-.298, 0, 0, .252, 0, 0, .252, .165, 0, .045, .165, 0, .298, .52, .2, .298, 1, .26,
		-.294, 1, .26, -.294, .63, 0, -.045, .63, 0, -.045, .825, .04, .04, .825, .04,
		.04, .60, .1, -.298, .12, .1]],
	"3": [[-.298, .4, 0, -.298, 0, .25, .298, 0, .25, .298, .50, .15, .23, .53, .05,
		.292, .57, .1, .292, 1, .25, -.298, 1, .25, -.298, .655, 0, -.045, .655, 0,
		-.045, .83, .04, .042, .83, .04, .042, .595, .07, -.1, .595, 0, -.1, .475, 0,
		.042, .475, .07, .042, .165, .04, -.045, .165, .04, -.045, .4, 0]],
	"4": [[-.04, 0, 0, .255, 0, 0, .255, .185, 0, .325, .185, 0, .325, .37, 0, .255, .37, 0,
		.255, 1, 0, -.115, 1, 0, -.325, .345, 0, -.325, .185, 0, -.04, .185, 0],
		[-.01, .66, 0, -.01, .37, 0, -.1, .37, 0]],
	"5": [[-.3, .39, 0, -.3, 0, .24, .3, 0, .24, .3, .735, .17, .03, .735, .07, -.02, .69, 0,
		-.02, .81, 0, .25, .81, 0, .25, 1, 0, -.3, 1, 0, -.3, .475, 0, -.045, .475, 0,
		-.045, .575, .04, .042, .575, .04, .042, .155, .04, -.045, .155, .04, -.045, .39, 0]],
	"6": [[.288, .71, 0, .288, 1, .25, -.289, 1, .25, -.289, 0, .25, .289, 0, .25,
		.289, .655, .17, .0, .655, .06, -.042, .62, 0, -.042, .835, .04, .042, .835, .04,
		.042, .71, 0],
		[-.042, .505, .04, .042, .505, .04, .042, .165, .04, -.042, .165, .04]],
	"7": [[-.13, 0, 0, .13, 0, 0, .15, .33, .12, .265, .79, 0, .265, 1, 0, -.265, 1, 0,
		-.265, .8, 0, .02, .8, 0, -.12, .36, .12]],
	"8": [[-.292, 0, .25, .292, 0, .25, .292, .5, .13, .235, .53, .04, .282, .56, .1,
		.282, 1, .25, -.282, 1, .25, -.282, .56, .1, -.235, .53, .04, -.292, .5, .13],
		[-.042, .46, .04, .042, .46, .04, .042, .16, .04, -.042, .16, .04],
		[-.042, .84, .04, .042, .84, .04, .042, .62, .04, -.042, .62, .04]],
	"9": [[-.288, .29, 0, -.288, 0, .25, .289, 0, .25, .289, 1, .25, -.289, 1, .25,
		-.289, .345, .17, .0, .345, .06, .042, .38, 0, .042, .165, .04, -.042, .165, .04,
		-.042, .29, 0],
		[-.042, .835, .04, .042, .835, .04, .042, .495, .04, -.042, .495, .04]],
	"x": [[-.265, 0, 0, -.053, 0, 0, 0, .19, 0, .053, 0, 0, .265, 0, 0, .18, .42, 0,
		.265, .81, 0, .046, .81, 0, 0, .65, 0, -.046, .81, 0, -.265, .81, 0, -.18, .42, 0]],
	"W": [[-.375, 0, 0, -.07, 0, 0, 0, .52, 0, .07, 0, 0, .375, 0, 0, .515, 1, 0, .27, 1, 0,
		.21, .47, 0, .135, 1, 0, -.135, 1, 0, -.21, .47, 0, -.27, 1, 0, -.515, 1, 0]],
	"Y": [[-.135, 0, 0, .135, 0, 0, .135, .4, 0, .335, 1, 0, .08, 1, 0, 0, .68, 0,
		-.08, 1, 0, -.335, 1, 0, -.135, .4, 0]],
	"o": [[-.28, 0, .24, .28, 0, .24, .28, .84, .24, -.28, .84, .24],
		[-.04, .68, .04, .04, .68, .04, .04, .16, .04, -.04, .16, .04]],
	"a": [[-.29, 0, .17, -.02, 0, .08, .035, .07, 0, .035, 0, 0, .29, 0, 0, .29, .84, .22,
		-.28, .84, .22, -.28, .53, 0, -.035, .53, 0, -.035, .69, .035, .035, .69, .035,
		.035, .52, .06, -.29, .45, .12],
		[-.035, .35, .03, .035, .39, 0, .035, .15, .035, -.035, .15, .035]],
	"h": [[-.29, 0, 0, -.035, 0, 0, -.035, .68, .035, .035, .68, .035, .035, 0, 0,
		.29, 0, 0, .29, .84, .17, .06, .84, .1, -.035, .76, 0, -.035, 1, 0, -.29, 1, 0]],
	"e": [[.28, .32, 0, .28, 0, .24, -.28, 0, .24, -.28, .84, .24, .28, .84, .24, .28, .39, 0,
		-.035, .39, 0, -.035, .15, .035, .035, .15, .035, .035, .32, 0],
		[-.035, .5, 0, .035, .5, 0, .035, .69, .035, -.035, .69, .035]],
	"!": [[-.08, .29, 0, .08, .29, 0, .17, 1, 0, -.17, 1, 0],
		[-.13, 0, 0, .13, 0, 0, .13, .2, 0, -.13, .2, 0]],
}


class Toss:
	var count: int
	var origin: Vector3
	var age := -DELAY
	var label := MeshInstance3D.new()
	var flash := MeshInstance3D.new()


static var _labels: Array[QuadMesh] = []
static var _disc: QuadMesh
var tosses: Array[Toss] = []


func _init() -> void:
	# Before the fighters, so a new badge is first drawn at its first tick.
	process_physics_priority = -2
	# A lesson card stops the arena behind it, not the badge that ends the lesson.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	top_level = true


func _ready() -> void:
	if _disc:
		return
	# While the match loads. One label costs most of a 120 Hz tick.
	_disc = _quad(Vector2.ONE * FLASH_SPAN, 3)
	_disc.material.set_shader_parameter(&"span", FLASH_SPAN)
	for count in NUMERIC_CAP + 3:
		var ink := RESET_INK if count == 0 else INK
		var art := _picture(label(count), ink, 1)
		var mesh := _quad(art.get_size() * DIGIT_HEIGHT / RASTER, 4)
		mesh.material.set_shader_parameter(&"ink", art)
		mesh.material.set_shader_parameter(&"mask", _picture(label(count), MASK, .25))
		mesh.material.set_shader_parameter(&"em", Vector2.ONE * RASTER / art.get_size())
		var light := RESET_LIGHT if count == 0 else LIGHT
		mesh.material.set_shader_parameter(&"near_light", light[0])
		mesh.material.set_shader_parameter(&"face_light", light[1])
		mesh.material.set_shader_parameter(&"wide_light", light[2])
		_labels.append(mesh)


## Count 0 is the cyan reset.
func toss(count: int, at: Vector3) -> void:
	var badge := Toss.new()
	badge.count = count
	badge.origin = at
	badge.flash.mesh = _disc
	badge.label.mesh = _labels[mini(count, _labels.size() - 1)]
	for quad: MeshInstance3D in [badge.flash, badge.label]:
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		quad.position = badge.origin
		quad.hide()
		add_child(quad)
	tosses.append(badge)


func clear() -> void:
	for badge in tosses:
		_free(badge)
	tosses.clear()


func _physics_process(delta: float) -> void:
	for badge in tosses.duplicate():
		badge.age += delta
		var age: float = badge.age + .000001
		if age >= LIFETIME:
			_free(badge)
			tosses.erase(badge)
			continue
		badge.label.visible = age >= 0
		badge.label.position = badge.origin + Vector3.UP * rise(age)
		badge.label.set_instance_shader_parameter(&"opacity", opacity(age))
		badge.flash.visible = age >= 0 and age < FLASH_TIME
		badge.flash.set_instance_shader_parameter(&"flash", age / FLASH_TIME)


func _free(badge: Toss) -> void:
	badge.label.queue_free()
	badge.flash.queue_free()


## Metres above the origin.
static func rise(age: float) -> float:
	age = maxf(0, age)
	return RISE_SPEED * age - .5 * GRAVITY * age * age


## The first flash frame shows no label.
static func opacity(age: float) -> float:
	return clampf((age - .02) / .05, 0, 1) * clampf((LIFETIME - age) / (LIFETIME - FADE_START), 0, 1)


static func label(count: int) -> String:
	if count <= NUMERIC_CAP:
		return "%dx" % count
	return "Yeah!" if count == NUMERIC_CAP + 1 else "Woah!"


static func _quad(size: Vector2, priority: int) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = size
	mesh.material = ShaderMaterial.new()
	mesh.material.shader = LOOK
	mesh.material.render_priority = priority
	return mesh


static func _picture(text: String, ink: Array, scale: float) -> Texture2D:
	var image := Image.new()
	image.load_svg_from_string(_svg(text, ink), scale)
	image.premultiply_alpha()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _svg(text: String, ink: Array) -> String:
	var unit := RASTER
	var starts := PackedFloat32Array()
	var width := 0.0
	if text.ends_with("x"):
		# The digit sits on the same centre whatever its width.
		starts = [.3, .3 + X_OFFSET]
		width = starts[1] + .265
	else:
		unit *= WORD_SCALE
		for letter in text:
			var span := _span(letter)
			starts.append(width - span.x)
			width += span.y - span.x + LETTER_GAP
		width -= LETTER_GAP
	# All mip levels of the mask must keep the same centre.
	var size := (Vector2(width + 2 * MARGIN, 1 + 2 * MARGIN) * unit / 64).ceil() * 64
	var corner := (size / unit - Vector2(width, 1)) / 2
	var shape := ""
	for i in text.length():
		shape += _path(text[i], corner + Vector2(starts[i], 1), unit)
	var stroke := '<path d="%s" fill="none" stroke="#%s" stroke-width="%f" stroke-linejoin="round"%s/>'
	return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d"><defs>'
			+ '<linearGradient id="face" gradientUnits="userSpaceOnUse" x1="0" y1="%f" x2="0" y2="%f">'
			+ '<stop offset="0" stop-color="#%s"/><stop offset=".5" stop-color="#%s"/>'
			+ '<stop offset="1" stop-color="#%s"/></linearGradient>'
			+ '<clipPath id="in"><path d="%s"/></clipPath></defs>%s'
			+ '<path d="%s" fill="url(#face)"/>%s</svg>') % [
			size.x, size.y, corner.y * unit, (corner.y + 1) * unit, ink[0], ink[1], ink[2], shape,
			stroke % [shape, ink[4], LINE * unit * 2, ""],
			shape, stroke % [shape, ink[3], RIM * unit * 2, ' clip-path="url(#in)"']]


static func _span(letter: String) -> Vector2:
	var span := Vector2(INF, -INF)
	for contour: Array in GLYPHS[letter]:
		for i in range(0, contour.size(), 3):
			span = Vector2(minf(span.x, contour[i]), maxf(span.y, contour[i]))
	return span


static func _path(letter: String, at: Vector2, unit: float) -> String:
	var svg := ""
	for contour: Array in GLYPHS[letter]:
		var points := PackedVector3Array()
		for i in range(0, contour.size(), 3):
			points.append(Vector3(at.x + contour[i], at.y - contour[i + 1], contour[i + 2]) * unit)
		for i in points.size():
			var corner := points[i]
			var from := _corner(corner, points[i - 1])
			svg += "%s%f %f" % ["L" if i else "M", from.x, from.y]
			if corner.z > 0:
				var to := _corner(corner, points[(i + 1) % points.size()])
				svg += "Q%f %f %f %f" % [corner.x, corner.y, to.x, to.y]
		svg += "Z"
	return svg


# Where the rounding of a corner starts on the edge to the next one. Two rounded
# corners share the edge between them.
static func _corner(corner: Vector3, next: Vector3) -> Vector2:
	var at := Vector2(corner.x, corner.y)
	var edge := Vector2(next.x, next.y) - at
	return at + edge.limit_length(minf(corner.z, edge.length() * (.5 if next.z > 0 else 1.0)))
