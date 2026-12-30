# Mac Controller Setup (PS5 + Xbox, Bluetooth or USB-C)

Play Plastic Dojo on a Mac connected to a TV over HDMI with up to four players (PlayStation/Xbox controllers, keyboard, and CPU fighters).

## 1. Pair or plug in

| Pad | Bluetooth (System Settings > Bluetooth > Nearby Devices) | USB-C / Wired |
|---|---|---|
| DualSense / DualSense Edge | Pad off. Hold **Create + PS** until the light bar flashes, then pick "DualSense Wireless Controller". | Use a **data** cable. The light bar turns on by itself. |
| Xbox Series / Bluetooth Xbox One | Turn on, hold the **pairing button** on top until the Xbox button flashes fast, then pick "Xbox Wireless Controller". | Series: USB-C data cable. |
| DualShock 4 | Hold **Share + PS**. | Micro-USB data cable. |

- Pair once. After that the pad reconnects when you press its PS or Xbox button.
- A charge-only cable will not pass controller input. If the pad charges but does not respond in-game, swap the cable.
- Xbox 360 or older non-Bluetooth Xbox One pads need a wired connection or receiver that macOS and SDL recognize.
- Pair and connect pads before launching, or hot-plug them later during play.

## 2. Launch on the TV

1. Connect the Mac to the TV over HDMI. Set the TV as the main display, select its audio output, and enable the TV's game mode (and full-pixel / 1:1 scan if available).
2. Run `./play.sh --couch` (fullscreen, hidden pointer). A pad connected at boot also enters fullscreen and hides the pointer. Pass `--windowed` to keep it in a window.
3. On **Press Start**, press **Options / Menu** or **Cross / A** on the first pad: it becomes **P1** and controls the menus. Choose **Multiplayer**, then pick the stage, mode, and rules. On **Select Character**, additional players press **Cross / A** to join and **Triangle / Y** to configure **Dummy AI** seats. On a keyboard, **Enter** joins P1 and **2** joins P2.
4. The terminal prints one line per joined pad, e.g. `[Pads] P1 PS5 Controller (playstation, device 2)`. If that line does not appear, macOS is not passing the pad to Godot.

## 3. Couch-play checklist

1. **Mixed pads.** Join a DualSense and an Xbox pad together. Button prompts follow each player's pad family (Cross/Circle on PlayStation, A/B on Xbox).
2. **Two identical pads.** If two identical pads unplug and reconnect, each pad claims the lowest waiting seat on its first button press — press in player order. Guide, Touchpad, and Capture buttons are ignored.
3. **Bluetooth to USB-C.** Plugging or unplugging a pad's USB-C data cable mid-session preserves its player seat when the OS reports the same device serial/path.
4. **Sleep and wake.** Waking a sleeping pad reconnects cleanly without triggering spurious menu selections from stick drift or system buttons.
5. **Pause and disconnects.** Press **Options** (PS5) or **Menu** (Xbox) on any joined pad to pause and resume. If a pad disconnects mid-match, play continues without interruption and that fighter stands idle until the pad returns. A manual pause stays open through disconnects and reconnects.
6. **CPU players.** CPU seats configured on **Select Character** keep their difficulty across disconnects, reconnects, and rematches. A new pad pressing Start takes a disconnected human seat first, then a CPU seat.
7. **TV safe area.** Open **Options > Adjust Screen** from the main menu and adjust the overscan margin (0%–10% per edge) until all four corner guides sit comfortably inside your TV frame. Enable your TV's game mode at 60 Hz for lowest input lag.
8. **Short delay.** A press acts on the next physics step of the game. The pad, macOS, and the TV add their own delay on top. A USB-C data cable is the safest choice. On Bluetooth, macOS **Game Mode** (Apple silicon, macOS Sonoma 14 or later) reads the pads twice as often ([Apple](https://support.apple.com/105118)). It turns on by itself for a game in full screen and shows a controller icon in the menu bar. If macOS does not treat Godot as a game, that icon stays away: use cables.
9. **Feel.** Try this on both kinds of pads:
   - Run, then push the stick hard to the other side. He brakes, turns over the planted foot, and runs back.
   - Run, then let go of the stick. He stands after about half a metre.
   - Hold the stick toward a rival and press Square / X three times in a steady rhythm. The third punch launches him. Mashing does not.
   - Hold Circle / B while a rival hits you with light blows. The guard comes back up after the first one.
   - Press a button just before a move ends. It acts when the move ends.

## 4. Troubleshooting & advanced settings

- **Swapped seats after reconnecting identical pads:** unplug both, reconnect, and press a button in player order.
- **Extra seat appears when a pad wakes:** note the pad model, transport (Bluetooth or USB), and the terminal `[Pads]` lines.
- **Identical anonymous pads:** if two pads report identical device metadata with no serial, leave any spare pad idle until active players have reclaimed their seats.
- **Additional controller settings:** rumble, rumble intensity, stick deadzone (`Loose`, `Default`, `Tight`), swapped confirm/back, and TV overscan step are stored in `~/Library/Application Support/Godot/app_userdata/Plastic Dojo/input.cfg`. Edit this file with the game closed if you want to customize those defaults.

## 5. What is only tested in simulation

The router, identity matching, claims, pause, and prompts are tested headless at 60 and 120 Hz with simulated SDL reports. Real Bluetooth, real HDMI timing, real battery sleep, DualSense motors, and macOS device metadata (names, GUIDs, and serials) depend on real hardware. If a controller behaves unexpectedly on your Mac, include the `[Pads]` lines printed in your terminal when reporting the issue.
