# Plastic Dojo

An original local party brawler with articulated toy fighters. Godot 4.8 runs Jolt at 120 Hz. The target display is a 60 Hz TV.

## Play on a Mac

From your existing checkout with Godot 4.8 in Applications, run

```sh
git switch main
git pull --ff-only origin main
export GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot
./play.sh --headless --import
./play.sh
```

The launcher imports automatically on a fresh checkout. Refresh the import after an update. On Linux set GODOT_BIN to your Godot 4.8 executable. F11 toggles fullscreen.

**Four-Way Brawl** fills open seats with bots. On one pad press D-pad down three times from Play Match and confirm with Cross or A. The selecting pad takes P1. To include a keyboard with one to three pads, accept with Enter. Four pads use all four seats.

**Local Multiplayer** starts a smaller match. Confirm with a pad for two or more pad players, or use the keyboard alongside a single pad. **Play Match** starts a bot duel. **Sandbox Practice** lets you try props with 1–4, cycle the opponent with 5 and reset with R. Solo modes prefer a connected controller.

| Move | Keyboard | DualSense | Xbox |
|---|---|---|---|
| Move and aim | WASD | Left stick | Left stick |
| Swing a held object | Arrows | Right stick | Right stick |
| Jump | Space | Cross | A |
| Punch or throw | J | Square | X |
| Kick | K | Triangle | Y |
| Guard | L | Circle | B |
| Grab | U | R1 | RB |
| Chi | I | L1 | LB |
| Meditate | Hold O | Hold R3 | Hold RS |
| Air tilt | Q or E | L2 or R2 | LT or RT |
| Free pose | Hold F | Both triggers | Both triggers |
| Pause and controls | Esc | Options | Menu |

Aim at a grip and press Grab. Hold to catch a beam in flight. Release Grab before selecting another target. To drop through a raised platform, aim down and jump.

- Hold Chi, then punch to launch a Lightning Ball.
- Hold punch or kick, then tap Chi for Firefly. Aim toward the deck to recover.
- Hold guard, then press and release Chi for a Slam.

## Verify a checkout

```sh
./check.sh
./check.sh --long
```

Choose one. Both import, launch the main scene, test the audio mix and run gameplay probes at 60 and 120 fixed presentation rates. The extended series uses four three-minute matches. Logs stay in the printed temporary directory. See the [Cloud playtest](research/13-cloud-playtest.md) for exact probes, render commands and hardware checks.

The [review frames](game/tools/review_frames) include a synthetic score and marker stress test in frame 06. [Blender sources](game/tools/blender/README.md) and [historical research](research/README.md) document the original assets and design background.
