extends SceneTree
## Run in an empty project. Pass the absolute game folder after --.
## Import directly from the GLBs, without the editor cache or gameplay scripts.

const BOUNDS := {
    "MainDeck": [-10, -1.2, -2, 11.5, 0, 2],
    "RightTempleWall": [11.5, 0, -2.5, 12.5, 12, 2.5],
    "MidLeftPlatform": [-8.5, 2.35, -1.2, -4, 2.6, 1.2],
    "MidRightPlatform": [4, 2.35, -1.2, 8.5, 2.6, 1.2],
    "HighBridge": [-3.2, 4.75, -1.2, 3.2, 5, 1.2],
    "SwingBeamLeft": [-5.96, 5.24, -1.1, -5.64, 5.56, 1.1],
    "SwingBeamRight": [5.64, 5.24, -1.1, 5.96, 5.56, 1.1],
    "staff": [-.045, -.85, -.045, .045, .85, .045],
    "nunchaku_handle": [-.038, -.17, -.038, .038, .17, .038],
    "shuriken": [-.14, -.14, -.0125, .14, .14, .0125],
    "clay_pot": [-.22, -.225, -.22, .22, .225, .22],
    "weapon_crate": [-.275, -.275, -.275, .275, .275, .275],
    "noodle_box": [-.13, -.15, -.13, .13, .15, .13],
    "chi_idol": [-.14, -.19, -.14, .14, .19, .14],
}
var checked: Array[String] = []
var failures := 0
var glbs := 0
var team_surfaces := 0
var face_seen := false
var scene: Node3D
var shader: Shader

func check(ok: bool, detail: String) -> void:
    if not ok:
        push_error(detail)
        failures += 1

func inspect_mesh(m: MeshInstance3D, file: String) -> void:
    var key := str(m.name) if file == "lantern_cliff_courtyard" else file
    var b := m.get_aabb()
    check(m.transform.is_equal_approx(Transform3D.IDENTITY), key + " has a local transform")
    if key in BOUNDS:
        var values := [b.position.x, b.position.y, b.position.z, b.end.x, b.end.y, b.end.z]
        for i in 6:
            check(absf(float(values[i]) - float(BOUNDS[key][i])) < .0005, "%s bound %d = %.7f" % [key,i,values[i]])
        checked.append(key)
        print(key, " ", b)
    if key == "lower_leg":
        check(b.end.x > .18 and b.position.x > -.11, "Boot direction")
    if key.begins_with("KarstRange"):
        check(b.position.z >= -38 and b.end.z <= -18, "Mountain depth")
    if key == "ForegroundReeds":
        check(b.position.z >= 3.2 and b.end.z <= 4.2, "Reed depth")
    for i in m.mesh.get_surface_count():
        var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
        check(mat != null, key + " missing material")
        if mat != null and mat.resource_name.begins_with("PlayerColor"):
            team_surfaces += 1
        if key == "head" and mat != null and mat.albedo_texture != null:
            check(mat.albedo_texture.get_width() == 2048, "Print resolution")
            face_seen = true

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var game := OS.get_cmdline_user_args()[0]
    var env := load(game + "/scenes/arena/arena_environment.tres") as Environment
    check(env != null and env.tonemap_mode == Environment.TONE_MAPPER_ACES, "ACES")
    check(env.sky.sky_material is ProceduralSkyMaterial and env.glow_enabled, "Sky or glow")
    check(env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH and env.fog_depth_begin == 23, "Depth fog")
    shader = load(game + "/shaders/plastic_toy.gdshader") as Shader
    var params: Array[String] = []
    for uniform in shader.get_shader_uniform_list():
        params.append(uniform.name)
    print("Uniforms ", params)
    for key in ["albedo_color", "roughness", "clearcoat", "clearcoat_roughness", "rim_strength", "chi_glow", "chi_color", "hit_flash"]:
        check(key in params, "Missing shader parameter " + key)
    for folder in ["arena", "fighter_parts", "weapons"]:
        var path: String = game + "/assets/models/" + folder
        for file in DirAccess.get_files_at(path):
            if not file.ends_with(".glb"):
                continue
            var doc := GLTFDocument.new()
            var state := GLTFState.new()
            var result := doc.append_from_file(path + "/" + file, state)
            check(result == OK, "Import " + file)
            if result != OK:
                continue
            glbs += 1
            var model := doc.generate_scene(state) as Node3D
            for node in model.find_children("*","MeshInstance3D",true,false):
                inspect_mesh(node, file.get_basename())
            if model is MeshInstance3D:
                inspect_mesh(model, file.get_basename())
            if folder == "arena":
                scene = model
            else:
                model.free()
    check(glbs == 19, "Expected 19 GLBs")
    check(checked.size() == BOUNDS.size(), "Bounds checks " + str(checked.size()))
    check(face_seen, "No embedded face map")
    check(team_surfaces == 3, "Expected 3 PlayerColor surfaces, got " + str(team_surfaces))
    print("Imported ", glbs, " files. Verified ", checked.size(), " bounds, ", team_surfaces, " color surfaces. Failures ", failures)
    scene.free()
    quit(1 if failures else 0)
