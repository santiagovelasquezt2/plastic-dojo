# Mac controller setup (PS5 + Xbox, Bluetooth or USB-C)

Use a Mac as a couch console over HDMI to a TV, with up to four players mixing gamepads, keyboard, and CPU fighters.

## 1. Pair or plug in

| Pad | Bluetooth (System Settings > Bluetooth > Nearby Devices) | USB-C |
|---|---|---|
| DualSense / DualSense Edge | Pad off. Hold **Create + PS** until the light bar flashes, then pick "DualSense Wireless Controller". | Use a **data** cable. The light bar turns on by itself. |
| Xbox Series / Bluetooth Xbox One | Turn on, hold the **pairing button** on top until the Xbox button flashes fast, then pick "Xbox Wireless Controller". | Series: USB-C data cable. |
| DualShock 4 | Hold **Share + PS**. | Micro-USB data cable. |

- Pair once. After that the pad reconnects when you press its PS or Xbox button.
- A charge-only cable does nothing. If the pad charges but does not work in the game, swap the cable.
- Xbox 360 or older non-Bluetooth Xbox One pads need a wired connection or receiver that macOS recognizes. This is not tested.
- Pair and connect every pad before launching. Hot-plugging later also works.

## 2. Launch on the TV

1. HDMI to the TV. Set the TV as the main display, pick its audio output, turn on game mode.
2. `./play.sh --couch` (fullscreen, hidden pointer). A pad connected at boot also goes fullscreen and hides the pointer. `--windowed` keeps it in a window (the pointer still hides when `--couch` or a pad is detected).
3. At the title press **Start** (or Cross / A) on the first pad: it becomes **P1** and controls the menus. Choose **Multiplayer**, the level, the mode and the rules. On **Select Character** the others press Cross / A to join. Triangle / Y opens **Dummy AI** for CPU players. On a keyboard, Enter joins P1 and `2` joins P2.
4. The terminal prints one line per joined pad, e.g. `[Pads] P1 PS5 Controller (playstation, device 2)`. If that line does not appear, the pad is not reaching Godot.

## 3. What to check (10 minutes)

1. **Mixed pads.** Join a DualSense and an Xbox pad. Check the prompts per player: Cross/Circle on PS5, A/B on Xbox. Run a punch, a kick, guard, grab, jump on both. Both pads should feel the same.
2. **Two identical pads.** Join two DualSense pads (or two Xbox). Unplug both and plug them back in. Nothing appears on screen. Each pad takes the lowest waiting player number on its first button press, so P1 presses first. Guide, Touchpad and Capture are ignored.
3. **Bluetooth to USB-C.** With a pad in play, plug in its cable and unplug it. It must keep its player number.
4. **Sleep and wake.** Let a pad sleep, wake it in a different order. Stick drift or Guide, Share or touchpad presses must not select menu items or add a player.
5. **Pause per pad.** Press Options (PS5) or Menu (Xbox) on each pad in turn: pause and resume work. Turn one pad off mid-match: play goes on, nothing is shown and that fighter stands idle. Turn it back on: the same player controls it again. A manual pause stays open through this.
6. **CPU players.** Give a seat to the CPU on Select Character. It should keep its difficulty through a pad disconnect, a reconnect and a rematch. A new pad pressing Start takes a lost player's seat first, then a CPU seat.
7. **TV.** Check the Press Start screen and adjust the margin under **Options > Adjust Screen** so all four corner markers stay visible. Nothing important should touch the edge. Enable your TV's game mode at 60 Hz for lowest input lag.

## 4. If something is off

- Two identical pads came back swapped: unplug both, plug them in again and press in player order.
- Extra "player" appears when a pad wakes: note the pad, the transport (Bluetooth or USB) and the terminal `[Pads]` lines.
- Two identical pads reporting exactly the same identity cannot be told apart by the game. Keep a spare one untouched until everyone is back.
- Swap confirm/back, rumble, intensity and deadzone have no screen. Edit them, with the game closed, in `~/Library/Application Support/Godot/app_userdata/Plastic Dojo/input.cfg`. The screen margin saves there too.

## 5. What is only tested in simulation

The router, identity matching, claims, pause and prompts are tested headless at 60 and 120 Hz with simulated SDL reports. Real Bluetooth, real HDMI timing, real battery sleep, DualSense motors and macOS device metadata (names, GUIDs and serials) depend on real hardware. If a controller behaves unexpectedly on your Mac, include the `[Pads]` lines printed in your terminal when reporting the issue.
