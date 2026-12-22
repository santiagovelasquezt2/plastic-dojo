class_name PlasticToyMaterials
extends RefCounted
## Reusable toy-material factory for Plastic Dojo fighters, props, and diorama arenas.
## Provides Plastic Dojo inspired presets backed by res://assets/shaders/plastic_toy.gdshader
## plus true alpha-translucent Chi plastic via StandardMaterial3D.

const SHADER_PATH: String = "res://assets/shaders/plastic_toy.gdshader"

const PRESET_GLOSSY_ABS: String = "glossy_abs"
const PRESET_MATTE_CLOTH_TOY: String = "matte_cloth_toy"
const PRESET_LACQUERED_WOOD: String = "lacquered_wood"
const PRESET_PAINTED_CERAMIC: String = "painted_ceramic"
const PRESET_TRANSLUCENT_CHI_PLASTIC: String = "translucent_chi_plastic"
const PRESET_METALLIC_GONG: String = "metallic_gong"

const PRESET_NAMES: Array[String] = [
	PRESET_GLOSSY_ABS,
	PRESET_MATTE_CLOTH_TOY,
	PRESET_LACQUERED_WOOD,
	PRESET_PAINTED_CERAMIC,
	PRESET_TRANSLUCENT_CHI_PLASTIC,
	PRESET_METALLIC_GONG,
]

const REQUIRED_SHADER_UNIFORMS: Array[String] = [
	"base_color",
	"roughness",
	"metallic",
	"specular",
	"clearcoat",
	"clearcoat_roughness",
	"fresnel_sheen_color",
	"fresnel_sheen_strength",
	"fresnel_power",
	"rim_color",
	"rim_strength",
	"subsurface_tint",
	"subsurface_strength",
	"seam_strength",
	"seam_width",
	"seam_ao_strength",
	"micro_grain_strength",
	"micro_grain_scale",
	"paint_accent_mask",
	"paint_accent_color",
	"paint_accent_strength",
	"paint_accent_roughness",
	"chi_glow",
	"chi_color",
	"hit_flash",
]

