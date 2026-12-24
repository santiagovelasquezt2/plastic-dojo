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
2. **Quick Match** is highlighted. Confirm twice to play Deathmatch against one Normal CPU on a seeded random stage. Before the second press, use up/down to choose a row and left/right to change it. The game remembers the last bot count (1–3), difficulty (Easy through Master Bao) and stage, including Random. You can also change the mode for this round.
3. For a group, open **Players**. Friends join with Start or confirm and leave with Back. The host uses up/down to select a CPU and left/right to cycle its difficulty. Host confirm or Start plays immediately with all four seats filled. Triangle / Y closes the lobby without starting. Use **Multiplayer** to pick the stage, mode and rules.
4. In a match, Start opens Pause. On the results screen choose **Rematch** to repeat the stage, rules, seats and bot settings, or **Back to menu**. Triangle / Y shows scores.
5. If the TV cuts off the edges, open **Settings → Adjust Screen**, press confirm and use left/right until all four corners are visible. Choose 0%, 2.5%, 5% (default), 7.5% or 10% per edge. Confirm or Back closes the pattern. Changes save immediately in `user://input.cfg`. The 3D camera stays fixed relative to the game viewport.

**Character Editor** uses five numbered slots. Choose a slot, confirm the preview, change categories with the shoulders and equip with confirm. Back opens the save dialog. Select Save and Exit to keep the design without entering a name. **Challenges** opens the tutorial and the available timed challenges.

Preview the [title](compare/controllers/couch_title.png), [main menu](compare/controllers/couch_main_menu.png), [Quick Match defaults](compare/controllers/couch_quick_match.png), [PlayStation](compare/controllers/couch_quick_match_ps5.png) and [Xbox](compare/controllers/couch_quick_match_xbox.png) prompts, [CPU lobby](compare/controllers/couch_lobby_botfill.png) and [TV pattern](compare/controllers/couch_safe_area_pattern.png). End-to-end mixed-pad flow frames: [title](compare/controllers/e2e_title.png), [main menu](compare/controllers/e2e_main_menu.png), [Quick Match](compare/controllers/e2e_quick_match.png), [PS5+Xbox+CPU lobby](compare/controllers/e2e_lobby.png), [4P HUD](compare/controllers/e2e_in_match_hud.png), [reconnect claim](compare/controllers/e2e_pause_claim.png) and [results](compare/controllers/e2e_results.png).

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

From the level or mode card, open **Players** with Triangle, Y or Home. Open **Options** with Square, X or Tab. The pad's Options or Menu button also opens Options. Choose Challenges, Character Editor, Main Controls or Controller Settings there. You can still start a match directly by confirming the level, mode and rules.

- **Players** shows four slots. Press confirm or Start on a new pad to join and cancel to leave. A disconnected pad keeps its reservation. Use 1 and 2 to toggle keyboard reservations. The host can use Triangle / Y or Tab to finish without starting, or Start or confirm to play immediately.
- **Prompts** in Players, Controller Settings and the HUD use each seat's layout. Shared prompts follow the last key, pad button or deliberate stick or trigger input. By default, confirm and back are Cross and Circle on PlayStation, A and B on Xbox, B and A on Switch Pro, and 1 and 2 on a generic pad. Enter and Esc stay fixed. Main Controls also shows the combat bindings. Use the shoulders or Q and E to switch pages.
- **During play**, press Start or confirm on the joining device to take an open seat. The first press only joins. Options or Menu on a joined pad, or F1, opens Pause/Options. Select Main Controls or Controller Settings, or resume with the pause button. Esc remains the quick exit during play. On the winner screen use Triangle, Y or Home for Details. Choose Rematch or Back to menu. Direct scripted matches retain the timed return.
- **Controller Settings** saves immediately. Left and right change the selected value. Set rumble strength in 25% steps. Loose ignores more stick movement near center, Tight responds sooner, and Default uses the device profile. Select Identify, choose a player with left or right and confirm to flash its marker and pulse its pad if rumble is on.
- **Match hints** are off by default. Turn them on in [Controller Settings](compare/controllers/ui_settings.png) to show Jump and Guard for each connected human player during the first four seconds of a multiplayer match. Join and reconnect prompts work with either setting.

### Playing with PS5 / Xbox controllers on a Mac

Short checklist for the TV setup: [docs/MAC_CONTROLLER_SETUP.md](docs/MAC_CONTROLLER_SETUP.md).

Open **System Settings > Bluetooth**, put the controller in pairing mode and select it under Nearby Devices.

