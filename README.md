# Plastic Dojo

An original local party brawler with articulated toy fighters. Godot 4.8 runs Jolt at 120 Hz. The target display is a 60 Hz TV.

## Couch mode

Connect the Mac to the TV over HDMI. Choose the TV as the main display, select its audio output and enable the TV's game mode and full-pixel picture setting if available. Pair the [controllers](#playing-with-ps5--xbox-controllers-on-a-mac) before launch. For a fresh checkout, follow [Play on a Mac](#play-on-a-mac) first.

```sh
./play.sh --couch
./play.sh --windowed
```

Graphical launches open **Press Start**. Either `--couch` or a controller detected at boot selects fullscreen and hides the pointer. `--windowed` wins over both fullscreen triggers. With neither trigger the game starts in a window. Headless runs keep their existing entry point. Direct `--players` launches skip the title.

1. Press Options on PlayStation, Menu on Xbox, or Cross / A on either pad to take the first free seat and control the menus. Use the D-pad or left stick, Cross / A to confirm and Circle / B to go back. Back from the main menu releases the seats and returns to Press Start.
2. Choose **Multiplayer**, then the level, the game mode and the rules.
3. On **Select Character** friends press confirm to join an empty well and Back to leave. Triangle / Y opens **Dummy AI**, where left/right sets a CPU level for each empty well. Each player confirms a fighter, then Start begins the match.
4. In a match, Start opens Pause. On the results screen choose **Rematch** to repeat the stage, rules, seats and bot settings, or **Back to menu**. Triangle / Y shows scores.
5. If the TV cuts off the edges, open **Options → Adjust Screen** from the main menu and use left/right until all four corners are visible. Choose 0%, 2.5%, 5% (default), 7.5% or 10% per edge. Confirm or Back closes the pattern. Changes save immediately in `user://input.cfg`. The 3D camera stays fixed relative to the game viewport.

**Character Editor** uses five numbered slots. Choose a slot, confirm the preview, change categories with the shoulders and equip with confirm. Back opens the save dialog. Select Save and Exit to keep the design without entering a name. **Challenges** opens the tutorial and the available timed challenges.

Preview the [TV pattern](compare/controllers/couch_safe_area_pattern.png), and the menus and HUD [before and after the PC-only extras were removed](compare/fp1224/audit-fixes/pc-extras/REPORT.md). Older frames under `compare/controllers/` still show the removed screens.

## Play with two to four fighters

**B on the keyboard**, **R3 + Create** on PlayStation or **View** on Xbox switches P2 between human and CPU.

To choose a lineup directly, put match arguments after `--`. The first three examples put you against one, two and three bots.

```sh
./play.sh -- --players=2 --bots=1 --mode=Dodgeball --stage=Windmill
./play.sh -- --players=3 --bots=1,2 --mode="Capture the Fish" --stage=Village
./play.sh -- --players=4 --bots=1,2,3 --difficulty=2 --mode=Deathmatch --stage=Glade --seed=7
./play.sh -- --players=4 --bots= --teams --mode="King of the Hill" --stage="City Park"
./play.sh -- --players=4 --keyboard --bots=
```

- **Seats use zero-based indices.** `--bots=1,3` puts CPUs in P2 and P4. An empty `--bots=` selects all humans. On a regular graphical launch, omit the flag to fill open seats after counting connected pads and reserving at least one human.
- Use `--keyboard` to reserve P1 for the keyboard when joining with up to three pads. Without it, the two keyboard layouts share P1 and P2 with their pads. Up to four fighters play at a time.
- `--difficulty=2` sets every CPU to Hard. A list such as `--difficulty=1,0,2,3` follows absolute seat order. Levels run from 0 Easy through 1 Normal, 2 Hard, 3 Expert and 4 Master Bao.
- `--teams` with four seats pairs P1 and P3 in Red against P2 and P4 in Blue. Teammates share the score and cannot damage each other. Smaller matches use individual scores.
- `--custom=-1,2,-1,4` equips P2 and P4 from editor slots 2 and 4. Slots run from 0 to 4. Use `-1` for a seat's usual outfit. Unsaved slots use editor presets.
- `--seconds=30` starts a short round. For automated playback, add `--headless --fixed-fps 120 --quit-after 4100` **before** the `--` separator. For a 30-second round this includes the result and menu return.

