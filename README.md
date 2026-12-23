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

**Deathmatch** fills open seats with bots. On one pad press D-pad down three times from Play Match and confirm with Cross or A. The selecting pad takes P1. To include a keyboard with one to three pads, accept with Enter. Four pads use all four seats.

**Local Multiplayer** starts a smaller match. Confirm with a pad for two or more pad players, or use the keyboard alongside a single pad. **Play Match** starts a bot duel. **Sandbox Practice** lets you try props with 1–4, cycle the opponent with 5 and reset with R. Play Match and Sandbox prefer a connected controller.

**Party Rules** starts four-seat matches. Switch Teams on and use left or right on the D-pad or arrow keys to choose a teammate for P1. Teams share points and wear matching colors. Open seats use bots. Rematch keeps the chosen teams and seats.

| Game | How to score |
|---|---|
| Deathmatch | Knockouts and ring-outs. Pause to enable damage scoring. |
| King of the Hill | Keep opponents off the lit strip while standing on it. Free Pose doubles the rate. |
| Capture the Fish | Grab the fish. Toss it into either basket for two points. Pass to a teammate first for three. Carrying it in earns nothing. |
| Dodgeball | A knockout with the ball scores. Guard to return it. Tap Chi for a spare in place of Lightning Ball, then punch to throw. |

**Challenges & More** opens nine timed challenges, stage selection, Customize, music volume and fullscreen. Start with Enter for keyboard or Cross/A for that pad. Master Bao’s Tutorial guides you through twelve moves. Acrobatics takes you through a six-hoop route. In Catch & Cast, catching a serve earns one point and hitting the server earns two more.

Four medal tiers unlock gold leaf, a chef hat, a crown and a hood. Choose a player, edit one of five shared designs and select Wear this design. The numbers beside a design identify other players wearing it. Changes affect everyone wearing that design, including CPUs. Stage, music, best scores and outfits are stored locally in Godot's user://dojo_club.cfg.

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

## Controller prompt review

The [glyph sheets](compare/controllers/glyph_sheet_all.png) show the procedural legends at 24, 48 and 96 px. The keyboard sheet follows the rebuild's P1 bindings in `glade_match.gd` (W, F, G, R, H, T and E), with Enter and Esc in menus. The table above describes an earlier layout.

In a canvas draw callback, pass the seat's device kind to `PadGlyphs.action_button` and use the returned button in a `[button, text]` pair. `PadGlyphs.prompt_row` takes the top-left origin and glyph height, and returns the row bounds. Pass a null canvas to measure first. `PadGlyphs.controls_text(kind)` returns pairs for the controls screen.

Regenerate all five PNGs on Linux with a graphical renderer.

```sh
xvfb-run -a ./play.sh --rendering-driver opengl3 --script res://tools/render_pad_glyphs_sheet.gd
```

## Verify a checkout

```sh
./check.sh
./check.sh --long
```

Choose one. Both import, launch the main scene, test the audio mix and run gameplay probes at 60 and 120 fixed presentation rates. The extended series uses four three-minute mixed party rounds and four three-minute two- and four-fighter bot matches. Logs stay in the printed temporary directory. See the [Cloud playtest](research/13-cloud-playtest.md) for exact probes, render commands and hardware checks.

See the [club and party test log](research/14-club-playtest.md) for team controls, layout checks, rendered Chi tests and long runs.

The [review frames](game/tools/review_frames) include a synthetic score and marker stress test in frame 06. [Blender sources](game/tools/blender/README.md) and [historical research](research/README.md) document the original assets and design background.
