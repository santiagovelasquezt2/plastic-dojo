class_name BotProfiles
extends RefCounted
## Index by seat value. Medium in the reference setup corresponds to Normal.
enum Tier { EASY, NORMAL, HARD, EXPERT, MASTER_BAO }
const NAMES := ["Easy", "Normal", "Hard", "Expert", "Master Bao"]
# Delays in seconds, belt spacing in metres. Probabilities are per opportunity.
const LEVELS := [
	{reaction=.55, accuracy=.48, confirm=.22, aggression=.42, guard=.12,
		grab=.07, combo=2, props=.22, mistake=.28, recovery=.42, band=Vector2(.56, .97)},
	{reaction=.36, accuracy=.68, confirm=.47, aggression=.63, guard=.28,
		grab=.13, combo=2, props=.42, mistake=.16, recovery=.64, band=Vector2(.54, .87)},
	{reaction=.23, accuracy=.83, confirm=.72, aggression=.79, guard=.49,
		grab=.21, combo=3, props=.67, mistake=.08, recovery=.81, band=Vector2(.52, .82)},
	{reaction=.15, accuracy=.94, confirm=.90, aggression=.91, guard=.69,
		grab=.27, combo=3, props=.85, mistake=.035, recovery=.93, band=Vector2(.50, .78)},
	{reaction=.12, accuracy=.985, confirm=.98, aggression=.99, guard=.84,
		grab=.32, combo=3, props=.96, mistake=.01, recovery=.99, band=Vector2(.48, .76)},
]


static func get_profile(difficulty: int) -> Dictionary:
	return LEVELS[clampi(difficulty, 0, LEVELS.size() - 1)]
