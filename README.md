# Plastic Dojo

![Plastic Dojo](docs/media/plastic-dojo-title.png)

## Quickstart

Clone with Git, then run the command for your desktop.

```sh
git clone --depth 1 https://github.com/santiagovelasquezt2/plastic-dojo.git
cd plastic-dojo
```

| macOS, Linux or Git Bash | Windows PowerShell or Command Prompt |
| --- | --- |
| **`./play.sh`** | **`.\play.cmd`** |

Leave the terminal open. The first launch downloads official Godot 4.8 stable, verifies its SHA-512 checksum, imports the assets and opens the title screen. Later launches work offline. No separate Godot install or account is needed.

Press **Enter** (PlayStation **Cross** / Xbox **A**). Use the arrows and Enter to choose **Tutorial** or **Multiplayer**. On Select Character, press **2** to join as P2 on the same keyboard or **F** to add bots through Dummy AI.

| Match controls | Move | Jump | Punch / Kick | Grab | Guard | Pause |
| --- | --- | --- | --- | --- | --- | --- |
| P1 | A / D | W | F / G | H | R | F1 |
| P2 | ← / → | ↑ | J / K | L | I | F1 |
| PlayStation | Left stick | Cross | Square / Triangle | R1 | Circle | Options |
| Xbox | Left stick | A | X / Y | RB | B | Menu |

**Esc exits a match.** For a quick fight against a bot, run `./play.sh -- --players=2 --keyboard --bots=1`. On Windows substitute `.\play.cmd` for `./play.sh` throughout.

