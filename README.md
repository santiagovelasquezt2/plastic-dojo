# Plastic Dojo

An original local party brawler with articulated toy fighters. Godot 4.8 runs Jolt at 120 Hz. The target display is a 60 Hz TV.

## Play with two to four fighters

Run `./play.sh` for stage and mode selection. At startup, one player gets a Normal CPU opponent. Two to four connected pads start with that many human seats. Press a button on each pad in player order. **B on the keyboard** or **Create / View on a pad** switches P2 between human and CPU. After the result, confirm the same selections to play again with the same seats, outfits and difficulty.

To choose a lineup directly, put match arguments after `--`. The first three examples put you against one, two and three bots.

```sh
./play.sh -- --players=2 --bots=1 --mode=Dodgeball --stage=Windmill
./play.sh -- --players=3 --bots=1,2 --mode="Capture the Fish" --stage=Village
./play.sh -- --players=4 --bots=1,2,3 --difficulty=2 --mode=Deathmatch --stage=Glade --seed=7
./play.sh -- --players=4 --bots= --teams --mode="King of the Hill" --stage="City Park"
./play.sh -- --players=4 --keyboard --bots=
```

- **Seats use zero-based indices.** `--bots=1,3` puts CPUs in P2 and P4. An empty `--bots=` selects all humans. Omit the flag to fill open seats after counting connected pads and reserving at least one human.
- Use `--keyboard` to reserve P1 for the keyboard when joining with up to three pads. Without it, the two keyboard layouts share P1 and P2 with their pads. Up to four fighters play at a time.
- `--difficulty=2` sets every CPU to Hard. A list such as `--difficulty=1,0,2,3` follows absolute seat order. Levels run from 0 Easy through 1 Normal, 2 Hard, 3 Expert and 4 Master Bao.
- `--teams` with four seats pairs P1 and P3 in Red against P2 and P4 in Blue. Teammates share the score and cannot damage each other. Smaller matches use individual scores.
- `--custom=-1,2,-1,4` equips P2 and P4 from editor slots 2 and 4. Slots run from 0 to 4. Use `-1` for a seat's usual outfit. Unsaved slots use editor presets.
- `--seconds=30` starts a short round. For automated playback, add `--headless --fixed-fps 120 --quit-after 4100` **before** the `--` separator. For a 30-second round this includes the result and menu return.

See [match checks and review frames](PROGRESS.md#live-matches) for coverage and [Bots](PROGRESS.md#bots) for the CPU behaviour study. The archived lobby notes below describe an older build.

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

## Playing with PS5 / Xbox controllers on a Mac

Open **System Settings > Bluetooth**, put the controller in pairing mode and select it under Nearby Devices.

- On a powered-off DualSense or DualSense Edge, hold **Create + PS** until the light bar flashes. On DualShock 4 use **Share + PS**. A USB-C data cable also works with DualSense. See [Apple’s PlayStation instructions](https://support.apple.com/en-us/111100).
- On an Xbox Series or Bluetooth-capable Xbox One controller, turn it on and hold the **pairing button** until the Xbox button flashes. See [Apple’s Xbox instructions](https://support.apple.com/en-us/111101). For wired play, use a data cable appropriate to the controller, such as USB-C on Series. Xbox 360 and older non-Bluetooth One controllers need a compatible wired connection or receiver that macOS and SDL recognize.

Launch with `./play.sh`. Press a button on each pad in player order. The terminal prints the player number, controller name, family and device ID, for example `[Pads] P1 PS5 Controller (playstation, device 2)`. Match the player number to the marker over the fighter. The router holds four seats across rematches and menu visits. Both keyboard layouts stay active on their human seats.

| Action | PlayStation | Xbox | P1 keyboard | P2 keyboard |
|---|---|---|---|---|
| Navigate | D-pad or left stick | D-pad or left stick | Arrows | Arrows |
| Confirm / back | Cross / Circle | A / B | Enter / Esc | Enter / Esc |
| Move and aim | Left stick or D-pad | Left stick or D-pad | WASD | Arrows |
| Run | Push past 85% horizontally | Push past 85% horizontally | Hold Shift | Hold period |
| Sweep a held object or override aim | Right stick | Right stick | — | — |
| Jump | Cross | A | W | Up |
| Punch or throw | Square | X | F | J |
| Kick | Triangle | Y | G | K |
| Heavy punch / kick | Hold R3 + Square / Triangle | Hold RS + X / Y | C / V | N / M |
| Guard | Circle | B | R | I |
| Ground Slam with Chi | Hold R3 + Circle | Hold RS + B | — | — |
| Grab or drop | R1 | RB | H | L |
| Chi / Firefly | L1 | LB | T | O |
| Free Pose in King of the Hill | Either trigger + stick | Either trigger + stick | E + direction | U + direction |
| Taunt | L3 | LS click | Q | P |
| Pause / resume | Options | Menu / Start | Esc exits | Esc exits |
| Toggle P2 sparring bot | Create / Share | View / Back | B | B |

W and Up also aim upward. Aim down and jump to drop through a raised platform. With a staff, a light attack swings it and a heavy attack throws it. In solo challenges the tutorial uses L1/LB for Lightning Ball, L3/LS for Firefly, R3/RS for Slam and D-pad down for meditation. Use Create/View or Tab to review a lesson.

**Disconnects and pause.** Play freezes when a participating pad disconnects. Reconnect every missing pad to resume. A replacement can take a missing seat with a button press. If two identical pads expose no serial numbers, reconnect them in player order. A manual pause stays paused after reconnecting. Press Options/Menu again to resume, or use the menu back button to exit.

**Swap confirm/back and rumble.** After the first launch, close the game and open `user://input.cfg` in the Godot app data folder. In Finder use **Go > Go to Folder** and enter `~/Library/Application Support/Godot/app_userdata/Plastic Dojo/`. Set `swap_confirm_back=true` for Circle/B to confirm and Cross/A to go back. Set `rumble=false` to disable vibration. Restart after editing. The defaults are

```ini
[input]
swap_confirm_back=false
rumble=true
```

Generic pads use SDL face positions. On Nintendo-style labels, the south button may say B. The existing menu art shows PlayStation symbols. The [Godot input API](https://docs.godotengine.org/en/stable/classes/class_input.html) provides standard two-motor rumble. The router exposes presets for combat integration. This build does not use DualSense adaptive triggers, advanced haptics, gyro or touchpad gestures. Guide, touchpad click and capture buttons have no gameplay effect.

<details>
<summary>Archived club and party menu notes from the previous build</summary>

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

</details>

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