const PRESET_CONFIGS: Dictionary = {
	PRESET_GLOSSY_ABS: {
		"kind": "shader",
		"base_color": Color(0.89, 0.24, 0.19, 1.0),
		"roughness": 0.20,
		"metallic": 0.0,
		"specular": 0.58,
		"clearcoat": 0.86,
		"clearcoat_roughness": 0.14,
		"fresnel_sheen_color": Color(1.0, 0.94, 0.84, 1.0),
		"fresnel_sheen_strength": 0.26,
		"fresnel_power": 3.2,
		"rim_color": Color(1.0, 0.86, 0.66, 1.0),
		"rim_strength": 0.22,
		"subsurface_tint": Color(1.0, 0.72, 0.52, 1.0),
		"subsurface_strength": 0.14,
		"seam_strength": 0.38,
		"seam_width": 0.014,
		"seam_ao_strength": 0.32,
		"micro_grain_strength": 0.03,
		"micro_grain_scale": 48.0,
		"paint_accent_color": Color(0.98, 0.84, 0.30, 1.0),
		"paint_accent_strength": 0.0,
		"paint_accent_roughness": 0.34,
	},
	PRESET_MATTE_CLOTH_TOY: {
		"kind": "shader",
		"base_color": Color(0.93, 0.88, 0.78, 1.0),
		"roughness": 0.68,
		"metallic": 0.0,
		"specular": 0.32,
		"clearcoat": 0.12,
		"clearcoat_roughness": 0.42,
		"fresnel_sheen_color": Color(1.0, 0.95, 0.88, 1.0),
		"fresnel_sheen_strength": 0.20,
		"fresnel_power": 2.6,
		"rim_color": Color(1.0, 0.90, 0.75, 1.0),
		"rim_strength": 0.16,
		"subsurface_tint": Color(1.0, 0.82, 0.66, 1.0),
		"subsurface_strength": 0.08,
		"seam_strength": 0.22,
		"seam_width": 0.016,
		"seam_ao_strength": 0.24,
		"micro_grain_strength": 0.18,
		"micro_grain_scale": 82.0,
		"paint_accent_color": Color(0.84, 0.22, 0.18, 1.0),
		"paint_accent_strength": 0.0,
		"paint_accent_roughness": 0.58,
	},
	PRESET_LACQUERED_WOOD: {
		"kind": "shader",
		"base_color": Color(0.56, 0.20, 0.12, 1.0),
		"roughness": 0.26,
		"metallic": 0.0,
		"specular": 0.55,
		"clearcoat": 0.90,
		"clearcoat_roughness": 0.13,
		"fresnel_sheen_color": Color(1.0, 0.88, 0.72, 1.0),
		"fresnel_sheen_strength": 0.22,
		"fresnel_power": 3.4,
		"rim_color": Color(1.0, 0.82, 0.58, 1.0),
		"rim_strength": 0.16,
		"subsurface_tint": Color(0.95, 0.55, 0.30, 1.0),
		"subsurface_strength": 0.06,
		"seam_strength": 0.12,
		"seam_width": 0.012,
		"seam_ao_strength": 0.18,
		"micro_grain_strength": 0.11,
		"micro_grain_scale": 34.0,
		"paint_accent_color": Color(0.92, 0.74, 0.28, 1.0),
		"paint_accent_strength": 0.0,
		"paint_accent_roughness": 0.24,
	},
	PRESET_PAINTED_CERAMIC: {
		"kind": "shader",
		"base_color": Color(0.79, 0.36, 0.20, 1.0),
		"roughness": 0.17,
		"metallic": 0.0,
		"specular": 0.64,
		"clearcoat": 0.95,
		"clearcoat_roughness": 0.09,
		"fresnel_sheen_color": Color(1.0, 0.96, 0.90, 1.0),
		"fresnel_sheen_strength": 0.30,
		"fresnel_power": 3.6,
		"rim_color": Color(1.0, 0.88, 0.70, 1.0),
		"rim_strength": 0.20,
		"subsurface_tint": Color(1.0, 0.74, 0.55, 1.0),
		"subsurface_strength": 0.05,
		"seam_strength": 0.08,
		"seam_width": 0.010,
		"seam_ao_strength": 0.14,
		"micro_grain_strength": 0.04,
		"micro_grain_scale": 64.0,
		"paint_accent_color": Color(0.96, 0.92, 0.84, 1.0),
		"paint_accent_strength": 0.0,
		"paint_accent_roughness": 0.20,
	},
	PRESET_TRANSLUCENT_CHI_PLASTIC: {
		"kind": "translucent",
		"base_color": Color(0.22, 0.86, 1.0, 0.72),
		"alpha": 0.72,
		"roughness": 0.15,
		"metallic": 0.0,
		"specular": 0.62,
		"clearcoat": 0.92,
		"clearcoat_roughness": 0.10,
		"rim": 0.68,
		"rim_tint": 0.45,
		"emission_energy": 0.90,
		"backlight_strength": 0.60,
	},
	PRESET_METALLIC_GONG: {
		"kind": "shader",
		"base_color": Color(0.86, 0.67, 0.26, 1.0),
		"roughness": 0.24,
		"metallic": 0.88,
		"specular": 0.70,
		"clearcoat": 0.38,
		"clearcoat_roughness": 0.18,
		"fresnel_sheen_color": Color(1.0, 0.93, 0.74, 1.0),
		"fresnel_sheen_strength": 0.24,
		"fresnel_power": 3.0,
		"rim_color": Color(1.0, 0.88, 0.56, 1.0),
		"rim_strength": 0.18,
		"subsurface_tint": Color(1.0, 0.85, 0.45, 1.0),
		"subsurface_strength": 0.0,
		"seam_strength": 0.05,
		"seam_width": 0.010,
		"seam_ao_strength": 0.10,
		"micro_grain_strength": 0.09,
		"micro_grain_scale": 96.0,
		"paint_accent_color": Color(0.68, 0.16, 0.12, 1.0),
		"paint_accent_strength": 0.0,
		"paint_accent_roughness": 0.30,
	},
}

static var _cached_shader: Shader = null


static func load_shader() -> Shader:
	if _cached_shader == null and ResourceLoader.exists(SHADER_PATH):
		_cached_shader = load(SHADER_PATH) as Shader
	return _cached_shader


static func get_preset_names() -> Array[String]:
	return PRESET_NAMES.duplicate()


static func has_preset(preset: String) -> bool:
	return PRESET_CONFIGS.has(preset)


static func get_preset_config(preset: String) -> Dictionary:
	if not PRESET_CONFIGS.has(preset):
		return {}
	return (PRESET_CONFIGS[preset] as Dictionary).duplicate(true)


