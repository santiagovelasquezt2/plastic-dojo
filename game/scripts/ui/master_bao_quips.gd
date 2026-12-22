class_name MasterBaoQuips
extends RefCounted

## Original, humorous kung-fu-toy-master proverbs and arena callouts in the
## playful dojo spirit of Master Bao. 100% original writing.

const CATEGORIES: Array[String] = [
	"ko_streak",
	"self_ringout",
	"fish_steal",
	"dodgeball_bonk",
	"chi_slam",
	"pause_wisdom",
	"medal_unlock",
]

const QUIPS: Dictionary = {
	"ko_streak": [
		"Three rivals folded like origami. Master Bao approves.",
		"Unstoppable! Even your loose elbow joints are applauding.",
		"A streak so shiny it voids the toy-box warranty.",
		"Mercy is a virtue, yet your fists chose overtime.",
		"Count the knockouts — your knuckles are doing all the math.",
		"Hotter than a fresh steamer of dojo dumplings!",
		"Rivals keep tumbling; somebody fetch the courtyard broom.",
	],
	"self_ringout": [
		"Gravity remains undefeated in the dojo, grasshopper.",
		"Bold strategy: inspecting the canyon floor up close.",
		"A true master knows where the cliff stops. You did not.",
		"You outmaneuvered everyone — including the floor.",
		"Plastic floats in legends, not off lantern cliffs.",
		"Next time, pack a parachute or sturdier footwork.",
		"The abyss sends its compliments on that dismount.",
	],
	"fish_steal": [
		"Yoink! The freshest catch changes hands mid-flop.",
		"A slippery heist worthy of the harbor kitchen.",
		"He who snoozes loses the plastic sea bass.",
		"Snatched right from their grip — smells like victory.",
		"Never trust a rival smiling near your prize fish.",
		"Basket-bound burglary! Master Bao sheds a proud tear.",
		"One flipper forward, two rivals thoroughly baffled.",
	],
	"dodgeball_bonk": [
		"BONK! The glowing orb respects neither stance nor pride.",
		"If you cannot dodge the ball, try dodging the floor.",
		"Direct hit! Pure hollow-head plastic resonance.",
		"Guard up next time — your forehead is not a shield.",
		"A textbook ricochet right off the painted eyebrows.",
		"Catch the rhythm, not the sphere with your nose.",
		"Three-strike thunder packed into one bouncy sphere!",
	],
	"chi_slam": [
		"EARTH-SHAKING CHI SLAM! The tea cups are rattling!",
		"Maximum Chi, minimum mercy — courtyard officially cleared.",
		"When the sky drops a fist, wise toys step sideways.",
		"That shockwave just rearranged everyone's posture.",
		"Pure golden thunder! Even the paper lanterns flinched.",
		"Charged to the brim and delivered with pot-smashing flair.",
		"One mighty slam to settle four arguments at once.",
	],
	"pause_wisdom": [
		"A rested wrist swings twice as recklessly. — Master Bao",
		"Loosen the shoulders, tighten the grip, respect the cliff. — Master Bao",
		"Meditation restores Chi; snacks restore the player. — Master Bao",
		"Even a wobbly knee can kick a rival into next Tuesday. — Master Bao",
		"Raise your guard when the orb glows, not after it bonks. — Master Bao",
		"The tallest hat grants no extra health, only extra swagger. — Master Bao",
		"Swing from the ledge before gravity writes your poem. — Master Bao",
		"Victory belongs to the calmest thumb on the stick. — Master Bao",
	],
	"medal_unlock": [
		"Gleaming hardware! Your toy shelf grows mightier.",
		"Freshly molded glory — wear it with reckless flair.",
		"Master Bao stamps this triumph with official plastic wax.",
		"Shiny new gear earned the hard, floppy way.",
		"From dojo rookie to prized collector's edition!",
		"Another medal claimed — the training dummies salute you.",
		"Polished to perfection! Now test it in a four-way brawl.",
	],
}

static var _rotation_cursors: Dictionary = {}


static func get_categories() -> Array[String]:
	return CATEGORIES.duplicate()


static func has_category(category: String) -> bool:
	return QUIPS.has(category)


static func get_quips(category: String) -> Array[String]:
	var result: Array[String] = []
	var source: Variant = QUIPS.get(category, [])
	if source is Array:
		for entry in source:
			result.append(String(entry))
	return result


static func pick(category: String, index: int = -1, rng: RandomNumberGenerator = null) -> String:
	var bank := get_quips(category)
	if bank.is_empty():
		bank = get_quips("pause_wisdom")
	if index >= 0:
		return bank[posmod(index, bank.size())]
	if rng != null:
		return bank[rng.randi_range(0, bank.size() - 1)]
	return pick_next(category)


static func pick_next(category: String) -> String:
	var key := category if QUIPS.has(category) else "pause_wisdom"
	var bank := get_quips(key)
	var cursor: int = int(_rotation_cursors.get(key, 0))
	var chosen := bank[posmod(cursor, bank.size())]
	_rotation_cursors[key] = (cursor + 1) % bank.size()
	return chosen


static func format_callout(category: String, subject: String = "", index: int = -1) -> String:
	var line := pick(category, index)
	var clean_subject := subject.strip_edges()
	if clean_subject.is_empty():
		return line
	return "%s — %s" % [clean_subject, line]


static func reset_rotation() -> void:
	_rotation_cursors.clear()
