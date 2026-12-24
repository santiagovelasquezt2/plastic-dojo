extends "res://scripts/challenges/drills/brawl_drill.gd"
## C 0-336 s. A knockout or a throw off the cliff pays 100. Clearing a late wave
## pays more: knockout 15 gave 584 in all, 17 a later 640, 20 gave 1601, and the
## next Plastic run 1604. What the game calls these bonuses is unknown.

const WAVE_BONUS := {15: 480, 17: 640, 20: 1500}


const BALCONY := Vector3(3.9, 4.5, 0) # C 7:58, the first opponent


func _doorway() -> Vector3:
	return BALCONY if _down.size() == 1 and defeated == 0 else super()


func crowd() -> int:
	return 1 if defeated == 0 else (2 if defeated < 4 else 3)


func knocked_out(slot: int) -> void:
	super(slot)
	if defeated > 20:
		if (defeated - 20) % 3 == 0:
			solo._award(WAVE_BONUS[20])
	elif WAVE_BONUS.has(defeated):
		solo._award(WAVE_BONUS[defeated])
