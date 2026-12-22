extends SceneTree
## Validates plastic_toy.gdshader, PlasticToyMaterials presets & helpers,
## arena_environment.tres lighting setup, and grounded/airborne contact shadows.

const SHADER_PATH := "res://assets/shaders/plastic_toy.gdshader"
const ENV_PATH := "res://scenes/arena/arena_environment.tres"
const CONTACT_SHADOW_SCRIPT := preload("res://scripts/match/contact_shadow.gd")
const FIGHTER_SCENE := preload("res://scenes/fighter/ragdoll_fighter.tscn")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("[FAIL] plastic_materials_test: ", label)


func _run() -> void:
	var baseline_orphans: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)

	await _test_shader_compilation()
	_test_material_presets_and_helpers()
	_test_arena_environment()
	await _test_contact_shadow_behavior()

	await process_frame
	var final_orphans: float = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_check(final_orphans <= baseline_orphans, "no leaked orphan nodes (%.0f -> %.0f)" % [baseline_orphans, final_orphans])

	if _failures == 0:
		print("[PASS] plastic_materials_test (%d checks)" % _checks)
	else:
		printerr("[FAIL] plastic_materials_test (%d/%d failed)" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _test_shader_compilation() -> void:
	var shader := load(SHADER_PATH) as Shader
	_check(shader != null, "load plastic_toy.gdshader")
	if shader == null:
		return

	_check(not shader.code.is_empty(), "shader code non-empty")
	_check(shader.get_mode() == Shader.MODE_SPATIAL, "shader mode is MODE_SPATIAL")

	var uniforms: Array[String] = []
	for u in shader.get_shader_uniform_list():
		uniforms.append(str(u["name"]))
	for req in PlasticToyMaterials.REQUIRED_SHADER_UNIFORMS:
		_check(req in uniforms, "shader uniform present: " + req)

	# Attach to a live MeshInstance3D to force compilation & parameter binding in-tree.
	var mesh_inst := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.25
	sphere.height = 0.5
	mesh_inst.mesh = sphere
	var mat := PlasticToyMaterials.apply_to_mesh_instance(mesh_inst, PlasticToyMaterials.PRESET_GLOSSY_ABS, Color(0.18, 0.77, 0.31))
	_check(mat is ShaderMaterial and (mat as ShaderMaterial).shader == shader, "apply glossy_abs binds plastic_toy shader")
	root.add_child(mesh_inst)
	await process_frame
	mesh_inst.queue_free()
	await process_frame


func _test_material_presets_and_helpers() -> void:
	var expected_presets: Array[String] = [
		"glossy_abs",
		"matte_cloth_toy",
		"lacquered_wood",
		"painted_ceramic",
		"translucent_chi_plastic",
		"metallic_gong",
	]
	var actual_presets := PlasticToyMaterials.get_preset_names()
	_check(actual_presets.size() == expected_presets.size(), "preset count == 6")
	for name_key in expected_presets:
		_check(PlasticToyMaterials.has_preset(name_key), "has_preset: " + name_key)
		_check(not PlasticToyMaterials.get_preset_config(name_key).is_empty(), "preset config non-empty: " + name_key)

	# Full suite verification via zero-arg verify_material_params()
	var suite_res := PlasticToyMaterials.verify_material_params()
	_check(bool(suite_res.get("ok", false)), "verify_material_params() suite ok: " + str(suite_res.get("errors", [])))
	_check(int(suite_res.get("checked", 0)) > 50, "verify_material_params() checked count > 50")

	# Instantiate each preset via dedicated constructors and verify specific physical bounds
	var abs_mat := PlasticToyMaterials.glossy_abs(Color(0.89, 0.22, 0.18))
	_check(abs_mat != null, "glossy_abs() non-null")
	if abs_mat != null:
		var abs_r := float(abs_mat.get_shader_parameter("roughness"))
		var abs_cc := float(abs_mat.get_shader_parameter("clearcoat"))
		var abs_seam := float(abs_mat.get_shader_parameter("seam_strength"))
		var abs_sheen := float(abs_mat.get_shader_parameter("fresnel_sheen_strength"))
		_check(abs_r >= 0.14 and abs_r <= 0.28, "glossy_abs roughness in [0.14, 0.28]")
		_check(abs_cc >= 0.70, "glossy_abs clearcoat >= 0.70")
		_check(abs_seam > 0.0 and abs_sheen > 0.0, "glossy_abs seam and fresnel sheen enabled")
		_check(bool(PlasticToyMaterials.verify_material_params(abs_mat, "glossy_abs")["ok"]), "verify glossy_abs")

	var cloth_mat := PlasticToyMaterials.matte_cloth_toy()
	_check(cloth_mat != null and float(cloth_mat.get_shader_parameter("roughness")) > 0.5, "matte_cloth_toy matte roughness")
	_check(bool(PlasticToyMaterials.verify_material_params(cloth_mat, "matte_cloth_toy")["ok"]), "verify matte_cloth_toy")

	var wood_mat := PlasticToyMaterials.lacquered_wood()
	_check(wood_mat != null and float(wood_mat.get_shader_parameter("clearcoat")) >= 0.75, "lacquered_wood clearcoat")
	_check(bool(PlasticToyMaterials.verify_material_params(wood_mat, "lacquered_wood")["ok"]), "verify lacquered_wood")

	var ceramic_mat := PlasticToyMaterials.painted_ceramic()
	_check(ceramic_mat != null and float(ceramic_mat.get_shader_parameter("clearcoat")) >= 0.85, "painted_ceramic glaze clearcoat")
	_check(bool(PlasticToyMaterials.verify_material_params(ceramic_mat, "painted_ceramic")["ok"]), "verify painted_ceramic")

	var chi_mat := PlasticToyMaterials.translucent_chi_plastic(Color(0.25, 0.90, 1.0, 0.72))
	_check(chi_mat != null, "translucent_chi_plastic() non-null")
	if chi_mat != null:
		_check(chi_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "translucent_chi_plastic alpha transparency")
		_check(chi_mat.albedo_color.a > 0.1 and chi_mat.albedo_color.a < 0.99, "translucent_chi_plastic alpha range")
		_check(chi_mat.emission_enabled and chi_mat.clearcoat_enabled, "translucent_chi_plastic emission & clearcoat")
		_check(bool(PlasticToyMaterials.verify_material_params(chi_mat, "translucent_chi_plastic")["ok"]), "verify translucent_chi_plastic")

	var gong_mat := PlasticToyMaterials.metallic_gong()
	_check(gong_mat != null and float(gong_mat.get_shader_parameter("metallic")) >= 0.80, "metallic_gong high metallic")
	_check(bool(PlasticToyMaterials.verify_material_params(gong_mat, "metallic_gong")["ok"]), "verify metallic_gong")

	# Exercise apply_to_mesh_instance for every preset + paint accent & combat FX helpers
	var holder := Node3D.new()
	var test_mesh := MeshInstance3D.new()
	test_mesh.mesh = BoxMesh.new()
	holder.add_child(test_mesh)
	var custom_col := Color(0.18, 0.53, 0.96, 1.0)
	for preset_name in expected_presets:
		var applied := PlasticToyMaterials.apply_to_mesh_instance(test_mesh, preset_name, custom_col)
		_check(applied != null and test_mesh.material_override == applied, "apply_to_mesh_instance override: " + preset_name)
		_check(bool(PlasticToyMaterials.verify_material_params(applied, preset_name)["ok"]), "applied material valid: " + preset_name)

		var surf_applied := PlasticToyMaterials.apply_to_mesh_instance(test_mesh, preset_name, custom_col, 0)
		_check(surf_applied != null and test_mesh.get_surface_override_material(0) == surf_applied, "apply_to_mesh_instance surface 0: " + preset_name)

	# Paint accent mask + combat FX mutation checks
	var mask_img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	mask_img.fill(Color(1.0, 1.0, 1.0, 1.0))
	var mask_tex := ImageTexture.create_from_image(mask_img)
	PlasticToyMaterials.set_paint_accent(abs_mat, Color(0.96, 0.78, 0.14), mask_tex, 0.85, 0.30)
	_check(is_equal_approx(float(abs_mat.get_shader_parameter("paint_accent_strength")), 0.85), "set_paint_accent strength")
	_check(abs_mat.get_shader_parameter("paint_accent_mask") == mask_tex, "set_paint_accent mask bound")

	PlasticToyMaterials.set_combat_fx(abs_mat, 0.75, 0.50, Color(0.25, 0.93, 1.0))
	_check(is_equal_approx(float(abs_mat.get_shader_parameter("chi_glow")), 0.75), "set_combat_fx chi_glow")
	_check(is_equal_approx(float(abs_mat.get_shader_parameter("hit_flash")), 0.50), "set_combat_fx hit_flash")
	_check(bool(PlasticToyMaterials.verify_material_params(abs_mat, "glossy_abs")["ok"]), "verify after paint & FX updates")

	PlasticToyMaterials.set_base_color(chi_mat, Color(1.0, 0.75, 0.20, 1.0))
	_check(is_equal_approx(chi_mat.albedo_color.r, 1.0) and chi_mat.albedo_color.a < 0.95, "set_base_color preserves translucent alpha")

	var hierarchy_mats := PlasticToyMaterials.apply_to_hierarchy(holder, "lacquered_wood", Color(0.60, 0.22, 0.14))
	_check(hierarchy_mats.size() == 1, "apply_to_hierarchy applied 1 mesh")
	holder.free()

	# Negative test: verify_material_params catches out-of-range roughness & null shader
	var bad_mat := ShaderMaterial.new()
	_check(not bool(PlasticToyMaterials.verify_material_params(bad_mat)["ok"]), "verify rejects null-shader ShaderMaterial")
	var bad_rough := PlasticToyMaterials.glossy_abs()
	bad_rough.set_shader_parameter("roughness", 0.95)
	_check(not bool(PlasticToyMaterials.verify_material_params(bad_rough, "glossy_abs")["ok"]), "verify rejects out-of-band glossy_abs roughness")


func _test_arena_environment() -> void:
	var env := load(ENV_PATH) as Environment
	_check(env != null, "load arena_environment.tres")
	if env == null:
		return

	_check(env.background_mode == Environment.BG_SKY, "environment background_mode is BG_SKY")
	_check(env.sky != null and env.sky.sky_material is ProceduralSkyMaterial, "ProceduralSkyMaterial present")
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat := env.sky.sky_material as ProceduralSkyMaterial
		_check(sky_mat.sky_horizon_color.r > sky_mat.sky_horizon_color.b, "golden-hour warm horizon")
		_check(sky_mat.sky_top_color.b > sky_mat.sky_top_color.r, "cool cerulean sky zenith")
		_check(sky_mat.sky_energy_multiplier >= 0.8 and sky_mat.sky_energy_multiplier <= 1.8, "sky energy in clean range")

	_check(env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY, "ambient_light_source uses SKY fill")
	_check(env.ambient_light_sky_contribution >= 0.35 and env.ambient_light_sky_contribution <= 0.85, "sky contribution balanced")
	_check(env.ambient_light_energy >= 0.25 and env.ambient_light_energy <= 0.75, "ambient energy avoids washing out plastic")
	_check(env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY, "reflected light from sky for clearcoat")

	_check(env.tonemap_mode == Environment.TONE_MAPPER_ACES, "ACES tonemap enabled")
	_check(env.tonemap_exposure >= 0.75 and env.tonemap_exposure <= 1.25, "tonemap exposure in valid range")
	_check(env.tonemap_white >= 2.0 and env.tonemap_white <= 12.0, "tonemap white in valid range")

	_check(env.glow_enabled, "glow enabled for Chi accents")
	_check(env.glow_intensity > 0.1 and env.glow_intensity <= 0.9, "glow intensity restrained")
	_check(env.glow_hdr_threshold >= 1.0, "glow HDR threshold protects base plastic")

	_check(env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH, "depth fog enabled")
	_check(is_equal_approx(env.fog_depth_begin, 23.0), "fog_depth_begin == 23.0")
	_check(env.fog_depth_end > env.fog_depth_begin + 10.0, "fog_depth_end beyond begin")


func _test_contact_shadow_behavior() -> void:
	var arena_root := Node3D.new()
	root.add_child(arena_root)

	# Minimal Layer-1 World deck matching arena surface Y = 0.0 on X in [-6, +6]
	var deck := StaticBody3D.new()
	deck.collision_layer = RagdollFighter.LAYER_WORLD
	deck.collision_mask = 0
	deck.position = Vector3(0.0, -0.5, 0.0)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12.0, 1.0, 4.0)
	col.shape = box
	deck.add_child(col)
	arena_root.add_child(deck)

	var fighter_node := FIGHTER_SCENE.instantiate()
	var fighter := fighter_node as RagdollFighter
	_check(fighter != null, "instantiate RagdollFighter")
	if fighter == null:
		if fighter_node != null:
			fighter_node.free()
		arena_root.queue_free()
		await process_frame
		await process_frame
		return
	arena_root.add_child(fighter)
	fighter.setup(0, Color(0.18, 0.77, 0.31), Vector3(0.0, 1.2, 0.0), false, 0)

	var shadow_node := CONTACT_SHADOW_SCRIPT.new()
	var shadow := shadow_node as MeshInstance3D
	_check(shadow != null, "instantiate contact shadow")
	if shadow == null:
		if shadow_node is Node:
			(shadow_node as Node).free()
		arena_root.queue_free()
		await process_frame
		await process_frame
		return
	fighter.add_child(shadow)

	# 1. Grounded settle over deck
	for _i in 24:
		await physics_frame
	_check(shadow.visible, "contact shadow visible when grounded")
	_check(absf(shadow.global_position.y - 0.012) < 0.08, "grounded shadow rests cleanly on Y=0 deck")
	var grounded_scale_x: float = shadow.scale.x
	var grounded_trans: float = shadow.transparency

	# 2. Airborne figure above deck (simulate high jump / juggle at Y = 4.6)
	fighter.respawn_at(Vector3(0.0, 4.6, 0.0))
	await physics_frame
	await physics_frame
	_check(not fighter.is_grounded(), "fighter airborne after high respawn")
	_check(shadow.visible, "contact shadow stays visible beneath airborne figure")
	_check(absf(shadow.global_position.y - 0.012) < 0.08, "airborne shadow projects onto deck Y=0")
	_check(shadow.scale.x < grounded_scale_x, "airborne shadow tightens with height")
	_check(shadow.transparency > grounded_trans, "airborne shadow softens smoothly with height")

	# 3. Over lethal drop (no floor below X = -14.0)
	fighter.respawn_at(Vector3(-14.0, 2.0, 0.0))
	await physics_frame
	await physics_frame
	_check(not shadow.visible, "contact shadow hides cleanly over open drop")

	arena_root.queue_free()
	await process_frame
	await process_frame
