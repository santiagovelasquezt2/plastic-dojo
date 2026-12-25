class_name BotProfiles
extends RefCounted
## Index by seat value. Medium in the reference setup corresponds to Normal.
enum Tier { EASY, NORMAL, HARD, EXPERT, MASTER_BAO }
const NAMES := ["Easy", "Normal", "Hard", "Expert", "Master Bao"]
# Reaction in seconds, band in metres. Pace is the time between new
# commitments in 30 Hz decisions. Linked attacks share one commitment.
# Even Master Bao can hesitate, miss, drop guard or fumble a link.
# Footage M 2900–2990 shows the Bao outfit on Hard. Expert and Master
# Bao are local extensions of Hard, independent of costume or tutorial.
# Master Bao's guard trait (proactive cover chance) is .65, above Expert's .46:
# its 0-.25 s block draw often parries, which ends an exchange early, so the
# extra cover keeps its live guard time above Hard's under a masher.
# See research/spec/bot_ai_footage_evidence.md for the measured exchanges.
# Block is the reaction to each incoming strike in seconds, drawn per strike
# (prototype aiNPCSettings minBlockReactionTime..maxBlockReactionTime). Easy
# is NPCSimple 0.1-0.4 s and Hard is NPCHard 0.0-0.35 s. Normal sits between.
# Expert and Master Bao narrow the Hard maximum (local extensions).
const LEVELS := [
	{reaction=.55, accuracy=.48, confirm=.24, pace=Vector2i(24, 39), guard=.15,
		grab=.09, combo=2, props=.28, hesitate=.32, recovery=.52, band=Vector2(.61, 1.14), block=Vector2(.10, .40)},
	{reaction=.36, accuracy=.67, confirm=.44, pace=Vector2i(19, 32), guard=.26,
		grab=.13, combo=2, props=.42, hesitate=.23, recovery=.66, band=Vector2(.58, 1.02), block=Vector2(.05, .375)},
	{reaction=.20, accuracy=.81, confirm=.65, pace=Vector2i(16, 27), guard=.38,
		grab=.18, combo=3, props=.58, hesitate=.16, recovery=.79, band=Vector2(.55, .91), block=Vector2(0, .35)},
	{reaction=.15, accuracy=.88, confirm=.75, pace=Vector2i(14, 24), guard=.46,
		grab=.22, combo=3, props=.69, hesitate=.11, recovery=.86, band=Vector2(.52, .89), block=Vector2(0, .30)},
	{reaction=.12, accuracy=.93, confirm=.84, pace=Vector2i(12, 21), guard=.65,
		grab=.25, combo=3, props=.78, hesitate=.07, recovery=.92, band=Vector2(.49, .88), block=Vector2(0, .25)},
]


static func get_profile(difficulty: int) -> Dictionary:
	return LEVELS[clampi(difficulty, 0, LEVELS.size() - 1)]
