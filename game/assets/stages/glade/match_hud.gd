extends "res://scripts/ui/combat_hud.gd"

# The opening in [05] shows scores and markers before the clock appears.
func _digit(ch: String, x: int, y: int) -> void:
	if y != 84 and get_node_or_null("../../Glade") and seconds_left > get_node("../..").seconds - 1.0:
		return
	super(ch, x, y)