static func create_material(preset: String = PRESET_GLOSSY_ABS, color: Variant = null, overrides: Dictionary = {}) -> Material:
	if not PRESET_CONFIGS.has(preset):
		push_warning("PlasticToyMaterials: unknown preset '%s', falling back to '%s'." % [preset, PRESET_GLOSSY_ABS])
		preset = PRESET_GLOSSY_ABS

	var cfg: Dictionary = (PRESET_CONFIGS[preset] as Dictionary).duplicate(true)
	for key in overrides:
		cfg[key] = overrides[key]

	var resolved_color: Color = cfg["base_color"] as Color
	if color is Color:
		resolved_color = color as Color
	elif color is String and Color.html_is_valid(color as String):
		resolved_color = Color(color as String)

	if str(cfg.get("kind", "shader")) == "translucent":
		return _build_translucent_material(cfg, resolved_color)
	return _build_shader_material(cfg, resolved_color)


static func glossy_abs(color: Variant = null, overrides: Dictionary = {}) -> ShaderMaterial:
	return create_material(PRESET_GLOSSY_ABS, color, overrides) as ShaderMaterial


static func matte_cloth_toy(color: Variant = null, overrides: Dictionary = {}) -> ShaderMaterial:
	return create_material(PRESET_MATTE_CLOTH_TOY, color, overrides) as ShaderMaterial


static func lacquered_wood(color: Variant = null, overrides: Dictionary = {}) -> ShaderMaterial:
	return create_material(PRESET_LACQUERED_WOOD, color, overrides) as ShaderMaterial


static func painted_ceramic(color: Variant = null, overrides: Dictionary = {}) -> ShaderMaterial:
	return create_material(PRESET_PAINTED_CERAMIC, color, overrides) as ShaderMaterial


static func translucent_chi_plastic(color: Variant = null, overrides: Dictionary = {}) -> StandardMaterial3D:
	return create_material(PRESET_TRANSLUCENT_CHI_PLASTIC, color, overrides) as StandardMaterial3D


static func metallic_gong(color: Variant = null, overrides: Dictionary = {}) -> ShaderMaterial:
	return create_material(PRESET_METALLIC_GONG, color, overrides) as ShaderMaterial


static func apply_to_mesh_instance(
	mesh_instance: MeshInstance3D,
	preset: String = PRESET_GLOSSY_ABS,
	color: Variant = null,
	surface_index: int = -1,
	overrides: Dictionary = {}
) -> Material:
	if mesh_instance == null:
		push_warning("PlasticToyMaterials.apply_to_mesh_instance: mesh_instance is null.")
		return null
	var mat := create_material(preset, color, overrides)
	if mat == null:
		return null
	if surface_index >= 0 and mesh_instance.mesh != null and surface_index < mesh_instance.mesh.get_surface_count():
		mesh_instance.set_surface_override_material(surface_index, mat)
	else:
		mesh_instance.material_override = mat
	return mat


static func apply_to_hierarchy(
	root_node: Node,
	preset: String = PRESET_GLOSSY_ABS,
	color: Variant = null,
	preserve_textured_surfaces: bool = true,
	overrides: Dictionary = {}
) -> Array[Material]:
	var applied: Array[Material] = []
	if root_node == null:
		return applied
	var shared_mat := create_material(preset, color, overrides)
	if shared_mat == null:
		return applied
	var nodes: Array[Node] = root_node.find_children("*", "MeshInstance3D", true, false)
	if root_node is MeshInstance3D:
		nodes.push_front(root_node)
	for node in nodes:
		var mesh_inst := node as MeshInstance3D
		if mesh_inst == null or mesh_inst.mesh == null:
			continue
		var surface_count := mesh_inst.mesh.get_surface_count()
		if not preserve_textured_surfaces or surface_count <= 0:
			mesh_inst.material_override = shared_mat
			applied.append(shared_mat)
			continue
		var any_textured := false
		for s in surface_count:
			var existing := mesh_inst.get_active_material(s)
			if existing is StandardMaterial3D and (existing as StandardMaterial3D).albedo_texture != null:
				any_textured = true
				break
		if not any_textured:
			mesh_inst.material_override = shared_mat
			applied.append(shared_mat)
		else:
			for s in surface_count:
				var existing := mesh_inst.get_active_material(s)
				if existing is StandardMaterial3D and (existing as StandardMaterial3D).albedo_texture != null:
					continue
				mesh_inst.set_surface_override_material(s, shared_mat)
				applied.append(shared_mat)
	return applied