[Full controls](#controls) · [Launch options](#launch-options) · [Headless boot and tests](AGENTS.md) · [MIT license](LICENSE)

<div align="center">

**An articulated-ragdoll martial arts party brawler built with Godot 4.8 and Jolt Physics.**

`Godot 4.8 (Forward+)` · `120 Hz Jolt Physics` · `2–4 Local Players + Bots` · `PlayStation / Xbox / Keyboard`

![4-player Deathmatch chaos in the Glade](docs/screenshots/glade-brawl.png)

*Four articulated toy fighters clashing in the Glade — live ragdoll momentum, mid-air combos, and Chi bursts.*

</div>

---

**Plastic Dojo** is a local multiplayer martial arts brawler starring glossy, articulated action figures. Every punch, kick, grab, throw, weapon swing, and tumble is driven by active-ragdoll physics running at 120 Hz on Jolt—turning every match into fast, physical couch chaos for up to four players (or solo play against bots and timed challenges).

Plug in PlayStation 5 DualSense, Xbox, or Switch controllers alongside a keyboard, hook up to a TV with `./play.sh --couch`, and fight across eight multi-tier arenas in four party modes.

## Screenshots

| Aerial Weapon Combat — City Park | Chi Powers & Props — Village |
| :---: | :---: |
| ![Mid-air Bo Staff strike in moonlit City Park](docs/screenshots/city-park-combat.png) | ![Four fighters trading Lightning Ball and Gold Pot blows in the Village](docs/screenshots/village-chi-brawl.png) |
| *Moonlit rooftops, glowing lanterns, and physics-driven mid-air Bo Staff clashes.* | *Charge a crackling Lightning Ball or hurl a Gold Pot across the hillside.* |

<div align="center">

![2v2 Capture the Fish on the Windmill](docs/screenshots/windmill-capture-the-fish.png)

*2v2 **Capture the Fish** on the **Windmill** — scramble across rotating wooden sails and sink the fish into the basket.*

</div>

## Features

- **Active-Ragdoll Physics Combat (120 Hz Jolt):** Physics-driven articulated toy fighters with light and heavy strikes, directional air juggles, grabs, overhead throws, wall rebounds, knockdowns, get-ups, and Free Pose stances.
- **Four Local Party Modes (2–4 Players, Free-for-All or 2v2 Teams):**
  - **Deathmatch:** Score via knockouts and ring-outs, with an optional Damage Scoring toggle.
  - **King of the Hill:** Control the lit scoring zone to rack up crowns; hold **Free Pose** on the hill to double your score rate, or KO leaders to steal points.
  - **Capture the Fish:** Wrestle over a slippery fish and launch or drop it into the open basket for 10 points, with full 2v2 passing and team scoring.
  - **Dodgeball:** Grab and rocket the ball across the arena for 5-point knockouts—time a guard to deflect it and flip possession.
- **Eight Interactive Arenas:** *Whale Restaurant*, *Lion Temple*, *Glade*, *Staring Forest*, *Village*, *City Park*, *Windmill*, and *Ninja Hideout*—featuring multi-tier ledges, moving windmill sails, swinging temple hazards, waterfront docks, and dynamic per-stage music.
- **Weapons, Props & Chi Powers:** Pick up and swing or throw Bo Staves, Nunchaku, Shuriken, Clay & Gold Pots, Crates, Fish, and healing Noodles. Build up to five Chi orbs to unleash **Firefly** dashes, charged **Lightning Balls**, **Ground Slams**, or **Meditate** to recover health.
- **Solo Mode & Character Editor:** Learn the ropes in the interactive **Tutorial**, chase Bronze through Plastic medals across **8 timed solo challenges** (*Survival*, *Sharpshooter*, *Capture the Fish*, *Acrobatics*, *King of the Hill*, *Way of the Firefly*, *Cleaning Up*, and *Dojo Juggling*), and build custom fighters across 7 part categories saved in 5 local slots.
- **Drop-In Controllers & Smart CPU Bots:** Mix DualSense, DualShock 4, Xbox, Switch Pro, and keyboard seats seamlessly with automatic per-player button glyphs, two-motor rumble, TV safe-area adjustment, and 5 CPU difficulty tiers (*Easy*, *Medium*, *Hard*, *Expert*, *Master*).

## Launch options

Use an x86-64 or ARM64 desktop with graphics drivers for Godot Forward+. If Vulkan is unavailable on Linux, try `./play.sh --rendering-driver opengl3`.

- macOS uses built-in tools. Linux uses Bash, curl or GNU Wget, sha512sum (or shasum) and gzip. The engine goes in `~/.cache/plastic-dojo` or `$XDG_CACHE_HOME/plastic-dojo`.
- Windows 10/11 uses built-in Windows PowerShell 5.1 and caches the engine in `%LOCALAPPDATA%\plastic-dojo`. You can also double-click `play.cmd`.

The launcher checks the [official download](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable) against [pinned hashes](tools/godot.sha512). To use a local Godot 4.8 executable, set `GODOT_BIN` to its absolute path. Imports refresh after a pull that changes `game/`. After local asset or global class edits, run `./play.sh --headless --import`.

### Couch / TV Mode

Connect your computer to a TV over HDMI, enable the TV's Game Mode, pair your controllers, and launch fullscreen with a hidden pointer:

```sh
./play.sh --couch     # Fullscreen with hidden mouse cursor
./play.sh --windowed  # Force windowed mode (overrides --couch and gamepad auto-fullscreen)
```

> **Tip:** Any gamepad detected at startup automatically launches fullscreen with the cursor hidden unless `--windowed` is passed. If your TV crops the edges of the HUD, open **Options → Adjust Screen** from the main menu to set a per-edge safe-area margin (`0%`, `2.5%`, `5%` default, `7.5%`, or `10%`).

### Direct Match Launch (CLI)

To jump straight past the menus into a specific match setup, pass match arguments after `--`:

```sh
# 1v1 Dodgeball against a CPU on Windmill
./play.sh -- --players=2 --bots=1 --mode=Dodgeball --stage=Windmill

# 4-player Deathmatch against 3 Hard bots in the Glade
./play.sh -- --players=4 --bots=1,2,3 --difficulty=2 --mode=Deathmatch --stage=Glade --seed=7

# 2v2 Capture the Fish (all-CPU exhibition on Windmill)
./play.sh -- --players=4 --bots=0,1,2,3 --difficulty=1,0,1,2 --stage=Windmill --mode="Capture the Fish" --teams --seed=29

# 4-player human-only King of the Hill on City Park
./play.sh -- --players=4 --bots= --teams --mode="King of the Hill" --stage="City Park"

# Reserve P1 for the keyboard alongside up to three gamepads
./play.sh -- --players=4 --keyboard --bots=
```

| Flag | Description |
| --- | --- |
| `--players=2\|3\|4` | Number of fighters in the match (triggers direct launch). |
| `--stage="<name>"` | Stage name (`Whale Restaurant`, `Lion Temple`, `Glade`, `Staring Forest`, `Village`, `City Park`, `Windmill`, `Ninja Hideout`). Defaults to `Glade`. |
| `--mode="<name>"` | Party mode (`Deathmatch`, `King of the Hill`, `Capture the Fish`, `Dodgeball`). Defaults to `Deathmatch`. |
| `--bots=0,1,...` | Zero-based CPU seat indices (`--bots=` for all humans; omit to fill vacant seats automatically). |
| `--difficulty=0..4` | Single level or comma-separated per-seat list: `0` Easy, `1` Medium, `2` Hard, `3` Expert, `4` Master. Defaults to `1`. |
| `--teams` | Enables 2v2 teams (P1 + P3 Red vs. P2 + P4 Blue) in 4-player matches. |
| `--keyboard` | Reserves seat 0 (P1) for the keyboard when mixing with controllers. |
| `--custom=-1,2,-1,4` | Equips Character Editor slots `0..4` per seat (`-1` keeps the default outfit). |
| `--seconds=180` | Round length in seconds (`1..5999`). |
| `--seed=7` | Deterministic seed for AI and item drops (locks roster takeovers for repeatable runs). |

## Controls

On the title screen, press **Options** (PlayStation), **Menu** (Xbox), **Cross / A**, or **Enter** to claim P1 and navigate menus. On **Select Character**, additional players press confirm (`2` joins P2 on a shared keyboard) to enter an empty well, and **Triangle / Y** (`F` on keyboard) opens **Dummy AI** to add CPU fighters.

Each player is tracked by a color-coded HUD bar and overhead marker: **P1 Green**, **P2 Blue**, **P3 Yellow**, and **P4 Red**.

| Action | PlayStation (PS5 / PS4) | Xbox (Series / One) | P1 Keyboard | P2 Keyboard |
| --- | --- | --- | --- | --- |
| **Navigate menus** | D-pad / Left stick | D-pad / Left stick | Arrow keys | Arrow keys |
| **Confirm / Back** | Cross / Circle | A / B | `Enter` / `Esc` | `Enter` / `Esc` (`J` / `I` on Select) |
| **Move & aim** | Left stick / D-pad | Left stick / D-pad | `W` `A` `S` `D` | Arrow keys |
| **Run** | Push stick past 85% | Push stick past 85% | Hold `Shift` | Hold `.` |
| **Jump / Drop through** | Cross *(Down + Cross)* | A *(Down + A)* | `W` *(`S` + `W`)* | `Up` *(`Down` + `Up`)* |
| **Punch / Throw** | Square | X | `F` | `J` |
| **Kick** | Triangle | Y | `G` | `K` |
| **Heavy punch / kick** | Hold `R3` + Square / Triangle | Hold `RS` + X / Y | `C` / `V` | `N` / `M` |
| **Guard / Block** | Circle | B | `R` | `I` |
| **Grab / Pick up / Drop** | `R1` | `RB` | `H` | `L` |
| **Swing weapon / Aim override** | Right stick | Right stick | `3` `4` `5` `6` *(L/D/U/R)* | `7` `8` `9` `0` *(L/D/U/R)* |
| **Firefly (Chi dash)** | `L1` | `LB` | `T` | `O` |
| **Lightning Ball (Chi)** | Hold `R3` + `L1` | Hold `RS` + `LB` | Hold `Z` | Hold `;` |
| **Ground Slam (Chi)** | Hold `R3` + Circle | Hold `RS` + B | `Y` | `/` |
| **Meditate (Chi → health)** | Hold `R3` + `L3` | Hold `RS` + `LS` | Hold `X` | Hold `,` |
| **Free Pose** | `L2` or `R2` + stick | `LT` or `RT` + stick | `E` *(or `` ` ``)* + dir | `U` + dir |
| **Taunt** | `L3` | `LS` click | `Q` | `P` |
| **Pause / Resume** | `Options` | `Menu` | `F1` *(`Esc` exits match)* | `F1` |
| **Toggle P2 human / CPU** | — | — | `B` | `B` |

- **Upward attacks & weapons:** Aiming upward while tapping Punch/Kick triggers a rising heavy strike. While holding a melee weapon (such as a Bo Staff), light attacks swing it and heavy attacks throw it. `W` and `Up` also aim upward.
- **Strings & rhythm:** Three steady punches or four steady kicks end in a launcher. Rapid mashing breaks the string and never launches. A press made just before a move ends acts as soon as the body is free.
- **Solo Tutorial & Challenges:** Uses dedicated Chi shortcuts—on gamepad, `L1`/`LB` charges Lightning Ball, `L3`/`LS` launches Firefly, `R3`/`RS` triggers Slam, `D-pad Down` meditates, and `Create`/`View` reviews the current lesson. On keyboard, `W` or `Space` jumps, `Q` charges Lightning Ball, `E` launches Firefly, `C` triggers Slam, `M` meditates, `Z` taunts, and `Tab` reviews a lesson.
- **In-game reference:** Open **Pause → Controls** or **Pause → Moves** during any match to view dynamic control diagrams tailored to your active controller or keyboard.

## Controller Setup

Plastic Dojo supports **PlayStation 5 DualSense / DualSense Edge**, **DualShock 4**, **Xbox Series / Bluetooth Xbox One**, **Switch Pro**, and generic SDL gamepads over **Bluetooth or USB-C**, and lets you mix controllers and keyboards freely.

- **macOS pairing & TV checklist:** See [`docs/MAC_CONTROLLER_SETUP.md`](docs/MAC_CONTROLLER_SETUP.md) for Bluetooth pairing, USB-C data cable tips, hot-plugging, and couch-play verification.
- **Hot-plug & disconnects:** Disconnecting a controller mid-match releases its held buttons silently without pausing play and keeps its seat reserved. Reconnecting the same pad restores control automatically (preferring USB over Bluetooth when both are present). Pressing **Start** or confirm on a new pad takes over a disconnected seat first, then a CPU seat.
- **Input & rumble preferences:** Stored in `user://input.cfg` (edit while the game is closed):
  - **macOS:** `~/Library/Application Support/Godot/app_userdata/Plastic Dojo/input.cfg`
  - **Linux:** `~/.local/share/godot/app_userdata/Plastic Dojo/input.cfg`

```ini
[input]
swap_confirm_back=false
rumble=true
rumble_intensity=1.0
deadzone="Default"
overscan_step=2
```

`deadzone` accepts `"Default"`, `"Loose"`, or `"Tight"`. Two-motor rumble fires on strikes, knockdowns, grabs, throws, and victories.

## Project Layout

```text
plastic-dojo/
├── play.sh                       # Godot 4.8 launcher & argument wrapper
├── play.cmd                      # Windows entry point via PowerShell
├── tools/                        # Engine bootstrap and pinned SHA-512 hashes
├── check.sh                      # Headless import, boot & full test suite runner (60 Hz & 120 Hz)
├── LICENSE                       # MIT license
├── docs/
│   ├── MAC_CONTROLLER_SETUP.md   # macOS Bluetooth / USB-C controller & TV setup guide
│   └── screenshots/              # In-game screenshots
└── game/                         # Godot 4.8 project (project.godot)
    ├── scenes/                   # Main flow, 8 stages, fighters, weapons/props, modes, UI & VFX
    ├── scripts/                  # GDScript gameplay systems
    │   ├── physics/              # Active-ragdoll fighter rig, hit reactions, ground combat & carry physics
    │   ├── matches/              # Match controller, intros, respawns & ready stances
    │   ├── modes/                # Deathmatch, King of the Hill, Capture the Fish & Dodgeball
    │   ├── ai/                   # Bot decision brains, pickup logic & difficulty profiles
    │   ├── input/                # Multi-pad router, hot-plug identity matching, glyphs & rumble
    │   ├── camera/               # Dynamic framing, zoom, respawn lookahead & impact shake
    │   ├── audio/                # Music director, voice cues & combat SFX
    │   ├── challenges/           # Tutorial & 8 timed solo challenge drills
    │   ├── props/                # Weapons, shatterable pots, crates, fish & debris
    │   ├── stages/               # Stage scripts, platforms & environmental hazards
    │   ├── ui/                   # Menus, Character Select, Character Editor, HUD & TV safe-area layout
    │   └── vfx/                  # Combat impacts, Chi effects & winner spotlight
    ├── assets/                   # 3D models, toy/cloth shaders, stage art & audio
    └── tests/                    # Automated headless test suites (*_test.gd)
```

## Running Tests

In Bash (Git Bash on Windows), run the full headless verification gate with [`check.sh`](check.sh):

```sh
./check.sh
```

`check.sh` runs:
1. A headless asset import (`./play.sh --headless --import`).
2. A main scene startup smoke check (`./play.sh --headless --quit-after 8`).
3. Every `*_test.gd` suite under [`game/tests/`](game/tests/) (covering active-ragdoll physics, combat, weapons, stage hazards, modes, bot AI, camera framing, audio, UI, and controller routing) at **both 60 Hz and 120 Hz** fixed frame rates, writing per-suite logs to a temporary directory (cleaned up on pass unless `KEEP_LOGS=1`, and preserved on failure).

To run an individual test suite directly:

```sh
./play.sh --headless --fixed-fps 120 --script res://tests/bootstrap_smoke_test.gd
```

## License

Copyright (c) 2026 Santiago Velasquez.

Released under the [MIT License](LICENSE).
