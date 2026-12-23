extends RigidBody3D
## Green plastic fish [19]. Tail bends about its root as the body spins.
const Parts := preload("res://scripts/modes/prop_mesh.gd")
var tail := Node3D.new()


func _ready() -> void:
	Parts.part(self, SphereMesh.new(), Vector3.ZERO, Vector3(.69,.35,.26), Color("25b64f"))
	Parts.part(self, SphereMesh.new(), Vector3(0,-.06,0), Vector3(.57,.25,.25), Color("98da68"))
	Parts.part(self, SphereMesh.new(), Vector3(-.04,.14,0), Vector3(.25,.15,.06), Color("188641"))
	for side in [-1, 1]:
		var eye := Vector3(.215,.046,.096 * side)
		Parts.part(self, SphereMesh.new(), eye, Vector3.ONE * .107, Color("fff9d8"))
		Parts.part(self, SphereMesh.new(), eye + Vector3(.014,0,.04 * side), Vector3.ONE * .06, Color("13251d"))
	add_child(tail)
	tail.position.x = -.26
	for side in [-1, 1]:
		var fin := Parts.part(tail, SphereMesh.new(), Vector3(-.11,.066 * side,0),
				Vector3(.31,.14,.075), Color("13a757"))
		fin.rotation.z = -.58 * side


func _physics_process(dt: float) -> void:
	tail.rotation.z = lerpf(tail.rotation.z, clampf(-angular_velocity.z * .055, -.7, .7), 1 - exp(-12 * dt))