static func set_base_color(mat: Material, color: Color) -> void:
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		sm.set_shader_parameter("base_color", Color(color.r, color.g, color.b, 1.0))
	elif mat is StandardMaterial3D:
		var std := mat as StandardMaterial3D
		var a := std.albedo_color.a if std.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else color.a
		std.albedo_color = Color(color.r, color.g, color.b, a)
		if std.emission_enabled:
			std.emission = Color(color.r, color.g, color.b, 1.0)
		if std.backlight_enabled:
			std.backlight = Color(color.r, color.g, color.b, 1.0) * 0.6


static func set_paint_accent(
	mat: Material,
	accent_color: Color,
	mask: Texture2D = null,
	strength: float = 1.0,
	accent_roughness: float = 0.34
) -> void:
	if not (mat is ShaderMaterial):
		return
	var sm := mat as ShaderMaterial
	sm.set_shader_parameter("paint_accent_color", Color(accent_color.r, accent_color.g, accent_color.b, 1.0))
	sm.set_shader_parameter("paint_accent_strength", clampf(strength, 0.0, 1.0))
	sm.set_shader_parameter("paint_accent_roughness", clampf(accent_roughness, 0.04, 1.0))
	if mask != null:
		sm.set_shader_parameter("paint_accent_mask", mask)


static func set_combat_fx(mat: Material, chi_glow: float = 0.0, hit_flash: float = 0.0, chi_color: Variant = null) -> void:
	var clamped_chi := clampf(chi_glow, 0.0, 1.0)
	var clamped_flash := clampf(hit_flash, 0.0, 1.0)
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		sm.set_shader_parameter("chi_glow", clamped_chi)
		sm.set_shader_parameter("hit_flash", clamped_flash)
		if chi_color is Color:
			sm.set_shader_parameter("chi_color", chi_color as Color)
	elif mat is StandardMaterial3D:
		var std := mat as StandardMaterial3D
		if chi_color is Color:
			std.emission = chi_color as Color
		std.emission_enabled = true
		std.emission_energy_multiplier = 0.90 + clamped_chi * 1.6 + clamped_flash * 2.2


