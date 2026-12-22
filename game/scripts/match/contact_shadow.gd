extends MeshInstance3D

@onready var fighter := get_parent() as RagdollFighter


func _ready() -> void:
	var patch := PlaneMesh.new()
	patch.size = Vector2(1.16, 0.72)
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/contact_shadow.gdshader")
	patch.material = ink
	mesh = patch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()


func _physics_process(_dt: float) -> void:
	var grounded := fighter.is_alive and fighter.is_grounded() and not fighter.is_grabbed()
	if not grounded:
		hide()
		return
	var pos := fighter.get_focus_position()
	global_position = Vector3(pos.x, fighter._ground_y + 0.012, 0)
	if not visible:
		reset_physics_interpolation()
		show()
