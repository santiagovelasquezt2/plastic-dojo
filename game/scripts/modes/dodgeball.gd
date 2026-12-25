extends RigidBody3D
const Parts := preload("res://scripts/modes/prop_mesh.gd")
var armed := false
var trail: MeshInstance3D


func _ready() -> void:
	# Median over 91 frames of J9Au: #5b57fb. A third of a fighter tall (230 s).
	Parts.part(self, SphereMesh.new(), Vector3.ZERO, Vector3.ONE * .5, Color("5b57fb"), true)
	Parts.glow(self, Vector3.BACK * .26, Vector2(1.05, 1.05), Color("2a26a8"))
	Parts.glow(self, Vector3(-.05, .08, .27), Vector2(.36, .36), Color("5a5a78"))
	trail = Parts.glow(self, Vector3.ZERO, Vector2(1.9, .55), Color("6a58ff"))
	trail.visible = false


func _physics_process(_delta: float) -> void:
	trail.visible = armed
	if armed:
		trail.rotation.z = atan2(linear_velocity.y, linear_velocity.x)
		trail.position = -linear_velocity.normalized() * .55