static func verify_material_params(mat: Material = null, preset: String = "") -> Dictionary:
	var errors: Array[String] = []
	var checked: int = 0

	if mat == null:
		var shader := load_shader()
		checked += 1
		if shader == null:
			errors.append("Missing shader at " + SHADER_PATH)
		else:
			var uniform_names: Array[String] = []
			for u in shader.get_shader_uniform_list():
				uniform_names.append(str(u["name"]))
			for req in REQUIRED_SHADER_UNIFORMS:
				checked += 1
				if not (req in uniform_names):
					errors.append("Shader missing required uniform: " + req)

		for preset_name in PRESET_NAMES:
			var sample := create_material(preset_name)
			var sub := verify_material_params(sample, preset_name)
			checked += int(sub["checked"])
			for err in (sub["errors"] as Array):
				errors.append(str(err))

		return {
			"ok": errors.is_empty(),
			"checked": checked,
			"errors": errors,
		}

	var tag := preset if not preset.is_empty() else mat.get_class()
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		checked += 1
		if sm.shader == null:
			errors.append("%s: ShaderMaterial has null shader" % tag)
			return {"ok": false, "checked": checked, "errors": errors}

		var color_val: Variant = sm.get_shader_parameter("base_color")
		checked += 1
		if not (color_val is Color) or not _is_valid_color(color_val as Color):
			errors.append("%s: invalid base_color" % tag)

		var float_bounds := {
			"roughness": Vector2(0.04, 1.0),
			"metallic": Vector2(0.0, 1.0),
			"specular": Vector2(0.0, 1.0),
			"clearcoat": Vector2(0.0, 1.0),
			"clearcoat_roughness": Vector2(0.02, 1.0),
			"fresnel_sheen_strength": Vector2(0.0, 1.0),
			"fresnel_power": Vector2(1.0, 8.0),
			"rim_strength": Vector2(0.0, 1.0),
			"subsurface_strength": Vector2(0.0, 1.0),
			"seam_strength": Vector2(0.0, 1.0),
			"seam_width": Vector2(0.002, 0.08),
			"seam_ao_strength": Vector2(0.0, 1.0),
			"micro_grain_strength": Vector2(0.0, 1.0),
			"micro_grain_scale": Vector2(4.0, 180.0),
			"paint_accent_strength": Vector2(0.0, 1.0),
			"paint_accent_roughness": Vector2(0.04, 1.0),
			"chi_glow": Vector2(0.0, 1.0),
			"hit_flash": Vector2(0.0, 1.0),
		}
		for param_name in float_bounds:
			var bounds: Vector2 = float_bounds[param_name] as Vector2
			var raw: Variant = sm.get_shader_parameter(param_name)
			checked += 1
			if not (raw is float or raw is int):
				errors.append("%s: parameter '%s' missing or non-numeric" % [tag, param_name])
				continue
			var val := float(raw)
			if is_nan(val) or is_inf(val) or val < bounds.x - 0.0001 or val > bounds.y + 0.0001:
				errors.append("%s: parameter '%s'=%.4f outside [%.4f, %.4f]" % [tag, param_name, val, bounds.x, bounds.y])

		if preset == PRESET_GLOSSY_ABS:
			var r := float(sm.get_shader_parameter("roughness"))
			checked += 1
			if r < 0.14 or r > 0.28:
				errors.append("glossy_abs roughness %.3f outside ABS target [0.14, 0.28]" % r)
		elif preset == PRESET_METALLIC_GONG:
			var m := float(sm.get_shader_parameter("metallic"))
			checked += 1
			if m < 0.7:
				errors.append("metallic_gong metallic %.3f below 0.70" % m)
	elif mat is StandardMaterial3D:
		var std := mat as StandardMaterial3D
		checked += 4
		if not _is_valid_color(std.albedo_color):
			errors.append("%s: invalid albedo_color" % tag)
		if std.roughness < 0.04 or std.roughness > 1.0:
			errors.append("%s: roughness %.3f outside [0.04, 1.0]" % [tag, std.roughness])
		if std.metallic < 0.0 or std.metallic > 1.0:
			errors.append("%s: metallic %.3f outside [0.0, 1.0]" % [tag, std.metallic])
		if std.clearcoat_enabled and (std.clearcoat < 0.0 or std.clearcoat > 1.0):
			errors.append("%s: clearcoat %.3f outside [0.0, 1.0]" % [tag, std.clearcoat])
		if preset == PRESET_TRANSLUCENT_CHI_PLASTIC:
			checked += 3
			if std.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
				errors.append("translucent_chi_plastic must enable TRANSPARENCY_ALPHA")
			if std.albedo_color.a <= 0.1 or std.albedo_color.a >= 0.99:
				errors.append("translucent_chi_plastic alpha %.3f outside (0.1, 0.99)" % std.albedo_color.a)
			if not std.emission_enabled or not std.clearcoat_enabled:
				errors.append("translucent_chi_plastic must enable emission and clearcoat")
	else:
		checked += 1
		errors.append("%s: unsupported material type %s" % [tag, mat.get_class()])

	return {
		"ok": errors.is_empty(),
		"checked": checked,
		"errors": errors,
	}


