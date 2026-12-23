# Mac controller setup (PS5 + Xbox, Bluetooth or USB-C)

For Santiago: Mac as the console, HDMI to the TV, up to four people (pads, keyboard, CPU players).

## 1. Pair or plug in

| Pad | Bluetooth (System Settings > Bluetooth > Nearby Devices) | USB-C |
|---|---|---|
| DualSense / DualSense Edge | Pad off. Hold **Create + PS** until the light bar flashes, then pick "DualSense Wireless Controller". | Use a **data** cable. The light bar turns on by itself. |
| Xbox Series / Bluetooth Xbox One | Turn on, hold the **pairing button** on top until the Xbox button flashes fast, then pick "Xbox Wireless Controller". | Series: USB-C data cable. |
| DualShock 4 | Hold **Share + PS**. | Micro-USB data cable. |

- Pair once. After that the pad reconnects when you press its PS or Xbox button.
- A charge-only cable does nothing. If the pad charges but the game never says "joined", swap the cable.
- Xbox 360 or older non-Bluetooth Xbox One pads need a wired connection or receiver that macOS recognizes. This is not tested.
- Pair and connect every pad before launching. Hot-plugging later also works.

## 2. Launch on the TV

1. HDMI to the TV. Set the TV as the main display, pick its audio output, turn on game mode.
2. `./play.sh --couch` (fullscreen, hidden pointer). A pad connected at boot also goes fullscreen and hides the pointer. `--windowed` keeps it in a window (the pointer still hides when `--couch` or a pad is detected).
3. At the title press **Start** (or Cross / A) on the first pad — that pad claims **P1 (Host)**. Select **PLAYERS** (or press Triangle / Y from the Multiplayer level/mode card). Only **P2–P4** press Start or confirm there to join; pressing Start or confirm on P1 launches the match. Keyboard seats use `1` and `2`. Seats nobody joins are filled by CPU players.
4. The terminal prints one line per joined pad, e.g. `[Pads] P1 PS5 Controller (playstation, device 2)`. If that line does not appear, the pad is not reaching Godot.

## 3. What to check (10 minutes)

1. **Mixed pads.** Join a DualSense and an Xbox pad. Check the prompts per player: Cross/Circle on PS5, A/B on Xbox. Run a punch, a kick, guard, grab, jump on both. Both pads should feel the same.
2. **Two identical pads.** Join two DualSense pads (or two Xbox). Unplug both, plug them back in the reverse order. The game should show a reconnect card with a highlighted player. D-pad left/right picks the player; press a face, shoulder or Start button on the pad that belongs to that player (Guide/Touchpad/Capture are ignored; Circle/B — or Cross/A when swapped — or Create/View cancels the prompt without freeing the seat).
3. **Bluetooth to USB-C.** With a pad in play, plug in its cable and unplug it. It must keep its player number. In **SETTINGS** (from Title) or **Options / Pause > Controller Settings**, **Identify** pulses the right pad.
4. **Sleep and wake.** Let a pad sleep, wake it in a different order. Stick drift or Guide, Share or touchpad presses must not select menu items or add a player (note: Share/Create can still switch the prompt glyph family or cancel an open claim card).
5. **Pause per pad.** Press Options (PS5) or Menu (Xbox) on each pad in turn: pause and resume work. Turn one pad off mid-match: play pauses and says which player is missing. Turn it back on: it resumes, unless someone paused by hand. (Once two identical pads without serials share a transport, reconnect uses the claim card in check 2 even if only one drops later.) A manual pause stays open. On a disconnect card, a remaining player can pick **Continue with CPU** (Solo shows **Continue with Keyboard**), or press `K` for Keyboard 1/2 (hint displays when keyboard is active).
6. **CPU players.** Leave one seat without a pad. The CPU should fill it and keep its difficulty through a pad disconnect, a reconnect and a rematch. A new pad pressing Start can take an open seat, never a seat a missing player is holding.
7. **TV.** Check the Press Start screen and the lobby against the [TV safe-area pattern](../compare/controllers/couch_safe_area_pattern.png) (and adjust margin under **SETTINGS > Adjust Screen**, or **Pause > Controller Settings > Adjust Screen**). Nothing important should touch the edge. Note any input lag (try game mode and 60 Hz).

## 4. If something is off

- Wrong player number after a reconnect: press the claim button on the right pad, or leave the game alone for 30 s. The reservations stay and nothing is lost.
- Extra "player" appears when a pad wakes: note the pad, the transport (Bluetooth or USB) and the terminal `[Pads]` lines.
- Two identical pads reporting exactly the same identity cannot be told apart by the game. Keep the idle one untouched during claims.
- Settings (swap confirm/back, rumble, intensity, deadzone, screen margin, match hints) save in `~/Library/Application Support/Godot/app_userdata/Plastic Dojo/input.cfg`.

## 5. What is only tested in simulation

The router, identity matching, claims, pause and prompts are tested headless at 60 and 120 Hz with simulated SDL reports. Real Bluetooth, real HDMI timing, real battery sleep, DualSense motors and what macOS reports for names, GUIDs and serials still need the hardware pass above. Send the `[Pads]` lines and any odd moment to the controllers lane.