See [match checks and review frames](PROGRESS.md#live-matches) for coverage and [Bots](PROGRESS.md#bots) for the CPU behaviour study. The archived lobby notes below describe an older build.

## Bots

Easy pauses often and swings wide. Normal will sometimes back off, jump in or grab a nearby item. Hard links more strikes. Expert and Master Bao close gaps sooner, but still drop their guard and miss. Each CPU reads a delayed view of the fight and uses the same movement, grab, throw and Chi controls as a player.

**Expert (3) and Master Bao (4)** extend the three recorded settings. In the [Windmill footage](research/spec/bot_ai_footage_evidence.md#expert-and-master-bao), the fighter dressed as Bao plays on Hard. He throws a pot, shields briefly and charges a Lightning Ball from across the arena. The [side-by-side comparison](compare/bot_ai/master_bao.jpg) shows how the level 4 CPU handles similar situations. Picking the difficulty leaves the outfit unchanged. The tutorial teacher follows the lesson script.

Matches with a CPU can drop loose equipment in all eight arenas and all four party modes. Anyone can grab it. A CPU may stop for a pot or a crate, close in with a staff, nunchaku or fish, or throw a star. It can also eat noodles when hurt. On the hill, CPUs look for gear along the climb and stay on the scoring strip once they reach it. In Capture the Fish and Dodgeball, they free a hand when the objective comes within reach.

**Capture the Fish** works with two to four fighters in all eight arenas. CPUs chase the loose fish, attack or grab the carrier, dodge on the way to the basket and go after rebounds. In 2v2 they can also protect the carrier or run ahead for a pass. A throw or deliberate drop through the open rim earns **10 points** for the last player to release it. Teams pool those points. Holding the fish, knocking it loose and completing a pass earn zero.

Use these commands for repeatable four-CPU matches. The second plays the Windmill 2v2 round in the [Fish review frames](compare/bot_ai/fish.jpg). The third uses the same four-second round as the Expert and Master Bao replay test.

```sh
./play.sh -- --players=4 --bots=0,1,2,3 --difficulty=1,0,1,2 --stage=Windmill --seed=29
./play.sh -- --players=4 --bots=0,1,2,3 --difficulty=1,0,1,2 --stage=Windmill --seed=29 --mode="Capture the Fish" --teams
./play.sh -- --players=4 --bots=0,1,2,3 --difficulty=1,0,3,4 --stage=Windmill --seconds=4 --seed=29
```

With `--seed` or a headless launch, the default is P1 human and CPU opponents in the remaining seats, independent of host pads. Specify every seat in `--bots` for hands-off playback. An explicit seed or an all-bot lineup locks the roster (`roster_locked`, also defaulted on direct all-bot launches of `glade_match.tscn`), ignoring the P2 shortcut, mid-match takeovers and controller pause/join input from CPU seats while leaving human seats and keyboard pause/exit intact. Omit `--seed` for ordinary couch play. Headless playback uses factory pad settings and built-in outfit presets.

[Footage notes](research/spec/bot_ai_footage_evidence.md) · [Windmill comparison](compare/bot_ai/windmill.jpg) · [Equipment in all eight arenas](compare/bot_ai/equipment.jpg) · [Replays and measured behaviour](PROGRESS.md#bots)

## Play on a Mac

From your existing checkout with Godot 4.8 in Applications, run

```sh
git switch main
git pull --ff-only origin main
export GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot
./play.sh --headless --import
./play.sh
```

Run the import on a fresh checkout and after updates. On Linux set GODOT_BIN to your Godot 4.8 executable. Use `./play.sh --couch` to force fullscreen.

## Controllers

Players join on **Select Character**. Nothing on screen announces a controller being connected, lost or returned.

- **Prompts** follow the last key, pad button or deliberate stick or trigger input. By default, confirm and back are Cross and Circle on PlayStation, A and B on Xbox, B and A on Switch Pro, and 1 and 2 on a generic pad. Enter and Esc stay fixed. **Pause → Controls** shows the combat bindings. Use the shoulders or Q and E to switch pages.
- **During play**, press Start or confirm on a new pad to take over a lost player's seat or, if there is none, a CPU seat. The first press only joins. Options or Menu on a joined pad, or F1, opens Pause. Esc remains the quick exit during play. On the winner screen use Triangle, Y or Home for Details. Choose Rematch or Back to menu. Direct scripted matches retain the timed return.
- **Tuning** has no screen. Rumble, its strength, stick deadzone (Loose, Default or Tight) and swapped confirm/back are read from `user://input.cfg`, described below.

### Playing with PS5 / Xbox controllers on a Mac

Short checklist for the TV setup: [docs/MAC_CONTROLLER_SETUP.md](docs/MAC_CONTROLLER_SETUP.md).

Open **System Settings > Bluetooth**, put the controller in pairing mode and select it under Nearby Devices.

- On a powered-off DualSense or DualSense Edge, hold **Create + PS** until the light bar flashes. On DualShock 4 use **Share + PS**. A USB-C data cable also works with DualSense. See [Apple’s PlayStation instructions](https://support.apple.com/en-us/111100).
- On an Xbox Series or Bluetooth-capable Xbox One controller, turn it on and hold the **pairing button** until the Xbox button flashes. See [Apple’s Xbox instructions](https://support.apple.com/en-us/111101). For wired play, use a data cable appropriate to the controller, such as USB-C on Series. Xbox 360 and older non-Bluetooth One controllers need a compatible wired connection or receiver that macOS and SDL recognize.

Launch with `./play.sh`. Bluetooth and USB pads mix freely. Join in player order with Start or confirm. The terminal prints the player number, controller name, family and current device ID, for example `[Pads] P1 PS5 Controller (playstation, device 2)`. The router holds four seats across rematches and menu visits. Both keyboard layouts stay active on their human seats.

Find your player label at the top of the screen and follow the matching triangle above your fighter. P1 is green, P2 blue, P3 yellow and P4 red. The overhead triangles have no numbers, even in team matches.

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
| Pause / resume | Options | Menu / Start | F1 | F1 |
| Toggle P2 sparring bot | — | — | B | B |

W and Up also aim upward. Aim down and jump to drop through a raised platform. With a staff, a light attack swings it and a heavy attack throws it. In solo challenges the tutorial uses L1/LB for Lightning Ball, L3/LS for Firefly, R3/RS for Slam and D-pad down for meditation. Use Create/View or Tab to review a lesson.

**Disconnects.** Losing a pad shows nothing and does not pause. Its held buttons are released, the fighter stands idle and the seat stays reserved. The same pad gets its seat back as soon as it returns. A different pad takes the seat with Start or confirm. A manual pause stays open through all of this. If the menu host's pad is lost, another player's Start or confirm takes over the menus. On Select Character a lost pad frees its well at once.

**Identical pads.** Reconnect in any order. A recognized serial, device path or unique name and GUID restores the seat automatically, including known Bluetooth and USB variants. If several players match, nothing is shown: each returning pad takes the lowest waiting seat on its first button press, so press in player order.

If an extra pad reports exactly the same identity, only the players can tell it apart, so leave that pad idle until everyone is back.

**Mac hot-plug checklist**

- Join a DualSense and an Xbox pad over Bluetooth. Plug a USB-C data cable into each in turn, then unplug it. Check that each pad keeps one player number. A charge-only cable should leave play unchanged.
- Let both pads sleep. Wake them in reverse order, with one on USB. Centre the sticks and release the triggers. Check for drift, extra players and accidental menu selections from Guide, Share or the touchpad.
- Repeat in play, during a manual pause and on results. Confirm that losing a pad never pauses, a manual pause stays open after reconnection, and Rematch keeps the players and CPU levels.

When both connections report the same unit serial or path, Pads prefers USB and falls back to Bluetooth if it is still connected. If macOS exposes two anonymous connections for one pad, use one transport at a time. A controller name and GUID can be shared by two real pads.

**Saved settings.** The router stores these defaults in `user://input.cfg`. On macOS use Finder's **Go > Go to Folder** with `~/Library/Application Support/Godot/app_userdata/Plastic Dojo/`. Edit the file while the game is closed. Deadzone is "Loose", "Default" or "Tight". Swapping confirm and back leaves combat actions unchanged.

```ini
[input]
swap_confirm_back=false
rumble=true
rumble_intensity=1.0
deadzone="Default"
overscan_step=2
```

Generic pads use SDL face positions. On Nintendo-style labels the south button may say B. Standard two-motor vibration follows each human fighter's hits, knockdowns, grabs, throws and wins. The build does not use adaptive triggers, advanced haptics, gyro or touchpad gestures.

<details>
<summary>Archived club and party menu notes from the previous build</summary>

**Deathmatch** fills open seats with bots. On one pad press D-pad down three times from Play Match and confirm with Cross or A. The selecting pad takes P1. To include a keyboard with one to three pads, accept with Enter. Four pads use all four seats.

**Local Multiplayer** starts a smaller match. Confirm with a pad for two or more pad players, or use the keyboard alongside a single pad. **Play Match** starts a bot duel. **Sandbox Practice** lets you try props with 1–4, cycle the opponent with 5 and reset with R. Play Match and Sandbox prefer a connected controller.

**Party Rules** starts four-seat matches. Switch Teams on and use left or right on the D-pad or arrow keys to choose a teammate for P1. Teams share points and wear matching colors. Open seats use bots. Rematch keeps the chosen teams and seats.

| Game | How to score |
|---|---|
| Deathmatch | Knockouts and ring-outs. Pause to enable damage scoring. |
| King of the Hill | Keep opponents off the lit strip while standing on it. Free Pose doubles the rate. |
| Capture the Fish | The old build used two points or three after a pass. See [current Fish scoring](#bots). |
| Dodgeball | A knockout with the ball scores. Guard to return it. Tap Chi for a spare in place of Lightning Ball, then punch to throw. |

**Challenges & More** opens nine timed challenges, stage selection, Customize, music volume and fullscreen. Start with Enter for keyboard or Cross/A for that pad. Master Bao’s Tutorial guides you through twelve moves. Acrobatics takes you through a six-hoop route. In Catch & Cast, catching a serve earns one point and hitting the server earns two more.

Four medal tiers unlock gold leaf, a chef hat, a crown and a hood. Choose a player, edit one of five shared designs and select Wear this design. The numbers beside a design identify other players wearing it. Changes affect everyone wearing that design, including CPUs. Stage, music, best scores and outfits are stored locally in Godot's user://dojo_club.cfg.

</details>

## Controller prompt review

The [glyph sheets](compare/controllers/glyph_sheet_all.png) show the procedural legends at 24, 48 and 96 px. The keyboard sheet follows the rebuild's P1 bindings in `glade_match.gd` (W, F, G, R, H, T and E), with Enter and Esc in menus.

In a canvas draw callback, pass the seat's device kind to `PadGlyphs.action_button` and use the returned button in a `[button, text]` pair. `PadGlyphs.prompt_row` takes the top-left origin and glyph height, and returns the row bounds. Pass a null canvas to measure first. `PadGlyphs.controls_text(kind)` returns pairs for the controls screen.

To refresh the glyph sheets on a graphical Linux host:

```sh
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --script res://tools/render_pad_glyphs_sheet.gd
```

## Verify a checkout

```sh
./check.sh
./check.sh --long
```

Choose one. Both import, launch the main scene, test the audio mix and run gameplay probes at 60 and 120 fixed presentation rates. The extended series uses four three-minute mixed party rounds and four three-minute two- and four-fighter bot matches. Logs stay in the printed temporary directory. See the [Cloud playtest](research/13-cloud-playtest.md) for exact probes, render commands and hardware checks.

See the [club and party test log](research/14-club-playtest.md) for team controls, layout checks, rendered Chi tests and long runs.

The [review frames](game/tools/review_frames) include a synthetic score and marker stress test in frame 06. [Blender sources](game/tools/blender/README.md) and [historical research](research/README.md) document the original assets and design background.