- On a powered-off DualSense or DualSense Edge, hold **Create + PS** until the light bar flashes. On DualShock 4 use **Share + PS**. A USB-C data cable also works with DualSense. See [Apple’s PlayStation instructions](https://support.apple.com/en-us/111100).
- On an Xbox Series or Bluetooth-capable Xbox One controller, turn it on and hold the **pairing button** until the Xbox button flashes. See [Apple’s Xbox instructions](https://support.apple.com/en-us/111101). For wired play, use a data cable appropriate to the controller, such as USB-C on Series. Xbox 360 and older non-Bluetooth One controllers need a compatible wired connection or receiver that macOS and SDL recognize.

Launch with `./play.sh`. Open Players to mix Bluetooth and USB pads. Join in player order with Start or confirm. The terminal prints the player number, controller name, family and current device ID, for example `[Pads] P1 PS5 Controller (playstation, device 2)`. The router holds four seats across rematches and menu visits. Both keyboard layouts stay active on their human seats.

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
| Toggle P2 sparring bot | Hold R3 + Create / Share | View / Back | B | B |

W and Up also aim upward. Aim down and jump to drop through a raised platform. With a staff, a light attack swings it and a heavy attack throws it. In solo challenges the tutorial uses L1/LB for Lightning Ball, L3/LS for Firefly, R3/RS for Slam and D-pad down for meditation. Use Create/View or Tab to review a lesson.

**Disconnects and pause.** A missing pad keeps its seat in Players and pauses a live match. Reconnect all missing pads to resume. A manual pause survives reconnection. A guest pad must wait while paused. To release the missing seat, use the keyboard or a remaining player’s pad to choose Continue with CPU. The CPU keeps the existing difficulty. A guest can then join. For P1 or P2 press K on the disconnect card to use that player's keyboard layout. Solo offers a keyboard replacement. Quit to Menu ends the session.

**Identical pads.** Reconnect in any order. A recognized serial, device path or unique name and GUID restores the seat automatically, including known Bluetooth and USB variants. If several players match, the [reconnect card](compare/controllers/identical_pads_claim.png) highlights one player at a time. Check the number, colour and controller. Use D-pad left or right to change players, then press a button on that player's controller. Each returning player claims once, including the last one. The same prompts work in Players and the menus.

Back or 30 seconds without a claim stops the prompt and keeps the seats reserved. Press the displayed confirm button to try again, then press to claim. Play waits for every missing player or an explicit handoff. A different model or conflicting serial cannot take a reserved seat. If an extra pad reports exactly the same identity, only the players can tell it apart, so leave that pad idle during claims.

**Mac hot-plug checklist**

- Join a DualSense and an Xbox pad over Bluetooth. Plug a USB-C data cable into each in turn, then unplug it. Check that each pad keeps one player number and that **Identify** pulses the right pad. A charge-only cable should leave play unchanged.
- Let both pads sleep. Wake them in reverse order, with one on USB. Centre the sticks and release the triggers. Check for drift, extra players and accidental menu selections from Guide, Share or the touchpad.
- Repeat during the opening hints, manual pause and results. Confirm that a missing player pauses play, a manual pause stays open after reconnection, and Rematch keeps the players and CPU levels.

When both connections report the same unit serial or path, Pads prefers USB and falls back to Bluetooth if it is still connected. If macOS exposes two anonymous connections for one pad, use one transport at a time. A controller name and GUID can be shared by two real pads.

**Saved settings.** The router stores these defaults in `user://input.cfg`. On macOS use Finder's **Go > Go to Folder** with `~/Library/Application Support/Godot/app_userdata/Plastic Dojo/`. Swapping confirm and back leaves combat actions unchanged.

```ini
[input]
swap_confirm_back=false
match_hints=false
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

Compare the [mixed Players panel](compare/controllers/mixed_lobby_ps5_xbox.png) and [opening HUD with Match hints ON](compare/controllers/mixed_hud_prompts.png). Both show the keyboard, DualSense, Xbox and a generic pad in the same order. The review script enables hints in memory for the capture and leaves your saved preference alone. The [reconnect card](compare/controllers/identical_pads_claim.png) shows two identical Xbox pads with Player 2 selected first. Run the following on a graphical Linux host to refresh the three frames.

```sh
/workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 --script res://tests/mixed_pads_test.gd -- --review
/workspace/plastic-dojo-rebuild/with_render_slot.sh xvfb-run -a ./play.sh --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 --script res://tests/identical_pads_test.gd -- --review
```

The [glyph sheets](compare/controllers/glyph_sheet_all.png) show the procedural legends at 24, 48 and 96 px. The keyboard sheet follows the rebuild's P1 bindings in `glade_match.gd` (W, F, G, R, H, T and E), with Enter and Esc in menus.

In a canvas draw callback, pass the seat's device kind to `PadGlyphs.action_button` and use the returned button in a `[button, text]` pair. `PadGlyphs.prompt_row` takes the top-left origin and glyph height, and returns the row bounds. Pass a null canvas to measure first. `PadGlyphs.controls_text(kind)` returns pairs for the controls screen.

The [PlayStation](compare/controllers/ui_ps5.png), [Xbox](compare/controllers/ui_xbox.png), [Players](compare/controllers/ui_lobby.png) and [disconnect](compare/controllers/ui_disconnect.png) previews are software replays of the UI drawing commands. The disconnect background uses the rebuild's offline Glade preview. The [settings preview with Match hints OFF](compare/controllers/ui_settings.png) comes from the OpenGL viewport. To refresh all five from the viewport, run the second command on a graphical Linux host.

```sh
slot=/workspace/plastic-dojo-rebuild/with_render_slot.sh
"$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --script res://tools/render_pad_glyphs_sheet.gd
"$slot" xvfb-run -a ./play.sh --rendering-driver opengl3 --fixed-fps 60 --script res://tests/controller_ui_test.gd -- --review
```

## Verify a checkout

```sh
./check.sh
./check.sh --long
```

Choose one. Both import, launch the main scene, test the audio mix and run gameplay probes at 60 and 120 fixed presentation rates. The extended series uses four three-minute mixed party rounds and four three-minute two- and four-fighter bot matches. Logs stay in the printed temporary directory. See the [Cloud playtest](research/13-cloud-playtest.md) for exact probes, render commands and hardware checks.

See the [club and party test log](research/14-club-playtest.md) for team controls, layout checks, rendered Chi tests and long runs.

The [review frames](game/tools/review_frames) include a synthetic score and marker stress test in frame 06. [Blender sources](game/tools/blender/README.md) and [historical research](research/README.md) document the original assets and design background.
