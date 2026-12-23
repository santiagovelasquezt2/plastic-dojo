extends RigidBody3D
const Parts := preload("res://scripts/modes/prop_mesh.gd")
var armed := false
var trail: MeshInstance3D


func _ready() -> void:
	Parts.part(self, SphereMesh.new(), Vector3.ZERO, Vector3.ONE * .42, Color("168cff"), true)
	Parts.glow(self, Vector3.BACK * .22, Vector2(1.18,1.18), Color("31aaff"))
	Parts.glow(self, Vector3(-.04,.04,.23), Vector2(.38,.38), Color.WHITE)
	trail = Parts.glow(self, Vector3.ZERO, Vector2(1.8,.48), Color("5eeaff"))
	trail.visible = false


func _physics_process(_delta: float) -> void:
	trail.visible = armed
	if armed:
		trail.rotation.z = atan2(linear_velocity.y, linear_velocity.x)
		trail.position = -linear_velocity.normalized() * .55
