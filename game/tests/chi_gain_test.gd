extends SceneTree
## Chi economy: four landed strikes fill orb one, three more fill orb two.

const FighterScene := preload("res://scenes/combat/ragdoll_fighter.tscn")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[CHI_GAIN] FAIL ", label)


func _run() -> void:
	var f: ActiveRagdollFighter = FighterScene.instantiate()
	root.add_child(f)
	await physics_frame
	f.chi = 0
	f.taunt_charge = 0.0
	var fills: Array[int] = []
	for hit in range(1, 11):
		var before := f.chi
		f.gain_chi(ActiveRagdollFighter.HIT_CHI)
		if f.chi > before:
			fills.append(hit)
	var expected: Array[int] = [4, 7, 10]
	_check(fills == expected, "chi orb fill hits, got %s" % [fills])
	f.chi = 5
	f.gain_chi(ActiveRagdollFighter.HIT_CHI)
	_check(f.chi == 5 and f.taunt_charge == 0.0, "full bar holds no partial orb")
	f.chi = 4
	f.taunt_charge = 0.9
	f.gain_chi(ActiveRagdollFighter.HIT_CHI)
	_check(f.chi == 5 and f.taunt_charge == 0.0, "last orb clears the partial")
	f.free()
	if failures == 0:
		print("[CHI_GAIN] PASS")
	quit(mini(failures, 1))
