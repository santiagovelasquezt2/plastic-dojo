# Local multiplayer

Run the main scene and confirm the stage, mode and settings. The live card enables all four modes on each installed stage. The standalone card keeps the combinations recorded in the menu footage. [Direct launches](../../../README.md#play-with-two-to-four-fighters) support two to four fighters. At four seats the Team switch pairs P1 and P3 against P2 and P4 in every mode. Their HUD totals are shared. Friendly grabs, damage and Dodgeball KOs are disabled. Two teammates on the hill earn one stream of points, doubled if either poses.

| Action | Player 1 | Player 2 | Controller |
|---|---|---|---|
| Move and aim | WASD | Arrows | Left stick |
| Jump | W | Up | Cross / A |
| Grab or drop | H | L | R1 / RB |
| Punch or throw | F | J | Square / X |
| Guard | R | I | Circle / B |
| Firefly | T | O | L1 / LB |
| Free Pose on the hill | Hold E and aim | Hold U and aim | Hold either trigger and move the sticks |

Grab the fish or ball within reach. Press punch to throw in the aimed direction. The hand releases eight frames into the throw at 60 Hz. A second grab drops the prop. Face an incoming dodgeball and hold guard to return it.

## Rules and evidence

- A KO returns only that fighter, to another spawn mark away from the fighters still standing (M 6415, M 6462, B 4781). The other fighters, the ball or fish, the hill holder and the clock continue. The wait is 1.4 s in Dodgeball, 182 frames at 60 Hz in Windmill Deathmatch and 3 s in all other cases. The Capture the Fish wait is not measured.
- Deathmatch gives one point per KO. Damage scoring gives one point per ten damage and three per KO. The damage formula is inferred in [research/02](../../../research/02-modes-challenges-progression.md).
- A grounded fighter holding the hill alone earns two points per second. Free Pose doubles the rate. Both values are tuning estimates from [the rule audit](../../../research/09b-contradiction-audit.md).
- A fish entering the open rim earns ten points. Dodgeball awards five for a ball KO and one for a normal KO. These values follow the interpretations in research/02. The dodgeball remains active on a rebound until its speed falls below 3 m/s, an unverified threshold.
- A zero limit means the clock decides the round. Simultaneous scores resolve together. A tie gives a TIE! result. The result stays up for three seconds before returning to selection.

For render review, compare the props against [HUD frames 19–20](../../../research/spec/ui_hud.md) and [stage frames W1, L2, L4 and M4](../../../research/spec/stages_all.md). Whale Restaurant supplies its own bowl. Glade's upper-deck basket and Village's central ground hill are estimates for combinations dimmed in the recorded menu.

Run `./play.sh --headless --fixed-fps 60 --script res://tests/game_modes_test.gd` from the repository root. The script switches Jolt between 60 and 120 Hz independently of the render cadence.