static func _build_shader_material(cfg: Dictionary, resolved_color: Color) -> ShaderMaterial:
	var shader := load_shader()
	if shader == null:
		push_error("PlasticToyMaterials: failed to load shader at " + SHADER_PATH)
		return null
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("base_color", Color(resolved_color.r, resolved_color.g, resolved_color.b, 1.0))
	mat.set_shader_parameter("use_vertex_color_mask", bool(cfg.get("use_vertex_color_mask", false)))
	mat.set_shader_parameter("roughness", clampf(float(cfg.get("roughness", 0.20)), 0.04, 1.0))
	mat.set_shader_parameter("metallic", clampf(float(cfg.get("metallic", 0.0)), 0.0, 1.0))
	mat.set_shader_parameter("specular", clampf(float(cfg.get("specular", 0.58)), 0.0, 1.0))
	mat.set_shader_parameter("clearcoat", clampf(float(cfg.get("clearcoat", 0.86)), 0.0, 1.0))
	mat.set_shader_parameter("clearcoat_roughness", clampf(float(cfg.get("clearcoat_roughness", 0.14)), 0.02, 1.0))
	mat.set_shader_parameter("fresnel_sheen_color", cfg.get("fresnel_sheen_color", Color(1.0, 0.94, 0.84, 1.0)))
	mat.set_shader_parameter("fresnel_sheen_strength", clampf(float(cfg.get("fresnel_sheen_strength", 0.26)), 0.0, 1.0))
	mat.set_shader_parameter("fresnel_power", clampf(float(cfg.get("fresnel_power", 3.2)), 1.0, 8.0))
	mat.set_shader_parameter("rim_color", cfg.get("rim_color", Color(1.0, 0.86, 0.66, 1.0)))
	mat.set_shader_parameter("rim_strength", clampf(float(cfg.get("rim_strength", 0.22)), 0.0, 1.0))
	mat.set_shader_parameter("subsurface_tint", cfg.get("subsurface_tint", Color(1.0, 0.72, 0.52, 1.0)))
	mat.set_shader_parameter("subsurface_strength", clampf(float(cfg.get("subsurface_strength", 0.14)), 0.0, 1.0))
	mat.set_shader_parameter("seam_strength", clampf(float(cfg.get("seam_strength", 0.38)), 0.0, 1.0))
	mat.set_shader_parameter("seam_width", clampf(float(cfg.get("seam_width", 0.014)), 0.002, 0.08))
	mat.set_shader_parameter("seam_ao_strength", clampf(float(cfg.get("seam_ao_strength", 0.32)), 0.0, 1.0))
	mat.set_shader_parameter("micro_grain_strength", clampf(float(cfg.get("micro_grain_strength", 0.03)), 0.0, 1.0))
	mat.set_shader_parameter("micro_grain_scale", clampf(float(cfg.get("micro_grain_scale", 48.0)), 4.0, 180.0))
	mat.set_shader_parameter("paint_accent_color", cfg.get("paint_accent_color", Color(0.98, 0.84, 0.30, 1.0)))
	mat.set_shader_parameter("paint_accent_strength", clampf(float(cfg.get("paint_accent_strength", 0.0)), 0.0, 1.0))
	mat.set_shader_parameter("paint_accent_roughness", clampf(float(cfg.get("paint_accent_roughness", 0.34)), 0.04, 1.0))
	mat.set_shader_parameter("chi_glow", clampf(float(cfg.get("chi_glow", 0.0)), 0.0, 1.0))
	mat.set_shader_parameter("chi_color", cfg.get("chi_color", Color(0.22, 0.90, 1.0, 1.0)))
	mat.set_shader_parameter("hit_flash", clampf(float(cfg.get("hit_flash", 0.0)), 0.0, 1.0))
	if cfg.has("albedo_texture") and cfg["albedo_texture"] is Texture2D:
		mat.set_shader_parameter("albedo_texture", cfg["albedo_texture"])
	if cfg.has("paint_accent_mask") and cfg["paint_accent_mask"] is Texture2D:
		mat.set_shader_parameter("paint_accent_mask", cfg["paint_accent_mask"])
	return mat


static func _build_translucent_material(cfg: Dictionary, resolved_color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var alpha := clampf(float(cfg.get("alpha", resolved_color.a)), 0.15, 0.95)
	if resolved_color.a < 0.99 and not cfg.has("alpha"):
		alpha = clampf(resolved_color.a, 0.15, 0.95)
	var rgb := Color(resolved_color.r, resolved_color.g, resolved_color.b, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	mat.albedo_color = Color(rgb.r, rgb.g, rgb.b, alpha)
	mat.roughness = clampf(float(cfg.get("roughness", 0.15)), 0.04, 1.0)
	mat.metallic = clampf(float(cfg.get("metallic", 0.0)), 0.0, 1.0)
	mat.metallic_specular = clampf(float(cfg.get("specular", 0.62)), 0.0, 1.0)
	mat.clearcoat_enabled = true
	mat.clearcoat = clampf(float(cfg.get("clearcoat", 0.92)), 0.0, 1.0)
	mat.clearcoat_roughness = clampf(float(cfg.get("clearcoat_roughness", 0.10)), 0.02, 1.0)
	mat.rim_enabled = true
	mat.rim = clampf(float(cfg.get("rim", 0.68)), 0.0, 1.0)
	mat.rim_tint = clampf(float(cfg.get("rim_tint", 0.45)), 0.0, 1.0)
	mat.backlight_enabled = true
	mat.backlight = rgb * clampf(float(cfg.get("backlight_strength", 0.60)), 0.0, 1.0)
	mat.emission_enabled = true
	mat.emission = rgb
	mat.emission_energy_multiplier = maxf(0.0, float(cfg.get("emission_energy", 0.90)))
	return mat


static func _is_valid_color(c: Color) -> bool:
	return not (is_nan(c.r) or is_nan(c.g) or is_nan(c.b) or is_nan(c.a)
		or is_inf(c.r) or is_inf(c.g) or is_inf(c.b) or is_inf(c.a)
		or c.r < 0.0 or c.g < 0.0 or c.b < 0.0 or c.a < 0.0)
