extends Node3D
## ui_hud [20]. Broad glowing edge, floating cyan emblem and four knuckles.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
const TINTS := [Color("61eaff"), Color("09ff00"), Color("385aff"), Color("fff807"), Color("e00000")]
# Reference strip (1ueveCIqD-Q): pale cyan core, lavender ends, violet falloff.
const CORE := Color("d0fbff")
const ENDS := Color("c3b4f6")
const BLOOM := Color("7868c4")
# Fist scale from fighter-height ratios and the monitor-2338 reference frame (estimate).
const ICON_SCALE := 0.8
var width := 4.0
var stripe: MeshInstance3D
var _neutral := _strip_texture(false)
var _tintable := _strip_texture(true)


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(width * 1.08, .52)
	stripe = Parts.part(self, quad, Vector3(0, 0.05, 0.63), Vector3.ONE, Color.WHITE, true)
	var mat := stripe.material_override as StandardMaterial3D
	mat.albedo_texture = _neutral
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.texture_repeat = false

	var icon := Node3D.new()
	icon.position = Vector3(0, .52, .65)
	icon.scale = Vector3.ONE * ICON_SCALE
	add_child(icon)
	Parts.glow(icon, Vector3.ZERO, Vector2(1.0, 1.0), TINTS[0])
	Parts.part(icon, SphereMesh.new(), Vector3.ZERO, Vector3(.51,.37,.21), TINTS[0], true)
	Parts.part(icon, BoxMesh.new(), Vector3.DOWN * .18, Vector3(.33,.11,.15), Color.WHITE, true)
	for i in 4:
		var offset := Vector3((i - 1.5) * .128, .16 - .02 * absf(i - 1.5), .04)
		Parts.part(icon, SphereMesh.new(), offset, Vector3(.124,.24,.13), Color.WHITE, true)
	Parts.part(icon, SphereMesh.new(), Vector3(-.14,0,.1), Vector3(.25,.12,.11), Color.WHITE, true)


func set_holder(index: int) -> void:
	var mat := stripe.material_override as StandardMaterial3D
	mat.albedo_texture = _neutral if index < 0 else _tintable
	mat.albedo_color = Color.WHITE if index < 0 else TINTS[index + 1]


## Soft core plus a wider faint falloff; both ends fade out. The tintable
## version is white, so a holder colour multiplies it cleanly.
static func _strip_texture(tintable: bool) -> ImageTexture:
	var image := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	for x in 256:
		var u := absf(x / 255.0 * 2.0 - 1.0)
		var fade := 1.0 - smoothstep(0.86, 1.0, u)
		var core_color := CORE.lerp(ENDS, smoothstep(0.15, 0.8, u))
		for y in 64:
			var v := (y - 31.5) / 32.0
			var core := exp(-pow(v / 0.22, 2.0))
			var bloom := 0.65 * exp(-pow(v / 0.55, 2.0)) * (1.0 - smoothstep(0.8, 1.0, absf(v)))
			var color := Color.WHITE if tintable else BLOOM.lerp(core_color, core)
			color.a = maxf(core * 0.92, bloom) * fade
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
