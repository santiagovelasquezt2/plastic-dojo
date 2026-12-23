# Plastic Dojo — Missing-Features & Parity Gap Backlog

**Audit Date:** December 23, 2026 (America/Toronto)  
**Audited Commit:** `3b37c0a` (`main`)  
**Reference Sources:** console reference footage (`/workspace/plastic-dojo-rebuild-ref/videos`, `videos_motion_v2`), extracted research reports & stills (`/workspace/plastic-dojo-research-frames`), existing UI/animation specs (`docs/ui/original_ui_spec.md`, `docs/ui/small_anims.md`), monitor reviews 64–67, public console guides/trophy lists, and the Oct 2007 console dev prototype XML configs (`DOJO00000`, reference-only — zero assets copied).  
**Note on In-Flight Worktrees:** As of commit `3b37c0a`, the UI lane is actively building the 4-well Select Character screen in a separate worktree (not yet merged into `main`). Select Character gaps below reflect `main` at `3b37c0a` and should be checked off once merged.

## Multi-Model Swarm Coverage

Every audit area was independently inspected by **two different models** acting as a cross-check (14 agents total, 382 raw findings deduplicated into **306 backlog items**):

| Area | Model A | Model B | Raw Findings | Deduped Items | P0 | P1 | P2 | 2-Model Consensus |
|---|---|---|---:|---:|---:|---:|---:|---:|
| Area 1: Main Menu, Options & Settings | Gemini Helium (`agy`) | Claude Sonnet 5.5 (`agy`) | 59 | 43 | 8 | 19 | 16 | 16 |
| Area 2: Character Editor & Customization | Gemini Helium (`agy`) | Claude Sonnet 5.5 (`agy`) | 52 | 40 | 11 | 19 | 10 | 12 |
| Area 3: Select Character, Multiplayer Setup, Team & AI | Gemini Helium (`agy`) | Claude Sonnet 5.5 (`agy`) | 51 | 43 | 9 | 21 | 13 | 8 |
| Area 4: Challenges, Tutorial & Game Modes | Gemini Neon (`agy`) | Claude Sonnet 5.5 (`agy`) | 61 | 51 | 14 | 20 | 17 | 10 |
| Area 5: In-Match HUD, Pause, Record/Replay & Results | Gemini Helium (`agy`) | Claude Sonnet 5.5 (`agy`) | 57 | 44 | 9 | 19 | 16 | 13 |
| Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds | Gemini Neon (`agy`) | Claude Sonnet 5.5 (`agy`) | 58 | 48 | 6 | 26 | 16 | 10 |
| Area 7: Levels, Items, Weapons, Hazards & Props | MiMo v2.6 Flash (`opencode`) | Claude Sonnet 5.5 (`agy`) | 44 | 37 | 2 | 14 | 21 | 7 |
| **TOTAL** | — | — | **382** | **306** | **59** | **138** | **109** | **76** |

**Models Unavailable During This Run:**
- **Codex Astra (`gpt-6.3-astra`)**: Out of usage until Dec 30, 2026.
- **Claude CLI (`Opus 5.6` & `Sonnet 5.6`)**: 5-hour Anthropic CLI limit hit; resets Dec 23 at 3:20 PM ET (used `claude-sonnet-5-5-high` via Antigravity instead).
- **Gemini Carbon (`gemini-4-carbon-high`) & DeepSeek v4.1 Flash**: Timed out on Area 7; Area 7 second pass completed by `opencode/mimo-v2.6-flash-free`.

## Priority Rubric
- **P0 (Missing Feature):** Entire screen, sub-page, challenge, mode, unlockable set, spawner, or core mechanic absent from `main`.
- **P1 (Wrong Behavior / Layout):** Feature exists in `main` but has wrong rules, wrong layout/options, stubbed logic, or broken wiring.
- **P2 (Polish & Details):** Visual, animation, transition, audio cue, or subtle fidelity mismatch.

## Top 10 Most Important Missing Pieces

- **1. Five of Nine Solo Challenges Missing (GAP-127..131):** Capture the Fish (Whale Restaurant), King of the Hill (Lion Temple), Way of the Firefly, Cleaning Up (Ninja Hideout), and Kung Fu Juggling (Village frog) are completely unplayable.
- **2. Main Menu Entry Set & Options Submenu Missing (GAP-001..007):** Main Menu omits `TUTORIAL`, invents `QUICK MATCH` and `PLAYERS`, and collapses the 4-item `OPTIONS` submenu (Settings, Controls, Credits, Rewards) into a single controller-config page — with no Audio volume sliders, no Credits screen/music, and no 3-page Controls viewer.
- **3. Select Character 4-Well Flow & AI Setup Modal Not Wired on `main` (GAP-084..092):** Multiplayer skips the 4-well live-3D Select Character screen, has no per-seat Custom 1–5 / preset fighter picker, no Triangle `Dummy AI` modal, no Team assignment UI, and no Red/Blue Team Hats.
- **4. Unlock Progression, Persistent Save & 27-Reward Catalog Disconnected (GAP-044..054, GAP-133..135):** Solo challenge scores/medals never persist to disk, medal rewards never unlock Character Editor parts, the Rewards viewer is a static 6-card mock (missing 21 of 27 rewards & paging), and Custom 1* ('Challenge Character') is never loaded into Solo Challenges or Tutorial.
- **5. Missing Unlockable Figures & Costumes Including Sackboy, Lobster & Frog Sets (GAP-046, GAP-048, GAP-049, GAP-051):** Sackboy secret costume, 5-piece Lobster Plastic set, 2-piece Frog Juggling set, and named unlockable figures (Master Mei, Sin, Santiago Velasquez/Kaito, Kaito Black, White Ninja) are missing, and 42 locked grid cells lack backing geometry.
- **6. Loose Pots, Crates, Weapons & Noodles Never Spawn in Human-Only Matches (GAP-270, GAP-137):** The item/pot spawner is bot-gated and test-only, leaving human-only couch multiplayer arenas barren of loose weapons, breakable pots, noodles, and Chi statuettes.
- **7. Multiplayer Freezes & Resets Whole Arena on Every KO (GAP-138):** Instead of console's continuous individual fighter respawns during Deathmatch/KOTH/CTF/Dodgeball, our build freezes and resets the entire arena on every KO.
- **8. Tutorial Missing Five Core Master Bao Lessons (GAP-132):** Tutorial lacks throwing pots, grabbing Master Bao, Chi callout/moves, pickups/meditation, and rope/beam swinging.
- **9. Pause `Record` Feature, Pre-Match Intros, Results Details & Unlock Toasts Missing (GAP-178..186):** No Pause `Record` / replay capture, no individual pre-match fighter camera introductions, no floating combo multiplier popups (1x/2x/3x), no separate Details/Statistics results flow, no bottom-right yellow unlock toasts, and no PSN-style trophy/award tracking.
- **10. Loading Screens & Screen-to-Screen Transitions Missing (GAP-223..227):** Zero loading screens (no sunburst card with Master Bao portrait/tips/yin-yang spinner, no multiplayer mode pictogram loader) and no upward panel-retract glow transitions between menus.

---

## Area 1: Main Menu, Options & Settings (43 items)

### GAP-001 [P0] Credits screen and credits music are entirely missing
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Options > Credits plays a ~6:35 scrolling black/white credit roll over a red-and-yellow sunburst, silhouetted Chinese junk boats and karst mountains on water, with the arched game logo at top-left and the dedicated Credits music cue by Peter W. Credits lists the 7-hero cast and cue list (SharpNine, Peter W). Prototype Audio/engine has a `Credits` GameMode value.
- **Ours (`main` @ `3b37c0a`):** No credits scene/script exists: grep for 'Credits' in game/scripts and game/scenes returns nothing. game/assets/audio/music has only editor, forest, groove, menu, plucks, reeds, tutorial, twang (.ogg) and music_manifest.json; scripts/audio/music_director.gd has no 'credits' cue/context (MENUS array lists title/options/settings etc. but all map to the generic menu bed).
- **Evidence:** ZY6Std_lk_c (Europe console credits, 6:35); pzt9LdKSRHE (credits theme 6:49); kPavuP6a23Q 22:23-22:51 (credits roll after speedrun); research/09c-content-completeness.md sections 4.1/4.3 (lines 154, 187); /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000 research note in 09a line ~869 (`GameMode: ... Credits`); YouTube ZY6Std_lk_c (6:35 Europe credits roll) and it7-a3GOkp0 at 01:56; /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md (sections 4.1, 4.3); /workspace/plasti

### GAP-002 [P0] Main Menu has the wrong entry set: TUTORIAL missing, QUICK MATCH and PLAYERS invented, OPTIONS renamed SETTINGS
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Exactly five centered, closely stacked lines in this order: MULTIPLAYER, CHALLENGES, TUTORIAL, CHARACTER EDITOR, OPTIONS. Selected line is larger and orange (#FF931C), others pale lemon (#FFFF82) with heavy black edging; no enclosing plaque. TUTORIAL is its own top-level entry (it also appears again as row 0 of the Challenges list).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen.gd: `enum Item { QUICK, PLAYERS, MULTIPLAYER, CHALLENGES, EDITOR, SETTINGS }` and `CHOICES := ["QUICK MATCH","PLAYERS","MULTIPLAYER","CHALLENGES","CHARACTER EDITOR","SETTINGS"]` = 6 lines, no TUTORIAL. title_screen_flow.gd `_select()` only routes PLAYERS/MULTIPLAYER, CHALLENGES (solo_challenges.tscn) and EDITOR (character_editor.tscn); the Tutorial is only reachable as row 0 inside scripts/challenges/solo_challenges.gd. Capture compare/controllers/couch_main_menu.png shows the 6-line menu. QUICK MATCH opens scripts/ui/quick_match.gd (not an original screen). monitor review-64 already flagged this as a BASELINE watch item.
- **Evidence:** cOZJkHw1MEw 00:08-00:16 and 00:12; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/02-menu.jpg; research/spec/ui_hud.md section 2 (frame 02 boxes MULTIPLAYER/CHALLENGES/TUTORIAL/CHARACTER EDITOR/OPTIONS); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 1 'Main menu options'; research/09a-cua-primary-source-verification.md line 88; /workspace/plastic-dojo-monitor/review-64.md (BASELINE watch-item); /workspace/plastic-dojo-rebuild/main/research/spec/frames

### GAP-003 [P0] Missing Audio Volume settings (Music/SFX/Master sliders) and audio bus separation
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** console prototype defines a grouped background soundbank volume (/Ragdoll/Data/Audio/Audio.xml: <group id="background" volume="1">). Note: verbatim reference console Options -> Settings sub-item labels for Music/SFX sliders remain flagged [Unknown] in research docs, though standard separate Music/SFX volume control is audited for Area 1 parity.
- **Ours (`main` @ `3b37c0a`):** No game/default_bus_layout.tres exists; no AudioServer.set_bus_volume_db anywhere. scripts/audio/music_director.gd `@export var bus := &"Master"` / `volume_db := 0.0`, scripts/audio/voice_bank.gd and audio_bank.gd default to Master with fixed @export volume_db. controller_settings.gd Row enum {SWAP, RUMBLE, INTENSITY, DEADZONE, OVERSCAN, MATCH_HINTS, IDENTIFY} has no audio row, and pad_router.gd load_settings()/save_settings() persist only overscan, swap_confirm_back, match_hints, rumble, rumble_intensity, deadzone.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Audio/Audio.xml; /workspace/plastic-dojo-rebuild/main/research/06-ui-ux-presentation-footage.md (section 1.10); /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md (sections 4.3, 5); research/09a-cua-primary-source-verification.md lines 107 and ~935-946 (SystemSettings: ScreenSize 1.0, Brightness 1.0, VolumeMusic 0.7, VolumeFX 1.0, ShowTips true; TCRF Cut Online-Multiplayer); /workspace/plastic-dojo

### GAP-004 [P0] Missing boot sequence, health/safety warning, and first-run setup screens
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Startup shows Publisher/Developer/Middleware logos (the publisher at 00:57, Plastic Dojo at 01:09, Havok logo at 01:15 & 01:21), packaged Bao against yellow (sD.1), centered warning on black (sD.13) fading white into Title (sD.17), plus first-run 'Creating Save Game' autosave warning with yin-yang (n7.50) and 'Adjust Screen Size' calibration (n7.55).
- **Ours (`main` @ `3b37c0a`):** game/scripts/main.gd (_ready() lines 46-47 -> begin_title()) launches directly into title_screen.gd with no startup logo splashes, no warning screen, no white fade-in transition, no first-run Creating Save Game notice, and no first-run Adjust Screen Size wizard.
- **Evidence:** YouTube it7-a3GOkp0 00:57-01:21; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 1: sD.1, sD.13, sD.17, n7.50, n7.55); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md; it7-a3GOkp0 00:57, 01:09, 01:15, 01:21; research/spec/ui_hud.md section 1 (frames sD.1, sD.13, sD.17); research/09a-cua-primary-source-verification.md line 50

### GAP-005 [P0] Missing Chi Power Moves page, rear controller diagram, leader lines, and 6 combos in Controls viewer
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Controls is a 3-page reference viewer cycled via L1 Previous / R1 Next (Circle Exit): (1) Main Controls with BOTH a front and rear DualShock 3 / SIXAXIS diagram connected by white leader lines, red-starred 'Block/Slam*' and 'Free-Pose*' labels, and red footnote referencing 'Chi Power Moves' and 'Moves'; (2) Moves listing 6 named combos (Plastic Fist, Plastic Ram, Back Kick, Lob Kick, Side Kick, Uppercut); (3) Chi Power Moves detailing the 4 SIXAXIS moves.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_settings.gd (_draw_controls(), _moves(), lines 157-185) supports only 2 pages (_page = 1 - _page), draws only a single front controller silhouette via _device() with no rear view or leader lines, omits the red asterisk footnote, omits the entire Chi Power Moves page in multiplayer/options controls, and omits all 6 combo listings.
- **Evidence:** YouTube it7-a3GOkp0 01:58-02:08; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 9, capture 4F.1407); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (sections 'Controls' and combo table); it7-a3GOkp0 02:01 footnote text; research/09a-cua-primary-source-verification.md lines 19, 69-83 (six GameFAQs combos, same order in 2019 copy); research/spec/ui_hud.md section 9; research/09c-content-completeness.md line 21 ('Pause L1/R1 Moves/Chi Mov

### GAP-006 [P0] No Options submenu: OPTIONS (Settings / Controls / Credits / Rewards) is collapsed into a single 'SETTINGS' controller-config page
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Selecting OPTIONS opens a 4-line submenu in the same cover style listing Settings, Controls, Credits, Rewards. Controls fades back to the menu on exit (it7-a3GOkp0 02:09-02:10).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen.gd `Item.SETTINGS: settings.open()` calls game/scripts/ui/controller_settings.gd directly with help=false, i.e. a 'Controller Settings' panel (rows Swap confirm/back, Rumble, Intensity, Stick deadzone, Adjust Screen, Match hints, Identify). There is no submenu node/script with Settings/Controls/Credits/Rewards. The Main Controls viewer (settings.controls=true) is only opened from the pause menu (controller_overlay.gd) or the Multiplayer-screen side panel (controller_menu.gd CHOICES), never from the title menu.
- **Evidence:** it7-a3GOkp0 01:56 (Options submenu reads Settings, Controls, Credits, Rewards), 01:58-02:10 (Controls visit); research/09a-cua-primary-source-verification.md lines 54-55. NOTE: research/spec/ui_hud.md section 2 says an opened top-level Options page was 'not established' - 09a's later verified 01:56 sample supersedes it.; YouTube it7-a3GOkp0 at 01:56; /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (section 'Controls')

### GAP-007 [P0] Rewards viewer not reachable from Options (only inside Character Editor), hard-coded to 2 challenges
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Options > Rewards opens the paged Rewards cards directly (2x3 gold cards, Silver/Gold/Plastic per challenge, L1 Previous / R1 Next paging, Circle/Cross exit). Rewards are also reachable by Square in the editor.
- **Ours (`main` @ `3b37c0a`):** Rewards exist only as Page.REWARDS inside game/scripts/ui/character_editor.gd (opened with the 'rewards' shortcut from the editor; Prompts.ROWS[&"rewards"] = [cancel Exit] only, no L1/R1 hint). title_screen.gd, controller_settings.gd and controller_menu.gd have no route to it. Content covers only Tutorial and Challenge 2 Survival cards, no pagination for the other 7 solo challenges.
- **Evidence:** cOZJkHw1MEw 09:24-09:30 (Square opens Rewards, L1/R1 pages, Cross exits); it7-a3GOkp0 01:56; research/spec/frames/ui/12-rewards.jpg; /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 6 (L1/R1 'Previous / next editor category or rewards page'); docs/ui/original_ui_spec.md section 1A; YouTube it7-a3GOkp0 at 01:56 and cOZJkHw1MEw 09:29-09:30; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/12-rewards.jpg; /workspace/plastic-dojo-rebuild/main/research/09a-cua-

### GAP-008 [P0] Missing Pause menu Record feature and mismatched Pause menu item labels
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In-game Pause/Options modal displays 4 exact items in order: 'Resume', 'Controls', 'Record' (console video/replay recording; dimmed when unavailable, highlighted in Capture the Fish), and 'End Session', with only 'Cross Select' in the footer.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_overlay.gd (PAUSE_CHOICES, line 8) lists ['Resume', 'Main Controls', 'Controller Settings', 'Quit to Menu']. 'Record' is completely absent (no replay/video recording UI or stub), 'Controls' is renamed 'Main Controls', and 'End Session' is renamed 'Quit to Menu'.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 9); YouTube kPavuP6a23Q 11:15.3 & 12:39, DUm4NDarqnY 05:04.6

### GAP-009 [P1] Adjust Screen Size calibration pattern and first-run trigger differ
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** First-run 'Adjust Screen Size': black screen with four large cream triangles touching the edge midpoints pointing outward, Decrease / Increase labels around a directional control, and 'Cross Ok' below (n7.55 headline box `578 194 295 49`).
- **Ours (`main` @ `3b37c0a`):** controller_settings.gd `_draw_pattern()`: heading 'Adjust Screen' (not 'Adjust Screen Size'), cream triangles + orange chevrons drawn at the four CORNERS (loops over x in [0,1280], y in [0,720]), an '‹ 5% ›' stepper (tv_layout.gd MARGINS 0/2.5/5/7.5/10 %), and an 'Ok' pill. Only reachable by selecting 'Adjust Screen' then Confirm in Settings; never auto-shown on first launch (pad_router.gd load_settings defaults `overscan_step` to 2).
- **Evidence:** research/spec/ui_hud.md section 1 (frame n7.55, 'four large cream triangles touching the edge midpoints, points outward, with Decrease / Increase around a directional control and Cross Ok below'); research/09a-cua-primary-source-verification.md; frame IDs n7.55 per ui_hud.md section 1; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 1, n7.55)

### GAP-010 [P1] Missing Brightness/Gamma, Display Mode, Resolution, and stick-inversion settings
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Prototype Settings/System/SystemSettings.xml includes <Param id="InvertSticksWithR2Held" value="true" /> alongside PostProcessing.xml tuning; desktop/modern options parity expects display/video controls (Fullscreen/Windowed, Resolution, V-Sync, Brightness/Gamma).
- **Ours (`main` @ `3b37c0a`):** controller_settings.gd only exposes overscan margin ('Adjust Screen', 0%-10% via tv_layout.gd). There are zero Brightness/Gamma/Contrast sliders, zero Stick Inversion toggles, and no Fullscreen/Windowed/Resolution/V-Sync menu — fullscreen can only be toggled via CLI args (--couch / --windowed) in game/scripts/main.gd lines 40-43.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml (line 18); /workspace/plastic-dojo-rebuild/main/game/scripts/main.gd (lines 40-43); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_settings.gd; research/09a-cua-primary-source-verification.md lines 107, ~935-946 (Brightness 1.0); /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/System/PostProcessing.xml

### GAP-011 [P1] No SIXAXIS/motion support: Meditate by turning the controller upside down, no motion toggle/sensitivity/calibration
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Meditate is triggered by turning the controller upside down (SIXAXIS), confirmed by the loading-screen instruction card (8+ s on screen). Prototype InputMapping lists TILT_X/TILT_Y/TILT_Z/TILT_GYRO inputs. A motion sensitivity/calibration setting is [Unknown] but the feature itself is verified.
- **Ours (`main` @ `3b37c0a`):** No gyro/accelerometer code: grep for gyro/accel/tilt only matches pad_device.gd:83 (a token list that filters motion devices out). Meditate is a held D-pad Down (controller_prompts.gd SHORTCUTS &"meditate": [&"dpad_down", &"meditate"]). controller_settings.gd offers no motion on/off toggle, sensitivity, or calibration row, and the Controls viewer never documents the upside-down gesture.
- **Evidence:** gZvqGoZZ3Ys 02:58-03:06 ('Turn controller upside down = Meditate' loading card); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 6 table; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Config/InputMapping_01.xml (header comment 'Tilt and gyro: TILT_X TILT_Y TILT_Z TILT_GYRO'); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md (trophy 'Mover and Shaker'); /workspace/plastic-dojo-rebuild/main/research/07

### GAP-012 [P1] Pressing Cancel/Esc on Pause modal immediately quits match with no confirmation
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** End Session is a selectable row; Circle on the Controls page is 'Exit' back to the pause panel. Original behavior of the pause menu's back button is not documented as 'quit'.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_overlay.gd (_paused_input(), lines 72-73) maps action == &"ui_cancel" (Circle or Esc) directly to pause.quit_to_menu() with no confirmation dialog, even though the footer (Prompts.ROWS[&"pause"]) only advertises 'Select'.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg; /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd (lines 72-73); research/spec/ui_hud.md section 9 (Pause/Options rows, Circle Exit only on Controls page); research/09a-cua-primary-source-verification.md lines 67 and 111. [Uncertain] original pause Circle behavior not captured.

### GAP-013 [P1] Title / Main Menu 3D diorama is frozen orthographic snapshot with missing staff and no camera drift
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Prototype MainMenu camera uses perspective framing (fieldOfView=0.6536 rad) with continuous subtle camera drift (variationSpeed='0.005 0.01 0.015', positionalVariation='1.5 1.0 2.0', directionalVariation='0.02 0.01 0.0'). In reference frames 01-start.jpg/02-menu.jpg, the left afro fighter holds a red staff with yellow tips diagonally behind Master Bao, and main-menu text baseline tilts subtly across poses.
- **Ours (`main` @ `3b37c0a`):** title_screen.gd `_studio()` builds a SubViewport with `render_target_update_mode = SubViewport.UPDATE_ONCE` and an orthographic Camera3D (`projection = PROJECTION_ORTHOGONAL`, `size = 1.875`, position (0,1.15,6)); `_salute()` poses Bao statically. Only the sunburst rotates (`phase * .05`) in canvas space, so the figures never move or sway. compare/controllers/couch_title.png shows a static frame.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/Cameras/MainMenu/Fixed_MainMenu.xml; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/01-start.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 2, sD 17.5s/26.5s); /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/Cameras/MainMenu/Fixed_MainMenu.xml (camera id MainMenu01); research/spec/frames/ui/01-start.jpg; cOZJkHw1MEw 00:07-00:16 (menu)

### GAP-014 [P1] Title screen prompt wording, extra Play pill button, and missing legal copy
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Bottom two lines: 'Plastic Dojo(TM): Plastic Dojo (c)2009 the publisher. Published by the publisher Developed by Plastic Dojo AB. "Plastic Dojo" is a trademark of Santiago Velasquez.' (box `33 673 1208 37`; wording differs slightly between 01-start and 02-menu).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen.gd (_draw(), lines 183-196) shortens the prompt to 'PRESS START' lower down at (640, 543), draws an unauthentic rounded yellow pill box at Rect2(532, 582, 216, 63) labeled '[button] Play', and omits the bottom legal/copyright lines entirely.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/01-start.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 1); research/spec/frames/ui/01-start.jpg and 02-menu.jpg; research/spec/ui_hud.md section 1 (legal copy `33 673 1208 37`)

### GAP-015 [P1] Confirm/Back button convention mismatch when no real gamepads are attached
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** console captures vary consistently by console/region setting: NA/Tutorial/Pause (22-pause.jpg, rACwTMDssIE) use Cross Select / Circle Back, while EU/Game Archive (cOZJkHw1MEw) uses Circle Select / Cross Back. On-screen legends match the active convention.
- **Ours (`main` @ `3b37c0a`):** game/scripts/input/pad_router.gd defaults swap_confirm_back = false (Cross confirm / Circle cancel), while game/scripts/ui/mode_level_select.gd (lines 51-52) and character_editor.gd (lines 69-71) default var circle_selects := true when pads.has_pads() is false — reversing confirm/back behavior between padless/synthetic and real-pad runs.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (lines 113, 1040); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md (section 6); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd (lines 51-52)

### GAP-016 [P1] Leaderboard / Ranking Board and online prompt absent (no even local ranking)
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Challenge rows show 'Ranking Board' as a prompt; selecting it opens online leaderboards (with a 'Connect Online' EULA/PSN sign-in dialog, 4F.418). Per-challenge best scores and medal fists are listed in the Challenges menu (13-challenges.jpg, scores 11222, 13080, ...).
- **Ours (`main` @ `3b37c0a`):** No leaderboard/ranking screen or script (grep 'leaderboard|ranking|connect online' in game/scripts returns nothing). Title/Options have no scores viewer; Prompts.ROWS has no Ranking Board action; solo_challenges.gd lists only local score/medals.
- **Evidence:** research/spec/ui_hud.md section 6 ('The Ranking Board prompt appears on challenge rows. 4F.418 shows a centered Connect Online prompt'); research/spec/frames/ui/13-challenges.jpg

### GAP-017 [P1] Main Controls unreachable from Title Screen and misplaced in Multiplayer Options modal
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Main Menu -> Options -> Controls opens Main Controls directly from the front end.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_menu.gd (CHOICES line 9) provides an 'Options' modal opened only via Tab/Square inside Multiplayer Setup (mode_level_select.gd lines 173-180), duplicating Multiplayer/Players/Challenges/Character Editor alongside 'Main Controls' and 'Controller Settings'. Meanwhile Title Screen's SETTINGS (title_screen.gd line 120) never exposes Main Controls.
- **Evidence:** YouTube it7-a3GOkp0 at 01:56; /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd; /workspace/plastic-dojo-rebuild/main/game/scripts/ui/title_screen.gd

### GAP-018 [P1] Main Controls viewer lacks the rear-controller diagram, white leader lines and red asterisk footnote
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Main Controls page (opened from Options > Controls or Pause > Controls) draws a FRONT and a REAR console controller with white leader lines to labels: START Pause/Options, Triangle Kick, Square Punch/Throw, Circle Block/Slam*, Cross Jump, Right stick Swing Weapon or Object, Left stick Move/Aim, L2+R2 (joined by one line) Free-Pose*, R1 Pick Up/Grab/Drop. Starred labels are red and a red footnote reads: *Additional input needed for this move/attack. See "Chi Power Moves" and "Moves" for instructions.
- **Ours (`main` @ `3b37c0a`):** controller_settings.gd `_draw_controls()` draws one front silhouette via controller_panel.gd `_device(kind, Vector2(350,330), 1.7)` and a plain list of rows from controller_prompts.gd `Prompts.controls()` / pad_glyphs.gd `controls_text()` with no rear view, no leader lines, no red asterisks on 'Block/Slam' or 'Free Pose', and no footnote. controls_text also invents a 'Firefly/Chi' row and renders 'Free Pose (or R2)' (L2/R2 pairing not drawn as one linked callout) and keyboard-only 'Swing staff'.
- **Evidence:** it7-a3GOkp0 02:01 (Main Controls) and 02:04; research/spec/ui_hud.md section 9 (frame 4F.1407: front controller `204 184 354 236`, rear `624 486 220 120`, callouts `618 152 350 296`); research/09a-cua-primary-source-verification.md lines 58-69

### GAP-019 [P1] Main Controls/Settings not reachable from the front-end menu; a non-original 6-line 'Options' panel is used instead
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Options is a top-level menu item; Controls/Rewards/Credits/Settings live under it. Multiplayer screens have no separate 'Options' hub.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_menu.gd (invoked by mode_level_select.gd `_unhandled_input` on Start/punch/Tab via `controllers.open()` (Triangle opens `controllers.open(true)` = Players)) draws heading 'Options' with CHOICES ["Multiplayer","Players","Challenges","Character Editor","Main Controls","Controller Settings"] - a duplicated navigation hub with no console counterpart; Prompts.ROWS[&"main"] adds 'Players'/'Options' shortcut glyphs. Title menu itself has no path to Main Controls.
- **Evidence:** research/spec/ui_hud.md section 2 (frame 02 menu has no plaque or hub); docs/ui/original_ui_spec.md Screen #2; /workspace/plastic-dojo-monitor/review-64.md

### GAP-020 [P1] Missing Language / localization selector and hardcoded English UI strings
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** console shipped multi-region builds (NPUA80217, NPEA00103, NPEA00142, NPHA80055, NPJA90107) with a localized text asset tree (/Ragdoll/Data/Textures/Texts/en/).
- **Ours (`main` @ `3b37c0a`):** All UI text in title_screen.gd, controller_menu.gd, controller_settings.gd, controller_overlay.gd, controller_prompts.gd, and mode_level_select.gd is hardcoded English strings with zero tr() localization calls, no translation CSV/PO files, and no Language setting.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Textures/Texts/en/; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (intro paragraph)

### GAP-021 [P1] Missing Leaderboards / High Scores / Manual viewer accessible from front-end or Options
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** console featured Challenge score leaderboards (with 'Registering Highscore' dialog cO.500 after runs) and console XMB/manual integration.
- **Ours (`main` @ `3b37c0a`):** No Leaderboard viewer, global/local high-score table, or Help/Manual page exists in title_screen.gd, controller_settings.gd, or controller_menu.gd. Only per-row previous_best is tracked transiently inside game/scripts/challenges/solo_challenges.gd.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/06-ui-ux-presentation-footage.md (sections 1.1, 1.2); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 9, cO.500)

### GAP-022 [P1] Missing unified Save Data / Reset to Defaults UI and Saving Game yin-yang indicator
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Shows a 'Creating Save Game' screen on first boot (n7.50) and a centered yellow-orange 'Saving Game' dialog with animated yin-yang progress indicator when saving character edits, match results, or highscores (cO.501, cOZJkHw1MEw 09:34-09:40).
- **Ours (`main` @ `3b37c0a`):** Settings persist silently to user://input.cfg (game/scripts/input/pad_router.gd lines 25, 778-799) and character slots to user://character_editor.cfg (game/scripts/ui/character_editor.gd line 74). There is no unified Save Data screen, no Reset to Defaults / Clear Save Data option in controller_settings.gd, and no Saving Game yin-yang indicator after saving settings or completing matches.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 1 n7.50, section 9 cO.501); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md (section 1, cOZJkHw1MEw 09:34-09:40)

### GAP-023 [P1] No 'Creating Save Game' notice or save/autosave feedback; no Reset/Delete Save Data
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** First run shows 'Creating Save Game' (white on black, autosave warning, lower-right yin-yang spinner, n7.50). The editor shows a saving panel with a warning about power, the PS button and HDD activity (cO.576). Exiting the editor offers Back / Save and Exit / Exit without saving.
- **Ours (`main` @ `3b37c0a`):** pad_router.gd `save_settings()` silently writes user://input.cfg (SETTINGS) whenever a row changes; the only feedback is controller_settings.gd `_save_error` drawing the raw text 'Cannot save input.cfg'. No saving indicator, no yin-yang, no first-run notice, no Reset Settings / Erase Save Data entry anywhere in controller_settings.gd, controller_menu.gd or title_screen.gd.
- **Evidence:** research/spec/ui_hud.md section 1 (n7.50) and section 5 (cO.574-576); research/09a-cua-primary-source-verification.md; frame n7.50 per ui_hud.md section 1

### GAP-024 [P1] Pause/Options menu items and order differ: 'Main Controls / Controller Settings / Quit to Menu' vs original 'Controls / Record / End Session'
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Pause/Options panel (yellow plastic modal, burgundy heading, dimmed live arena, top-left gauge left visible) lists exactly: Resume, Controls, Record (subdued when unavailable), End Session. Footer 'Cross Select'.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_overlay.gd `PAUSE_CHOICES := ["Resume","Main Controls","Controller Settings","Quit to Menu"]`; `_draw()` heading 'Pause/Options' is right, but there is no Record row (no video-capture hook), 'Controller Settings' is an addition, and End Session is relabeled 'Quit to Menu'. Footer ROWS[&"pause"] = [confirm Select] (ok).
- **Evidence:** research/spec/frames/ui/22-pause.jpg (frame boxes Resume/Controls/Record/End Session); kPavuP6a23Q 11:15, 12:39; DUm4NDarqnY 05:04; research/09a-cua-primary-source-verification.md line 111

### GAP-025 [P1] Press Start prompt wording, size, placement and button differ
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Small 'PRESS START BUTTON' text (box `518 492 234 44`, ~18% x 6% of frame, color #F8FA95) sitting across Bao's clasped hands; reacts only to the Start button. Title music/menu appears on Start.
- **Ours (`main` @ `3b37c0a`):** title_screen.gd `_draw()`: large pulsing 'PRESS START' (height 51, bobbing +/-3 px) at (640, 543) plus an extra yellow 'Play' pill with the confirm glyph (`Prompts.button(pads,"confirm")`, Rect2(532,582,216,63)). `_unhandled_input` accepts ui_accept (A/Cross/Enter) as well as Start, and also claims a seat/joins keyboard.
- **Evidence:** research/spec/ui_hud.md section 1 (frame 01 PRESS START BUTTON box, #F8FA95); it7-a3GOkp0 01:47 (PRESS START BUTTON); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 1

### GAP-026 [P1] Settings rows are controller-centric extras; original Settings baseline (Music, Effects, ScreenSize, Brightness, Tips) not represented; 'Match hints' defaults off while ShowTips defaults on
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Settings data: ScreenSize 1.0, Brightness 1.0, VolumeMusic 0.7, VolumeFX 1.0, ShowTips = true (tips default ON). Exact reference slider labels/ranges remain [Unknown].
- **Ours (`main` @ `3b37c0a`):** controller_settings.gd LABELS = ["Swap confirm/back","Rumble","Intensity","Stick deadzone","Adjust Screen","Match hints","Identify"] (heading 'Controller Settings'). pad_router.gd `match_hints := false` and `config.get_value("input","match_hints", false)` - default off. Rumble On/Off + 25/50/75/100 % intensity and deadzone preset names ('Default', ...) are non-original conveniences.
- **Evidence:** research/09a-cua-primary-source-verification.md lines 107, ~944-946 (VolumeMusic 0.7, ShowTips true); /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/System/SystemSettings.xml (InvertSticksWithR2Held etc.)

### GAP-027 [P1] Title cast and composition differ: no afro Hip with the red-and-yellow staff, no Hero on the right; ninja substitutes
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Title/menu cover: afro Master Fen (left, holding a long red-and-yellow staff running up from bottom-left), Master Bao with beard clasping hands (center, directly below the logo), long-haired black-jacket Hero (right); yellow/ochre rays inside a white sloped-hanger frame with gray inner bevel.
- **Ours (`main` @ `3b37c0a`):** title_screen.gd `FIGURES := [fighter_p1.tscn, master_bao.tscn, fighter_p2.tscn]` places Hero on the LEFT, Bao center and the red conical-hat ninja (fighter_p2) on the RIGHT; no Hip, no staff prop. compare/controllers/couch_title.png / couch_main_menu.png confirm the cast. White hanger/bevel and rays are drawn in `_cover()` but rays are a flat 64-spoke fan and the logo sits lower/narrower than the original.
- **Evidence:** research/spec/frames/ui/01-start.jpg and 02-menu.jpg; research/spec/characters_fighters.md lines 78, 84 (Hip afro, Hero black jacket); research/spec/ui_hud.md section 1 (figures `0 216 1014 446`, staff runs up from bottom left)

### GAP-028 [P2] Main Menu typography, vertical placement, spacing, and blister-card border mismatch
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** 01-start.jpg and 02-menu.jpg feature a full white rounded outer blister-card frame enclosing all four sides above the legal text (90.83% frame height, gray inner bevel), an arched red/black/yellow logo with Chinese '功夫' characters, 'Plastic Dojo' subtitle, and TM mark, and 5 tightly stacked condensed uppercase lines (Anton-like face) at y=444, 483, 518, 554, 591 (~35-39px step).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen.gd (_cover(), _wordmark(), _draw(), lines 125-203) omits the side and bottom white blister border (rays bleed off left, right, and bottom edges), omits the subtitle and TM mark, uses emboldened Godot fallback sans-serif font instead of a tall condensed display font, and stacks 6 wider lines higher up at y=416 with 46px spacing.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/01-start.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/02-menu.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (sections 1, 2, font table); research/spec/ui_hud.md section 2 table and typography table (Anton Regular compressed); cOZJkHw1MEw 00:12

### GAP-029 [P2] Raw hardcoded filename 'Cannot save input.cfg' error string in Controller Settings
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** console uses clean console-friendly save status/error dialogs without exposing internal file names.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_settings.gd (lines 152-153) draws raw text 'Cannot save input.cfg' at (356, 609) adjacent to the footer prompt bar, hardcoded even when settings_path is overridden to another path.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_settings.gd (lines 9, 152-153); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 1 n7.50, section 9 cO.501); research/spec/ui_hud.md (no Settings page captured); research/09a-cua-primary-source-verification.md line 107 ([Unknown] actual Settings contents)

### GAP-030 [P2] Unused UI sound cues menu.online_prompt and menu.mode_focus and missing Press Start guitar intro
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Title screen opens with a twangy East-Asian electric-guitar riff intro (00:07-00:14) before the full funk groove kicks in during Main Menu navigation (00:14-00:18), accompanied by distinct physical menu confirmation and focus effects.
- **Ours (`main` @ `3b37c0a`):** game/scripts/main.gd (_ready(), line 29) immediately loops menu.ogg at launch with no separate Press Start intro cue or title->menu transition. Assets registered in voice_manifest.json / audio_bank.gd — 'menu.online_prompt' and 'menu.mode_focus' — are never triggered anywhere in game/scripts/.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md (section 1, cOZJkHw1MEw 00:07-00:18); /workspace/plastic-dojo-rebuild/main/game/scripts/audio/audio_bank.gd (lines 36-38); /workspace/plastic-dojo-rebuild/main/game/assets/audio/voice/voice_manifest.json; research/spec/ui_hud.md section 6 (4F.418 Connect Online prompt; Ranking Board prompt on challenge rows); /workspace/plastic-dojo-research-frames/reports/audio_menus.md

### GAP-031 [P2] Confirm/Back mapping is a manual toggle with Circle default; original shows both conventions depending on build/region
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Footers show 'Circle Select' / 'Cross Back' in the multiplayer/editor captures (cOZJkHw1MEw 00:18-00:20) but 'Cross Select' in the pause panel and challenge captures (4FBm7_KmQbI f_00396); editor captures swap Cross/Circle between recordings (rACwTMDssIE 04:20 vs cOZJkHw1MEw 08:41). The mapping follows the console region setting, not a user toggle.
- **Ours (`main` @ `3b37c0a`):** controller_settings.gd Row.SWAP 'Swap confirm/back' (pads.swap_confirm_back, default false) and mode_level_select.gd `circle_selects` fallback when no pad is attached; Prompts.ROWS legends switch glyphs but there is no region-derived default.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 6 (note on Circle Back vs Cross Back); research/09a-cua-primary-source-verification.md line 19

### GAP-032 [P2] Controls viewer footer / page-transition behavior differs (no dimmed L1 on first page, no fade, no page tick)
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Footer reads L1 Previous (dimmed on the first page), R1 Next, Circle Exit. The page replaces the pause panel after the panel drop-in (~0.2 s) and fades back to the menu on exit (02:09-02:10).
- **Ours (`main` @ `3b37c0a`):** controller_prompts.gd ROWS[&"controls"] = [previous, next, cancel Exit] always drawn at full brightness even on page 0 (controller_settings.gd `_draw_controls` -> Prompts.draw(..., &"controls")); left/right/L1/R1 all just toggle `_page = 1 - _page` with cue lesson.page; no fade or slide (no Tween/AnimationPlayer anywhere in controller_*.gd or title_screen*.gd).
- **Evidence:** research/09a-cua-primary-source-verification.md line 67 (footer dim L1) and line 54 (02:09-02:10 fade); research/spec/ui_hud.md section 9 (4F 1404.3-1405.9 s drop-in then controls page)

### GAP-033 [P2] Keyboard pause key is F1/Tab shortcuts; Start glyph in legends inconsistent with the original 'START Pause/Options' label
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Main Controls labels START as 'Pause/Options'; keyboard players on the PC build have no console label.
- **Ours (`main` @ `3b37c0a`):** controller_overlay.gd `_pause_key()` only accepts KEY_F1; controller_prompts.gd SHORTCUTS &"pause": [&"start", &"pause_key"] while Controls/Settings shortcuts use `tab`, so legends for Options (west glyph / Tab), Done (start / Tab) and Pause (F1) use three different keyboard keys.
- **Evidence:** research/09a-cua-primary-source-verification.md line 58 (START = Pause/Options)

### GAP-034 [P2] Keyboard pause key mismatch (F1 vs Esc glyph) in controller_overlay.gd and pad_glyphs.gd
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** console uses one consistent START button to both open and close Pause/Options.
- **Ours (`main` @ `3b37c0a`):** game/scripts/input/pad_glyphs.gd maps &'start' to 'Esc' (line 51) but &'pause_key' to 'F1' (line 48). In game/scripts/ui/controller_overlay.gd (_pause_key(), lines 121-122), F1 pauses/resumes while pressing Esc triggers ui_cancel and immediately quits the match instead of resuming.
- **Evidence:** YouTube it7-a3GOkp0 at 02:01; /workspace/plastic-dojo-rebuild/main/game/scripts/input/pad_glyphs.gd (lines 48, 51); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd (lines 72-75, 121-122)

### GAP-035 [P2] Logo is 'PLASTIC DOJO' wordmark rather than the arched Plastic Dojo / Plastic Dojo logo
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Large curved logo: irregular red brush lettering 'Plastic Dojo' with red kung-fu kanji mark, black backing, white exterior keyline, yellow bold 'Plastic Dojo' subtitle and TM (box `348 28 614 224`).
- **Ours (`main` @ `3b37c0a`):** title_screen.gd `_wordmark()` draws 'PLASTICDOJO' letter-by-letter from the fallback FontVariation (`logo`) on a procedural black bent backing; no subtitle line, no kanji icon, no TM; the same logo is not used in the top-left of sub-screens the way the console 'small arched logo' appears in Multiplayer/Editor/Credits.
- **Evidence:** research/spec/frames/ui/01-start.jpg; research/spec/ui_hud.md section 1 (logo `#F00428`, backing `#020001`, subtitle `#E9D129`) and typography table (custom lettering)

### GAP-036 [P2] Main-menu confirm sound is a generic accept; original uses an exaggerated 'ka-CHUNK-whoop' on entering a mode
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Entering Multiplayer (00:17-00:18) gives a loud compact impact then a sweeping hollow 'ka-CHUNK-whoop'; accept in match settings is a heavy low thump + crunchy attack + downward swoosh; cursor movement is short dry plastic/wood taps.
- **Ours (`main` @ `3b37c0a`):** title_screen.gd `_unhandled_input` calls `VoiceBank.cue(&"menu.accept")` for every main-menu choice (same cue as Controller Settings rows); the heavier menu.launch cue is only used by quick_match.gd and controller_menu.gd `_close_party`, not for entering Multiplayer/Challenges/Editor.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md section 1 rows 00:17-00:18, 00:36-00:37;

### GAP-037 [P2] Menu/title music does not follow the original progression (twang riff intro -> funk groove) and the same bed is used for every menu
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Title/menu: a twangy bending East Asian guitar riff over funk accompaniment (00:07-00:14), full funk groove entering at ~00:14 (~95-105 BPM), unbroken through stage select with a wailing lead; Character Editor has its own cue. Prototype soundbank also includes `Plastic Dojo_Theme.mp3`.
- **Ours (`main` @ `3b37c0a`):** scripts/audio/music_director.gd `MENUS` list maps title/start/menu/main/options/settings/... all to the single 'menu' cue (assets/audio/music/menu.ogg, 120 BPM per music_manifest.json); no distinct riff-intro-to-groove transition and no separate cue for the Options screens or Credits.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md section 1 (cOZJkHw1MEw 00:07-00:18); /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Audio/Audio.xml (Plastic Dojo_Theme)

### GAP-038 [P2] Missing animated transitions on menu entry/exit, Pause drop-in, and Controls fade
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Title fades in from white (sD.17). Leaving Main Menu clears options to the cover, then the Multiplayer card descends into place over ~0.20s (cO 17.55-17.75s). Pause/Options drops in (4F 1404.3-1404.5s), and Controls fades back to menu (it7-a3GOkp0 02:09-02:10).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen_flow.gd (_select(), home(), lines 89-107) and game/scripts/ui/controller_overlay.gd (_pause_changed(), _paused_input()) perform instant hide()/show() swaps with no fade, slide, or wipe transitions.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (sections 1, 3, 9); /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md (Transitions & Motion Timing Targets); YouTube it7-a3GOkp0 02:09-02:10

### GAP-039 [P2] No dimming for unavailable L1/R1 paging prompts or disabled Pause/Controls entries
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In Main Controls (it7-a3GOkp0 02:04), 'L1 Previous' is visibly dimmed on page 1 while 'R1 Next' and 'Circle Exit' remain bright. In Pause/Options (22-pause.jpg), unavailable 'Record' is rendered subdued.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_prompts.gd (ROWS[&"controls"], line 22) and game/scripts/ui/controller_settings.gd (_draw_controls(), line 168) draw both L1 Previous and R1 Next at full opacity on every page, and Prompts.TV.prompt() (tv_layout.gd lines 40-52) has no per-item alpha/dimming parameter.
- **Evidence:** YouTube it7-a3GOkp0 at 02:04; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (section 9)

### GAP-040 [P2] No menu transitions or animations (screen wipe, slide-down dialogs, selection ease, active-tab scale)
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Screen wipe: outgoing panel retracts upward in ~0.20 s, warm yellow-orange glow band ~0.40 s, new card slides in ~0.15 s (cO 56.25-57.05 s). Main menu clears to the cover at 17.55 s and the next card descends by 17.75 s. Settings dialog drops in ~0.18 s ease-out and retracts ~0.15 s. Pink selection pill eases between rows (~0.08 s).
- **Ours (`main` @ `3b37c0a`):** title_screen.gd, title_screen_flow.gd, controller_menu.gd, controller_settings.gd and controller_overlay.gd contain no Tween/AnimationPlayer; `show()/hide()` is instant, `_choices()` jumps the cursor, and the pause panel appears in one frame (`visible = manual or missing >= 0`).
- **Evidence:** research/spec/ui_hud.md section 3 'Motion' (cO 17.55-18.35, 29.85-29.95) and section 9 (4F 1404.3-1404.5 pause drop-in); docs/ui/original_ui_spec.md 'Transitions & Motion Timing Targets'

### GAP-041 [P2] Non-uniformly stretched modal chrome and missing active-player triangle on Pause panel
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Pause/Options (22-pause.jpg) and Settings (05-settings.jpg) panels render crisp rounded bevels, warm orange lower seam (#FC7100), and a small colored player-identification triangle docked at top center of the Pause border.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_panel.gd (_panel(), lines 38-41) stretches settings.png (authored for 916x540) non-uniformly to 1056x592 (controller_settings.gd line 118), 720x434 (controller_overlay.gd line 224), and 1180x602 (quick_match.gd line 75), distorting corner radii/border widths, and omits the pausing player's triangle indicator on Pause/Options.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/05-settings.jpg; /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_panel.gd (lines 38-41)

### GAP-042 [P2] Silent no-op on Identify button for empty seats and opaque deadzone preset names
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Settings feedback should clearly convey unavailable actions and concrete adjustment values.
- **Ours (`main` @ `3b37c0a`):** In game/scripts/ui/controller_settings.gd (_identify(), lines 74-76), pressing Confirm on 'Identify' for an empty/disconnected seat silently returns with no audio feedback or disabled styling. 'Stick deadzone' shows qualitative labels ('Default', 'Loose', 'Tight') from pad_router.gd (line 47) without showing the numeric inner radius values (+0.0/+0.08/-0.08 in input_actions.gd line 61).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_settings.gd (lines 74-76, 124); /workspace/plastic-dojo-rebuild/main/game/scripts/input/pad_router.gd (line 47); /workspace/plastic-dojo-rebuild/main/game/scripts/input/input_actions.gd (lines 60-61)

### GAP-043 [P2] Solo Challenges Controls page overwrites multiplayer Moves page with shortcut list
- **Area:** Area 1: Main Menu, Options & Settings
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Pause -> Controls maintains consistent tabbed reference pages (Main Controls, Moves, Chi Power Moves) across modes.
- **Ours (`main` @ `3b37c0a`):** In game/scripts/ui/controller_settings.gd (_moves(), lines 171-185), when solo == true (set from controller_overlay.gd line 81), page 1 replaces the multiplayer Moves list with a solo-only shortcut list (Hold for Lightning Ball, Firefly, Slam, Hold to meditate, Review lesson) instead of offering a separate Chi Power Moves tab.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_settings.gd (lines 157-185); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (section 'Controls')

## Area 2: Character Editor & Customization (40 items)

### GAP-044 [P0] Custom slots cannot be chosen in-game; Custom 1 'Challenge Character' not used in Solo Challenges
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Select Character screen cycles stock fighters and saved custom characters (Custom 1 appears in the carousel). Slot 1 (starred, '*Challenge Character') is the fighter used in all Solo Challenges.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/mode_level_select.gd only exposes `@export var custom_slots: Array[int]`; no UI cycles Custom 1-5. Slots are applied only via the debug CLI `--custom=` parsed in game/scripts/main.gd lines ~144-146 and glade_match.gd `_load_custom_parts()` / `_outfit()`. game/scripts/challenges/solo_challenges.gd and solo_arena.gd never populate `custom_slots`, so the starred slot is purely cosmetic and challenges always use the stock outfit.
- **Evidence:** https://www.youtube.com/watch?v=cOZJkHw1MEw&t=39s (Custom 1 in selector); https://www.youtube.com/watch?v=rACwTMDssIE&t=256s ('*Challenge Character' legend); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md sections 2.1-2.2, 4.2; /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md section 2 row 6; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §4.2 (rACwTMDssIE 04:16, cOZJkHw1MEw 08:36); /workspace/plastic-dojo-rebuild/main/r

### GAP-045 [P0] Medal rewards never unlock editor parts (no unlock system wired to Challenges)
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Parts are gated by Challenge medals. Tutorial and 8 Solo Challenges award Silver/Gold/Plastic rewards (27 total: Master Bao Action Figure/Fishing Garb/Finery, Blue Ninja Gear/Master Kaito Black Outfit/White Ninja Gear, Hero Shaolin Apprentice Gear/Gunslinger Hat/Top Knot Hair, Hip Party Outfit/Purple hat/Monday Morning Shirt, Master Ling Spring/Winter Dress/Lobster Feet, Master Master Mei Action Figure/Training Gear/Lobster Claws, Hero Cobra Style Gear/Hero Shaolin Master Gear/Lobster Legs, Master Sin Action Figure/Battle Armor/Lobster Torso, Frog Suit/Frog Helmet/Lobster Head). Earning a medal permanently unlocks the matching grid cells; locked cells are yellow padlock tiles.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd hardcodes only 6 entries in const REWARDS (lines 28-31) and const REWARD_PARTS (line 32) for Tutorial and Challenge 2 only. Challenges 3-9 (Sharpshooter, Capture the Fish, Acrobatics, King of the Hill, Way of the Firefly, Cleaning Up, Kung Fu Juggling) and their 21 rewards are completely absent. REWARD_PARTS[4] and REWARD_PARTS[5] (Master Kaito Black Outfit, White Ninja Gear) are empty [] permanently displaying padlocks. change_category() returns immediately when page != Page.PARTS (line 346), so L1/R1 cannot paginate Rewards.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 7.2-7.5; https://www.youtube.com/watch?v=cOZJkHw1MEw&t=569s (Rewards screen); /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md 'Exact medal rewards' table (27 rewards); /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md section 1.A; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/12-rewards.jpg; /workspace/plastic-dojo-rebuild/main/research/03-characters-aren

### GAP-046 [P0] Missing 5-piece Lobster Plastic set and 2-piece Frog Juggling reward set
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Challenges 5-9 award 5 separate Lobster Plastic pieces (Lobster Feet Ch.5, Lobster Claws Ch.6, Lobster Legs Ch.7, Lobster Torso Ch.8, Lobster Head Ch.9) and Kung Fu Juggling awards Frog Suit (Ch.9 Silver) and Frog Helmet (Ch.9 Gold).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd has no Lobster or Frog entries in GRID, _head(), _top(), _hand(), _legs(), _foot(), or _hair(). It only contains generic tinted green placeholders (top 18 'round green' adding a SphereMesh 'Shell', hand 8 'green' with sphere digits, legs 16 'green thin', feet 13 'green').
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md 'Acrobatics — Challenge 5' (A_m6GoQq-tA 02:29 Lobster Feet); /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §2 (OA_QQWcofeg 01:57, RPvBrX2USzA 04:49, O9r5MgduA9Y 01:38, fNwq87IPQTs 06:18, DUm4NDarqnY 05:03, kPavuP6a23Q 21:45, ZNebIq7CWLY 02:50); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md line 18; /workspace/plastic-dojo-rebuild/main/research/03-charact

### GAP-047 [P0] Missing matching red and blue Team Hats in multiplayer Team Play
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** In multiplayer Team Play, teammates are visually identified by matching red or blue martial-arts hats/helmets placed on their fighters regardless of custom headgear.
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_match.gd applies a team headband (PROGRESS.md: 'team headband keeps its color during hit flashes') while `_outfit()` -> `Parts.assemble()` also mounts the player's custom `HAIR` piece. The interaction between a chosen hat/hair and team hats is not defined or tested (no hat replacement for team colour).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md §1A 'Team Hats'; /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2; /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md §4 (GameFAQs #57271); /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md section 1.A 'Team Hats' (GameFAQs #57271)

### GAP-048 [P0] Missing named unlockable action figures and outfits (Master Mei, Sin, Santiago Velasquez/Kaito, Kaito Black, White Ninja, etc.)
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Challenge rewards include Master Master Mei Action Figure & Training Gear (Ch.6), Master Sin Action Figure & Battle Armor (Ch.8), Santiago Velasquez/Kaito bald head (all Plastic medals), Master Kaito Black Outfit (Ch.2 Gold), White Ninja Gear (Ch.2 Plastic), Hero Shaolin Apprentice Gear / Gunslinger Hat / Top Knot Hair (Ch.3), Hip Party Outfit / purple hat / Monday Morning Shirt (Ch.4), Master Ling Spring & Winter Dress (Ch.5), and Hero Cobra Style / Shaolin Master Gear (Ch.7).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd MODELS only contains 5 donor rigs (fighter_p1..p4, master_bao; lines 8-14). There are no Master Master Mei, Master Sin, or Santiago Velasquez/Kaito heads/models, no White Ninja mask/gear, no Gunslinger Hat, no Top Knot Hair, no Master Ling Winter Dress, and no modeled Master Kaito Black Outfit or Hero Cobra/Shaolin Master gear. Only rough color-tinted donor variants exist (e.g., top 8 'ochre', top 9 'black', top 13 'blue dots', top 14 'teal', top 17 'purple', head 9 'purple').
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §2.3, §7.2 (4FBm7_KmQbI 19:40, 22:11; cOZJkHw1MEw 07:40, 09:29); /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §1-2; /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md §1A; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md Exact medal rewards table and thumbnail descriptions; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md

### GAP-049 [P0] Missing Sackboy secret unlockable costume and Puppet Master completion tie-in
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Sackboy costume unlocks by collecting all in-game rewards (Puppet Master) or via the Time Saver Pack (30 Jul 2009, up to 80 extra parts); Santiago Velasquez's bald head requires Plastic on every challenge; free DLC competition figures Mistress of Mime and Shaolin Scarecrow (12 Nov 2009) are mix-and-matchable. Panda and brown bear exist as unused costumes in game data.
- **Ours (`main` @ `3b37c0a`):** Zero occurrences of sackboy/Sackboy or Puppet Master exist anywhere in game/scripts/ or game/scenes/. Neither game/scripts/ui/editor_parts.gd nor game/scripts/ui/character_editor.gd defines a Sackboy head, torso, hands, legs, feet, or unlock condition.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §1 'Named figures' and §2 'Award messages and completion rewards' (Lf5p0_b2P4k 00:09); /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md 'Award messages and completion rewards' and 'Downloads and entitlement boundaries' (GameRevolution, SuperCheats, the producer, TCRF); /workspace/plastic-dojo-rebuild/main/docs/ui/origin

### GAP-050 [P0] No multiplayer Select Character screen to choose Custom 1-5 or stock fighters
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Between Multiplayer Settings and match launch, the console game displays the Select Character screen with 4 simultaneous player compartments (Player 1-4), horizontal character selectors cycling stock fighters and saved Custom 1-5 slots, AI Setup modal (Triangle), ready poses, and PRESS START BUTTON prompt.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/mode_level_select.gd jumps directly from Page.SETTINGS on accept() (lines 140-144) to emitting confirmed, which calls _start_match() in game/scripts/main.gd (lines 151-193). There is no Select Character scene or UI widget anywhere to pick Custom 1-5 or stock presets; custom_slots is only populated via the --custom= CLI flag in main.gd (lines 144-146).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md §2 #6; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §4 (06-join.jpg, 07-ai.jpg, 08-ready.jpg); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §2.1-2.2 (cOZJkHw1MEw 00:35-00:56); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=519s (08:39 Custom 2 empty); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 4.2; /workspace/plastic-dojo-research-frames/stills

### GAP-051 [P0] 42 locked grid cells lack backing geometry and donor mappings (out-of-bounds if unlocked)
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Every locked padlock cell in the 7 editor tabs corresponds to a real unlockable mesh/part that becomes equippable when earned.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd GRID has 137 total cells (95 unlocked, 42 empty '' locked slots: HEAD 2 [10,11], TOP 14 [19-22,26-35], HANDS 3 [9,10,12], LEGS 11 [12,17,19-27], FEET 4 [16-19], EYES 3 [4-6], HAIR 5 [12,15-17,19]). The donor arrays inside _head() (len 10), _top() (len 26), _hand() (len 12), _legs() (len 19), and _foot() (len 16) are shorter than GRID, so indices beyond those lengths have zero geometry and would crash with out-of-bounds array indexing if unlocked.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/editor_parts.gd lines 21-38, 143, 173-175, 198-200, 213, 232; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §5.1-5.7

### GAP-052 [P0] Fresh-save locked state is not reproduced: whole catalog is available from first boot
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** A less-unlocked save shows Master Bao head, green masked head, green novelty hands/feet and several lower-row headwear cells as padlocked; a more-unlocked save shows them open. New players start with a small subset of parts.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd `GRID` marks every named cell available. character_editor.gd header comment: 'The stand-alone browser exposes the full catalog.' Bao head (HEAD idx 5), green masks (6), green hands (HANDS 8), boxing gloves (11), animal ears hat (HAIR 10), pointed hat (11), wide brim (13) are all selectable immediately. `locked_heads` default is empty. Preset slot 5 (`Parts.PRESETS[4]`) is a full Master Bao loadout available on day one.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 7.5 (https://www.youtube.com/watch?v=4FBm7_KmQbI&t=656s Bao head locked; https://www.youtube.com/watch?v=4FBm7_KmQbI&t=676s headwear locked; https://www.youtube.com/watch?v=cOZJkHw1MEw&t=567s unlocked save)

### GAP-053 [P0] No challenge/award unlock wiring or persistent solo progression on disk
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Customization parts start locked (padlock tiles) and progressively unlock as the player earns Silver/Gold/Plastic challenge medals and in-game awards. Unlock state persists on HDD across sessions.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd only exposes @export var locked_heads := PackedInt32Array() (line 75) covering the HEAD tab alone, with no locking array or dictionary for the other 6 tabs (TOP, HANDS, LEGS, FEET, EYES, HAIR). Neither main.gd nor solo_challenges.gd passes any lock state into character_editor.tscn (so all 95 implemented cells are unlocked by default). Solo medals, records, and stats live strictly in RAM on game/scripts/challenges/solo_hud.gd (lines 15-17) and are never saved to user://.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §4.3, §7.2-7.5 (cOZJkHw1MEw 08:42, 09:27, 09:29; rACwTMDssIE 04:18-05:42); /workspace/plastic-dojo-rebuild/main/game/scenes/ui/COMPARE_VIEWS.md line 23

### GAP-054 [P0] Rewards page is a static 6-card mock covering 6 of 27 rewards with no L1/R1 paging or lock state
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Square opens a Rewards screen: 2 columns x 3 panels per challenge (Silver/Gold/Plastic) with item thumbnail or padlock and the exact reward name; footer shows L1 Previous / R1 Next / Cross Exit, so the player pages through Tutorial and Challenges 2-9. Locked entries show padlocks (e.g. Master Kaito Black Outfit and White Ninja Gear locked in the capture).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd: `REWARDS` const holds only 6 strings (Tutorial + Challenge 2); `REWARD_PARTS` = [[0,5],[1,8],[1,9],[0,7],[],[]]; `_draw_rewards()` draws a single page; prompt set `&"rewards"` in game/scripts/ui/controller_prompts.gd line 18 is only [cancel, Exit] (no Previous/Next). Items 5-6 always draw padlocks regardless of progress, and items 1-4 always draw thumbnails regardless of progress (no real lock state). Challenges 3-9 (21 rewards) do not exist.
- **Evidence:** https://www.youtube.com/watch?v=cOZJkHw1MEw&t=569s (09:29, footer L1/R1/Cross); /workspace/plastic-dojo-research-frames/stills/12-rewards.jpg; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 7.1-7.3

### GAP-055 [P1] Missing 'Saving Game' modal, HDD warning text, and spinning yin-yang indicator
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Choosing 'Save and Exit' from the Character Editor exit dialog displays a centered 'Saving Game' panel with power/PS-button/HDD-activity warning text and a rotating yin-yang spinner before returning to the slot list.
- **Ours (`main` @ `3b37c0a`):** In game/scripts/ui/character_editor.gd accept() (lines 389-392), selecting _exit_choice == 1 calls save_preset() synchronously, plays editor.save, and immediately calls show_slots() with no saving panel, warning text, or spinner animation. There is also no visible error banner if save_preset() fails (save_failed signal is emitted on line 178 with no UI listener).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §6.4 (cOZJkHw1MEw 09:34-09:39; rACwTMDssIE 05:45-05:50); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §5 (cO.574, cO.576); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=576s (09:36-09:39); https://www.youtube.com/watch?v=rACwTMDssIE&t=347s (05:47-05:50); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 6.4

### GAP-056 [P1] Missing award-linked unlockable parts and DLC/unused costumes
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** In-game awards grant specific costume parts: Mover and Shaker (green lower-face mask), Bouncer (dark broad-brimmed hat), First Aid (light gray/white jacket), Combo Meal, and King by a Hair. Later Nov 2009 free DLC added mix-and-match contest winners Mistress of Mime and Shaolin Scarecrow (and TCRF notes unused Panda and Brown Bear costumes in console data).
- **Ours (`main` @ `3b37c0a`):** No award/trophy tracker anywhere in game/scripts/ (no persistence of match events), and no cells in `Parts.GRID` flagged as award-locked. The solo medal system (solo_challenges.gd) is the only progression and itself is not persisted.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §2 'Award messages and completion rewards' and 'Downloads and entitlement boundaries' (uJ0tUckya2k 26:10, uc3Jhsa0X4s 00:16, DPV9FJpk3FY 00:11, QigbekJ1rWE 00:13, lrYByYrvEZk 00:12); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md line 27; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md 'Award messages' table; https://www.youtube.com/watch?v=uJ0tUckya2k&t=1

### GAP-057 [P1] No empty-slot state, copy, delete, randomize, or custom naming (and unconfirmed Preset wipe)
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** On console, unused slots such as Custom 2 can appear empty inside the blue preview compartment (cOZJkHw1MEw 08:39). Note: console footage does NOT establish an on-screen naming keyboard, copy-slot, delete-slot, or randomize button; slots remain fixed labels Custom 1* through Custom 5.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd load_preset() (lines 153-163) always falls back to Parts.PRESETS[slot], so no slot can ever be empty or deleted. There is no copy-slot, delete/clear, randomize, or naming UI. Pressing Triangle/Home (ui_preset) on Page.SLOTS (lines 488-490) immediately overwrites the slot's in-memory parts with factory defaults and enters Page.PARTS with no confirmation prompt.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §4.2, §6.3 (cOZJkHw1MEw 08:36-08:39; 4FBm7_KmQbI 11:10-11:20); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 153-163, 488-490; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md sections 4.2 and 4.4 (no naming, colour or other tool visible); https://www.youtube.com/watch?v=rACwTMDssIE&t=256s

### GAP-058 [P1] No in-challenge reward toast, Bronze unlock notice or results 'Rewards' receptacles
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** During a challenge a lower-right notification shows challenge number, medal, equipment thumbnail and exact reward name (e.g. Challenge 3 Silver: Hero Shaolin Apprentice Gear); a Challenge 3 Bronze notice announces the next challenge unlock; the results/statistics screen has a Rewards area with four square receptacles, the earned item in the first.
- **Ours (`main` @ `3b37c0a`):** No toast implementation: grep of game/scripts and game/scenes finds no reward notification (despite PROGRESS.md line 249 claiming a 'bottom-right toast'). game/scripts/challenges/solo_hud.gd draws medals via `awards` only; no reward thumbnail, no 'Saving' progress, no four-slot Rewards area.
- **Evidence:** https://www.youtube.com/watch?v=cOZJkHw1MEw&t=460s (07:40 Silver toast); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=360s (06:00 Bronze toast); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=497s and https://www.youtube.com/watch?v=4FBm7_KmQbI&t=1349s (receptacles); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 7.4; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §7.4 (cOZJkHw1MEw 06:00, 07:40; 4FBm7_KmQbI 08:17, 22:11, 22:29)

### GAP-059 [P1] Only 5 base fighters for 6 stock roster slots; no selectable stock Master Mei/Sin/Hip entries
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Stock selectable fighters include Master Mei, Hero, Master Bao, Red Masked Ninja, Hip, and Kaito (plus unlockable/named cast Master Mei and Sin), and the Character Editor slot screen shows the active slot label highlighted in orange with a burgundy chevron pointing at the miniature blue preview.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd PRESETS (lines 15-21) contains only 5 fixed presets (Hero/P1, Red Ninja/P2, Master Mei/P3, Kaito/P4, Master Bao). Hip (afro + purple/blue-dots disco shirt) is absent from PRESETS—only appearing as the right flanking bust in show_slots() line 431 via inline array [2, 13, 2, 3, 0, 0, 3]—and the editor provides no Preset label/preview before Triangle immediately overwrites the active slot.
- **Evidence:** https://www.youtube.com/watch?v=cOZJkHw1MEw&t=36s..&t=42s; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 2.2 (table of 7 appearances) and 2.3; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §2.2 (cOZJkHw1MEw 00:36-00:40); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/editor_parts.gd lines 15-21; /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 430-436, 488-490

### GAP-060 [P1] Blue Ninja Gear reward only unlocks/references the head instead of full outfit
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Challenge 2 Silver awards 'Blue Ninja Gear' (displayed as a blue masked ninja wearing a conical straw hat; corresponds to the full blue ninja outfit family).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd line 32 sets REWARD_PARTS[3] to [0, 7] (just HEAD index 7 'blue'). To make the Rewards card resemble the original icon, _thumbnails() (lines 463-464) temporarily mounts HAIR index 5 (conical hat) onto the thumbnail only, without representing a full outfit bundle (head + torso + legs + hat).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/12-rewards.jpg; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §7.2 (cOZJkHw1MEw 09:29); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 32, 463-464

### GAP-061 [P1] Category tab switching resets cursor to 0 and Back always opens Exit dialog even when clean
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Switching categories and browsing parts preserves intuitive focus around the selected/equipped options; exiting without unsaved edits should not falsely force a discard prompt.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd change_category() (lines 345-351) unconditionally resets cursor = 0 and _scroll = 0 instead of focusing the currently equipped part in that category (parts[category]). back() (lines 396-409) always transitions from Page.PARTS to Page.EXIT (Back / Save and Exit / Exit without saving) even when parts matches the last saved state with zero changes.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 345-351, 396-409

### GAP-062 [P1] Crude procedural primitive shapes used instead of sculpted toy-vinyl meshes for key parts
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** All customization pieces are sculpted, molded glossy action-figure meshes—including lumpy sculpted Afro curls, contoured boxing gloves, sculpted moustache/beard, bulbous frog/green torso, shaped animal-eared hood, conical hat, domino mask/sunglasses, and pointed purple hat.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd _shape() (lines 109-130) builds key parts out of bare SphereMesh/CylinderMesh/TorusMesh primitives: Afro (hair 3: 1 sphere + 24 ovals), round green torso (top 18: 1 sphere 'Shell'), boxing gloves (hand 11: 2 spheres), claw digits (hands 7-8: stretched spheres), moustache/beard (heads 2,9: spheres), eyewear 1/2/3/7 (toruses and spheres), and hats 6/7/9/10/11/13/18 (cylinders and spheres). Also prototype assets ninjaBandana.dae (blackNinja.xml) and pantherUpperbody_discoshirt.dae (panther/redNinja setups) have no sculpted counterparts.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/charactersetups/blackNinja.xml; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/charactersetups/redNinja.xml; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/headAttachments/ninjaBandana.dae; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §1.4, §5.2-5.7

### GAP-063 [P1] Custom face prints (portrait_0..4.png) and editor vinyl material do not carry into matches
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Custom fighters look consistent between the Character Editor preview case and live matches, preserving sculpted/painted facial expressions and skin/clothing surface shading.
- **Ours (`main` @ `3b37c0a`):** character_editor.gd _studio() (lines 191-224) overrides PaintedFace meshes with FACE_PRINTS (res://scenes/ui/portrait_0..4.png) and applies editor_vinyl.gdshader only to editor instances. In matches, glade_match.gd _outfit() (lines 221-228) attaches fighter_p1.gd which applies plastic_toy.gdshader using mesh_instance.get_active_material(0) without FACE_PRINTS, so custom heads do not use the same painted face textures seen in the editor.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 13-19, 189-224; /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd lines 221-228; /workspace/plastic-dojo-rebuild/main/game/scenes/characters/fighter_p1.gd lines 18-34

### GAP-064 [P1] Editor opens straight into the parts page; 'Select Character on HDD' slot screen is not the entry point
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Choosing Character Editor from the main menu first shows the 'Select Character on HDD' slot screen (Custom 1*-5, blue preview case, burgundy chevron). Selecting a slot flashes the figure into its ready pose, then opens the parts editor.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd `@export var start_in_slots := false`; game/scenes/ui/character_editor.tscn does not enable it, and title_screen_flow.gd line 109 / controller_menu.gd line 84 only open the scene. `_ready()` calls `load_preset(slot)` then `_browse()` which sets `Page.PARTS`, so users land in the editor on the last used slot and only reach the slot list after Save and Exit.
- **Evidence:** https://www.youtube.com/watch?v=rACwTMDssIE&t=256s (04:16 first editor screen); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 4.2; /workspace/plastic-dojo-research-frames/stills/10-slots.jpg

### GAP-065 [P1] Hair/hat tab lacks Top Knot Hair, Gunslinger Hat, 'Purple hat', helmet-like head and other unlockables; several cells are permanently blank placeholders
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** HAIR tab (tab 7, bowler-hat icon): remove, shaggy black hair, pinned updo, Afro, blonde bun, conical hat, bowler, top hat, white swept hair, blue sculpted hair, animal-ear headpiece, tall purple pointed hat, wide magenta hat, red pinned double-bun, dark helmet-like item, plus reward items Gunslinger Hat (Ch.3 Gold), Top Knot Hair (Ch.3 Plastic), Purple hat (Ch.4 Gold), Frog Helmet (Ch.9 Gold).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd `GRID[HAIR]` has 20 slots with 5 permanently empty (indices 12,15,16,17,19); `_hair()` builds hats from primitive `_shape()` spheres/cylinders (Afro, bowler, top hat, wide brim, pointed hat) rather than modelled assets. No Top Knot, Gunslinger or Frog Helmet cells.
- **Evidence:** https://www.youtube.com/watch?v=rACwTMDssIE&t=292s (04:52-05:06); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 5.7; https://www.youtube.com/watch?v=GpOtR2rFtX4&t=163s (Gunslinger), https://www.youtube.com/watch?v=DUm4NDarqnY&t=189s (Top Knot), https://www.youtube.com/watch?v=0q06WJR4-4k&t=285s

### GAP-066 [P1] Multi-piece reward bundles (Action Figures, Gear, Outfits) collapsed into a single part cell
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Rewards such as Master Bao Action Figure (head+torso portrait), Blue Ninja Gear (blue masked figure with conical hat), Hero Shaolin Apprentice Gear, Master Master Mei Action Figure and Master Sin Action Figure are full figure/gear bundles; Lobster is five separate Plastic parts (Feet, Claws, Legs, Torso, Head) across Challenges 5-9; Frog is Suit (Ch.9 Silver) + Helmet (Ch.9 Gold).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd `REWARD_PARTS` maps 'Master Bao Action Figure' -> [HEAD,5] only (plus a hair piece drawn in the thumbnail via `Parts.piece(Parts.HAIR, 5)`), 'Blue Ninja Gear' -> [HEAD,7] (blue mask head only, no conical hat/gloves/legs), 'Fishing Garb' -> TOP 8, 'Finery' -> TOP 9. No bundle concept in game/scripts/ui/editor_parts.gd, so a reward cannot unlock several tabs at once.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 7.2; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md Exact medal rewards (Lobster x5, Frog x2); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=569s

### GAP-067 [P1] No independent belt/sash, back/accessory, color/material/pattern, or voice/taunt pickers
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** The console 7-tab editor has no standalone color wheel, material/pattern editor, height/weight slider, back accessory tab, or voice/taunt tab—it represents color/pattern variations as separate thumbnails inside each tab and bakes sashes/belts into torso/leg items (e.g., Master Bao's green fish belt, Master Mei's metallic waist wrap).
- **Ours (`main` @ `3b37c0a`):** Plastic Dojo matches the 7-tab structure (HEAD, TOP, HANDS, LEGS, FEET, EYES, HAIR in editor_parts.gd line 5), with no color/material/skin/pattern picker, no belt/waist or back slot, no body proportion control, and no voice/taunt picker. Consequently, missing recolor variants cannot be customized manually, and waist wraps/belts seen on stock fighters cannot be mixed independently.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §1.2, §4.4, §9; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §2 'Seven part categories'

### GAP-068 [P1] Parts are tinted donor-rig recolors and primitive meshes, not distinct sculpted pieces
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Each grid cell is a unique modelled part with its own sculpt, painted face and fabric print (e.g. bulbous green torso with green arms, large green elongated-finger hand, brown boxing-glove hand, green splayed-toe foot, elderly Bao head with wrinkles and beard).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd: tops/legs/feet are `_segment(donor, ...)` clones of fighter_p1-p4 / master_bao with `_paint()` tint dictionaries `TOP_TINT`, `LEG_TINT`, and per-tab ad-hoc `_shape()` spheres/cylinders (Shell for round green torso, Digit fingers, BoxingGlove, Boot, Afro curls). Many cells differ only by albedo colour; the green hand/foot are stand-ins, no wrinkles/painted print beyond `FACE_PRINTS` portraits 0-4 and `_print_cloth()` dots.
- **Evidence:** https://www.youtube.com/watch?v=rACwTMDssIE&t=270s, &t=272s, &t=286s (green/boxing/novelty parts); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md sections 5.2-5.5; prototype: /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/{heads,upperbody,lowerbody,hands,feets}/*.dae (one distinct mesh per part)

### GAP-069 [P1] Permanent padlock placeholders have no unlock path (about 30 locked cells)
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Locked cells are real parts that become available through medals/awards; the grid grows as the player progresses.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd `GRID` contains empty strings that draw yellow padlock tiles forever: HEAD 10-11, TOP 19-22 and 26-35, HANDS 9,10,12, LEGS 12,17,19-27, FEET 16-19, EYES 4-6, HAIR 12,15,16,17,19. `equip()` returns false for them and nothing can ever flip them, so these are dead cells rather than unlockables.
- **Evidence:** https://www.youtube.com/watch?v=rACwTMDssIE&t=260s, &t=268s, &t=274s, &t=278s, &t=296s (locked rows in the more-unlocked save); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md sections 5.1-5.7

### GAP-070 [P1] Preview lacks pose/animation testing, zoom, idle breathing, and slot-screen rotation
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** The Character Editor preview case shows front, three-quarter, and side views of the live figure with subtle pose transitions when confirming a slot and blue-white flash dissolves when swapping pieces. Note: dedicated taunt/attack test buttons and zoom are not confirmed in console footage, while our editor intentionally exposes A/D and right-stick rotation.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd only poses the figure in 3 static keyposes (STANDING, CONFIRMED, INSPECT; lines 37-48) and plays a one-shot TURN orbit ending at tick 301 (lines 50-60, 326-331). There is no idle breathing/fidget animation, no zoom control, no taunt/attack/victory pose preview buttons, and rotate_preview() (line 301) ignores input unless page == Page.PARTS (so Page.SLOTS miniature case cannot be rotated).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §6.2 (cOZJkHw1MEw 09:24-09:27; rACwTMDssIE 04:20-04:26, 05:41-05:42); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 37-60, 301-331

### GAP-071 [P1] Rewards screen footer omits L1 Previous and R1 Next prompts
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** The Rewards screen footer displays three controls: L1 Previous (dimmed on page 1), R1 Next, and Cross Exit.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_prompts.gd line 18 defines &'rewards': [["cancel", "Exit"]], completely omitting L1 Previous and R1 Next from the footer drawn by character_editor.gd line 619.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/12-rewards.jpg; /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §7.1 (cOZJkHw1MEw 09:29); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §5

### GAP-072 [P1] Save file stores raw catalog indices only; unlock state, slot metadata and error handling are missing
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Characters and unlocks persist on the HDD between sessions; failed saves would surface as a system message.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd writes user://character_editor.cfg ([custom] 0..4 = 7-int arrays, [editor] slot). No [unlocks] section, no schema version, no thumbnail/name per slot. `save_failed(error)` signal is emitted but nothing in game/scripts/ui or main.gd connects to it, so a write failure is silent. Invalid arrays silently revert to presets (tested in game/tests/character_editor_test.gd 'invalid preset fallback') with no warning to the player.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 4.2 ('Select Character on HDD') and 6.4; /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md section 2 row 8 (saves to user:// and reflects in Select Character & Matches)

### GAP-073 [P1] Solo Challenges keeps 5 of 9 challenges permanently locked without sequential Bronze unlocking
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Challenges unlock sequentially in order (Tutorial -> Survival -> Sharpshooter -> Capture the Fish -> Acrobatics -> King of the Hill -> Way of the Firefly -> Cleaning Up -> Kung Fu Juggling) whenever the player earns at least Bronze.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_challenges.gd enum Mode (line 9) only implements TUTORIAL (0), SURVIVAL (1), SHARPSHOOTER (2), and ACROBATICS (4). Rows 3, 5, 6, 7, and 8 are permanently dimmed in solo_hud.gd (line 262) and unplayable—blocking any future path to earn 15 of the 27 medal rewards.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md §7.3-7.4 (4FBm7_KmQbI 06:40, 25:34); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.1, §2.3

### GAP-074 [P2] Character Editor audio lacks per-item pop pitch variety and theme-song vocal/scratch character
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** console Character Editor plays the funky 'Plastic Dojo' vocal theme featuring kung fu shouts, turntable scratches, and Chinese-opera vocal breakdown, layered with crisp plastic taps and softly pitched bubble-like pops when applying parts.
- **Ours (`main` @ `3b37c0a`):** character_editor.gd line 242 plays a single static cue VoiceBank.cue(&"editor.apply") without per-category timbre or pitch variation on apply, and game/scripts/audio/music_director.gd routes 'character_editor' (lines 136-137) to generic instrumental editor.ogg without the vocal/opera/scratch breakdown style documented in audio_menus.md.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md §2-4 (cOZJkHw1MEw 08:34-09:20; UXdyNcgL028 00:00-01:30); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd line 242; /workspace/plastic-dojo-rebuild/main/game/scripts/audio/music_director.gd lines 135-137

### GAP-075 [P2] Editor sound design thin: no locked-cell rejection, tab-change or scroll cues
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Navigation is accompanied by short, percussive clicks, pops and swishes over the editor music; prototype ships Menu_Step.wav, Menu_Select.wav and Menu_Return.wav.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd cues only `editor.move` (cursor and tab), `editor.apply` (equip), `editor.slot`, `editor.save`, `menu.accept`, `menu.back` (audio_bank.gd line 38). `equip()` on a locked/blank cell returns false silently (no denied cue), tabs reuse `editor.move`, and there is no distinct reward-page sound.
- **Evidence:** https://www.youtube.com/watch?v=cOZJkHw1MEw&t=522s (08:42-09:18); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 6.2; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Sounds/Menu_Step.wav, Menu_Select.wav, Menu_Return.wav

### GAP-076 [P2] Eyewear tab layout deviates and includes an unverified 'purple scowl' mask
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Eyewear/face-accessory tab: red X remove, black domino eye mask, sunglasses, yellow oval mask, plus locked padlock cells; no purple scowl mask is documented.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd `GRID[EYES]` = [remove, eye mask, purple scowl, shades, '', '', '', yellow]; `_eyes()` builds 'purple scowl' (index 2) from primitive shapes, and cells 4-6 are locked gaps with the yellow mask jumping to index 7. The ordering and the purple mask are not backed by captured frames.
- **Evidence:** https://www.youtube.com/watch?v=rACwTMDssIE&t=290s (04:50-04:52); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=555s (09:15-09:18); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 5.6; /workspace/plastic-dojo-rebuild/main/BASELINE.md rule 2 (zero invented content)

### GAP-077 [P2] Invented 'Preset' recall button (Triangle/Home) and R-key shortcut not in original
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Slot screen shows only the original prompt set (Select / Back); Editor footer is L1 Previous, R1 Next, Select, Back, Rewards. No factory-reset action is shown.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_prompts.gd line 17: `&"slots": [["preset","Preset"],["confirm","Select"],["cancel","Back"]]`; character_editor.gd `_unhandled_input` handles `ui_preset` (Home/Triangle) -> `load_preset(slot, true)`; input_actions.gd maps KEY_HOME->ui_preset and KEY_R->ui_rewards. The Preset recall is an addition and its prompt is drawn in the footer.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 6.1 (footer actions); /workspace/plastic-dojo-research-frames/stills/10-slots.jpg and 11-editor.jpg; /workspace/plastic-dojo-rebuild/main/BASELINE.md rule 2

### GAP-078 [P2] No mouse/pointer interaction or hover states in Character Editor
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** On console, navigation is controller-only (D-pad/L1/R1/Cross/Circle/Square). In a desktop/PC Godot 4.8 build, users may also expect mouse clicks on tabs, grid cells, scrollbar arrows, dialog choices, and drag-rotation on the preview case.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd _unhandled_input() (lines 482-514) processes only pads.ui_action(event) (gamepad/keyboard), with mouse_filter = 2 on the root Control, Grid, and Dialog in game/scenes/ui/character_editor.tscn (lines 38, 92, 99). Clicking tabs, items, scrollbar arrows, or dragging the turntable does nothing.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 482-514; /workspace/plastic-dojo-rebuild/main/game/scenes/ui/character_editor.tscn lines 38, 92, 99

### GAP-079 [P2] Preview rotation scheme and zoom/pose behaviour unverified; only a fixed scripted intro turn plus stick rotation
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Preview case shows front, three-quarter and side orientations when parts change; exact control is [Uncertain]. A pale blue-white flash/dissolve accompanies some figure changes. No zoom or test-animation control is visible.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd `TURN` keyframe table (study ticks 101-301) auto-plays an orbit on tab entry, then `rotate_preview()` via `pads.preview_rotation()` (right stick / A-D). `_fade` produces the blue flash (0.42s on equip). `STANDING`, `CONFIRMED`, `INSPECT` are the only poses. No zoom, no mouse/touch rotate, no taunt/test-animation previews. Match with the original is derived from keyposes.json and unconfirmed for stick control.
- **Evidence:** https://www.youtube.com/watch?v=cOZJkHw1MEw&t=564s and https://www.youtube.com/watch?v=rACwTMDssIE&t=341s (rotated views); https://www.youtube.com/watch?v=rACwTMDssIE&t=260s (flash); /workspace/plastic-dojo-research-frames/reports/characters_and_customizer.md section 6.2; /workspace/plastic-dojo-rebuild/main/research/motion/menu_editor_poses/keyposes.json

### GAP-080 [P2] Prototype-only parts: ninja bandana, disco shirt, straw hat, hero hair attachment and per-character voices not mirrored
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Prototype charactersetups (blackNinja, hero, ninja, panther, panther2, redNinja) define six part slots (head, upperbody, lowerbody, hands, feet, headattachment) including ninjaBandana.dae, strawHat_ninja.dae, hair_hero.dae, afroHair_panther.dae and pantherUpperbody_discoshirt.dae; Textures/characters include DOJO_SKIN_user_1..8, ninja_black, master_tak, ha_ji_mi, troll, ming_mong, fat_bong etc.; Sounds include player1_sound1-10 and player2_sound1-6 per-character voice sets. These are early-prototype assets, not proven in the final console build.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/editor_parts.gd has no bandana, disco-shirt or black/red ninja gear cells, no named skins, and the equipped parts do not change the fighter's voice (Parts.assemble() only builds meshes; no voice/taunt selection exists in character_editor.gd).
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/RenderCharacters/charactersetups/{blackNinja,hero,ninja,panther,panther2,redNinja}.xml; .../headAttachments/ninjaBandana.dae; .../upperbody/pantherUpperbody_discoshirt.dae; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Textures/characters/; .../Data/Sounds/player1_sound*.wav

### GAP-081 [P2] Scrollbar thumb tracks cursor index instead of scroll window and renders active on non-scrolling tabs
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In 11-editor.jpg, the vertical scrollbar thumb sits at the top of the yellow rail representing the current 4x3 scroll window offset.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd _draw_parts() (lines 579-581) sets the pink thumb fraction to float(cursor) / (Parts.GRID[category].size() - 1) instead of basing thumb position and visibility on _scroll and total scrollable rows. Even tabs that fit completely in 3 rows (HEAD with 12 cells, EYES with 8 cells) move the thumb down the full track as the cursor moves.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/11-editor.jpg; /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 575-581

### GAP-082 [P2] Slot-screen flanking fighter busts lack studio vinyl shader and Hero's nunchucks; slot switching omits flash
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In 10-slots.jpg, the flanking cropped fighters (Hero on left holding nunchucks, Hip in blue-dots disco shirt on right) share the glossy molded action-figure lighting, and changing previews flashes/dissolves softly in the blue case.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd show_slots() (lines 430-436) adds both hardcoded portraits straight to _items without calling _studio(), leaving them without editor_vinyl.gdshader highlights, and Hero is unarmed (no nunchucks). When cycling slots in Page.SLOTS, move_cursor() calls load_preset(), which calls _refresh_fighter(false) (line 160), disabling the blue-white preview flash.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/10-slots.jpg; /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 153-163, 429-436

### GAP-083 [P2] Spurious editor.move / editor.slot SFX fired on no-op inputs
- **Area:** Area 2: Character Editor & Customization
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Editor navigation clicks, pops, and swishes respond only to valid cursor/tab/slot movements.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd _unhandled_input() (lines 511-512) unconditionally triggers VoiceBank.cue(&"editor.slot" if page == Page.SLOTS else &"editor.move") for any matched action other than ui_accept/ui_cancel—including L1/R1/Square/Left/Right pressed on Page.REWARDS, Page.SLOTS, or Page.EXIT where those calls are immediate no-ops.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md §2 (cOZJkHw1MEw 08:40-09:20); /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 486-513

## Area 3: Select Character, Multiplayer Setup, Team & AI (43 items)

### GAP-084 [P0] AI Setup modal (Triangle 'Dummy AI') is missing
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Triangle on Select Character opens a yellow 'Settings' sheet titled 'AI Setup' (modal 266,90 748x540) with exactly three rows - Player 2, Player 3, Player 4 - each with red triangular steppers and a value field that defaults to 'None'; bottom prompts '(Cross) Cancel' and '(Circle) Accept'. Cancel discards, Accept commits; the sheet slides in from the top and retracts upward on accept while the wells flash blue/yellow/red.
- **Ours (`main` @ `3b37c0a`):** No such modal. CPU difficulty is cycled inline on an empty well in controller_menu.gd::_party_input() (ui_left/ui_right change levels[cursor], ui_up/ui_down use _next_cpu()) with an invented hint line 'Up / Down  Choose CPU   Left / Right  Difficulty' in _draw_players(). There is no Triangle/Dummy AI action (controller_prompts.gd ROWS has no 'dummy ai' entry; SHORTCUTS 'players' maps north to 'Done'), no Cancel/Accept semantics for the AI choices, and the P1 row is not excluded explicitly.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/07-ai.jpg; research/spec/ui_hud.md section 4 table (modal 266,90; rows at 480,244/316/388; Cancel/Accept 564,574); research/09b-contradiction-audit.md section 2.4; YouTube cOZJkHw1MEw 00:46-00:49 (Easy/Medium/None then Hard) and uJ0tUckya2k 59:50; research/spec/ui_hud.md §4 (07-ai.jpg, cO.45-49); docs/ui/original_ui_spec.md Screen #6; research/02-modes-challenges-progression.md §1.2; compare/controllers/couch_lobby_botfill.png

### GAP-085 [P0] Missing dedicated console Select Character screen (4 live 3D fighter wells, character slider, ready poses, color flashes)
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** After accepting Multiplayer Settings, the game transitions to a dedicated Select Character screen with four equal-width recessed yellow wells (P1-P4, 232x450 px at y=140). Joined seats display a live full-body 3D fighter above an arrowed horizontal slider (< thumb >) cycling preset outfits and Custom 1-5 HDD slots; confirming locks the seat, flashes the well in player color (P1 Green #2EE64B, P2 Blue #2979FF, P3 Yellow #FFE033, P4 Red #FF2E2E), and switches the fighter to a martial-arts ready pose. Empty seats show 'Player N / Press O'. When >=2 combatants are ready, 'PRESS START BUTTON' pulses at bottom-center (518, 592) and footer reads 'Triangle Dummy AI / X Back / O Select'. Top-right shows two rounded stage & mode badges.
- **Ours (`main` @ `3b37c0a`):** No Select Character scene or script exists on main (HEAD 3b37c0a; only an unmerged worktree wt-ui-select-custom references it). Accepting Settings in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd:133-138 emits confirmed directly to /workspace/plastic-dojo-rebuild/main/game/scripts/main.gd:151 _start_match(). The only lobby UI on main is the 2D 'Players' overlay in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd:165-208, which draws controller silhouettes instead of live 3D fighters, has no character slider, no ready poses, no per-seat Ready lock state, no player-color well flashes, no top-right stage/mode badges, and no 'PRESS START BUTTON' banner.
- **Evidence:** docs/ui/original_ui_spec.md Screen #6; research/spec/ui_hud.md §4 (frames 06-join.jpg, 07-ai.jpg, 08-ready.jpg); reports/ui_camera_physics.md §1 'Character selection' (gZvqGoZZ3Ys 02:55-02:57); compare/controllers/couch_lobby_botfill.png; review-67.md; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg, 07-ai.jpg, 08-ready.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 4 'Select Character' (pixel table); docs/ui/original_ui_spec.md Screen #6; YouT

### GAP-086 [P0] Cannot disable CPU seats ('None') in couch lobby; forced 4-player bot fill after opening Players
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** P2, P3, and P4 default to 'None' in AI Setup, allowing 2-player (1v1) and 3-player matches without CPU opponents filling unused slots.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/ai/bot_profiles.gd:5, NAMES is ['Easy', 'Normal', 'Hard', 'Expert', 'Master Bao'] with no 'None' option. Worse, /workspace/plastic-dojo-rebuild/main/game/scripts/ui/title_screen_flow.gd:125,134-136 sets party = true whenever _lobby_closed() runs and forces menu.player_count = 4, filling every unoccupied seat with a CPU bot forever (even if the user only wanted a 2P or 3P match).
- **Evidence:** research/spec/ui_hud.md §4 (07-ai.jpg, 5b.57-60); research/02-modes-challenges-progression.md §1.2; game/scripts/ui/title_screen_flow.gd:124-136

### GAP-087 [P0] Missing Red/Blue team hats on fighters during Team Play
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In Team Play, teammates are visually designated in-arena by matching red or blue hats worn by the fighters.
- **Ours (`main` @ `3b37c0a`):** No team-hat accessory swap or material tint exists anywhere in /workspace/plastic-dojo-rebuild/main/game/scripts/ (zero matches for team_hat/red_hat/blue_hat). Team membership is only indicated by tiny 'Red'/'Blue' text next to player names in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd:206-211.
- **Evidence:** docs/ui/original_ui_spec.md §1A 'Team Hats' (GameFAQs #57271); research/02-modes-challenges-progression.md §1.2; game/scripts/ui/combat_hud.gd:206-211

### GAP-088 [P0] Multiplayer flow skips Select Character: Settings 'Accept' launches the match directly
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Flow is Level -> Game Mode -> Settings sheet (Cancel/Accept) -> Select Character (join, pick fighter, Dummy AI, Ready, Start) -> match. The Settings sheet retracts upward as the wells flash, then the Select Character screen appears (cO 46-49 s, 56.25-57.05 s).
- **Ours (`main` @ `3b37c0a`):** game/scripts/main.gd line ~38 connects menu.confirmed (emitted by game/scripts/ui/mode_level_select.gd::accept() on Page.SETTINGS) straight to main.gd::_start_match(). title_screen_flow.gd::_select() only calls menu.show() for MULTIPLAYER; the roster is established separately via the title-screen 'PLAYERS' item or the 'Players' shortcut (ui_preset) on the Level card (mode_level_select.gd::_unhandled_input -> controllers.open(true)), and _lobby_closed(play=true) re-uses menu.stage_index/mode_index. The two screens are not chained and roster setup happens BEFORE stage/mode choice.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md Screen #5 ('Confirm advances to Select Character') and #6; research/spec/ui_hud.md section 3 Motion + section 4 (cO 46-49 s, 56.25-57.05 s); YouTube cOZJkHw1MEw 00:29-00:57

### GAP-089 [P0] No per-seat character choice (preset slider + Custom 1-5 slots) in the UI
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Each joined well shows a '< --o-- >' slider under the feet that cycles the roster presets and the player's HDD Custom 1-5 characters; the chosen figure is what fights. P1's slider is visible in 06-join; two independent sliders are visible at 5bfIZyc1oE0 ~57 s.
- **Ours (`main` @ `3b37c0a`):** Seats are hard-wired to fighter_p1..p4 via glade_match.tscn 'outfits' (scenes/characters/fighter_p1..p4.tscn). Custom Editor characters are only wired through glade_match.gd::custom_slots/_load_custom_parts()/_outfit(), but nothing in the UI sets them: mode_level_select.gd exports custom_slots yet only main.gd::_debug_launch() fills it from the '--custom=' CLI arg. controller_menu.gd::_draw_players has no slider, no left/right character selection, no Custom 1-5 entries, and the Challenge-Character star slot is not surfaced.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg (slider at 84,554 208x26), 08-ready.jpg; research/spec/ui_hud.md section 4 ('5b.57 shows two upright fighters and two independent sliders'); docs/ui/original_ui_spec.md Screen #6 and section 1A (5 custom slots selectable in Multiplayer); research/09c-content-completeness.md section 4.3

### GAP-090 [P0] No Team vs FFA assignment UI, forced P1+P3 vs P2+P4 only in 4P, and Team ignored for 2P/3P
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Multiplayer supports Free-for-All and Team Play configurations including 2v2, 3v1, and 2 humans vs 1 human + 1 CPU, with players assigned to Red or Blue teams.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd:117,267-270 only offers a binary 'Team: Yes/No' toggle with no team-assignment selector or preview of who is on Red vs Blue. In /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd:167-169, 'if team and player_count == 4: mode.teams.assign([0, 1, 0, 1])' silently ignores team = true for 2-player and 3-player matches (making 2v1/3P teams impossible) and hardcodes P1+P3 (Red) vs P2+P4 (Blue) with no 3v1 or custom pairing.
- **Evidence:** research/02-modes-challenges-progression.md §1.2; game/scripts/matches/glade_match.gd:167-169; game/scripts/ui/mode_level_select.gd:117,267-270

### GAP-091 [P0] No UI to select Custom 1-5 HDD slots or preset fighters per player in Multiplayer
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Each joined player in Select Character can independently cycle between launch preset figures (Hero, Master Kaito, Master Fen, Master Master Mei, ninja variants, etc., up to 12 unlocked including Master Bao, Master Mei, Sin, Frog, Lobster, Sackboy) and the 5 persistent HDD Custom Slots (Custom 1*-Custom 5) directly on the character slider before locking in.
- **Ours (`main` @ `3b37c0a`):** The backend supports loading custom slots in /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd:204-224 _load_custom_parts() (and CLI --custom= in main.gd:144-146), and /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd:586-600 saves Custom 1*-5. However, neither mode_level_select.gd, controller_menu.gd, nor quick_match.gd provides any UI to pick a preset fighter or Custom 1-5 slot for any player, leaving custom_slots empty during normal menu play.
- **Evidence:** docs/ui/original_ui_spec.md §1A & Screen #6; research/09c-content-completeness.md §3.1; research/spec/ui_hud.md §4-5 (06-join.jpg, 10-slots.jpg); game/scripts/ui/editor_parts.gd:14-20 PRESETS

### GAP-092 [P0] Wells show controller silhouettes instead of live 3D fighters / ready poses
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Joined wells render the live 3D fighter (neutral upright with slider in 06-join; distinct martial-arts ready stance per seat in 08-ready: crane/guard/fist poses, ~0.25 s spring settle per docs/ui/small_anims.md). Wells are recessed amber plastic with a darker inner panel.
- **Ours (`main` @ `3b37c0a`):** controller_menu.gd::_draw_players() calls controller_panel.gd::_device(kind, Vector2(x, 342)) which draws a procedurally-drawn gamepad/keyboard polygon in each well; there is no SubViewport with fighter rigs (unlike title_screen.gd::_studio() which only renders the 3 cover figures). No idle/ready pose is ever shown on this screen; glade_ready_stance.gd exists only for the in-arena intro.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg and 08-ready.jpg; research/spec/ui_hud.md section 4 (P1-P4 posed rectangles 104,235 / 422,191 / 721,202 / 1007,225); docs/ui/small_anims.md 'Character Select Ready Pose (08-ready.jpg)'; YouTube gZvqGoZZ3Ys 02:55

### GAP-093 [P1] AI level list/naming is wrong: no 'None', 'Normal' instead of 'Medium', invented 'Expert' and 'Master Bao'; default is CPU Normal not None
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Verified AI Setup list is exactly None / Easy / Medium / Hard. 'None' = empty slot (default for all three rows). Footage never shows Expert or Master; the 'Master Bao' seen in footage is a costume on a Hard fighter, not a difficulty.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ai/bot_profiles.gd: enum Tier { EASY, NORMAL, HARD, EXPERT, MASTER_BAO } and NAMES := ["Easy","Normal","Hard","Expert","Master Bao"] (comment admits 'Medium ... corresponds to Normal'). controller_menu.gd::_draw_players() shows 'CPU (Normal)' captions from Profiles.NAMES; quick_match.gd shows the same names. controller_menu.gd levels defaults [1,1,1,1] = Normal, and title_screen_flow.gd::roster() marks every seat that is not a human as a bot, so the default for an unjoined seat is a Normal CPU rather than None. Research itself (research/spec/bot_ai_footage_evidence.md 'Expert and Master Bao') states no footage establishes either extra tier.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09b-contradiction-audit.md section 2.4 ('Full list: None, Easy, Medium, Hard'); research/spec/bot_ai_footage_evidence.md rows M 00:48 and 'Expert and Master Bao'; frames/ui/07-ai.jpg; YouTube cOZJkHw1MEw 00:48, uJ0tUckya2k 59:50 (Hard, Medium, None); research/02-modes-challenges-progression.md §1.2 (cOZJkHw1MEw 0:48, uJ0tUckya2k 59:50); research/09b-contradiction-audit.md §1 item 5; research/spec/bot_ai_behaviour.md 'Limits and test contract'; game/

### GAP-094 [P1] Back/Leave semantics differ: Back un-seats the player instead of returning to the mode card
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** The legend labels Cross 'Back'. The posed lineup empties and the Settings/mode card returns (cO 56.25-57.05 s), i.e. Back steps out of Select Character to the previous card.
- **Ours (`main` @ `3b37c0a`):** controller_menu.gd::_party_input(): ui_cancel from a seated pad calls pads.leave(seat) and stays in the lobby; the lobby only closes with owner Tab/ui_preset ('Done') or when an unseated spectator presses Back while owner_seat < 0 (_close_party(false)). title_screen_flow.gd::_lobby_closed(false) goes home() (title) when direct_lobby or no owner, not back to the Settings/mode card. Prompt text is 'Leave', not 'Back'.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg (legend), research/spec/ui_hud.md section 4 final paragraph (cO 56.25-57.05 s); docs/ui/original_ui_spec.md Screen #5 ('Back retracts sheet upward'); game/scripts/ui/controller_lobby.gd:59-64

### GAP-095 [P1] Capture the Fish 'Allow Player In Basket' setting row is missing
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** The Settings sheet carries a mode-specific toggle 'Allow Player In Basket' (Yes/No) for Capture the Fish in addition to Team / Time Limit / Score Limit; Damage Scoring is Deathmatch-only.
- **Ours (`main` @ `3b37c0a`):** mode_level_select.gd::_settings_count() returns 4 for Deathmatch else 3 (Team, Time Limit, Score Limit); change_setting() has no basket case; the confirmed signal carries only (stage, mode, team, seconds, score_limit, damage_scoring). A repo-wide grep for allow_player_in_basket/Basket toggles in game/scripts, scenes and tests returns nothing (goal_basket.gd has no such rule).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md section 4.3 ('Allow Player In Basket (Yes/No, Capture the Fish)'); research/09b-contradiction-audit.md roadmap row 20 ('Allow Player In Basket (Fish)'); CheatCC + YouTube Z8kkbSNraNU; research/02-modes-challenges-progression.md §1.2 (citing 09a, 09b §2.4/§3.8); game/scripts/ui/mode_level_select.gd:109-125

### GAP-096 [P1] Invented 'Quick Match' and 'Players' main-menu entries (Tutorial missing) bypass the original setup flow
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Main menu is exactly five lines: MULTIPLAYER, CHALLENGES, TUTORIAL, CHARACTER EDITOR, OPTIONS. Seat joining happens only on the Select Character screen.
- **Ours (`main` @ `3b37c0a`):** title_screen.gd::CHOICES = ["QUICK MATCH", "PLAYERS", "MULTIPLAYER", "CHALLENGES", "CHARACTER EDITOR", "SETTINGS"] (Item enum QUICK, PLAYERS, ...): two invented entries, 'OPTIONS' renamed 'SETTINGS', and no TUTORIAL entry. Quick Match (quick_match.gd + title_screen_flow.gd::_quick_match) launches a CPU duel with its own 'Opponents / Difficulty / Stage / Game Mode' form using the non-original difficulty names, so the original join/AI-setup path is sidestepped. controller_menu.gd::CHOICES (in-game Options) also lists 'Players', 'Main Controls', 'Controller Settings'.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/02-menu.jpg; /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md 'Main menu options' (cOZJkHw1MEw 00:08-00:16); /workspace/plastic-dojo-monitor/review-64.md (BASELINE watch-item on Screen #2); research/spec/ui_hud.md §2 (02-menu.jpg); docs/ui/original_ui_spec.md Screen #2; review-64.md BASELINE.md watch-item; game/scripts/ui/title_screen.gd:13

### GAP-097 [P1] Missing prototype Match Rules toggles: Friendly Fire, Lives, Weapon/Pot spawn frequency, Starting Health/Handicap, Chi
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** The console prototype DeathMatch.xml defines configurable match parameters beyond Team/Time/Score/Damage Scoring: teamDamageFactor (friendly fire multiplier, default 0.0), playerLives (0=infinite stock lives), playerHealth (100 base health), and potSpawnRateRandom/Empty/Health/Weapon (30s default, 0=disabled for weapon/item frequency). Note: reference Settings screen 05-settings.jpg only shows Team, Time Limit, Score Limit, Damage Scoring.
- **Ours (`main` @ `3b37c0a`):** These are all hard-coded or absent: there is no data-driven game-mode settings file in game/ (a grep for lives, handicap, spawn_rate, pot_spawn finds nothing outside the pad_pause comment 'Lives only for the duration of a match'); mode_base.gd has no lives counter and respawn() is unconditional; pot/weapon spawn timing lives in stage scripts. mode_level_select.gd exposes only team, time, score limit, damage scoring. Nothing is a regression versus reference UI, but the prototype's configurable lives/pot-spawn-rate/team-damage-factor knobs have no equivalent for future parity.
- **Evidence:** prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml:30-45; game/scripts/physics/active_ragdoll_fighter.gd:1242,1545; game/scripts/modes/mode_base.gd:1-40; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml (reference only); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md 'Selectable time limits, score limits, handicaps ... [Uncertain]'; research/09c-content-completeness.md 4.3; NOTE: requested pat

### GAP-098 [P1] No Random stage option in Multiplayer Level list
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Level column lists exactly 8 stages (Whale Restaurant, Lion Temple, Glade, Staring Forest, Village, City Park, Windmill, Ninja Hideout); legend is only '(Cross) Back (Circle) Select' (see 05-settings frame). No Random entry has been observed in the original Multiplayer menu.
- **Ours (`main` @ `3b37c0a`):** mode_level_select.gd::STAGES matches the 8 names and AVAILABLE=[15,15,11,15,13,3,15,7] reproduces the 27-combination mode matrix (matches 09b). However Prompts.draw(self, pads, &"main") adds 'Players' and 'Options' prompts to the Level legend, and the invented Quick Match panel (quick_match.gd, LABELS Opponents/Difficulty/Stage/Game Mode with a 'Random' stage via resolve_stage()) is the only place Random exists. Review 64 (/workspace/plastic-dojo-monitor/review-64.md) flags extra Main-Menu entries as a BASELINE watch-item.
- **Evidence:** game/scripts/ui/mode_level_select.gd:9-10; game/scripts/ui/quick_match.gd:26,33-38; research/spec/ui_hud.md §3 (03-level.jpg); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md 'Multiplayer setup' (cOZJkHw1MEw 00:18-00:22); modes_and_items.md section 1; research/09b-contradiction-audit.md (27 enabled combinations); /workspace/plastic-dojo-monitor/review-64.md

### GAP-099 [P1] Bottom legend/prompts differ (Dummy AI / Back / Select vs. Join / Leave / Done + invented text line)
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Single legend at 756,657: '(Triangle) Dummy AI  (Cross) Back  (Circle) Select' (Circle/Cross swapped per region); PRESS START BUTTON centred under the wells once ready.
- **Ours (`main` @ `3b37c0a`):** controller_menu.gd::_draw_players(): in couch mode draws 'Up / Down    Choose CPU       Left / Right    Difficulty' at (640,593) plus Prompts.draw(..., &"party") whose ROWS['party'] in controller_prompts.gd is [confirm 'Join / Play'], [cancel 'Leave'], [players 'Done']; non-couch mode shows 'Use 1 or 2 to switch a keyboard player on or off.' and 'players'/'done' rows. No 'Dummy AI' label, no 'Select' meaning, and 'Back' is relabelled 'Leave'.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg, 08-ready.jpg; research/spec/ui_hud.md section 4 (Triangle Dummy AI, Cross Back, Circle Select 756,657 457x34); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md ('bottom legend includes a Triangle prompt for Dummy AI'; Circle Back prompt note)

### GAP-100 [P1] Couch lobby hides 'Use 1 or 2 to switch a keyboard player on or off' hint despite keys being active
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** On-screen prompts accurately describe available join/leave controls for all supported input methods.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd:99-100 handles KEY_1 and KEY_2 in couch mode (_party_input), yet lines 202-207 only draw 'Use 1 or 2 to switch a keyboard player on or off.' in the 'else:' (non-couch) branch. In compare/controllers/couch_lobby_botfill.png, keyboard players have no on-screen hint for joining/toggling P1/P2.
- **Evidence:** compare/controllers/couch_lobby_botfill.png; game/scripts/ui/controller_menu.gd:99-100,202-207

### GAP-101 [P1] Couch lobby restricts CPU/Done controls exclusively to Host (owner_seat); simultaneous P2-P4 pad navigation missing
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In console Select Character, any joined player can independently move their own slider, confirm Ready, or unready; pressing Triangle for Dummy AI or Start to launch works smoothly for local party play.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd:120-132, _party_input() locks CPU selection, difficulty cycling, Done/Tab, and Play strictly to 'seat == owner_seat' (Host). Guest PS5/Xbox controllers can only Join or Leave.
- **Evidence:** docs/ui/original_ui_spec.md Screen #6; game/scripts/ui/controller_menu.gd:120-132

### GAP-102 [P1] Generic controller 'Done' button renders raw '10' keycap instead of Start/Options label
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Menu footer legends display clear, readable button icons matching the active device family (e.g., Start/Options icon).
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/input/pad_glyphs.gd:33,198, generic controllers map &'start' to 'Button 10' and strip the prefix 'Button ', rendering a tiny square '[10] Done' keycap at bottom-center of compare/controllers/mixed_lobby_ps5_xbox.png with no indication that 10 means Start.
- **Evidence:** compare/controllers/mixed_lobby_ps5_xbox.png; game/scripts/input/pad_glyphs.gd:33,198

### GAP-103 [P1] Joined players in non-couch Players lobby still display 'Join' prompt instead of 'Ready' / 'Leave'
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Once a player joins a slot in Select Character, their seat transitions away from the 'Press O' join prompt so they can browse characters and confirm Ready; only empty seats show a join prompt.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd:193-194, every active non-host seat uses prompt row &'slot', which /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_prompts.gd:29 defines as [['confirm', 'Join'], ['cancel', 'Leave']]. In compare/controllers/mixed_lobby_ps5_xbox.png, all 4 already-connected players (Keyboard 1, PS5, Xbox Series X, generic) erroneously show 'Join' under their controllers.
- **Evidence:** compare/controllers/mixed_lobby_ps5_xbox.png; game/scripts/ui/controller_menu.gd:193-194; game/scripts/ui/controller_prompts.gd:29

### GAP-104 [P1] Missing CPU bot restriction guard in multiplayer Capture the Fish
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Original console strictly forbids CPU bots in multiplayer Capture the Fish (displaying 'AI IS NOT AVAILABLE IN THIS GAME MODE!'). Only the solo Capture the Fish challenge has AI defenders.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd:94-133 and title_screen_flow.gd:124-136 allow CPU bots in every multiplayer mode including Capture the Fish, and quick_match.gd:67 also permits launching Capture the Fish with 1-3 CPUs. While bot_fish.gd implements a project-extension Fish AI, there is no option or warning matching the original console restriction.
- **Evidence:** research/02-modes-challenges-progression.md §1.2 & §1.3 Mode 3; research/09b-contradiction-audit.md §3.9; research/spec/bot_ai_behaviour.md 'Fish'; game/scripts/ai/bot_fish.gd

### GAP-105 [P1] Missing pre-match mode rules / loading card between character confirmation and arena start
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** After confirming characters on Select Character, a full-screen yellow loading card (16, 8, 1248x700) displays the mode pictogram, mode name, objective sentence (e.g., 'Defeat your opponents as many times as possible to win the game.'), divider line, miniature Master Bao with gameplay tip, and a rotating yin-yang spinner.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/main.gd:151-190 _start_match() immediately instantiates scenes/matches/glade_match.tscn after Settings/lobby confirmation with no mode rules/loading card, objective copy, tip, or yin-yang spinner.
- **Evidence:** research/spec/ui_hud.md §3 (09-deathmatch.jpg, 5b.275); game/scripts/main.gd:151-190

### GAP-106 [P1] No 'None' / empty-slot option: party mode always forces a 4-fighter match with CPUs filling every seat
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** AI Setup defaults to None for P2-P4, so 2- and 3-player matches are made by leaving wells empty. Start is only offered once two combatants (human or AI) are present.
- **Ours (`main` @ `3b37c0a`):** title_screen_flow.gd::roster(): 'menu.player_count = 4 if party else maxi(2, humans.max()+1 ...)' and every seat not in humans is appended to menu.bot_seats, so after the Players lobby has been used (party=true) every match is 4 fighters with CPUs in all vacant seats. controller_menu.gd::_party_input() cycles only Profiles.NAMES (Easy..Master Bao) - there is no state that leaves a seat empty. Outside party mode, fill is implicit (main.gd::_ready: bot on P2 when <2 pads).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/07-ai.jpg (all rows None) and 08-ready.jpg; research/spec/ui_hud.md section 4 ('The three rows initially read None... At cO 46 s the rows read Easy, Medium, None'); 09b-contradiction-audit.md 2.4 ('None means an empty slot')

### GAP-107 [P1] No per-seat Ready/lock-in state; one confirm by the host starts the match
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Confirm (Circle) on a joined well locks that seat - the well flashes its player colour (P1 green, P2 blue, P3 yellow, P4 red) and the fighter snaps into a distinct fighting stance (08-ready). 'PRESS START BUTTON' then pulses below the wells (518,592) and Start launches. Seats still on the slider are visibly un-ready (5bfIZyc1oE0 ~57-62 s: P1 posed, P2 slider).
- **Ours (`main` @ `3b37c0a`):** controller_menu.gd::_party_input(): when the host seat (owner_seat) presses ui_accept/start it calls _close_party(true) -> lobby_closed(play=true) -> main.gd::_start_match immediately. Other seats' confirm only joins them (pads.join) and cannot ready/unready. No ready flag exists in pad_router.gd or controller_menu.gd, and there is no PRESS START BUTTON gating on >=2 combatants (the 'done' footer in controller_prompts.gd ROWS is simply shown when all four seats are full).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/08-ready.jpg; research/spec/ui_hud.md section 4 ('5b.272 P1 posed, P2 still has a slider'; '5b.60 second well flashes blue and the prompt appears'); docs/ui/original_ui_spec.md Screen #6; YouTube 5bfIZyc1oE0 ~00:57-01:02

### GAP-108 [P1] No team hats / team colouring on fighters or wells; team shown only as HUD text
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** In Team play, fighters wear matching red or blue hats so teams are readable in the arena; player identity otherwise uses green/blue/yellow/red triangles.
- **Ours (`main` @ `3b37c0a`):** combat_hud.gd::_draw_player() only prints the words 'Red' / 'Blue' next to the player name (teams[i] == 0 -> "Red") and _draw_result() prints 'Red Team' / 'Blue Team'. A grep of game/scripts shows no hat or tint assignment from fighter.team (team is only used for hit filtering in active_ragdoll_fighter.gd and bot_world/bot_brain). The (missing) select screen shows no team colour either.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md section 1A ('Team Hats: ... red or blue hats (GameFAQs #57271)'); research/02-modes-challenges-progression.md

### GAP-109 [P1] Quick Match ignores stage/mode compatibility matrix and skips match rules (Team/Time/Score/Damage Scoring)
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In console Multiplayer setup, incompatible stage+mode pairings are dimmed and unselectable (City Park: DM/KOTH only; Glade: no CTF; Village: no KOTH; Ninja Hideout: no Dodgeball), and configured match rules apply to the launched match.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/quick_match.gd:63-68 cycles mode across all 4 MODES regardless of stage and never calls Menu.is_mode_available(stage, mode). Launching City Park + Capture the Fish silently falls back to Vector3(0, 2, 0) in /workspace/plastic-dojo-rebuild/main/game/scripts/modes/capture_the_fish_mode.gd:32. Additionally, quick_match.gd:27 resets mode = 0 on open() instead of persisting it, and /workspace/plastic-dojo-rebuild/main/game/scripts/ui/title_screen_flow.gd:153 hardcodes team=false, seconds=180, score_limit=0, damage_scoring=false.
- **Evidence:** research/02-modes-challenges-progression.md §1.2; game/scripts/ui/quick_match.gd:22-29,63-68; game/scripts/ui/title_screen_flow.gd:153; game/scripts/modes/capture_the_fish_mode.gd:32; compare/controllers/couch_quick_match.png

### GAP-110 [P1] Score Limit presets capped at 10 (no higher score limits for KotH, Dodgeball, or CTF)
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** DeathMatch.xml defines matchMaxScore (0 = infinite; sample value 600), and observed reference matches routinely reach scores of 35 (DM), 51 (KotH), 20 (CTF), and 70 (Dodgeball). Score Limit 0 and 5 are confirmed on Settings.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd:26 hardcodes SCORE_LIMITS = [0, 1, 2, 3, 4, 5, 10], capping Score Limit at 10 so players cannot configure realistic limits for King of the Hill (50+), Dodgeball (25/50), or Capture the Fish (20/30/50).
- **Evidence:** prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml:33; reports/modes_and_items.md §3.1-3.4; research/spec/ui_hud.md §3 (05-settings.jpg, sD 41.5s); game/scripts/ui/mode_level_select.gd:26

### GAP-111 [P1] Team option is a bare 4-player-only toggle with fixed pairs and no team assignment UI
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Game supports FFA and Teams for 2-4 local players (GameCola/VGChartz), Settings row 'Team: No/Yes'. Team play assigns matching red or blue hats per team (GameFAQs #57271). Teammates cannot hurt each other (prototype teamDamageFactor = 0.0).
- **Ours (`main` @ `3b37c0a`):** mode_level_select.gd has a single bool 'team' (change_setting case 0). glade_match.gd::_ready(): 'if team and player_count == 4: mode.teams.assign([0, 1, 0, 1])' - Team=Yes with 2 or 3 players is silently ignored, pairs are hard-coded P1+P3 vs P2+P4, and neither the Settings sheet nor the (non-existent) Select Character screen allows choosing sides. Friendly-fire immunity is implemented (active_ragdoll_fighter.gd::receive_hit returns false for same team, mode_base.gd::score_for pools team scores) so that part matches. Evidence for the exact original assignment UI is [Uncertain] in research.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md ('Players & Bots: 2-4 local players; supports FFA, Teams'); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md section 2 ('Team options ... [Uncertain]'); docs/ui/original_ui_spec.md section 1A 'Team Hats'; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml (teamDamageFactor)

### GAP-112 [P1] Time Limit presets are unsorted and omit 00:00 (infinite), 01:00 (DM footage), and 01:30 (KotH footage)
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Prototype DeathMatch.xml line 32 specifies matchMaxTime=0 means infinite timer (default 600s / 10:00). Recorded reference matches demonstrate 01:00 (Deathmatch, 4RphqKqOZOE 0:12-1:12), 01:30 (KotH, 1ueveCIqD-Q 0:00), ~02:00 (CTF, f7fM3VLyGVg 0:00), 03:00 (Settings screen 05-settings.jpg), and 04:00 (Dodgeball, J9AukvdDzvQ 0:00).
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd:55 sets time_limits = PackedInt32Array([180, 240, 300, 900, 120]), which cycles non-monotonically (03:00 -> 04:00 -> 05:00 -> 15:00 -> 02:00) and omits 00:00 (infinite), 01:00, 01:30, and 10:00.
- **Evidence:** prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml:32; reports/modes_and_items.md §1 'Match settings'; game/scripts/ui/mode_level_select.gd:55

### GAP-113 [P1] Wrong title and missing stage/mode badges on the select screen
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Header reads 'Select Character' (burgundy, centred). Two small plastic badge buttons at top-right (946,24 126x64 stage icon e.g. Windmill; 1074,24 128x64 mode icon e.g. Deathmatch) remind the players what they are about to fight. Small logo top-left.
- **Ours (`main` @ `3b37c0a`):** controller_menu.gd::_draw_players() calls _heading("Players", 59) and re-stamps only the logo region of multiplayer.png (draw_texture_rect_region(CHROME, Rect2(535,25,210,68), ...) - an empty header plate). No stage or mode badge is drawn anywhere on the lobby, and the lobby doesn't know the stage/mode (it is opened before them).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg, 07-ai.jpg; research/spec/ui_hud.md section 4 table rows 'Select Character 509,37', 'Windmill badge 946,24', 'Deathmatch badge 1074,24'; docs/ui/original_ui_spec.md Screen #6 ('Top-right: two small stage & mode badges')

### GAP-114 [P2] Controller join prompt glyph styling and wording diverge from the original 'Press (circle)'
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Empty wells show 'Player N' above 'Press' + a small soft red glowing Circle glyph (halo); P3/P4 in one sequence show a Cross glyph (region swap).
- **Ours (`main` @ `3b37c0a`):** controller_menu.gd::_draw_players(): _label("Press", ...) + Glyphs.draw(self, pads.prompt_kind, Prompts.button(pads, "confirm"), ..., 46) - glyph comes from scripts/input/pad_glyphs.gd with a dark outline/fill. Review 67 flags the 'Press O' circle as a dark black outline/fill rather than the original's soft red glow. 'Press' sits at y=310 and the joined label uses 'Press any button'/'Reconnect' strings that have no console counterpart.
- **Evidence:** /workspace/plastic-dojo-monitor/review-67.md ('compare/ui/select_character/v1 ... Minor nit'); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg; research/spec/ui_hud.md section 4 ('5b.272 ... P3-P4 show Press Cross')

### GAP-115 [P2] CPU participation rules in Capture the Fish are unresolved (research says bots excluded; ours lets CPUs play)
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Research notes multiplayer Capture the Fish is human-only (no CPU bots) and lists verifying 'Capture the Fish AI-bot exclusion in-menu' as an open item; AI Setup is otherwise offered for any mode in the footage.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ai/bot_fish.gd and tests/bot_fish_test.gd implement full CPU Capture the Fish play, and the lobby/AI choices (controller_menu.gd, quick_match.gd) never disable CPUs by mode. No UI rule or warning ties AI availability to the selected mode.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md line ~67 ('CPU bots CANNOT be used in multiplayer Capture the Fish'); research/09c-content-completeness.md open item 6; research/spec/bot_ai_footage_evidence.md

### GAP-116 [P2] Custom-character selection ignores Challenge Character star/Custom slot semantics and HDD slot picker
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Custom 1-5 are HDD characters ('Select Character on HDD'); Custom 1* is the Challenge Character. In Multiplayer all five custom slots appear in the Select Character slider alongside presets, and edits in the Character Editor immediately reflect there.
- **Ours (`main` @ `3b37c0a`):** character_editor.gd has the 5-slot list (_draw_slots, 'Select Character on HDD', 'Custom 1*' footnote) and saves to user://character_editor.cfg, and glade_match.gd::_load_custom_parts() can read those slots, but no Multiplayer UI offers them; players can only get a custom body by launching with '--custom=...' (main.gd::_debug_launch) so Editor changes never reach Multiplayer through normal play.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/10-slots.jpg; docs/ui/original_ui_spec.md section 1A and Screen #8 ('immediately reflects in Select Character & Matches'); research/09c-content-completeness.md section 4.3

### GAP-117 [P2] Mid-match drop-in/CPU takeover and keyboard seats have no counterpart in the original
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** All seating (join, Dummy AI) is decided on Select Character before the match; console hot-plug and PS5/Xbox pads are not part of the original (console SIXAXIS/DualShock only).
- **Ours (`main` @ `3b37c0a`):** Extensions beyond the original: combat_hud.gd::_draw_seat_prompts() shows 'Press ... to join' footers on CPU seats during play, input/pad_pause.gd::replace_missing()/Router claim banner (controller_lobby.gd::ClaimBanner) handle disconnect/reclaim, and controller_lobby.gd/controller_menu.gd let keys 1/2 toggle two keyboard seats. These are robust (see tests/hotplug_storm_test.gd, mixed_pads_test.gd, identical_pads_test.gd) but should stay behind the original flow; currently they are the ONLY seat-management surface because Select Character is missing.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/07-remake-architecture-controllers.md; docs/ui/original_ui_spec.md Screen #6 ('Simultaneous independent input for all 4 pads + keyboard'); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md ('Start proceeds from character selection')

### GAP-118 [P2] Missing AI-spawn vocal chorus / laugh SFX and character-browse tick SFX
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Browsing fighters in Select Character emits short, hard-edged ticks (cOZJkHw1MEw 0:37-0:42); locking in plays a forceful impact + 'Yeah!'/'Yah!' cry (0:42-0:44); confirming AI Setup triggers a punchy impact, martial-arts yell, and deep male 'ha-ha-ha-ha!' laugh overlapping across AI fighters (0:49-0:51).
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd only calls VoiceBank.cue(&'menu.cursor') on difficulty change and Voices.ready_voice(seat) when a human joins; there is no fighter-browse tick sound and no overlapping AI-spawn confirmation impact/laugh chorus when configuring CPUs.
- **Evidence:** reports/audio_menus.md §1 (cOZJkHw1MEw 00:37-00:51); game/scripts/ui/controller_menu.gd:65-68,128-131

### GAP-119 [P2] Missing yellow-to-orange wipe & pink selection bar spring easing in Multiplayer Setup
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Outgoing setup panels retract upward in ~0.20 s leaving a warm yellow-to-orange glow band (~0.40 s) before incoming cards snap in (~0.15 s), and the magenta highlight strip eases smoothly between rows (~0.08 s spring).
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd:239 snaps the magenta pill instantly to ROW_Y[selected] - 5 with no interpolation. Only the Settings sheet has a vertical slide (_slide in lines 131, 201, 252); entering/exiting Multiplayer or transitioning out of Level/Mode has no retract/glow-band wipe.
- **Evidence:** docs/ui/original_ui_spec.md 'Transitions & Motion Timing Targets'; research/spec/ui_hud.md §3 'Motion' & §4 (cO 17.55-17.75s, cO 56.25-57.05s); game/scripts/ui/mode_level_select.gd:201,239,252

### GAP-120 [P2] Mode preview icon spins generically instead of console rod-and-hub turning animation
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In Multiplayer Game Mode selection (n7a2gDxcmUo 3216-3221s), orange mode silhouettes enter from below on thin rods attached to a hub at the aperture's bottom notch, turning smoothly while the magenta highlight bar can advance ahead of the icon.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd:233-235 rotates the flat sprite ICONS[mode_index >> 1] around (-150, -138) using a single scalar _turn = move_toward(_turn, 0, delta * 11.0), without support rods, hub pivot, or independent queued icon transition.
- **Evidence:** research/spec/ui_hud.md §3 'Moving mode icons' (n7a2gDxcmUo 3216-3221s); game/scripts/ui/mode_level_select.gd:104,200,233-235

### GAP-121 [P2] Players screen lacks visual distinction for P1-P4 player-color well frames on lock-in & omits soft red Circle halo aesthetic
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In console Select Character, empty wells display 'Press O' with a soft glowing red circle outline/halo (no harsh black border), and joined/locked wells illuminate in P1 Green / P2 Blue / P3 Yellow / P4 Red.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_panel.gd:80-89 _well() only toggles between translucent yellow and pink (#ed4082) for the active cursor—no per-seat Green/Blue/Yellow/Red well flash or tint. Empty well glyphs in controller_menu.gd:198 use dark black molded discs (pad_glyphs.gd:218-221) rather than a soft glowing red circle ring.
- **Evidence:** research/spec/ui_hud.md §4 (06-join.jpg, 08-ready.jpg); review-67.md ('Press O circle icon has dark black outline/fill instead of soft red glowing circle halo'); game/scripts/ui/controller_panel.gd:80-89; game/scripts/input/pad_glyphs.gd:218-221

### GAP-122 [P2] Prototype two-state per-player selection tiles and start/back buttons not represented
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The console prototype GUI atlas carries per-seat select tiles in two states (select_player1_1/_2, select_player2_1/_2, select_player3_1/_2.dds) plus selectstart.dds and selectback.dds - the ancestor of the joined/unjoined well states and Start/Back affordances in the reference screen.
- **Ours (`main` @ `3b37c0a`):** Our wells reuse a generic panel (scenes/ui/multiplayer.png, details.png markers, controller_panel.gd::_well) with no separate joined/unjoined/ready art states and no Start/Back plates; seat state is expressed only with text captions ('CPU (Normal)', controller name) in controller_menu.gd::_draw_players.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Textures/GUI/dds/select_player1_1.dds, select_player1_2.dds ... select_player3_2.dds, selectstart.dds, selectback.dds (reference only, not copied)

### GAP-123 [P2] Settings & Players text uses generic fallback font instead of condensed display typeface
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** console submenus and headers use a very tall, tightly condensed heavy display face (Anton-like) with crisp white outlines and drop shadows for headings/lists, paired with bold sans-serif for compact body copy.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd:74-76 and controller_panel.gd:22-24 both use ThemeDB.fallback_font with variation_embolden for 'Settings', 'Players', 'Quick Match', 'Yes'/'No', and button labels instead of a dedicated condensed display font resource.
- **Evidence:** research/spec/ui_hud.md 'Lettering'; reports/ui_camera_physics.md §2; game/scripts/ui/mode_level_select.gd:74-76; game/scripts/ui/controller_panel.gd:22-24; compare/controllers/couch_lobby_botfill.png

### GAP-124 [P2] Settings sheet prompt order/labels and close animation differ
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Sheet footer reads '(Cross) Cancel   (Circle) Accept' (Cancel left, Accept right, red-ringed glyphs); sheet slides down on enter and retracts upward on exit (~0.15 s) with a warm glow band before the next card.
- **Ours (`main` @ `3b37c0a`):** controller_prompts.gd ROWS['rules'] = [[confirm 'Accept'], [cancel 'Cancel']] (Accept first, Cancel second). mode_level_select.gd::accept() sets _slide = 1.0 only on open; leaving via Back/Accept just flips 'page' with no retract animation or glow band, and Accept leaves via _start_match with no wipe.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/05-settings.jpg and 07-ai.jpg; docs/ui/original_ui_spec.md 'Transitions & Motion Timing Targets' ('retracts upward (~0.15 s ease-in)'); research/spec/ui_hud.md section 3 Motion (cO 29.85 s)

### GAP-125 [P2] Time/Score Limit value sets and per-mode defaults don't match observed behaviour
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Time Limit verified at 02:00, 03:00, 05:00 and 15:00 (Deathmatch default 03:00); Score Limit 0 (= off), 5 and 10 observed; observed match lengths per mode: KotH 1:30, Capture the Fish >=1:50, Dodgeball 4:00. Ranges otherwise [Unknown].
- **Ours (`main` @ `3b37c0a`):** mode_level_select.gd: time_limits := [180, 240, 300, 900, 120] cycled with posmod wrap-around (order 3:00, 4:00, 5:00, 15:00, 2:00 - non-monotonic, includes an unobserved 4:00 preset) while SCORE_LIMITS := [0,1,2,3,4,5,10] uses clampi (no wrap), so the two steppers behave inconsistently. time_index is never reset per mode (always starts at 3:00 even for Dodgeball/KotH/CTF).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md section 4.3; /workspace/plastic-dojo-research-frames/reports/modes_and_items.md 'Match settings' (1ueveCIqD-Q 00:00 KotH 01:29; J9AukvdDzvQ 00:00 Dodgeball 03:59; f7fM3VLyGVg CTF); frames/ui/05-settings.jpg (03:00 / 0)

### GAP-126 [P2] Well geometry/colour feedback diverges (size, y-position, no colour flash on ready or on AI accept)
- **Area:** Area 3: Select Character, Multiplayer Setup, Team & AI
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Wells are 232x450 at y=140 (x 72/372/680/986), amber plastic with darker recess; on ready or AI-accept the wells flash blue/yellow/red (cO.49), later empty (56.35 s) before the sheet lifts and a yellow-orange glow band shows 56.55-56.95 s.
- **Ours (`main` @ `3b37c0a`):** controller_menu.gd::_draw_players(): x = 185 + 303*i, Rect2(x-125, 147, 250, 412) = ~250x412 at y=147 (x 60/363/666/969), drawn with controller_panel.gd::_well() (pale yellow, pink when 'chosen'). A coloured player marker triangle (_marker) is drawn inside every well permanently; there is no flash in player colours, no empty-wells beat and no glow-band wipe.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 4 (P1-P4 well px table; 'slots flash blue, yellow and red (cO.49)'; 'By 56.35 s the wells are empty... glow at 56.55-56.95 s'); docs/ui/original_ui_spec.md 'Transitions & Motion Timing Targets'; YouTube cOZJkHw1MEw 00:46-00:57

## Area 4: Challenges, Tutorial & Game Modes (51 items)

### GAP-127 [P0] Challenge 'Cleaning Up' (Master Sin, Ninja Hideout) is not playable
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** Row 7. Master Sin hosts on the moonlit Ninja Hideout ('Nin Bin') twin-pagoda cliff, 08:00 timer (07:58 at start). Successive waves of tougher opponents; scoring 0 -> 333 @00:23 -> 783 @00:47 in footage. Grabbing (R1) and throwing enemies off the cliff gives instant KOs; later waves resist grabs; Firefly upward rescues a player who falls off. Cuts (guide): Bronze 1,300, Silver ~2,100, Gold 4,000, Plastic ~8,000 (Gold/Plastic unverified). Silver unlocks the Master Sin Action Figure, Gold Master Sin's Battle Armor, Plastic Lobster Torso.
- **Ours (`main` @ `3b37c0a`):** Not implemented. No Cleaning Up entry in `Mode`, `DURATIONS`, `CUTS` or `STAGES` (/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd lines 9-17); greyed row in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd. The Ninja Hideout stage exists (/workspace/plastic-dojo-rebuild/main/game/scripts/stages/ninja_hideout_stage.gd) and is used by Acrobatics only; Survival respawns a single sparring partner via `solo_arena.gd replace_enemy()` and has no wave escalation, Master Sin figure, or cliff-throw scoring.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 'Cleaning Up' (https://www.youtube.com/watch?v=4E_mzoBrWxg&t=0s/&t=23s/&t=47s); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.3 row 8 and 'Challenge 8: Cleaning Up'; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md Master Sin row (https://www.youtube.com/watch?v=kPavuP6a23Q&t=1177s, card https://www.youtube.com/watch?v=uJ0tUckya2k&t=2070s); /workspace/pla

### GAP-128 [P0] Challenge 'King of the Hill' (Master Master Mei, Lion Temple) is not playable
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** Row 5 of the reference menu. Master Master Mei hosts; Lion Temple hill; 05:00 timer. Hold the glowing hill alone against waves of AI rivals including the boss-type Master Mei; Free Pose (hold L2/R2 and move the sticks) on the hill drastically raises the points tick rate and is needed for Gold/Plastic; Slam and Lightning Balls clear the hill. Menu inset shows a 'King Points' stat above the combat stats. Medal cuts (guide, partly inferred): Bronze 3,500, Silver 6,500-7,000, Gold ~9,500-10,000, Plastic 12,000. Silver unlocks the Master Master Mei Action Figure.
- **Ours (`main` @ `3b37c0a`):** Not implemented. No `KING_OF_THE_HILL` in the `Mode` enum, `DURATIONS`, `CUTS` or `STAGES` of /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd; row greyed in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd `_menu()`. The hill zone exists only for multiplayer (/workspace/plastic-dojo-rebuild/main/game/scripts/modes/king_of_the_hill_mode.gd, hill_zone.gd, scenes/modes/hill_zone.tscn) and is not used by the solo arena /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_arena.gd. No Master Mei fighter/outfit, no wave spawner, no 'King Points' statistic in `menu.statistics`.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.3 row 6 and 'Challenge 6: King of the Hill' (Free Pose, Master Mei); /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md Master Mei row (Silver KotH -> Action Figure, https://www.youtube.com/watch?v=kPavuP6a23Q&t=921s, card https://www.youtube.com/watch?v=uJ0tUckya2k&t=1541s); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §6 (4F.1174 'adds King Points above the combat stats'); /work

### GAP-129 [P0] Challenge 'Kung Fu Juggling' (frog opponent, Village garden) is not playable
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** Row 8 (last). Daylight Buddha-garden stage (trees, pink flowers, red gate). 03:00 timer (02:52 at start of the clip). The single opponent is a frog-costume fighter who must be kept airborne with chained hits: only hits while the frog is airborne score, a score multiplier builds, and 'When your opponent lands your Score multiplier is Reset'. Grab+toss then Lightning Balls / air kicks is the optimum; Firefly gives no points. Footage score ramp 25 -> 1,650 @00:12 -> 3,350 @00:24 -> 8,075 @00:36. Cuts: Bronze 600, Silver 2,000, Gold 15,000, Plastic 50,000. Rewards: Frog Suit (Silver), Frog Helmet (Gold), Lobster Head (Plastic).
- **Ours (`main` @ `3b37c0a`):** Not implemented. No Mode/DURATIONS/CUTS/STAGES entry (/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd), greyed row in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd. `juggle`/`juggle_links` in /workspace/plastic-dojo-rebuild/main/game/scripts/physics/active_ragdoll_fighter.gd (lines ~81-83, 1006) are only the dock-juggle uppercut animation, not a scoring mode. No frog outfit/opponent, no airborne-only combo detector, no multiplier-reset-on-landing logic.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 'Kung Fu Juggling' (https://www.youtube.com/watch?v=XWpCd-M4ljI&t=0s/&t=12s/&t=24s/&t=36s; coaching text at 00:00); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.3 row 9 and 'Challenge 9'; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md reward rows (Frog Suit https://www.youtube.com/watch?v=kPavuP6a23Q&t=1305s, Frog Helmet https://www.youtube.com/watch?v

### GAP-130 [P0] Challenge 'Way of the Firefly' (Master Bao) is not playable
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** Row 6. Master Bao hosts on the sunny Buddha garden (seated golden Buddha, red gate, distant pagodas). 02:00 timer (01:59 at start, 00:00 at end). The player launches Firefly through suspended bullseye targets while staying airborne; each destroyed target grants more Chi, so Firefly can be chained. Footage score ramp: 390 @00:10, 5,625 @00:32, 12,075 @01:05, 21,975 @01:37, 28,275 final @01:59. Cuts: Bronze 2,000, Silver 10,000, Gold 26,000, Plastic ~39,000 (39,375 triggers it; 45,000 was disproven). Rewards: Hero Cobra Style Gear (Silver), Hero Shaolin Master Gear (Gold), Lobster Legs (Plastic).
- **Ours (`main` @ `3b37c0a`):** Not implemented as a challenge. /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd has no mode, timer, target field, scoring or medal cuts for it; row greyed in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd. Only a 3-target Firefly tutorial lesson exists (/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd `FIREFLY` array / `&"firefly"` step) using `solo_targets.gd`, and Survival merely counts `_firefly_hits` for a stat. No Chi-per-target refill or hanging bullseye course.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 'Way of the Firefly' (https://www.youtube.com/watch?v=6sVX6rUR6i0&t=0s, &t=119s, score table); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.3 row 7 and 'Challenge 7' ('Each destroyed Target earns you more Chi', https://www.youtube.com/watch?v=uJ0tUckya2k&t=1780s); /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §2 reward rows (Hero Cobra/Shaolin gear, L

### GAP-131 [P0] Challenge 4 'Capture the Fish' (Master Fen, Whale Restaurant) is not playable
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** Reference Challenge menu row 3 (displayed as 'Challenge 4' on the unlock card). Master Fen hosts it on a Whale Restaurant / sunset-dock arena with a wicker basket on the left. 05:00 timer; plastic fish is grabbed (R1) and thrown into the basket; 'Score!' line pops on each capture; footage shows 1,000 at 00:20 and 2,009 at 00:41 (guide says 500 per fish plus hit points). AI henchmen defend and lone barrels clutter the throwing lane. Medal cuts (guide, partly inferred): Bronze ~3,000, Silver ~6,000, Gold 10,500, Plastic 13,500. Reward: Silver/Gold/Plastic outfit unlocks (Hip set); the HUD shows an unlock card 'Challenge 4: Bronze' with five lit Chi orbs and a progress strip (score 3001, timer 02:49).
- **Ours (`main` @ `3b37c0a`):** Not implemented. /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd declares `enum Mode { TUTORIAL, SURVIVAL, SHARPSHOOTER, ACROBATICS = 4 }`, so value 3 is skipped; `DURATIONS`, `CUTS`, `STAGES` and the `@export_enum` (line 27) have no Capture the Fish entry; `start_challenge()` returns early for any row not in `Mode.values()`. /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd lists it in `ROWS` but `_menu()` greys it (`tint := Color.WHITE if i in [0, 1, 2, 4] else Color("bba886")`). The multiplayer fish rules exist in /workspace/plastic-dojo-rebuild/main/game/scripts/modes/capture_the_fish_mode.gd (+ scenes/props/fish.tscn, scenes/modes/goal_basket.tscn) but are not wired into a solo scored challenge with AI defenders, 05:00 clock, medals or results.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 'Capture the Fish Challenge'; https://www.youtube.com/watch?v=LNPhuwhiZAw&t=20s and &t=41s (Score! 1,000 / 2,009; 04:59 opening timer); https://www.youtube.com/watch?v=uJ0tUckya2k (guide run); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.3 row 4 and 'Challenge 4'; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §6 and §8 (frame 21-challenge-hud.jpg, 'Challenge 4: Bron

### GAP-132 [P0] Tutorial Missing Five Core Master Bao Lessons (Throwing Pots, Grabbing Bao, Chi Callout, Pickups/Meditation, Swinging)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Master Bao's console Tutorial teaches the full move kit in sequence: (1) Basic Punch/Kick/Jump/Drop-through on 7 targets, (2) 'Throwing Items' — pick up ceramic pots with R1, aim with Left Stick, throw with Square to hit Master Bao 4 times (with explosion & 1x feedback), (3) Staff combat on 7 targets, (4) 'Grabbing Players' — grab Master Bao with R1 and throw him into the air twice, (5) 'Chi Power' HUD socket callout explaining melee/acrobatics Chi gain, (6) 'Health and Chi' + 'Meditation' — noodles heal, glowing Chi statue fills Chi, invert controller/Meditate to convert Chi to HP, (7) Lightning Ball on 5 targets, (8) Firefly on 3 targets, (9) Slam on Master Bao twice, and (10) Platform Grabbing & Swinging (hold R1 mid-air, swing with Left Stick, Triangle swing-kick, transfer platforms).
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd (line 10), STEPS := [&'move', &'jump', &'punch', &'kick', &'staff', &'lightning_ball', &'firefly', &'slam'] omits 5 major lessons completely: Throwing Items (4 pots at Master Bao), Grabbing Players (grab & throw Bao twice), Chi Power HUD callout, Health/Chi Pickups & Meditation (noodles, Chi statue, Meditate healing), and Platform Grabbing/Swinging. Players are also never taught Guard/Block during the tutorial.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §2 (YouTube 4FBm7_KmQbI 01:18-02:24); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md 'Tutorial and editor' (YouTube rACwTMDssIE 00:25-03:55); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 (4F.119, 4F.165, 4F.188, 4F.294, 4F.325, 4F.350).; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 'Other observed headings...' and 4F.294 table; /workspace/plastic-

### GAP-133 [P0] Challenge Medal Rewards, In-Game Unlock Toasts, Non-Medal Awards & Paginated Rewards Screen Disconnected/Missing
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** All 9 Challenge rows award Silver, Gold, and Plastic costume/figure unlocks (27 medal rewards total), plus All-Plastic unlocks Santiago Velasquez's bald head ('Kaito'), all rewards unlock Sackboy ('Puppet Master'), and gameplay feats trigger standalone awards ('Mover and Shaker', 'Bouncer', 'First Aid', 'Return to Sender', 'King by a Hair', 'Combo Meal', 'Bully', 'Fishy Billiards', 'Offside!', 'Room Clearer', 'Rag Doll Apprentice/Expert/Master'). Crossing any threshold immediately displays a yellow bottom-right unlock toast (21-challenge-hud.jpg), and the Character Editor Rewards screen (Square) paginates via L1/R1 across all rewards.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (_award) only plays Voices.award(medal) with no bottom-right unlock toast in solo_hud.gd and no connection to Character Editor locks. No reward/achievement tracking system exists anywhere in game/scripts/. In /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd (lines 25-29, 329-334, 587-603), REWARDS hardcodes only 6 static cards (Page 1: Tutorial + Challenge 2), REWARD_PARTS leaves Challenge 2 Gold/Plastic permanently locked ([]), and L1/R1 cannot paginate Page.REWARDS because change_category() exits immediately if page != Page.PARTS.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 (A_m6GoQq-tA 02:29 Lobster Feet, XWpCd-M4ljI 00:12 & 00:24 Rag Doll Apprentice/Expert); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (cOZJkHw1MEw 09:29, Reward banners table); /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md §1.2 & §3.2; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §5 & §8 (12-rewards.jpg, 21-challenge-hud.jpg).

### GAP-134 [P0] Challenge scores, medals and statistics are not persisted
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Menu shows saved best scores per row, accumulated Bronze/Silver/Gold/Plastic fists, and per-challenge statistics (Enemies Defeated, Lightning Ball Hits, Firefly Hits, three target sizes, Longest Combo, King Points) from earlier sessions; frame 13 shows saved values 11222, 13080, 10730, 22275, 8246, 3645, 2415, 7300. Results screen shows Highscore from the HDD save.
- **Ours (`main` @ `3b37c0a`):** `menu.records`, `menu.awards` and `menu.statistics` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd (`var records := {}` etc.) are plain in-memory dictionaries written by `_end()` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (line 149); there is no ConfigFile/user:// save anywhere in scripts/challenges (grep). Everything resets on relaunch, so `previous_best`, fists and stats never survive a session, contrary to PROGRESS.md's 'saved scores' claim.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §6 (frame 13-challenges.jpg, 'These values are saved progress'); /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §4; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/13-challenges.jpg

### GAP-135 [P0] Medal rewards do not unlock Character Editor parts; reward table covers 2 of 9 challenges
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Each challenge awards Silver/Gold/Plastic editor parts (27 total): e.g. Tutorial: Master Bao Action Figure / Fishing Garb / Finery; Survival: Blue Ninja Gear / Master Kaito Black Outfit / White Ninja Gear; King of the Hill Silver: Master Master Mei Action Figure; Cleaning Up: Master Sin Action Figure / Battle Armor / Lobster Torso; Acrobatics Plastic: Lobster Feet (shown in footage at 02:29), plus Lobster Claws/Legs/Torso/Head, Frog Suit/Helmet, Hero Cobra/Shaolin gear. Rewards page lists them; an award banner shows on completion; Santiago Velasquez bald head / Puppet Master after all Plastic.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd defines `REWARDS` for only two challenge columns (Tutorial and Challenge 2) and a static `REWARD_PARTS := [[0, 5], [1, 8], [1, 9], [0, 7], [], []]` (lines 28-33); `locked_heads` (line 75) is an @export that defaults to empty and is never fed from `solo_challenges.gd`. Medals earned in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd never touch the editor, and Acrobatics' 'Lobster Feet' Plastic reward, all Challenge 3-9 rewards and the Puppet Master reward are absent.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §2 reward table (27 verified rewards, 'Lobster has 5 separate Plastic parts'); https://www.youtube.com/watch?v=A_m6GoQq-tA&t=149s ('Lobster Feet' after Plastic); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=569s (Rewards page); /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 Acrobatics; /workspace/plastic-dojo-research-frames/stills/cOZJkHw1MEw

### GAP-136 [P0] Missing Multiplayer Select Character 4-Well Screen, Custom Slot Selection, Flexible Teams & Red/Blue Team Helmets
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** After Multiplayer Settings, the console game opens 'Select Character' (06-join.jpg, 07-ai.jpg, 08-ready.jpg): 4 side-by-side recessed yellow wells where all 4 players simultaneously browse preset fighters AND Custom 1-Custom 5 HDD slots, lock in with colored well flashes and fighting ready poses, open Triangle 'Dummy AI' setup (None/Easy/Medium/Hard per slot), and in Team mode assign flexible Red/Blue teams (2v2, 3v1, 2v1) visually indicated by matching Red or Blue helmets/hats on the 3D fighters (Helmet_01.dae / Helmet_02.dae).
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd (accept, lines 142-146), confirming Settings emits confirmed and launches directly into the match, completely bypassing any 4-well Select Character screen. There is no in-game UI to select fighter presets or Custom 1-5 slots for multiplayer (custom_slots is only exposed via CLI --custom= in main.gd line 153). In /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd (lines 173-176), Team mode only activates when player_count == 4, is hardcoded to [0, 1, 0, 1] (P1+P3 vs P2+P4—no 2v1, 3v1, or partner selection), and renders no Red/Blue helmets/hats on the 3D fighters (only small 'Red'/'Blue' HUD text in combat_hud.gd lines 215-220).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md §1A & §2 #6 (06-join.jpg, 07-ai.jpg, 08-ready.jpg); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §4 (cOZJkHw1MEw 00:43-00:49); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2 (GameFAQs #57271); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (teamIdentifier0_Mesh = Helmet_01.dae, teamIdentifier1_Mesh = Helmet_02.dae).

### GAP-137 [P0] Multiplayer Pickups/Pots Never Spawn in Human-Only Matches and Chi Statuettes Are Missing From Spawner
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** In all multiplayer modes, clay pots, gold pots, crates, staffs, nunchakus, shurikens, noodle bowls, and glowing Chi statuettes spawn periodically for all players regardless of whether bots are present (DeathMatch.xml defines potSpawnRateRandom=30, potSpawnRateEmpty=30, potSpawnRateHealth=30, potSpawnRateWeapon=30).
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd (lines 417-420), item spawning is gated behind 'if bot_seats:' (_pickups.tick(self, ticks)), so pure 2P-4P human couch matches spawn zero weapons, pots, crates, or health noodles. Furthermore, /workspace/plastic-dojo-rebuild/main/game/scripts/ai/bot_pickups.gd never spawns Chi statuettes (only village_stage.gd hangs one fixed charm), caps loose items at 2, and hardcodes gold_pot contents to shuriken instead of random Chi/health drops.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml (lines 38-41); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §4 (f7fM3VLyGVg 01:18-01:20 glowing Chi container, 1ueveCIqD-Q 00:43 clay pots, 4RphqKqOZOE 01:12 staff); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.3 Mode 1.

### GAP-138 [P0] Multiplayer Resets and Freezes Entire Arena on Every KO Instead of Continuous Individual Respawn
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Across all 4 multiplayer modes (Deathmatch, King of the Hill, Capture the Fish, Dodgeball), matches run continuously until time expires or score limit is reached. When one fighter's HP hits 0 or they ring out, ONLY that fighter respawns individually after ~3 seconds with full health and 1 Chi orb while all other players keep fighting, holding the Hill, carrying the Fish, or throwing the Dodgeball with no global freeze or round wipe.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd (lines 394-416), whenever ANY single fighter is KO'd, the match displays a 'KO' banner, halts every fighter's movement (for fighter in fighters: fighter.set_move(0.0)), freezes mode scoring via mode.tick(dt, _reset_delay > 0), and after _reset_delay calls _spawn_fighters(player_count) and mode.respawn()—wiping every player back to starting spawns, clearing KOTH hill ownership, and resetting the Fish or Dodgeball to origin on every single KO.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.1 (4RphqKqOZOE 00:33-00:46) & §3.4 (J9AukvdDzvQ 00:20-01:50); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §3 Health (4RphqKqOZOE 01:05-01:09); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §8 (4R.65-4R.69).

### GAP-139 [P0] No Persistence, Sequential Bronze Unlock Gating, or Custom 1* Loading in Solo Challenges
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Challenges unlock linearly: earning at least Bronze on a challenge unlocks the next row (locked rows stay dimmed/unplayable until unlocked, and crossing Bronze announces 'You unlocked the next challenge!'). Earned medals (Bronze/Silver/Gold/Plastic), highscores, and per-challenge statistics persist to HDD via a Saving Game flow, and Solo Challenges always load the player's Custom 1* ('*Challenge Character') HDD slot.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd (lines 15-17), records := {}, statistics := {}, and awards := {} are ephemeral in-memory dictionaries with zero ConfigFile or user:// persistence anywhere in game/scripts/challenges/. In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (_menu_input, start_challenge), all 4 implemented rows are unconditionally unlocked from first boot with no Bronze progression check. In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_arena.gd (setup, _spawn), _custom_parts is never loaded from user://character_editor.cfg, so solo challenges always spawn default outfits[0] instead of Custom 1*.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.1; /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md §1.1 (cOZJkHw1MEw 08:36, uJ0tUckya2k 01:50 & 25:41); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §5, §6 & §9 (10-slots.jpg, 13-challenges.jpg, 25-medal.jpg, 4F.405, cO.501).

### GAP-140 [P0] No unlock progression: every challenge row is selectable immediately
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Challenges unlock sequentially: earning at least Bronze on one challenge unlocks the next, and later rows appear grey/locked on a fresh save (frame 4F.411 shows all eight scores at 0 with later rows gray). 'Rag Doll Apprentice/Expert/Master' trophies depend on Bronze/Silver/Gold on all eight.
- **Ours (`main` @ `3b37c0a`):** `_menu_input()` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (line 343) cycles through every `Mode.values()` with no lock check and `start_challenge()` has no gating; the 'greyed' tint in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd `_menu()` (line 261) is hard-coded to rows that happen to be implemented (`i in [0, 1, 2, 4]`), not to saved progress. No Bronze-unlocks-next rule and no locked-row feedback sound/state.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.1 'Linear Progression' (Eurogamer p.2, Dan Carew); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §6 (4F.411/4F.413 locked rows); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §3 trophy rows 1-3

### GAP-141 [P1] Capture the Fish Missing Fishy Billiards, Fish-as-Weapon Combat, Allow Player In Basket Setting & Staring Forest/Ninja Hideout Baskets
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** In console Capture the Fish, shooting the loose Fish into the basket with a Lightning Ball registers as a valid goal ('Fishy Billiards'), the Fish can be thrown/swung as an improvised weapon against opponents, teammates can score 1-second alley-oop passes ('Offside!'), settings include 'Allow Player In Basket' (No/Yes), and all 6 CTF arenas have authored goal positions including Ninja Hideout's hanging net over the left cliff abyss and Staring Forest's basket.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/modes/capture_the_fish_mode.gd and /workspace/plastic-dojo-rebuild/main/game/scripts/physics/active_ragdoll_fighter.gd (_update_balls, lines 1445-1476), Lightning Balls only collide with WORLD and fighters—never applying impulse to or crediting the Fish (Fishy Billiards is impossible). Because fish.mode_managed = true in capture_the_fish_mode.gd line 42, /workspace/plastic-dojo-rebuild/main/game/scripts/props/weapon_prop.gd (lines 127, 155) disables fighter collision so the CTF fish cannot strike opponents. GOALS (lines 7-13) omits StaringForest and NinjaHideout (falling back to Vector3(0, 2, 0) mid-air instead of Ninja Hideout's left cliff net), no 1-second pass tracking exists, and mode_level_select.gd (_settings_count, line 114) omits 'Allow Player In Basket'.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2, §1.3 Mode 3 & §3.2 (Fishy Billiards, Offside!); /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md §2.2 (Ninja Hideout 15XpiA3d4AU, Whale Restaurant uyjtyOiMfTQ); /workspace/plastic-dojo-rebuild/main/research/09b-contradiction-audit.md §5.3.; /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md Mode 3 ('Lightning Ball Scoring', 'Alley-Oop / Team Passing', 'Fis

### GAP-142 [P1] In-challenge coaching messages and unlock/award notifications missing from the HUD
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** During play the solo HUD shows coaching lines ('Landing on your feet will Reset your Score multiplier' in Acrobatics; 'When your opponent lands your Score multiplier is Reset' in Juggling), a temporary 'Score!' line (Capture the Fish), an on-screen reward/trophy-style notification ('Rag Doll Apprentice - Earn Bronze on all challenges' at 00:12, 'Rag Doll Expert - Earn Silver on all challenges' at 00:24, Boxing Gloves reward, 'Lobster Feet' at 02:29) and a lower-right unlock card such as 'Challenge 4: Bronze' (displayed number != list position).
- **Ours (`main` @ `3b37c0a`):** `/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd` draws the score digits, a medal progress strip, timer, enemy bar and combo multiplier only. `_award()` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd plays `Voices.award(medal)` but shows no banner/card; results screen (`_results()`, HUD line 217) only prints 'You've earned the Fists of X!'. No coaching text, no 'Challenge N: <medal>' card, no reward-name banners, no trophy-style toast.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §8 'Solo challenge variant' (21-challenge-hud.jpg); /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md Kung Fu Juggling and Acrobatics sections (https://www.youtube.com/watch?v=XWpCd-M4ljI&t=12s/&t=24s, https://www.youtube.com/watch?v=A_m6GoQq-tA&t=121s/&t=149s); /workspace/plastic-dojo-research-frames/stills/XWpCd-M4ljI; /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 (6sVX6rUR6i0 

### GAP-143 [P1] Missing Host-Master Challenge Loading Briefings, Pre-Challenge Objective Cards, and Post-Challenge Statistics & Retry Screens
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Selecting any challenge shows a yellow sunburst loading card featuring the Host Master's circular portrait cutout (Bao, Kaito, Hip, Master Mei, Master Mei, Sin), title, narrative briefing (e.g., Sharpshooter's 'The Devil's Frisbee'), tip, and rotating yin-yang spinner, followed by an in-arena 'Challenge Objective' speech-pointer card before the timer starts. After completion, Results (25-medal.jpg) transitions to a dedicated Statistics panel (4F.1053) with an inline 4-well Rewards strip (cO.498) and Retry / Quit to Menu options.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (start_challenge, _end) jumps directly into gameplay with no loading/host briefing screen and no in-arena Challenge Objective speech card. After _end(), /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd (_results, lines 215-232) shows only Score/Highscore/Fist/bar and exits straight back to the Challenges menu on confirm—omitting the post-run Statistics screen, inline Rewards strip, and Retry button.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 Sharpshooter (4FBm7_KmQbI 11:20-11:26); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 & §9 (14-tutorial.jpg, 25-medal.jpg, 4F.424, 4F.1053, 4F.1182, cO.311, cO.498).; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 (14-tutorial.jpg, 15-speech.jpg, 4F.424, 4F.1182); https://www.youtube.com/watch?v=4FBm7_KmQbI&t=680s (Sharpshooter card); https://www.youtube.com/watch?v=uJ0tUckya2k&t=1541

### GAP-144 [P1] A single KO resets all fighters (round-style) instead of per-player respawn with infinite lives
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Rules: respawn takes ~3 s per defeated player in recorded Deathmatch with infinite lives (`playerLives 0`); other fighters keep fighting and health values persist ('fighters lose health and can return with replenished health').
- **Ours (`main` @ `3b37c0a`):** `_physics_process()` in /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd (lines ~357-375) waits `_reset_delay` (1.2 s default, 84 ticks in Dodgeball, 182 on Windmill DM) then calls `_spawn_fighters(player_count)` + `mode.respawn()` which frees and respawns every fighter, so in a 3-4 player match one KO refills everyone's health/Chi and cancels other fights. The code comment cites footage B 17056-17140 / M 6282-6464 (two-player), so the 4-player behaviour is unverified.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml (`playerLives`); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2 'Spawn & Invulnerability Rules'; /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.1 (https://www.youtube.com/watch?v=4RphqKqOZOE&t=33s-46s)

### GAP-145 [P1] Acrobatics ends on fall-out, has no coaching message, and scoring ramp is only partly matched
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Master Master Mei's Acrobatics (twin moonlit pagoda towers, 02:30). Score ramp 1,325 @00:13 -> 10,225 @00:40 -> 24,225 @01:21 -> 35,400 final = Plastic. 'Landing on your feet will Reset your Score multiplier' appears on screen (02:01). Touching the ground only resets the multiplier; the clock keeps running. Holding R1 in the air auto-latches onto platforms; Triangle swing-kick adds momentum. Gold needs ~x40 unbroken combo.
- **Ours (`main` @ `3b37c0a`):** `_acrobatics()` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (line 287) calls `_end()` as soon as `player.pelvis.global_position.y < -3`, immediately freezing the run, whereas the original (per guides) continues until the 02:30 clock expires. Award is `mini(1000, 25 * (1 + combo))` per grip (a comment-level estimate) rather than a visible ramp-fit; no on-screen coaching text; no Master Master Mei host.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 'Acrobatics - Challenge 5' (https://www.youtube.com/watch?v=A_m6GoQq-tA&t=13s, &t=40s, &t=81s, &t=121s, &t=149s); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md 'Challenge 5: Acrobatics' (Floor Touch Reset, Auto-Catch Drop-Through, Swing-Kick)

### GAP-146 [P1] Acrobatics Restricted to Two Alternating Decks With Instant-Fail Pit Death and Missing Coaching Banner
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** console Acrobatics (02:30, Ninja Hideout) has the player swing continuously across multiple staggered pagoda balconies, ledges, and an overhead rope while keeping feet off the ground to build ~x40+ combos, showing the coaching warning 'Landing on your feet will Reset your Score multiplier' and continuing through the 02:30 timer.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (_highlight_deck, _acrobatics, lines 259-290), only two platforms (UpperRight and UpperLeft on NinjaHideout, or UpperDeck/LowerDeck on Glade) are ever highlighted, ignoring lower balconies and overhead rope swinging. Falling below y < -3 immediately ends the entire challenge (_end()) instead of respawning/resetting combo, and no 'Landing on your feet will Reset your Score multiplier' coaching text is shown.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 Acrobatics (YouTube A_m6GoQq-tA 00:00-02:29, coaching message at 02:01); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §7 Jumping and swinging (A_m6GoQq-tA 00:00-00:20); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.4 Challenge 5.

### GAP-147 [P1] Deathmatch & ModeBase Attribution Bugs (Permanent 2P Self-KO Credit, 2s Knockdown-Only Ring-Out Window, No Combo Multipliers)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** In console Deathmatch, combat attacks display floating combo multipliers ('1x', '3x') and score live combat points (with Damage Scoring On: 1 pt/10 dmg + 3 pts/KO; Off: 1 pt/KO). Ring-out eliminations credit the attacker who launched the victim off-stage across a generous flight window (~6 s), while unprovoked self-KOs do not award free points.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/modes/mode_base.gd (lines 55, 146), 2-player matches permanently set _last_attacker[i] = 1 - i and never decay _credit_left ('if fighters.size() > 2:'), so a 1v1 self-inflicted fall always hands the opponent a KO point. In 3-4P matches (lines 67, 141), _credit_left decays after only 2.0 seconds and ring-out credit requires 'and fighters[i].knocked_down', failing to credit airborne knockbacks off cliffs. /workspace/plastic-dojo-rebuild/main/game/scripts/modes/deathmatch_mode.gd and combat_hud.gd have no combo multiplier tracking or floating '1x'/'3x' feedback.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.1 (4RphqKqOZOE 00:13-01:12, 1x/3x multipliers at 00:26 & 01:11); /workspace/plastic-dojo-rebuild/main/research/fidelity-spec-modes-challenges-hud.md (Party rules table: 6 s ring-out window, self-KO earns zero); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.3 Mode 1.

### GAP-148 [P1] Deathmatch default scoring is KO-only; footage shows points accruing from combat damage
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** In the four-player Deathmatch clip scores increase during successful exchanges while opponents remain alive; final totals 35 / 14 / 16 / 8 after about one minute with floating 1x and 3x combo multipliers. Research 02 documents 'Damage Scoring' as a setting (10 damage = 1 point, KO = 3).
- **Ours (`main` @ `3b37c0a`):** `damage_scoring := false` default in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd (line 61); /workspace/plastic-dojo-rebuild/main/game/scripts/modes/deathmatch_mode.gd awards only `+1` per KO unless the user toggles the setting, so default-settings matches rarely reach footage-like totals. The setting is exposed only for Deathmatch (`_settings_count()` returns 4 only there).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.1 Deathmatch ('Scoring: Scores increase during successful combat', verified scoreboard); https://www.youtube.com/watch?v=4RphqKqOZOE&t=13s, &t=26s, &t=72s; /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md Mode 1 'Scoring & Point Values'

### GAP-149 [P1] Dodgeball Missing Multi-Kill Piercing (Up to 3 KOs), Flaming-Ball VFX & Self-Hit Score Deduction
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** In console Dodgeball, throwing the glowing blue chi ball causes it to catch fire ('flaming ball') and rip through multiple fighters—capable of instant-KOing up to 3 opponents with a single throw. Recorded 4P Dodgeball gameplay also shows scores dropping in 5-point increments (e.g., P4 drops from 10 to 5).
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/modes/dodgeball_mode.gd (lines 63-67), in_flight() sets thrower = -1 and returns immediately after the very first fighter hit, making multi-kills (2-3 KOs per throw) impossible. In /workspace/plastic-dojo-rebuild/main/game/scripts/modes/dodgeball.gd (lines 1-19), the armed ball only displays a cyan glow strip (Color('5eeaff')) rather than catching fire. On self-hit, knockout() (lines 70-72) only skips awarding points instead of deducting points.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.4 (YouTube J9AukvdDzvQ 00:00-01:50, P4 drops 10->5 at 01:00-01:10); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.3 Mode 4 (Dan Carew Review, VideoGamer).

### GAP-150 [P1] King of the Hill Missing Staring Forest & Ninja Hideout Hill Placements, Armed/Universal Free Pose & Floating Multiplier Popups
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** console King of the Hill has authored hill zones on Staring Forest (central suspended cage bridge in front of the stone face) and Ninja Hideout (projecting left balcony of the right pagoda). Free Pose (hold L2 or R2 + sticks) works in all modes and even while holding items or charged Lightning Balls, accelerating KOTH scoring with floating pink-gold '2x'/'3x' multiplier popups near fighters.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/modes/king_of_the_hill_mode.gd (DECKS, lines 6-12), StaringForest and NinjaHideout are omitted (falling back to Vector3(0, 0, 3) on the floor instead of the hanging cage / pagoda balcony). In /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd (_pose_input, lines 515-522), Free Pose is hard-disabled outside KOTH ('if mode_name != "King of the Hill": return') and blocked whenever fighter.action != &'' (cannot Free Pose while holding a charged Lightning Ball). In /workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd, zero floating '2x'/'3x' multiplier popups are drawn in multiplayer.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md §2.2 (Staring Forest ItGUEhym2Q0, Ninja Hideout qrnCbBZ-pWc 30:30); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.3 Mode 2; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §8 (20-hill.jpg); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.2 (1ueveCIqD-Q 00:09-00:43).

### GAP-151 [P1] Missing Multiplayer Loading/Rules Card, Per-Fighter Camera Introductions, Automatic Finished Scoreboard & Detailed Stats
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Before multiplayer matches, console shows a Loading/Rules card (09-deathmatch.jpg, 5b.275) with mode pictogram, rule summary, miniature Master Bao tip (e.g., Meditation upside-down card), and yin-yang spinner, followed by sequential ~2 s camera close-ups introducing each player ('Player 1'..'Player 4') before pulling back for 'Go!'. After 'WINNER!' (with 'Score Limit Reached' ribbon when triggered by score cap), the game automatically advances to the 'Finished' scoreboard (24-finished.jpg) featuring mini Master Bao, winner crown, sorted scores, and 'Triangle Details' opening per-player combat stats (KOs, hits, etc.) before 'Rematch / Quit to Menu'.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/main.gd (_start_match) and glade_match.gd launch straight into the arena with no loading/rules/tip card and no sequential per-fighter camera introductions. /workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd (_draw_result) never draws a 'Score Limit Reached' ribbon, and /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd (_draw_details, lines 274-290) never opens 'Finished' automatically, omits mini Master Bao and the winner crown, and has no detailed per-player combat statistics screen behind Details.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §3, §8 & §9 (09-deathmatch.jpg, 17-go.jpg, 23-winner.jpg, 24-finished.jpg, cO.63-cO.69, 5b.266, 5b.275); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §4-5 & §8 (4RphqKqOZOE 00:02-00:12, gZvqGoZZ3Ys 02:58-03:06); /workspace/plastic-dojo-rebuild/main/research/09b-contradiction-audit.md §3.8 (uJ0tUckya2k 46:30).

### GAP-152 [P1] Multiplayer Settings & Stage/Mode Matrix Mismatches (Unscaled Score Limits, Missing 1:00/1:30 Timers, Disabled Combinations Unlocked)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Observed console match durations include 01:00 (Deathmatch), 01:30 (KOTH), 02:00 (CTF), 03:00 (Deathmatch default), and 04:00 (Dodgeball), with mode-appropriate score limits. The Multiplayer menu enforces the official 27-combination stage/mode availability matrix (Glade: no CTF; Village: no KOTH; City Park: DM & KOTH only; Ninja Hideout: no Dodgeball).
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd (lines 29, 55) hardcodes a single SCORE_LIMITS := [0, 1, 2, 3, 4, 5, 10] and time_limits := [180, 240, 300, 900, 120] for every mode—missing 01:00 (60 s) and 01:30 (90 s), and making Score Limits 1-5 end CTF/Dodgeball on the very first score and limit 10 end KOTH in 2-5 seconds. Meanwhile, /workspace/plastic-dojo-rebuild/main/game/scenes/main.tscn (line 10) sets all_modes_on_merged_stages = true and /workspace/plastic-dojo-rebuild/main/game/scripts/ui/quick_match.gd (line 66) skips Menu.is_mode_available(), allowing players to launch the 5 disabled stage/mode combinations onto unauthored fallback hill/basket positions.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §1 (4RphqKqOZOE 00:13, 1ueveCIqD-Q 00:00, f7fM3VLyGVg 00:00, J9AukvdDzvQ 00:00); /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md §2.1-2.2; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §3 (05-settings.jpg).

### GAP-153 [P1] No periodic pot spawner (random/empty/health/weapon pots every 30 s) in matches
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** GameModes/DeathMatch.xml defines timers: `potSpawnRateRandom`, `potSpawnRateEmpty`, `potSpawnRateHealth`, `potSpawnRateWeapon` = 30 s each (0 = disabled), so pots with random effects, nothing, health items and weapons respawn during a match. Reviews describe crates/pots dropping periodically.
- **Ours (`main` @ `3b37c0a`):** grep finds no timed spawner in /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd, scripts/modes/*.gd or scripts/props/weapon_prop.gd. Props are placed statically per stage; `scripts/ai/bot_pickups.gd` only tells bots where props are. After a pot is smashed it is not re-supplied on a 30 s cadence.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml (`<gamesettings id="objects">`); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md Mode 1 'Items & Combat Sandbox'

### GAP-154 [P1] Pause Menu Missing Moves Combo List, Chi Power Moves Page, Record Option, Aborted Scoreboard & Keyboard Pause Support
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** In-match 'Pause/Options' (22-pause.jpg) offers Resume, Controls, Record, and End Session. Controls paginates via L1/R1 across 3 pages: Main Controls, 'Moves' (the 6 martial-arts combos: Plastic Fist, Plastic Ram, Back Kick, Lob Kick, Side Kick, Uppercut), and 'Chi Power Moves' (Slam, Firefly, Lightning Ball, Meditation). Ending a multiplayer session early displays an 'Aborted' results table (5b.265).
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd (line 8) uses PAUSE_CHOICES := ['Resume', 'Main Controls', 'Controller Settings', 'Quit to Menu']—omitting Record and exiting directly without an 'Aborted' scoreboard. /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_settings.gd (_draw_controls, _moves, lines 155-185) has only 2 pages (_page = 1 - _page), omits the 6 combo strings and the entire 'Chi Power Moves' page (multiplayer _moves() does not list Firefly, Lightning Ball, or Meditation at all). Additionally, /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd (lines 545-549) immediately calls _finish() and aborts the match whenever a keyboard user presses the pause action (Esc) instead of opening the pause menu.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §9 (22-pause.jpg, 4F.1407, 5b.265); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md 'Controls' & 'Pause, ties and return choices' (it7-a3GOkp0 01:58-02:08, kPavuP6a23Q 11:15).

### GAP-155 [P1] Sharpshooter Blocks Rapid Successive Shuriken Throws and Uses Flat Discs Instead of Barrel Targets
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** console Sharpshooter (03:00, Staring Forest) gives the player a limitless supply of shurikens aimed with the Left Stick and thrown rapidly in quick succession ('faster tap gives rapid fire') at randomly spawning wooden barrel targets that shrink over time for higher point values; any missed throw resets the combo multiplier.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (lines 44, 224-255, 294), only a single shuriken projectile (_shot) may exist at a time ('and not _shot'), preventing rapid successive throws until the previous star hits or flies off-screen. Targets spawned via /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_targets.gd (place) are flat painted bullseye discs rather than wooden barrels.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 Sharpshooter (YouTube 4FBm7_KmQbI 11:20-11:26 'multiple throws in quick succession'); /workspace/plastic-dojo-rebuild/main/research/09b-contradiction-audit.md §3.4 (TRsC68yMN78 07:10, uJ0tUckya2k 10:35); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.4 Challenge 3.

### GAP-156 [P1] Survival Challenge Stubbed to Single 1v1 Respawning Opponent Without Multi-Enemy Waves, AI Variety, or Gold Pots
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** console Survival on City Park (10:00) pits the player against simultaneous multi-enemy escalating waves with varied AI archetypes (including tougher fighters who Meditate to heal and grab weapons) alongside spawning gold pots that shatter for damage and drop Chi/health pickups.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (_spawn_enemy, _survival, lines 198-221) and /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_arena.gd (replace_enemy, lines 107-118), Survival only ever spawns one single opponent (outfits[1]) at a time at a fixed difficulty (bot_difficulty[1] = 1) with a 1.5 s respawn delay. There are no simultaneous multi-enemy waves, no escalating difficulty or healing AI archetypes, and zero gold pots or pickups (_pickups is never ticked in solo_arena.gd).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 Survival (YouTube b1Yoawu3YB0 00:00-01:03 'fighting multiple opponents'); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.4 Challenge 2.

### GAP-157 [P1] Survival is a single sequential sparring partner, not multiple simultaneous opponents with AI behaviours
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Master Kaito's Survival on the dark City Park courtyard (04:38 -> 03:35 clip, 14,119 -> 17,557 score) throws multiple opponents at the player; guide notes tougher female AI fighters meditate to heal and pick up weapons, gold pots drop Chi/health, and a high platform + upward Firefly + Meditation lets the player heal out of reach. Per-KO score escalates (~438 -> ~833 per KO to reach 1,750 -> 20,000). Menu stats: Enemies Defeated, Lightning Ball Hits, Firefly Hits. Bonus jump 14,328 -> 17,542 within ~6 s seen in footage.
- **Ours (`main` @ `3b37c0a`):** `_survival()` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (line 204) keeps exactly one enemy: `_spawn_enemy()` -> `arena.replace_enemy()` pops the previous fighter and spawns a fresh one 1.5 s after each KO (`_respawn = 1.5`); score per KO is `150 + 50 * defeats` (a code-comment estimate). No concurrent enemies, no meditate/weapon-grab AI profile, no gold-pot Chi/health drops, no big bonus events. Plastic cut (20,000) and Bronze (1,500) are guide/inferred values.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 'Survival' (https://www.youtube.com/watch?v=b1Yoawu3YB0&t=0s, &t=46s-52s, &t=63s); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md 'Challenge 2: Survival' (Gold Pots, AI archetype, High-Altitude Safe Meditation) and §2.3 row 2; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md Master Kaito row (https://www.youtube.com/watch?v=uJ0tUckya2k&t=309s)

### GAP-158 [P1] Tutorial lacks the 'Throwing Items' lesson (pick up 4 pots, throw at Master Bao)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** After 'Kung Fu Lessons' (punch/kick to destroy 7 targets) comes a 'Throwing Items' card: R1 picks up an object, left stick aims, Square throws; objective 'Throw 4 pots at Master Bao'. Pots break with an explosion effect and a '1x' counter appears over the hit. The card has a pictogram with an arrow (4F.119).
- **Ours (`main` @ `3b37c0a`):** `STEPS` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd (line 10) is `[move, jump, punch, kick, staff, lightning_ball, firefly, slam]` - no pots lesson, no pot props placed in the tutorial scene, and no counter of pots thrown. `INSTRUCTIONS[4]` jumps straight to the staff pickup.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §2 Step 3 (https://www.youtube.com/watch?v=4FBm7_KmQbI&t=120s and &t=132s); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 (4F.119 Throwing Items pictogram); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md 'Challenge 1: Tutorial' ('picking up/throwing pots')

### GAP-159 [P1] Tutorial Missing Welcome Card, Mid-Lesson Bronze/Silver Awards, Illustrated Cards, Platform Drop-Through Check & Retry Flow
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** The console Tutorial opens with a Welcome speech card ('Welcome to Plastic Dojo™. Let's spend a few minutes learning the moves.' with illustrated target/debris art on rays), combines directional punch/kick/jump/drop-through on one Kung Fu Lessons card, uses raspberry/white/cyan pictograms and a Chi-socket pointer on subsequent cards, awards Bronze mid-lesson ('You unlocked the next challenge!') and Silver after Meditation (Master Bao Action Figure) before Gold/Plastic on completion, and ends with a completion card directing to Pause -> Controls plus Retry / Quit to Menu.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd skips the Welcome card (starting immediately on 'Move left or right.'), splits basic movement into 4 text-only cards without validating platform drop-through, grants no Bronze or Silver mid-tutorial milestones (jumping straight to medal = 4 Plastic on line 325), omits the completion instruction card and Retry choice, and /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd (_lesson, lines 199-212) renders plain text with zero pictograms or HUD socket pointers.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §2 (YouTube 4FBm7_KmQbI 01:18-01:54); /workspace/plastic-dojo-rebuild/main/research/09b-contradiction-audit.md §2.7 (gnp8Zw_X3B8 01:50 & 02:48); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (rACwTMDssIE 03:48-03:59); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 (15-speech.jpg, 16-lessons.jpg, 4F.119, 4F.294).

### GAP-160 [P1] Tutorial Staff Lesson Is Stubbed to Pickup Only (No Right-Stick Swinging or 7 Targets)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** In the console Tutorial 'Staff' lesson, after picking up the staff the player is taught to swing it in 360 degrees with the Right Analog Stick and destroy 7 targets.
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd (lines 19, 315-318, 405-411), the staff step spawns a non-WeaponProp visual node (targets.prop('staff')), instructs only 'Move next to the staff. / Pick it up.', fakes holding it via position assignment (staff.global_position = tip + Vector3.BACK * .15), and immediately completes the lesson on pickup without spawning targets or teaching Right-Stick weapon swinging.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md 'Tutorial and editor' (YouTube rACwTMDssIE 01:09 'Attack with the staff using the right stick. Break seven targets.'); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 (4F.165).

### GAP-161 [P2] Tutorial teaches button substitutes for SIXAXIS moves; no motion prompts for Slam, Lightning Ball and Meditate
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** Slam, Lightning Ball (shake to charge), Firefly (hold attack + directional jolt) and Meditation (flip the controller) are SIXAXIS moves taught in the tutorial and required by the 'Mover and Shaker' trophy; instruction cards show motion-sensor pictograms.
- **Ours (`main` @ `3b37c0a`):** Cards in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd (`INSTRUCTIONS[5]` 'Hold to charge', `INSTRUCTIONS[7]` `[&"solo_slam", "Slam while on the ground."]`) reference button actions only; there is no motion/shake pictogram, no 'shake to charge' wording and no Meditate prompt. (Motion-control support itself is outside this area but the lesson copy diverges.)
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md trophy table row 5 'Mover and Shaker' and 'Challenge 1'; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §7 (controller-part illustrations); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md 'Tutorial and editor' (rACwTMDssIE 02:14-03:07, uJ0tUckya2k 26:00, 29:43); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §8 (gZvqGoZZ3Ys 02:58-03:06).

### GAP-162 [P2] AI Setup Difficulty Names, Forced 4-Player Fill in Couch Players Lobby & Capture the Fish Bot Policy Divergence
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** console 'AI Setup' (07-ai.jpg) assigns each unoccupied slot (P2-P4) from exactly 4 choices: None (empty slot, allowing 2P or 3P matches), Easy, Medium, Hard. Additionally, console Capture the Fish multiplayer explicitly disallows AI bots ('AI IS NOT AVAILABLE IN THIS GAME MODE!').
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ai/bot_profiles.gd (line 5) defines NAMES := ['Easy', 'Normal', 'Hard', 'Expert', 'Master Bao']—renaming Medium to Normal, adding non-console tiers, and omitting 'None'. Consequently, in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_menu.gd (_party_input) and /workspace/plastic-dojo-rebuild/main/game/scripts/ui/title_screen_flow.gd (lines 105, 114: party = true; menu.player_count = 4 if party else ...), opening the couch Players lobby forces all 4 seats occupied with CPU bots and offers no way to leave P3/P4 empty for a 2P or 3P match. Meanwhile, /workspace/plastic-dojo-rebuild/main/game/scripts/ai/bot_fish.gd enables bots in multiplayer Capture the Fish contrary to console.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09b-contradiction-audit.md §2.4 & §3.9 (cOZJkHw1MEw 00:48, uJ0tUckya2k 59:50); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §4 (07-ai.jpg).

### GAP-163 [P2] Capture the Fish multiplayer supports CPU bots although reference excludes them
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Capture the Fish does NOT support CPU bots in multiplayer (the solo Capture the Fish challenge has AI defenders instead).
- **Ours (`main` @ `3b37c0a`):** PROGRESS.md 'P1 party modes' and /workspace/plastic-dojo-rebuild/main/game/scripts/ai/bot_fish.gd / bot_pickups.gd implement fish-chasing bots in all four modes; the AI Setup card does not disable bots when mode = Capture the Fish.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2 'AI Bots & Difficulty Tiers' and Mode 3 'Players & Bot Restriction' (09b §3.9)

### GAP-164 [P2] Challenge select screen lacks Ranking Board / online prompts and per-challenge stat sets beyond three rows
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Challenge select (13-challenges.jpg) shows a 'Triangle Ranking Board, Circle Back, Cross Select' prompt row on challenge rows, a Connect Online / EULA / PSN dialog (4F.418), the left stat inset with 'Enemies Defeated / Lightning Ball Hits / Firefly Hits' (Survival), three target sizes + Longest Combo (Sharpshooter), and 'King Points' for King of the Hill. Tutorial row shows no score but all four fists.
- **Ours (`main` @ `3b37c0a`):** `_menu()` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd (line 235) draws only `Prompts.draw(self, pads, &"select", ...)` - no Ranking Board prompt or online dialog (acceptable to stub offline, but undocumented). `menu.statistics` is filled for Survival, Sharpshooter and Acrobatics only (`_end()`), so Capture the Fish, King of the Hill (King Points), Way of the Firefly, Cleaning Up and Juggling show an empty inset.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §6 (rows 4F.1174, 4F.413, 4F.645, 4F.418, frame 13-challenges.jpg)

### GAP-165 [P2] Dodgeball: scoring attribution (+5 ball KO / +1 normal KO) and wall-rebound lethality are inferred
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Scores rise in +5 steps with occasional +1 steps (25 @00:30, 40 @00:40, 45 @01:00, 70 @01:50); the blue ball catches fire when thrown, one throw can pierce up to 3 fighters, Circle-block deflects it (Bouncer award), mid-air catch and rebound self-KO are unknown.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/modes/dodgeball_mode.gd hard-codes `BALL_POINTS := 5` for a ball KO and `+1` otherwise and implements guard redirect and multi-sweep; code comments say attribution is inferred. No flaming-ball VFX state beyond the trail in scenes/modes/dodgeball.tscn/`dodgeball.gd` (`armed` glow), no 'Bouncer' award.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.4 and score table (https://www.youtube.com/watch?v=J9AukvdDzvQ&t=30s, &t=40s, &t=60s, &t=110s); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md Mode 4 (flaming ball, up to 3 kills, Block/Deflect)

### GAP-166 [P2] King of the Hill rates are estimates and the 90 s default preset is missing
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Footage: 01:30 default clock (01:29 shown immediately), about +1 point per second of hill control (Player 2 reaches 7 within ~9 s), gold crown on the HUD leader distinct from the cyan hill crown, hill strip colour tracks holder.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/modes/king_of_the_hill_mode.gd uses `points_per_second := 2.0` (5.0 on City Park) and `pose_multiplier := 2.0`, both labelled estimates (09b §3.7); `time_limits` in mode_level_select.gd has 180/240/300/900/120 and no 90 s preset, so the observed 1:30 KotH match is not reproducible from the menu.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §1 Match settings and §3.2 (https://www.youtube.com/watch?v=1ueveCIqD-Q&t=0s/&t=9s/&t=34s); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md Mode 2 (40-80 pts/s in solo challenge)

### GAP-167 [P2] Main Menu Omits Direct TUTORIAL Entry; Challenges Menu Has Wrong Prompt Copy, Static Vignette & No Ranking Board Prompt
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** The console Main Menu lists 5 items: MULTIPLAYER, CHALLENGES, TUTORIAL (direct launch without entering Challenges), CHARACTER EDITOR, OPTIONS (with Settings, Controls, Credits, Rewards). The Challenges screen header reads 'Start any available Challenge of your choice:', and the footer includes 'Triangle Ranking Board' alongside Back/Select.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/ui/title_screen.gd (line 12) defines CHOICES := ['QUICK MATCH', 'PLAYERS', 'MULTIPLAYER', 'CHALLENGES', 'CHARACTER EDITOR', 'SETTINGS'], omitting the direct TUTORIAL entry and Credits/Rewards under Options. In /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd (lines 242, 270), the header reads 'Choose a challenge', the Ranking Board footer prompt is missing, and /workspace/plastic-dojo-rebuild/main/game/scenes/challenges/solo_challenges.tscn uses one static 3-figure vignette instead of updating per challenge/host.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §2 & §6 (02-menu.jpg, 13-challenges.jpg, 4F.1174); /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (cOZJkHw1MEw 00:12, it7-a3GOkp0 01:56, uJ0tUckya2k 04:38-04:42).

### GAP-168 [P2] Match defaults and rule parameters from the game-mode XML are not mirrored (lives, team damage, max time/score)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** DeathMatch.xml: `matchMaxTime` 600 s (0 = infinite), `matchMaxScore` 600 (0 = infinite), `teamDamageFactor` 0.0, `playerHealth` 100, `playerLives` 0 (infinite respawns), gravity (0, -180, 0), solver `SOLVER_TYPE_4ITERATIONS_MEDIUM`.
- **Ours (`main` @ `3b37c0a`):** Rules are set from the card in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd: `time_limits := [180, 240, 300, 900, 120]`, `SCORE_LIMITS := [0, 1, 2, 3, 4, 5, 10]`, default `score_limit = 0`; there is no concept of lives, and the score-limit scale (<= 10) is nowhere near 600 damage-point scoring. Friendly damage is blocked outright in `active_ragdoll_fighter.gd` (lines ~1242, 1545) instead of using a factor.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml; /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2 (Match Duration & Score Limit Options)

### GAP-169 [P2] Medal threshold confidence: several cuts are inferred, and only 3 of 8 scored challenges have any cuts
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** All eight scored challenges carry four cut scores (Bronze/Silver/Gold/Plastic) and a progress strip with four fists that fill during play; footage only confirms a few endpoints (Acrobatics Plastic <= 35,400; Way of the Firefly Plastic triggered by 39,375).
- **Ours (`main` @ `3b37c0a`):** `CUTS` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd (lines 12-16) covers only Survival (1,500/5,000/12,500/20,000 - Bronze inferred, Plastic guide-only), Sharpshooter and Acrobatics; the remaining five scored rows have no cuts at all. No second-source verification of Survival Bronze/Plastic or Acrobatics Plastic has been done (`game/tests/solo_challenges_test.gd` just asserts the current numbers).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §4 Medal thresholds ('No exact numerical medal requirement was legible'); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §2.3 daggers and Gaps §'Second-Source Confirmation'; /workspace/plastic-dojo-rebuild/main/research/09b-contradiction-audit.md §2.6

### GAP-170 [P2] Multiplayer HUD & Mode Presentation Polish (Tied-Leader Crowns, TIE! Ribbon, KOTH Crown Emblem & Countdown Urgency)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** On a tied multiplayer finish, console displays a TIE! ribbon above Rematch/Quit (n7.3200) and awards a gold crown to EVERY tied leader on the Finished scoreboard (uJ0tUckya2k 01:10:46-01:10:55). In King of the Hill, a glowing cyan crown marks the hill above an illuminated blue-purple strip (1ueveCIqD-Q 00:09).
- **Ours (`main` @ `3b37c0a`):** In /workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd (lines 140-149), an FFA tie for 1st clears leader to -1 (drawing zero crowns), and _draw_result() draws plain 'TIE!' text without the orange ribbon or spotlight framing. In /workspace/plastic-dojo-rebuild/main/game/scripts/modes/hill_zone.gd (lines 11-21), the floating hill emblem is built as a procedural sphere-and-knuckle fist rather than a crown, and combat_hud.gd blinks the timer under 8 s without a red warning color shift or final-countdown ticks.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09a-cua-primary-source-verification.md (uJ0tUckya2k 01:10:46-01:10:55); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §9 (n7.3200, 24-finished.jpg); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.2 & §4 (1ueveCIqD-Q 00:09-00:43).

### GAP-171 [P2] Per-mode default time limits are not applied (KotH 1:30, Dodgeball 4:00, Deathmatch ~1:00-3:00)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Observed durations: Deathmatch about 1 minute of play after intros (default 03:00 shown on the settings card), King of the Hill 1:30, Capture the Fish >= 1:50, Dodgeball 4:00 (03:59 on screen at start).
- **Ours (`main` @ `3b37c0a`):** `time_index := 0` (180 s) applies to every mode in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/mode_level_select.gd (line 62); changing mode does not preselect that mode's observed preset, so Dodgeball starts at 3:00 and KotH at 3:00.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §1 'Match settings' table (https://www.youtube.com/watch?v=1ueveCIqD-Q&t=0s, https://www.youtube.com/watch?v=J9AukvdDzvQ&t=0s, https://www.youtube.com/watch?v=f7fM3VLyGVg&t=0s)

### GAP-172 [P2] Sharpshooter scoring/target-shrink schedule is estimated, and Chi-per-target and barrel/bullseye variants are missing
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Master Bao's Sharpshooter (Staring Forest, 03:00): unlimited shuriken ('the Devil's Frisbee') aimed with the left stick and thrown with Square; a miss resets the multiplier; targets shrink over time and smaller ones score more; 'each destroyed target earns you more Chi'. Cuts 5,000/15,000/30,000/40,000 (verified).
- **Ours (`main` @ `3b37c0a`):** Implemented in `_sharpshooter()` (/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd line 226) with cuts matching the guide, but code comments state the scatter phase, size changes (`size_index := clampi(floori((180 - seconds_left) / 60), 0, 2)`) and size bonuses (`+ size_index * 50`) are estimates; `OPENING_POINTS` is a fit to one capture only. No Chi gain per target destroyed and the player's Chi row is not used. The shuriken is a straight `_velocity` line with no gravity/arc and no throw-count 'rapid succession' coaching text.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 'Sharpshooter' (https://www.youtube.com/watch?v=4FBm7_KmQbI&t=680s loading card); /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md 'Challenge 3: Sharpshooter' (Strict Combo Multiplier Reset; Shrinking Targets; 03:00)

### GAP-173 [P2] Solo Challenge HUD & Results Polish (1-Enemy Health Bar Cap, Missing Score! Flash, Overlapping Results Fists & Unlock Line)
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** In console Solo Challenges, scoring flashes a yellow 'Score!' callout beneath P1's Chi orbs (21-challenge-hud.jpg), multiple simultaneous enemies each get an overhead red health strip (4F.1311), and the Results panel (25-medal.jpg) displays the earned fist over golden rays, 'You unlocked the next challenge!' on first Bronze, and Bronze/Silver/Gold/Plastic fist markers seated above tick marks on the progress bar.
- **Ours (`main` @ `3b37c0a`):** /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd (_enemy_bar, lines 120-124) hardcodes a single enemy marker (_markers.has(2)) instead of iterating active enemies, omits the top-left 'Score!' flash under P1's Chi orbs, and in _results() (lines 215-232) draws the earned fist without radial rays, draws progress-bar fists overlapping the middle of the 17 px track (y + 8) rather than above ticks, and omits the 'You unlocked the next challenge!' line.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §8 & §9 (21-challenge-hud.jpg, 4F.1311, 25-medal.jpg).

### GAP-174 [P2] Team rules limited to Red/Blue toggle: no 2v2/3v1 lobby assignment or team-colored hat setup
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Team play (2v2, 3v1, humans vs CPU) is chosen by assigning matching red or blue hats; team scores display top-left red / top-right blue; secret trophy 'Bully' relies on a teammate holding an opponent while another KOs.
- **Ours (`main` @ `3b37c0a`):** The settings card only has a boolean `team := false` (mode_level_select.gd line 58) and `teams: Array[int]` is derived in the match; there is no per-seat team picker or 3v1 split, and the 'Bully'/'Room Clearer' style team awards are not tracked.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2 'Player Count & Teams' and trophy rows 'Bully', 'Offside!', 'Room Clearer'; /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §2 'HUD and team options' ([Uncertain] team menu)

### GAP-175 [P2] Tie handling: ours declares TIE!; reference sudden-death/overtime rule is unverified and unimplemented
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Research flags tiebreaker / sudden-death behaviour at identical scores as unknown; reference results show 'WINNER!' spotlight with reason banner (Score Limit Reached / Time Up) and Rematch/Menu prompts.
- **Ours (`main` @ `3b37c0a`):** `_resolve()` in /workspace/plastic-dojo-rebuild/main/game/scripts/modes/mode_base.gd clears winners when scores tie and `show_result(0)` in scripts/ui/combat_hud.gd (line 287) prints 'TIE!' for 3 s before returning to selection. No overtime or sudden death exists; whether the 'reason banner' (Time Up vs Score Limit) is displayed was not confirmed.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/02-modes-challenges-progression.md §1.2 'Sudden Death / Tiebreaker Rules' [Unknown]; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md (frames 23-winner.jpg, 24-finished.jpg); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.1 (https://www.youtube.com/watch?v=4RphqKqOZOE&t=72s)

### GAP-176 [P2] Tutorial completion immediately auto-awards Plastic; no staged Silver/Gold/Plastic reward banners
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Finishing the Tutorial awards the tiered rewards Master Bao Action Figure (Silver), Master Bao Fishing Garb (Gold) and Master Bao's Finery (Plastic) and the menu row shows four glossy fists with no numeric score. Banners name each reward as it is earned.
- **Ours (`main` @ `3b37c0a`):** `tutorial.completed.connect(func() -> void: menu.awards[Mode.TUTORIAL] = Medal.PLASTIC)` (/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_challenges.gd line 105) sets all four fists in one step and the `complete` step in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd `_next()` just shows the generic results panel (`hud.results = true`) without reward names.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md §6 (frame 13: Tutorial 'shows all four glossy fists'); /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md §2 (Tutorial Silver/Gold/Plastic rewards); https://www.youtube.com/watch?v=cOZJkHw1MEw&t=569s

### GAP-177 [P2] Tutorial lacks the 'Welcome to Plastic Dojo' opening card and the SELECT-to-reopen hint
- **Area:** Area 4: Challenges, Tutorial & Game Modes
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** First card reads 'Welcome to Plastic Dojo. Let's spend a few minutes learning the moves.' and explains that pressing SELECT reopens the last instruction screen; X confirms. The next card 'Kung Fu Lessons' combines aim/punch/kick/jump/drop-through and the single objective 'PUNCH and KICK to destroy 7 targets' (target dummies + bullseyes on wooden platforms).
- **Ours (`main` @ `3b37c0a`):** `INSTRUCTIONS[0]` in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_tutorial.gd opens directly with 'Move left or right.' and a 'Review the last lesson' prompt. The 7-target objective is split into four separate cards (move, jump, punch target #1, kick target, 'Punch or kick the rest'); the wording 'destroy 7 targets' never appears. The tutorial arena is Glade with only floating disc targets (`BASIC` array), not hanging dummies plus bullseyes on tree platforms.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §2 Steps 1-2 (https://www.youtube.com/watch?v=4FBm7_KmQbI&t=78s and &t=90s, &t=102s); /workspace/plastic-dojo-research-frames/stills/4FBm7_KmQbI

## Area 5: In-Match HUD, Pause, Record/Replay & Results (44 items)

### GAP-178 [P0] Missing individual pre-match player camera introductions and intro HUD prompt
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Before the Go! burst the camera cuts to each fighter in turn (~2 s each, ~8 s for four players, 4RphqKqOZOE 00:02-00:10; ui_camera_physics.md section 5 'Player introductions') with a large 'Player N' label low-centre below the figure (cO.63 469,529,147x57) and a rear-view controller graphic with stick icons low-left (cO.63 2,592,338x118). The top strip persists during the intro and the wide shot returns at 00:10-00:12.
- **Ours (`main` @ `3b37c0a`):** GladeMatch calls camera.frame_opening() and ReadyStance poses (/workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd, glade_ready_stance.gd), hold_opening only for 2-player Glade Deathmatch; four_player_opening exists only as a stage flag. There is no per-player close-up cycle, no large name label and no rear-controller/stick icon in CombatHUD. Instead CombatHUD._draw_seat_prompts() draws yellow footers with 'Press [confirm] to join' (can_join) or Jump/Guard hints (match_hints) under each HUD column - non-console UI.
- **Evidence:** research/spec/ui_hud.md §8 (cO.63–cO.69, controller prompt 2,592,338,118, Player 1 label 469,529,147,57); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §5 & §9; research/audio-call-ui-v4.md line 133; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 8 'Introductions and start' (cO.63/65/67/69); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 5 (Player introductions 4RphqKqOZOE 00:02-00:08) and section 9 timing table

### GAP-179 [P0] Missing live bottom-right yellow reward/unlock toast popup
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** A yellow rounded notification with an item thumbnail pops up in the lower-right when a reward is earned (XWpCd-M4ljI 00:09-00:11; ui_camera_physics.md section 3 'Reward notification'). Rewards: Tutorial Silver/Gold/Plastic -> Master Bao Action Figure/Fishing Garb/Finery; Challenge 2 Silver/Gold/Plastic -> Blue Ninja Gear/Master Kaito Black Outfit/White Ninja Gear; all Plastic -> Santiago Velasquez bald head etc.
- **Ours (`main` @ `3b37c0a`):** Nothing in CombatHUD/SoloHUD/SoloChallenges raises a notification (grep for unlock/reward finds only the character_editor Rewards page). CharacterEditor.REWARDS/REWARD_PARTS (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/character_editor.gd lines 28-32) is a static display and locked_heads is only an exported host list; the stand-alone browser exposes the full catalog, and SoloChallenges.challenge_completed is not wired to any unlock persistence.
- **Evidence:** research/spec/ui_hud.md §8 (21-challenge-hud.jpg, lower-right card at 736,536,530,184); research/spec/frames/ui/21-challenge-hud.jpg; /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §3 (XWpCd-M4ljI 00:09–00:11); research/09c-content-completeness.md §3.2 & §4.2; /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 1 'Character editor and rewards' and section 3 (Reward notification XWpCd-M4ljI 00:09-00:11); /workspace/plastic-dojo-rebuild/main/docs/ui/o

### GAP-180 [P0] Multiplayer floating combo/multiplier popups (1x, 2x, 3x) completely missing
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** In Deathmatch a bright floating multiplier ('1x', '3x') appears next to the attacked character (4RphqKqOZOE 00:26 and 01:11). In King of the Hill two pink/purple glowing '2x' and '3x' popups coexist at different heights (20-hill.jpg: 2x 353,12,56x42; 3x 392,91,59x46). Juggling challenge shows the same glow popups (XWpCd-M4ljI 00:06-00:11) and the score multiplier resets when the opponent lands.
- **Ours (`main` @ `3b37c0a`):** Only SoloHUD draws a multiplier (combo / combo_marker / combo_age -> '%dx' text in /workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd, fed by solo_challenges.gd). CombatHUD and GladeMatch have no combo counter, no popup spawner, and ModeBase.damage()/knockout() never signal a multiplier to the HUD. Review 67 also flags the pink 2x/3x neon signs on the City Park pagoda as absent.
- **Evidence:** research/spec/ui_hud.md §8 (20-hill.jpg showing simultaneous 2x and 3x, cO.500 showing 1x); research/spec/frames/ui/20-hill.jpg; /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.1; /workspace/plastic-dojo-monitor/review-67.md (city_park/v6); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md section 3.1 (Combos 4RphqKqOZOE 00:26, 01:11); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 3 'Timer, scores and feedback' (Combo feedback

### GAP-181 [P0] No Record / replay / video-or-photo capture feature (console Pause has a 'Record' entry)
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** The console Pause/Options card lists four entries: Resume, Controls, Record, End Session. 'Record' is a first-class pause item (rendered subdued/greyed in the captured frame, so it is conditionally available). Red 'REC' indicators also sit at lower-left (x~69,y~323 of 640x360) in the Capture-the-Fish and King-of-the-Hill clips and are absent in the Deathmatch clip, suggesting an in-game record mode with an on-screen REC badge [Uncertain whether REC is the game's or the capture rig's]. No instant-replay/photo mode is visible in any sampled footage, so Record is the only capture/replay feature that can be verified.
- **Ours (`main` @ `3b37c0a`):** Nothing. /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd defines PAUSE_CHOICES := ["Resume", "Main Controls", "Controller Settings", "Quit to Menu"] with no Record entry. There is no recording, replay, ghost, photo or clip code anywhere under /workspace/plastic-dojo-rebuild/main/game/scripts (grep for replay/record only hits bot_sim.gd regression harness, title_screen_flow.gd 'replaying' = rematch flag, and prose comments). No REC badge is drawn by /workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg (Record item); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 'Pause and controls' (Record box 595,396,80x35); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/19-fish.jpg and /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/20-hill.jpg (red REC at 69,323,22x32; ui_hud.md section 8 'Fish, hill, Dodgeball' table); /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.m

### GAP-182 [P0] Pause Controls sub-screen missing Chi Power Moves 3rd page and front/rear controller diagrams
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Controls page = 'Main Controls' with a large front controller diagram (204,184,354x236) and a rear controller diagram (624,486,220x120) joined to text callouts by white leader lines. Mapping: Triangle Kick, Square Punch/Throw, Circle Block/Slam*, Cross Jump, right stick Swing Weapon or Object, left stick Move/Aim; rear drawing labels 'Free-Pose*' and 'Pick Up/Grab/Drop'; asterisks refer to Chi Power Moves. Footer 'L1 Previous, R1 Next, Circle Exit'. Page replaces the pause card ~1.6 s after the card drops in.
- **Ours (`main` @ `3b37c0a`):** ControllerSettings._draw_controls() in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_settings.gd draws one generic gamepad/keyboard silhouette (ControllerPanel._device) at left and a vertical glyph list (Prompts.controls / _moves) at right across two pages ('Main Controls' / 'Moves'). No separate rear-view diagram, no leader lines, no asterisk footnotes, and the text labels are our own wording ('Hold to grab', 'Heavy punch / kick', 'Aim down to drop through'). The L1/R1/Circle footer ('controls' row in controller_prompts.gd) is present.
- **Evidence:** research/spec/ui_hud.md §9 (4F.1407, front 204,184,354,236 and rear 624,486,220,120); research/09a-cua-primary-source-verification.md (it7-a3GOkp0 02:01–02:04); research/09c-content-completeness.md §4.3; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 'Pause and controls' (4F.1407 front/rear controller boxes, Main callouts 618,152,350x296, legend 428,650); /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md screen #10

### GAP-183 [P0] Post-match solo Statistics panel and 4-well Rewards strip missing after Results
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Fists-of-Silver result (25-medal): Score + Highscore, 'You've earned the Fists of Silver!', large fist, 'You unlocked the next challenge!', horizontal Bronze/Silver/Gold progress meter with ticks (Gold->Plastic variant rA.232), 'X Ok'. After Results a Statistics panel (4F.1053) with a Rewards strip of four reward wells (cO.498), then 'Registering Highscore' (cO.500) and 'Saving Game' (cO.501/4F.405) dialogs and Loading (cO.508) back to Challenges.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_hud.gd (_results lines 221–234) shows only Score, Highscore, medal fist, progress bar, and Ok — confirming returns straight to show_menu() in game/scripts/challenges/solo_challenges.gd (lines 317–320). Statistics are never displayed post-match (only inside the menu inset) and are only updated when score >= previous record (lines 152–161).
- **Evidence:** research/spec/ui_hud.md §9 (4F.1049, 4F.1053 Statistics panel, cO.498 Statistics with 4 reward wells 388,372,504,100); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/25-medal.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 'Solo results and medal progression' (rA.232, 4F.1053, cO.498, cO.500, 4F.405)

### GAP-184 [P0] Missing 12 PSN trophies and non-medal in-game awards tracking/notifications
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Tracks and notifies 12 offline PSN trophies (Rag Doll Apprentice, Rag Doll Expert, Rag Doll Master, Learning the Ropes, Mover and Shaker, Combo Meal, Annoying Acrobat, Let Me Down!, Fishy Billiards, Offside!, Bully, Room Clearer) plus non-trophy in-game awards (Bouncer, First Aid, Return to Sender, King by a Hair, All-Plastic Mastery, Puppet Master), each unlocking Character Editor parts via the yellow toast system.
- **Ours (`main` @ `3b37c0a`):** Zero trophy or feat-award detection, persistence, or unlock notification code exists anywhere in game/scripts/. game/scripts/ui/character_editor.gd (lines 28–32, REWARDS and REWARD_PARTS) only hardcodes a static 6-card Rewards grid covering Tutorial and Survival with two empty slots.
- **Evidence:** research/02-modes-challenges-progression.md §3.1–3.2; research/09c-content-completeness.md §3.2 (Z8kkbSNraNU, 9RMwCUXloZ4, uyjtyOiMfTQ, DPV9FJpk3FY, uc3Jhsa0X4s, uJ0tUckya2k 1570s); /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 (Rag Doll Apprentice/Expert at XWpCd-M4ljI 00:12, 00:24)

### GAP-185 [P0] Post-match Finished panel flow skipped and separate Details stats screen missing
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** After the WINNER! spotlight, the Finished panel slides in showing Master Bao, ranked player rows with gold crown, and footer 'Triangle Details / Circle Ok' (or Cross Ok). Pressing Triangle opens a separate Details breakdown sub-screen, and confirming Ok proceeds to Rematch / Quit to Menu (or Saving Game back to Multiplayer).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd (lines 126–127, 302–303) and game/scripts/ui/controller_overlay.gd (lines 180–225, 275–289) skip the Finished panel entirely when offer_rematch is true, overlaying ['Rematch', 'Back to menu'] directly under WINNER!. Pressing Details only opens _draw_details(), which IS the basic Player/Score Finished table — there is no separate per-player Details stats breakdown screen.
- **Evidence:** research/spec/ui_hud.md §9 (23-winner.jpg, 24-finished.jpg, 5b.266); research/spec/frames/ui/24-finished.jpg; research/09a-cua-primary-source-verification.md (cOZJkHw1MEw 04:34–04:40, uJ0tUckya2k 01:10:46–01:10:55)

### GAP-186 [P0] Solo challenge records, statistics, and awards are not persisted; missing Registering Highscore & Saving Game dialogs
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P0`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Beating a challenge saves high scores, statistics, and medal awards to HDD, displaying centered yellow 'Registering Highscore' (cO.500) and 'Saving Game' dialogs with a rotating yin-yang progress spinner and power/HDD warning text before returning to the Challenges menu.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_challenges.gd (_end lines 150–167) stores menu.records, menu.statistics, and menu.awards strictly in in-memory Dictionaries on game/scripts/challenges/solo_hud.gd (lines 15–17). Zero ConfigFile / user:// save/load exists for solo challenges, and neither Registering Highscore nor Saving Game dialogs with a yin-yang spinner exist.
- **Evidence:** research/spec/ui_hud.md §9 (cO.500 Registering Highscore, cO.501 & 4F.405 Saving Game) & §5 (cO.576 spinner); research/09a-cua-primary-source-verification.md (cOZJkHw1MEw 04:40–04:50)

### GAP-187 [P1] Finished panel lacks Bao icon, sunburst heading, leader crown and rank-order polish; Triangle 'Details' leads nowhere
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** 'Finished' card 268,90,744x540: small Master Bao figure on a sunburst above the title, 'Player' / 'Score' column headings, rows sorted by score each with coloured triangle, name and score in cream-outlined pills, a gold crown on the top row, and footer 'Triangle Details   Circle Ok'. It follows WINNER! automatically (card enters from above ~274.58 s, settles 274.75 s).
- **Ours (`main` @ `3b37c0a`):** ControllerOverlay._draw_details() (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd) draws heading 'Finished', Player/Score headers and sorted rows with the player marker, but no Bao/sunburst icon, no crown for leaders, and the footer is only 'Ok' (Prompts ROWS &"ok"). It appears only if the player presses Triangle on the winner screen (details toggle), not automatically after WINNER!, and there is no drop-in-from-above animation. The 'Details' target does not exist as a further page.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/24-finished.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 rows [24] (Small Bao and Finished 570,126,130x108; Crown, red P4, 7 ...; Triangle Details, Circle Ok 645,574,236x34) and prose about 274.58-274.75 s; research/spec/frames/ui/24-finished.jpg; research/spec/ui_hud.md §9 (24-finished.jpg)

### GAP-188 [P1] HUD always prints 'Player N' + score digit; console 2P/tutorial/survival clips show only triangle + bar + orbs
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** In the console Glade 2P jab/kick, Tutorial carry and City Park Survival comparison clips the top-left group is just the green downward triangle, yellow health bar and five blue chi orbs - no 'Player 1' text, no '0' score digit, no bottom-centre timer (tutorial). The name + score + crown strip only appears in scored multiplayer modes (18-deathmatch-hud, 19-fish, 20-hill).
- **Ours (`main` @ `3b37c0a`):** CombatHUD._draw_player() (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd) unconditionally draws the white 'Player %d' label and, below it, the score digits for every group. SoloHUD._draw() (/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd) calls _draw_player(0,false) in the tutorial path, so the tutorial still shows 'Player 1' + '0' (and a faint timer when sparring_clock). Monitor reviews 64, 66, 67 list this as an open mismatch.
- **Evidence:** /workspace/plastic-dojo-monitor/review-64.md (glade_standing_jab_kick_exchange v1), review-65.md (qa_046 Survival), review-66.md (qa_047 Tutorial), review-67.md (qa_048); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/18-deathmatch-hud.jpg for the contrasting multiplayer strip; /workspace/plastic-dojo-monitor/review-64.md (glade_standing_jab_kick_exchange/v1); /workspace/plastic-dojo-monitor/review-66.md (qa_047); /workspace/plastic-dojo-monitor/review-67.md (qa_048)

### GAP-189 [P1] Missing FIGHT!, FINISHED!, TIME UP, and SUDDEN DEATH visual banners
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Verified console callouts: 'Go!' sunburst (letters 71.92-72.42 s, rays to 72.58 s, clear by 72.75 s: ~1 s), '00:00' timer blink at the end, 'WINNER!', 'Finished', 'TIE!', 'Score!' on fish capture. There is NO 3-2-1 countdown, NO 'FIGHT!' text, NO spoken or drawn KO announcement (audio_combat.md: 'no clearly distinguishable spoken KO announcement'; only a gong), NO 'TIME UP' and NO 'SUDDEN DEATH' - a tied match ends as TIE! with Rematch/Quit and 'No overtime or single-winner tie-break' (N 190896-191800).
- **Ours (`main` @ `3b37c0a`):** CombatHUD.BANNERS = {"Go!", "FIGHT!", "KO"} (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd line 17). 'Go!' (1.0 s, rotating burst) matches. 'KO' is shown by GladeMatch on every knockout (line ~365) although the console has no KO text card, and 'FIGHT!' is defined but never invoked. Do not add 3-2-1/TIME UP/SUDDEN DEATH banners - they are not in the original. Ties already resolve to winner=0 in ModeBase._resolve (no overtime), which is correct.
- **Evidence:** docs/ui/original_ui_spec.md Screen #9 & #11; research/spec/ui_hud.md §8 (17-go.jpg) & §9 (23-winner.jpg, 24-finished.jpg); game/scripts/audio/arena_voices.gd:36,134; research/review/ui_hud.md; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 8 (17-go.jpg timings 71.75-72.75 s); /workspace/plastic-dojo-research-frames/reports/audio_combat.md section 4 (KO stingers uncertain, no KO announcement); /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md row

### GAP-190 [P1] Pause item set/labels do not match console (Controls / Record / End Session); invented 'Controller Settings' and 'Quit to Menu'
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** Exact console pause card: heading 'Pause/Options' (burgundy, 527,199,214x46), four centered lines Resume (selected, orange), Controls, Record, End Session, footer 'X Select' only. There is NO Restart, NO Options/Sound sub-screen and NO Controller Settings page in the console pause card (verified: 22-pause.jpg; docs/ui/original_ui_spec.md lists exactly the same four items).
- **Ours (`main` @ `3b37c0a`):** PAUSE_CHOICES in /workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd = Resume / Main Controls / Controller Settings / Quit to Menu. 'Main Controls' is the console heading of the controls page, not the pause entry (console entry is 'Controls'). 'Controller Settings' (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_settings.gd: Swap confirm/back, Rumble, Intensity, Stick deadzone, Adjust Screen, Match hints, Identify) is an invented sub-screen not in the console pause card. 'Quit to Menu' replaces 'End Session'. The 'Record' row is missing (see Record item). Heading and 'Select' footer (Prompts ROWS &"pause") do match.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 (boxes Resume 586,279; Controls 587,339; Record 595,396; End Session 570,454); /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md screen #10; research/spec/ui_hud.md §9 (22-pause.jpg); research/spec/frames/ui/22-pause.jpg; research/09a-cua-primary-source-verification.md (kPavuP6a23Q 11:15.3)

### GAP-191 [P1] Team Play HUD uses 4 equal-spaced FFA slots instead of Red/Blue side pairing and shared team score
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** In Team Play, teammates group on the top-left (Red Team, red 'Player X' text) and top-right (Blue Team, blue 'Player X' text) with one shared score per team, gold crown/sunburst on the leading team, personal P1–P4 colored overhead triangles, and padded red/blue team helmets on fighters.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd (_draw_player lines 155–160, 214–223) keeps all 4 players at FFA positions POINTERS = [69, 376, 683, 990], keeps white 'Player N' labels while appending a floating 'Red'/'Blue' word at name_pos + Vector2(116, 0) that crowds adjacent slots, mirrors the team score onto all 4 slots individually, and applies no team helmets in-match.
- **Evidence:** research/09c-content-completeness.md §4.2 (ItGUEhym2Q0, ML4cwbS-XUo) & §4.3 (9IK83KEhgSg); docs/ui/original_ui_spec.md §1A (GameFAQs #57271 Team Hats); /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md section 1.A (Team Hats); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md section 2 'Team options [Uncertain]'

### GAP-192 [P1] WINNER! spotlight missing end-reason ribbon ('Score Limit Reached'), pulled-back framing, and gentle ray spin
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** When a match ends via score limit, a golden-yellow ribbon reading 'Score Limit Reached' appears directly beneath 'Player N'. The camera pulls back enough to show the full posing action figure clearly, backed by warm lemon-yellow sunburst rays rotating gently against a darkened perimeter.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd (_draw_result lines 290–310) renders no end-reason ribbon at all. game/scripts/matches/glade_match.gd (_follow_winner lines 433, 443) holds distance := 4.28 (noted as ~35–40% too tight in docs/ui/small_anims.md) and drives winner_rays.gdshader (24 orange-yellow spokes) at deg_to_rad(78)/s — roughly 3–4x faster and harsher than the original.
- **Evidence:** research/spec/frames/ui/23-winner.jpg; research/spec/ui_hud.md §9 (ribbon 454,564,370,36); docs/ui/small_anims.md §2A; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/23-winner.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 Multiplayer table 'Score Limit Reached ribbon 454 564 370 36' and prose about cO.259

### GAP-193 [P1] Capture the Fish 'Score!' flash missing below top-left HUD strip
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In Capture the Fish, scoring flashes the basket AND pops a yellow outlined 'Score!' callout on the HUD directly beneath the scoring player's 5 Chi orbs (166,88 in 21-challenge-hud.jpg).
- **Ours (`main` @ `3b37c0a`):** game/scripts/modes/goal_basket.gd (lines 26–33, 62–68) only shows a world-space Label3D 'Score!' beside the basket for 0.75 s; neither game/scripts/ui/combat_hud.gd nor game/scripts/challenges/solo_hud.gd renders a 'Score!' flash under the player's HUD Chi orbs.
- **Evidence:** research/spec/frames/ui/21-challenge-hud.jpg; research/spec/ui_hud.md §8 (21-challenge-hud.jpg, Score! flash 166,88,79,35); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md §3.3 (f7fM3VLyGVg 01:19)

### GAP-194 [P1] End Session / Back exits the match instantly: no Aborted results card, no confirmation, and Circle/Back quits
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Choosing End Session mid-match produces a 'Finished' results card whose title/state is 'Aborted' (two populated rows, no winner crown, only 'O Ok'; 5b.265), followed by a smaller low-on-screen two-choice card 'Rematch / Quit to Menu' over the gameplay (5b.266). Aborted results preserve in-match score deductions (e.g. self-KO penalty carried in the table). The pause card itself only advertises X Select - Circle is not shown as 'Back'.
- **Ours (`main` @ `3b37c0a`):** PadPause.quit_to_menu() (/workspace/plastic-dojo-rebuild/main/game/scripts/input/pad_pause.gd) emits exit_requested which is wired straight to GladeMatch._finish() (/workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd line ~161 '_pause.exit_requested.connect(_finish)' and _finish() at EOF) - the scene is freed immediately. No Aborted Finished card, no scoreboard, no Rematch/Quit offer. Additionally controller_overlay._paused_input maps ui_cancel (Circle/Back, Esc) to pause.quit_to_menu(), and PadPause._unhandled_input does the same, so one stray Back press during pause aborts the match with no confirm.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 Multiplayer table rows '5b.265 Aborted, two populated rows' and '5b.266 Rematch / Quit to Menu'; /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md Deathmatch table row 'B 7700-7800 ... Aborted results preserve both deductions'; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg (footer shows only X Select)

### GAP-195 [P1] Keyboard pause action (Esc) immediately quits the match instead of opening Pause/Options
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Pressing Start/Pause opens the Pause/Options overlay so players can resume, check controls, record, or choose End Session without accidentally losing an active match.
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_match.gd (_unhandled_input lines 488–493) executes `if event is InputEventKey or mode.winner >= 0: _finish()`, causing keyboard pause (Esc) to bypass _pause.pause() and instantly exit the match. Only joypads open Pause, while keyboard users must know the undocumented KEY_F1 shortcut in game/scripts/ui/controller_overlay.gd (line 122).
- **Evidence:** game/scripts/matches/glade_match.gd lines 488–493; game/scripts/ui/controller_overlay.gd line 122; research/spec/ui_hud.md §9 (22-pause.jpg)

### GAP-196 [P1] KO handling resets ALL fighters; console refills/respawns only the KO'd fighter with refill halo, arrival descent and brief immunity
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** After a KO only the defeated fighter's bar refills ('P2 refill at 6464, blue arrival then descent'); the others keep fighting. Observed KO->refill is ~3.003 s in Hideout/bridge falls (B 7442->7622), P2 gets uninterrupted immunity <=2.30 s after refill (M 14370-14508), and a halo appears on respawn (B 7628). Scores persist; the HUD bar turns red at KO and snaps to full on refill.
- **Ours (`main` @ `3b37c0a`):** GladeMatch._physics_process (/workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd ~line 361) on 'ko' shows banner 'KO', sets _reset_delay (1.2 s / 84/60 s Dodgeball / 182/60 s Windmill) and then calls _spawn_fighters(player_count) which frees and re-instantiates EVERY fighter, followed by mode.respawn(); everyone's position, held props, chi and combo state reset at once. No per-player respawn halo/descent and no immunity timer; HUD health only refills through that global respawn.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md Deathmatch table rows 'M 6281-6287, 6463-6464...', 'M 14369-14510', 'B 7300-7400...' ; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 8 (low red P2 in cO.105; P4 bar refills at respawn in 4RphqKqOZOE 01:05-01:09 per ui_camera_physics.md section 3 Health)

### GAP-197 [P1] Missing 'Aborted' panel when ending a session early from Pause
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Selecting End Session during a match transitions to an 'Aborted' results panel (5b.265) displaying the populated player rows with no winner crown and a Cross Ok prompt before returning to the menu.
- **Ours (`main` @ `3b37c0a`):** game/scripts/input/pad_pause.gd (quit_to_menu lines 71–76) immediately clears missing pads, unpauses, and emits exit_requested to tear down the match directly back to the menu with no Aborted summary panel.
- **Evidence:** research/spec/ui_hud.md §9 (5b.265 Aborted panel 362,152,550,244)

### GAP-198 [P1] No directional off-screen edge arrows for fighters, fish, basket, or dodgeball
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Off-screen fighters and objectives require clear edge guidance when outside camera framing (exact console arrow graphic is flagged [Unknown] in research docs; our rebuild must handle players and mode props leaving bounds cleanly).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd (_layout_markers lines 176–185) clamps every player's downward triangle marker inside Vector2(40, 134)..Vector2(1240, 664) with zero directional rotation or edge-arrow styling to show off-screen direction. Capture the Fish's fish/basket and Dodgeball's ball have no screen-space off-screen indicator at all.
- **Evidence:** research/06-ui-ux-presentation-footage.md §2 (Player ID Markers, CTF HUD, Dodgeball HUD); research/09c-content-completeness.md §4.2 (Off-Screen Edge Indicators)

### GAP-199 [P1] No per-player Details/stat breakdown page; 'Most Aggressive'-style awards are not evidenced and not implemented
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The console Finished card has a Triangle 'Details' action, so a deeper per-player page exists, but its contents are not captured in any sampled footage [Uncertain]. Solo results do have a Statistics page (Enemies Defeated, Lightning Ball Hits, Firefly Hits, Fish In Basket, King Points, Large/Medium/Small Targets, Longest Combo; 4F.1053/4F.1049). The research contains NO evidence of titled awards such as 'Most Aggressive' in multiplayer; only score ranking + crown is verified (ui_camera_physics.md section 4: 'A subsequent detailed statistics table ... is not established').
- **Ours (`main` @ `3b37c0a`):** No match-stat tracking: ModeBase keeps only scores/ranks (/workspace/plastic-dojo-rebuild/main/game/scripts/modes/mode_base.gd) - no hits landed, KOs, falls, items used, combo longest. The overlay 'Details' button simply toggles the Finished score list. Solo statistics are stored in solo_challenges.gd (menu.statistics) but only shown on the challenge menu inset, never as a post-Results Statistics page.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 4 ('[Uncertain] A subsequent detailed statistics table...'); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 'Solo results' (Statistics follows Results: 4F.1049, 4F.1053; cO.498); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/24-finished.jpg

### GAP-200 [P1] Solo enemy overhead red health bar supports only a single fighter and omits multi-enemy bars
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** In solo challenges with multiple enemies (such as Survival and Capture the Fish challenge), thin red rectangular health bars with dark borders float above every active opponent's head simultaneously.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_hud.gd (lines 34, 122–126) stores only a single scalar enemy_health and draws one bar anchored strictly to _markers[2]. game/scripts/challenges/solo_challenges.gd (lines 198–212) spawns only one enemy at a time in Survival, and no overhead HP bars exist for additional opponents.
- **Evidence:** research/spec/frames/ui/21-challenge-hud.jpg (two simultaneous red enemy bars); research/spec/ui_hud.md §8 (21-challenge-hud.jpg, 4F.1311); /workspace/plastic-dojo-monitor/review-65.md (qa_046 City Park Survival)

### GAP-201 [P1] Solo HUD & Challenges menu omit Survival top-center bar parity and 5 of 8 scored challenges
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** The Challenges menu lists all 9 playable entries (Tutorial + Survival, Sharpshooter, Capture the Fish, Acrobatics, King of the Hill, Way of the Firefly, Cleaning Up, Kung Fu Juggling) with saved scores, stats, and 4 fist icons each; City Park Survival shows its top-center blue/orange-yellow score bar and counter alongside enemy overhead bars.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_challenges.gd (line 9, enum Mode) only implements TUTORIAL, SURVIVAL, SHARPSHOOTER, and ACROBATICS. The other 5 entries appear grayed-out and unplayable in game/scripts/challenges/solo_hud.gd (lines 9–10, 260) with no records, stats, or results flow. review-65.md also notes the City Park Survival HUD comparison lacks the original top-center blue/orange-yellow bar + counter.
- **Evidence:** research/spec/ui_hud.md §6 (13-challenges.jpg, 4F.1174); research/09c-content-completeness.md §1.2; /workspace/plastic-dojo-monitor/review-65.md (qa_046 City Park Survival)

### GAP-202 [P1] Solo Results card missing fist sunburst, unlock line, above-bar vertical ticks, right-aligned scores, and Retry option
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** The solo Results card (25-medal.jpg) displays right-aligned Score/Highscore digits, a large medal fist over a yellow radial sunburst, 'You unlocked the next challenge!' below the fist, smaller bronze/silver/gold/plastic fists perched ABOVE a progress bar with vertical white tick marks through the track, and Tutorial Retry / Quit to Menu choices (rAC 03:59).
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_hud.gd (_progress lines 152–163, _results lines 221–234) left-aligns Score/Highscore digits at 772 + j * 18, draws the large fist with no sunburst glow, omits 'You unlocked the next challenge!', stamps small fists ON TOP of the progress bar at y + 8 with no vertical white tick lines, and offers only a single 'ok' prompt (no Retry).
- **Evidence:** research/spec/frames/ui/25-medal.jpg; research/spec/ui_hud.md §9 (25-medal.jpg, rA.232); research/09a-cua-primary-source-verification.md (rACwTMDssIE 03:59)

### GAP-203 [P1] Tie handling hides all leader crowns in-match and omits spotlight vignette & tied crowns on results
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** When scores are tied for first, every tied leader receives a gold crown both in-match and on the Finished/results scoreboard, and a tied match end presents the 'TIE!' ribbon over the dimmed results overlay alongside Rematch / Quit to Menu.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd (lines 142–149) sets leader = -1 whenever two non-teammate scores tie, hiding all in-match crowns. In _draw_result() (line 292), the radial dark vignette _aperture only draws when result > 0, leaving 'TIE!' bare over the un-vignetted arena, and _draw_details() (game/scripts/ui/controller_overlay.gd:275–289) renders no crowns at all.
- **Evidence:** research/09a-cua-primary-source-verification.md (uJ0tUckya2k 01:10:46–01:10:55); research/spec/ui_hud.md §9 (n7.3200 TIE! ribbon)

### GAP-204 [P1] TIE! presentation: console shows a ribbon over the Rematch/Quit card with no spotlight; ours reuses the WINNER! slot
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Tie: 'Tie ribbon fades in between N 191059 and 191071' (TIE! ribbon 564,346,324x54 in stream raster), then Finished crowns BOTH tied players, then 'Rematch / Quit to Menu' with the camera still on gameplay (no winner spotlight, no victory pose).
- **Ours (`main` @ `3b37c0a`):** ModeBase._resolve sets winner=0 for ties; CombatHUD._draw_result prints heading 'TIE!' with the same WINNER! typography at (640,506) and no name. GladeMatch._reveal_winner still runs celebrate() for mode.winners (empty on tie) and skips the rays, which is close, but no ribbon art, no fade-in timing, and _draw_details marks no crowns for tied leaders.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 (n7.3200 'TIE! ribbon', 5b.266); /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md row 'N 179000...191800 ... Finished crowns P1 and P2, then Tie with Rematch / Quit to Menu'

### GAP-205 [P1] Winner voice/hit audio timing out of sync with premature spotlight transition & 3s auto-exit
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P1`
- **Found by:** Gemini Helium (agy)
- **Original (console):** After 00:00, the HUD lingers ~2 s while the camera closes in on the winner, then the sunburst + WINNER! reveal triggers with the celebratory hit/announcement and holds for at least 3 seconds.
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_match.gd (lines 336–337) sets WINNER_HOLD = 0.5 s (from arena_camera.gd:32) and total _reset_delay = 3.0 s. Meanwhile game/scripts/audio/arena_voices.gd (lines 140–144) delays round.winner_hit by 1500 ms, the 'winner' announcer call by 1720–1890 ms, and the victory voice by 1970 ms — firing 1.0–1.47 s after the visual sunburst appears and leaving only ~1 s before auto-return when offer_rematch is false.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §4 (4RphqKqOZOE 01:11–01:17); game/scripts/audio/arena_voices.gd lines 130–144; game/scripts/matches/glade_match.gd lines 336–338

### GAP-206 [P2] No held-weapon/item HUD indicator or aim arrow
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Helium (agy)
- **Original (console):** The prototype ships weapon HUD icons (Textures/Weapons/Nunchaku_Icon.dds, Sword_Icon.dds) and aim-arrow particles (AimArrow.xml, AimArrowFull.dds, AimArrowWithBorder.dds) plus tilt rings (tiltRingThick/Thin.dds) for aimed throws. The final footage shows weapons carried in-hand with no dedicated HUD slot in 18/19/20, so the exact final-game indicator is [Uncertain], but an aim/throw indicator existed in the engine.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd displays no weapon/item state, and game/scripts/challenges/solo_challenges.gd (_sharpshooter lines 224–269) only allows a single _shot in flight with no HUD shot/ammo or reload readiness indicator; game/scripts/modes/dodgeball.gd only toggles a single linear trail sprite on the ball.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Textures/Weapons/Nunchaku_Icon.dds, Sword_Icon.dds; .../Data/ParticleSystems/AimArrow.xml; .../Data/AimArrowWithBorder.dds; .../Data/tiltRingThick.dds (reference only); game/scripts/challenges/solo_challenges.gd lines 224–269; game/scripts/modes/dodgeball.gd lines 14–19; research/spec/ui_hud.md §8

### GAP-207 [P2] 'Score!' callout is a 0.75 s 3D Label3D; console label persists ~2.5 s with basket flash and score roll
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** On a goal the basket flashes, the green fish vanishes, 'Score!' appears in yellow and the scorer's HUD number rolls up by 10 (f7fM3VLyGVg 01:18-01:20; F 1396). Goal->label-off is 2.503 s with visible return of the fish by 2.736 s and ground reset 3.80-3.87 s.
- **Ours (`main` @ `3b37c0a`):** GoalBasket.flash() (/workspace/plastic-dojo-rebuild/main/game/scripts/modes/goal_basket.gd) shows the glow + Label3D 'Score!' for a 0.75 s tween only. No HUD-space callout, no fish-return timing check, and no HUD score roll animation (CombatHUD._digit just redraws).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md section 3.3 (Verified scoring sequence 01:15-01:23); /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md Capture the Fish 'Windmill goal geometry B ... goal->label off 2.503 s'; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/19-fish.jpg

### GAP-208 [P2] Challenge HUD details: top-centre medal bar and floating enemy red HP bar mismatches
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Challenge HUD (21-challenge-hud, 4F.991, 4F.1311): top-centre medal progress strip scaled to the challenge thresholds with Bronze/Silver markers and score digits, plus a short red enemy health strip (470,93,60x12) tracking the opponent (floating above the red ninja in qa_046). Survival counter shows e.g. 187 -> 188.
- **Ours (`main` @ `3b37c0a`):** SoloHUD._solo_strip()/_progress()/_enemy_bar() exist (/workspace/plastic-dojo-rebuild/main/game/scripts/challenges/solo_hud.gd) but monitor review 65 still reports the replay render missing the top-centre Survival bar and the overhead enemy HP bar, and the tutorial path still shows the extra Player/score labels. Verify placement (enemy bar is pinned top, not over the enemy's head).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 8 (4F.991, 4F.1311 rows 'Hill enemy health strip'); /workspace/plastic-dojo-monitor/review-65.md item 1

### GAP-209 [P2] Chi orb glow diffusion, empty socket outline contrast, and Glade HUD blur shader divergence
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Lit Chi orbs have a crisp dark-blue core, mid-blue body, pale-blue rim, and bright top cap; empty sockets are tiny subdued dark dots with minimal outline weight; HUD text remains clean without uneven blur.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd (_draw_orb lines 255–261) renders a more diffuse first charged orb and stronger gray-backed empty socket outlines (also noted in research/review/ui_hud.md). game/assets/stages/glade/match_hud.gd (lines 13–33) applies a custom canvas blur shader that softens HUD typography/edges and has to be stripped (hud.material = null) on winner reveal.
- **Evidence:** research/spec/ui_hud.md §8 (17-go.jpg, 18-deathmatch-hud.jpg, sampled colors #172995/#4351BE/#80A3FF/#48AAFF); research/review/ui_hud.md (Combat HUD v3–v5 notes)

### GAP-210 [P2] Chi orb socket styling variants (hollow/dark/partial discs, pale rim) simplified
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Five sockets per fighter at fixed centres (P1 121,151,180,210,239 etc., y~83); lit orb = blue disc with pale rim and glow larger than core, unlit = small dark/hollow ring; first orb already lit at match start (17-go.jpg: one bright orb per player); in 18 P1's second socket is barely visible.
- **Ours (`main` @ `3b37c0a`):** CombatHUD._draw_orb() (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd) uses two sprite regions of details.png with a sine pulse (_pulse*6) and scale lerp(.22,1,charge). Coordinates (ORBS) match; the continual pulse on every lit orb and the scaling of a partial charge are our interpretation - console variants (hollow vs partially blue dots) are not distinguished.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 8 'Chi alignment' table (17-go.jpg P1 Chi 1 lit 110,71,23x23; Chi 2-5 empty 10x10)

### GAP-211 [P2] KOTH score-transfer feedback missing (gold burst, crown hops to new leader, floating crown pickup)
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** When a fighter is ejected, points move from victim to attacker ([23,57] -> [35,46]) with a gold burst and the leader crown displaced to the new leader (K 1455-1473); a floating cyan fist/crown marks the hill and a smaller gold crown tracks the HUD leader. City Park shows a glowing blue->green crown pickup and a purple->cyan floor energy strip.
- **Ours (`main` @ `3b37c0a`):** KingOfTheHillMode (/workspace/plastic-dojo-rebuild/main/game/scripts/modes/king_of_the_hill_mode.gd) only accrues points_per_second to the occupant (2.0/s, City Park 5.0/s, pose x2). No victim debit/transfer, no burst, no HUD popup. HillZone (hill_zone.gd) draws a stripe + cyan fist emblem tinted by holder. HUD crown is a static stamp on the current leader (combat_hud._draw_player).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md King of the Hill table (K 1052-1059, 1455-1473, 2913-2950, candidate debit floor(victimScore/5)); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/20-hill.jpg; /workspace/plastic-dojo-monitor/review-67.md (city_park/v6)

### GAP-212 [P2] Missing Challenges Ranking Board prompt, verbatim subtitle, and All Challenges completion audio hook
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** The Challenges selector reads 'Start any available Challenge of your choice:' with a 'Triangle Ranking Board' footer prompt opening the online leaderboard (or Connect Online prompt), and completing all challenges triggers a separate Rag Doll Apprentice / Expert / Master award cue.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_hud.gd line 246 prints 'Choose a challenge', line 268 footer only shows Select/Back (no Ranking Board prompt), and while game/scripts/audio/audio_bank.gd:42 defines 'reward.all_challenges', game/scripts/challenges/solo_challenges.gd never triggers it (confirmed in research/audio-call-ui-v4.md line 133).
- **Evidence:** research/spec/ui_hud.md §6 (4F.1174, 4F.418); research/audio-call-ui-v4.md line 133; game/scripts/challenges/solo_hud.gd lines 246, 268

### GAP-213 [P2] Missing panel drop-in/retract transition animations for Pause, Finished, and Results cards
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Pause/Options drops into place from above (~0.2 s at 4F 1404.3–1404.5 s), Controls replaces it cleanly, and the Finished results card slides down from above (~0.17 s at cO 274.58–274.75 s).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_overlay.gd (_pause_changed line 59, show_choices line 185) and game/scripts/challenges/solo_hud.gd (_results line 221) snap instantly via visible toggles and queue_redraw() with no slide/spring animation.
- **Evidence:** research/spec/ui_hud.md §9 (4F 1404.3–1404.5 s, cO 274.58–274.75 s); docs/ui/original_ui_spec.md (Transitions & Motion Timing Targets)

### GAP-214 [P2] No distinct results stinger assets mirrored from the prototype (Well_Done / Time_Bonus) and result-screen win panels per mode
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Prototype contains result sounds Well_Done.wav and Time_Bonus.wav and per-mode result panels (dmwin.dds, dmtied.dds, kothwin.dds, climbing_win.dds, playerwon.dds, dot_win/dot_lose round dots, quit_screen/2.dds, star.dds, FiveStar.dds). Final footage unifies on WINNER!/Finished, but the winner reveal carries a 'YEEAAAH!' swell, a huge low boom and a 'BA-DOOOOM' (4RphqKqOZOE 01:13-01:16) then calm birds/percussion while the pose holds (01:16-01:18).
- **Ours (`main` @ `3b37c0a`):** VoiceBank/AudioBank have post.* UI cues (post.stats, post.retry_menu, post.save in /workspace/plastic-dojo-rebuild/main/game/assets/audio/ui) and a 'round.winner_hit' voice key (/workspace/plastic-dojo-rebuild/main/game/scripts/audio/voice_bank.gd line 221) but no results-screen stinger named for the BA-DOOOOM/boom swell or any star/medal per-mode art.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_combat.md section 4 rows Deathmatch 01:13-01:14, 01:14-01:16, 01:16-01:18; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Sounds/Well_Done.wav, Time_Bonus.wav; .../Data/Textures/GUI/dds/dmwin.dds, dmtied.dds, kothwin.dds (reference only)

### GAP-215 [P2] No post-match Change Stage / Change Characters shortcuts and limited Score Limit / Timer blink tuning
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** console post-match offers Rematch and Quit to Menu (5b.266) returning to Multiplayer/Menu to change stage or characters; the bottom-center countdown blinks through 00:01–00:00 (cO.255–cO.257).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_overlay.gd (line 218) matches Rematch / Back to menu only (no direct Change Stage or Change Characters quick-jump), game/scripts/ui/combat_hud.gd (line 150) blinks below 8 s using fmod(seconds_left, 1.0) < 0.58 with floori() rounding (vs 00:00 display transition in cO.255–cO.257), and game/scripts/ui/mode_level_select.gd (line 29) caps SCORE_LIMITS at [0, 1, 2, 3, 4, 5, 10].
- **Evidence:** research/spec/ui_hud.md §8 (cO.250–cO.257) & §9 (5b.266); game/scripts/ui/combat_hud.gd lines 78–80, 150; game/scripts/ui/mode_level_select.gd line 29

### GAP-216 [P2] No console Trophy / achievement equivalent
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The console release has a Trophy list (PlayStationTrophies guide cited in the spec) tied to medals - e.g. 'All Plastic Medals' unlocks the Santiago Velasquez Bald Head and full reward set. Individual trophy titles/popup art cannot be verified from footage [Uncertain].
- **Ours (`main` @ `3b37c0a`):** No trophy/achievement code or assets under /workspace/plastic-dojo-rebuild/main/game (no popup, list or persistence). SoloChallenges.menu.awards stores medals only for the Challenge menu fists.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md section 1.A Sources (PlayStationTrophies Guide, IGN Cheats, 'All Plastic Medals')

### GAP-217 [P2] Pause presentation: console keeps the top-left gauge un-dimmed and drops the card in; ours dims everything and pops in
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Pause/Options 'dims the live view, leaving the top-left gauge visible' and the green fighter pointer remains bright over the card (22-pause.jpg). The panel drops in over ~0.2 s (4F 1404.3-1404.5 s), and the controls page replaces it by 1405.9 s. Pause card is a rounded yellow plastic panel 280,152,722x434 (21.88%,21.11%,56.41%,60.28%).
- **Ours (`main` @ `3b37c0a`):** ControllerPanel._panel() (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_panel.gd) draws a full-screen rect Color(0.06,.02,0,.59) over TV.BLEED before the panel texture; ControllerOverlay is a child of CombatHUD so the HUD strip is darkened too. The panel appears instantly on PadPause.changed (no slide/drop tween). Panel rect Rect2(280,152,720,434) matches the geometry.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 (timings '4F at 1404.3-1404.5 s the panel drops in. By 1405.9 s the controls page replaces it'); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/22-pause.jpg

### GAP-218 [P2] Player pointer triangles above fighters: clamp/stacking rules are ours, off-screen behaviour unverified
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Small coloured downward triangles (P1 green, P2 blue, P3 yellow, P4 red) float above each fighter and keep identification when fighters overlap or change platform; observed positions sit inside the frame (x 109-1194, y 203-399 in 18-deathmatch-hud) and are not edge arrows. No separate off-screen arrow is shown anywhere in the footage.
- **Ours (`main` @ `3b37c0a`):** CombatHUD.set_marker/_layout_markers/_free_column (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/combat_hud.gd) clamp the pointer to Vector2(40,134)-(1240,664) and slide it by 34 px columns to avoid overlap - an invented de-overlap heuristic. GladeMatch._update_player projects Head+0.55 m every physics tick. Behaviour is acceptable but unverified for off-screen and stacked fighters.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 8 Chi alignment table ('P1 moving marker 1168 374 26 22' ... 'P4 moving marker 1148 203'); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md section 3 (triangles float above fighters)

### GAP-219 [P2] Result choice labels/flow differ: 'Back to menu' vs 'Quit to Menu', prompt row 'Details / Select / Back'
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** After the Finished card the console shows a small two-choice card 'Rematch' / 'Quit to Menu' (340,456,600x168) over the live arena; there is no Change Stage / Change Characters / Main Menu list in the verified footage. Aborted shows 'O Ok' only.
- **Ours (`main` @ `3b37c0a`):** ControllerOverlay.draw: _choices(["Rematch", "Back to menu"], 587, 43) with a prompt row 'again' = Details/Select/Back (/workspace/plastic-dojo-rebuild/main/game/scripts/ui/controller_overlay.gd, controller_prompts.gd). Rematch/quit semantics match; wording and the extra 'Details' button differ.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 9 (5b.266 Rematch / Quit to Menu 340,456,600x168); /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md row N 191800

### GAP-220 [P2] Solo combo popup styling lacks glowing pink/yellow drift outside Tutorial and clears abruptly
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Gemini Helium (agy)
- **Original (console):** Combo multiplier popups appear with a bright yellow fill and pink-purple halo glow near the hit location, rising smoothly regardless of whether the player is in Tutorial, a Solo Challenge, or Multiplayer.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_hud.gd (lines 106–118) only draws the glow circles and animated vertical drift when `tutorial` is true; in Sharpshooter and Acrobatics, combo text sits statically at _markers[1] with no halo and disappears abruptly when _combo_time hits 0 (solo_challenges.gd:185–186, 0.65 s).
- **Evidence:** research/spec/ui_hud.md §8 (20-hill.jpg, yellow #FFE88D with glow #AA5EA6); game/scripts/challenges/solo_hud.gd lines 106–118

### GAP-221 [P2] Timer blink cadence and per-mode placement only approximated
- **Area:** Area 5: In-Match HUD, Pause, Record/Replay & Results
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Countdown MM:SS at bottom-centre with deliberate gaps; in the last seconds it alternates visible/absent (cO.255 reads 00:01, cO.256 blank, cO.257 reads 00:00); 'zero remains visible at 15400' after expiry. In 19-fish/20-hill the clock sits at 310,322 (48.44%,89.44%) vs 594,665 in 18/17.
- **Ours (`main` @ `3b37c0a`):** CombatHUD._draw shows digits when seconds_left >= 8, <= 0 or fmod(seconds_left,1) < .58 - a hand-tuned blink ('exact period not identified' in spec). Position is fixed at y=674 (or 30 when timer_at_top); no per-mode offset for Fish/Hill-style frames.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 8 (countdown prose cO.250-257; 19/20 row '00:50 310 322 55 17'); /workspace/plastic-dojo-rebuild/main/research/spec/gameplay/modes_solo_deep.md Deathmatch row 'M 1850... Zero remains visible at 15400'

## Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds (48 items)

### GAP-222 [P0] Missing 4P Select Character 3D Ready Poses, Slot Lock-In Flashes & Fighter Sliders
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** The dedicated 4-well Select Character screen displays live 3D fighters in upright standing poses above < —●— > sliders cycling preset and Custom 1-5 figures; locking in flashes the seat well in player color (Green/Blue/Yellow/Red) and snaps the fighter under the flash into a distinct martial-arts ready pose (e.g., raised right knee and forward fist, held cleanly), while confirming AI Setup retracts the modal upward as AI wells flash and posed CPU fighters appear.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/controller_panel.gd:_draw_players() / controller_lobby.gd show only four wells with device glyphs and 'Player N / Press (confirm)' text and CPU difficulty ('‹ Difficulty ›'); no SubViewport fighters, no character slider, no ready stance. Pose machinery exists only for the editor (game/scripts/ui/character_editor.gd STANDING/CONFIRMED/INSPECT L34-52, _process L305-318) and the title (title_screen.gd:_studio/_salute L36-69). docs/ui/small_anims.md s.D lists 'Character Select Ready Pose (08-ready.jpg)' as an unscored target.
- **Evidence:** docs/ui/original_ui_spec.md §2 row 6; docs/ui/small_anims.md §2.D; research/spec/ui_hud.md §4 (frames/ui/06-join.jpg, 07-ai.jpg, 08-ready.jpg); research/motion/menu_editor_poses/study.md (sD5j8GSyq4k frames 2810-2910); /workspace/plastic-dojo-research-frames/reports/audio_menus.md §1 (cOZJkHw1MEw 0:37-0:51); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/06-join.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/08-ready.jpg; /workspace/plastic-dojo-rebuild/main/docs

### GAP-223 [P0] Missing Solo Challenge & Tutorial Loading Screens (Circular Portrait, Overhanging Art & Lore Copy)
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Each loading card carries unique authored text. Multiplayer mode cards show a pictogram, the mode name and its rules line ('Defeat your opponents as many times as possible to win the game.') plus a rotating gameplay tip ('Use different attacks to surprise your opponent!'). Challenge/tutorial cards carry Bao lore ('Master Bao is a loner... he reeks of fish'; Sharpshooter 'The Devil's Frisbee' about shuriken accuracy; Way of the Firefly about catching/frying fish) with a Bao proverb in the footer ('Crab who walks in straight line is drunk.'). The controller-flip instruction 'TURN the wireless controller UPSIDE DOWN to start MEDITATING' is delivered via a card.
- **Ours (`main` @ `3b37c0a`):** No tip/proverb/description strings exist for loading. The only hint system is the in-match control hint timer (game/scripts/ui/combat_hud.gd:_hint_seconds L35, toggled by pad_router.gd:match_hints L41/783), which is not a loading tip pool. Tutorial lesson text lives in game/scripts/challenges/solo_tutorial.gd (TITLES L11, lesson arrays ~L24) and is shown only after the arena has loaded; Meditation instruction is never presented on a card.
- **Evidence:** research/spec/ui_hud.md §7 (frames/ui/14-tutorial.jpg, 4F.424); /workspace/plastic-dojo-research-frames/reports/challenges_and_tutorial.md §3 (4FBm7_KmQbI 11:20-11:26); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/09-deathmatch.jpg ('Use different attacks to surprise your opponent!' tip, rules line); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/14-tutorial.jpg (Bao lore + 'Crab who walks in straight line is drunk.'); /workspace/plastic-dojo-rebuild/main/research/

### GAP-224 [P0] Missing Multiplayer Mode Loading Screen (Sunburst Card, Mode Pictogram, Tips & Yin-Yang Spinner)
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Launching a multiplayer match displays a full-screen yellow sunburst loading card (e.g., Deathmatch 09-deathmatch.jpg, Dodgeball 5b.275, Meditation tip gZvqGoZZ3Ys 02:58-03:06) with a large mode pictogram, mode title, rules description, horizontal divider, miniature Master Bao beside a gameplay tip/proverb, and a rotating yin-yang spinner at bottom-right (1132, 643) while a low transition hit plays and menu music fades to silence.
- **Ours (`main` @ `3b37c0a`):** game/scripts/main.gd (_start_match) loads glade_match.tscn synchronously in a single frame with no loading screen scene or UI control at all. Line 156 calls music.set_context(&"loading"), which is immediately overwritten synchronously on line 185 by music.play_match(stage, _music_round), so neither the visual loading card, Master Bao tips, yin-yang spinner, nor the 1.25 s menu music fadeout ever occur.
- **Evidence:** research/spec/ui_hud.md §3 (frames/ui/09-deathmatch.jpg, 5b.275); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §6 & §8 (gZvqGoZZ3Ys 02:58-03:06); /workspace/plastic-dojo-research-frames/reports/audio_menus.md §1 (cOZJkHw1MEw 0:57-1:00); research/audio-music.md (Engine integration)

### GAP-225 [P0] Missing Pre-Match Arena Establishing Shot & Individual Fighter Close-Up Introductions
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Every multiplayer match opens with an ~8-10 s theatrical sequence: a wide establishing shot of the arena with ambient bird calls and Chinese-style intro strings, followed by sequential ~2 s camera close-ups centering each fighter with large Player N labels, rear controller + stick diagrams, and distinct exaggerated martial-arts intro vocalizations/poses (burble, warbling trill, nasal chatter, Bao murmur, Hip flutter) before pulling back to wide match framing for the Go! burst.
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_match.gd (_ready, _spawn_fighters) drops immediately into live combat on tick 0 with game/scripts/camera/arena_camera.gd (frame_opening) cutting straight to the wide group shot, game/scripts/ui/combat_hud.gd (show_start = true) firing Go! immediately, and game/scripts/audio/arena_voices.gd (_ready) playing round.go on frame 0. Consequently, ui/round.reveal.wav and 6 intro voice assets (intro.burble, intro.falsetto, intro.nasal, intro.quiet, intro.rising_vowel, intro.bao) in game/assets/audio/voice/voice_manifest.json are never played.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §5 & §9 (4RphqKqOZOE 0:00-0:12); /workspace/plastic-dojo-research-frames/reports/audio_menus.md §1 (cOZJkHw1MEw 1:00-1:10); /workspace/plastic-dojo-research-frames/reports/audio_combat.md §3 (4RphqKqOZOE 0:04-0:10); research/spec/ui_hud.md §8 (cO.63-69, 17-go.jpg); research/audio-call-ui-v4.md (noting no player close-up in current arena flow)

### GAP-226 [P0] Missing Screen-to-Screen Upward Panel Retract Wipe & Warm Yellow-Orange Glow Transition
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P0`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Major screen transitions (e.g., Main Menu -> Multiplayer at cOZJkHw1MEw 17.55-17.75 s and Select Character -> Loading card at 56.25-57.05 s) use a signature toy-card wipe: the outgoing panel retracts upward in ~0.20 s, leaving a warm horizontal yellow-to-orange glow band for ~0.40 s, before the incoming card drops/snaps into place over ~0.15 s.
- **Ours (`main` @ `3b37c0a`):** All screen transitions in game/scripts/ui/title_screen_flow.gd (_select, home), game/scripts/main.gd (_open_scene, _close_scene, _start_match, _return_to_menu), and game/scripts/challenges/solo_challenges.gd (show_menu, start_challenge) perform instant 0-frame hard cuts via hide()/show()/add_child()/queue_free() with no upward retraction, no yellow-orange glow band, and no incoming card wipe.
- **Evidence:** docs/ui/original_ui_spec.md §2 (Transitions & Motion Timing Targets); research/spec/ui_hud.md §3 (cO 17.55-17.75 s) & §4 (cO 56.25-57.05 s)

### GAP-227 [P0] No loading screen at all (Bao portrait card on sunburst with title, copy, miniature teacher + saying)
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Every match/challenge/tutorial launch passes through a full-screen loading card on a yellow sunburst: a circular portrait cutout (Master Bao with fish overhanging the rays for Tutorial; mode pictogram for Deathmatch), a centered outlined title ('Tutorial', 'Deathmatch'), a description/lore paragraph or two, a divider, a miniature teacher icon next to a one-line tip/saying, and a rotating yin-yang spinner at the bottom right. A bare 'Loading' state (low fan of rays + 'Loading' + same spinner) is also used for short loads (e.g. returning to Challenges).
- **Ours (`main` @ `3b37c0a`):** Nothing is drawn. game/scripts/main.gd:_start_match() (L151-193) only calls music.set_context(&"loading") (L160), hides the menu and instantiates the arena synchronously; game/scripts/ui/title_screen_flow.gd:before_match() (L152-158) just hides the title. game/scripts/challenges/solo_challenges.gd:_menu_input() (L343-351) calls start_challenge() directly after a 'challenge.page' cue. A grep for loading/Loading across game/scripts and game/scenes finds no UI, scene, texture or script for a loading card (only music_director.gd L126-143 'loading' fade). Result: hard cut from menu to arena.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/14-tutorial.jpg (Tutorial loading card); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/09-deathmatch.jpg (Deathmatch loading card, card rect 16,8,1248,700); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md section 'Rules and loading' + '7. Tutorial and speech cards' (4F.410 'Loading' 580,552,108,48; 4F.424 Survival card); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md s.8 (loading-screen instruction card visible >=8 s, gZvqGoZZ3Ys 02:58-03:06); /workspace/plastic-dojo-research-frames/reports/audio_menus.md row cOZJkHw1MEw 00:57-01:00 'Loading screen'; /workspace/plastic-dojo-rebuild/main/research/reference/challenges.md L84 (4FBm7_KmQbI 11:20 Sharpshooter card, 'The Devil's Frisbee'); 4FBm7_KmQbI 22:50 Way of the Firefly card; rACwTMDssIE 00:09 Tutorial card

### GAP-228 [P1] Meditate Lacks True 3D Crossed-Leg Lotus Pose & Suppresses Per-Orb Chi-to-Health Transfer Pulses
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Meditate levitates the fighter with a gentle sine bob in a true crossed-ankle lotus posture (knees flared outward, ankles crossed beneath hips) with relaxed cupped/opening arms, backed by a clean sky-blue backlight aura and visible dual-node chi-to-health pulses draining blue Chi into warm golden-green healing flashes.
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_ready_stance.gd (_face_camera, _gesture) folds legs purely in the 2D XY plane (leg.pole = Basis.IDENTITY) into an open frog-squat silhouette with rigid goalpost arms. game/scripts/vfx/combat_vfx.gd (_draw_source &"chi_aura") stacks 6 bright additive layers including a dense white BEAD over the torso, while trigger(&"chi_pulse", lines 324-328) explicitly returns early during sustained meditation, suppressing the visible per-orb chi-to-health transfer pulse.
- **Evidence:** docs/ui/small_anims.md §1 & §2.C.1 (chi_meditate_firefly score 5.6 vs 8.0+ target); research/motion/chi_meditate_firefly/study_v6.md (rACwTMDssIE 137.47 s); /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section 2.C.1 (08_chi_moves__meditate.png); /workspace/plastic-dojo-rebuild/main/research/01-combat-controls-chi.md L76/L323; /workspace/plastic-dojo-rebuild/main/research/08-clean-room-spec-and-roadmap.md L45 (~18% HP/orb, ~0.5 s delay)

### GAP-229 [P1] Missing Modal Slide-Down & Upward-Retract Animations on Settings Back, Pause, Results, Editor Exit & Tutorial Cards
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Overlay sheets consistently animate in and out (~0.15-0.20 s ease-out drop-in and ease-in upward retraction): Settings (cO 29.85-29.95 s), AI Setup retracting upward (cO.49), Pause/Options dropping in (4F 1404.3-1404.5 s), Finished card descending from above (cO 274.58-274.75 s), Editor Exit/Saving dialogs (cO.575), and Master Bao's Tutorial speech cards descending over the live Glade scene (4F 72.75-72.92 s).
- **Ours (`main` @ `3b37c0a`):** Only game/scripts/ui/mode_level_select.gd animates Settings opening (_slide = 1.0), and its back() snaps shut with zero upward retraction. All other overlays — game/scripts/ui/controller_overlay.gd (Pause, Finished/Details, Rematch, Disconnect), controller_menu.gd, controller_settings.gd, quick_match.gd, character_editor.gd (_dialog), and game/scripts/challenges/solo_hud.gd (_lesson, _results) — appear and vanish instantaneously with no slide/retract motion.
- **Evidence:** docs/ui/original_ui_spec.md §2 (Transitions & Motion Timing Targets); research/spec/ui_hud.md §3 (cO 29.85-29.95 s), §4 (cO.49), §5 (cO.575), §7 (4F 72.75-72.92 s), §9 (4F 1404.3-1404.5 s, cO 274.58-274.75 s); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L277 (15 Opening speech comes down at 4F 72.75-72.92 s), L229 (cO.575-576), L507; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/15-speech.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/25-medal.j

### GAP-230 [P1] Missing Stagger/Dizzy & Fish-Stun Micro-Animations and Star Particle Tells
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Beyond standard HurtHigh/HurtMid/HurtLow reactions (StaticPoseData.xml), guard breaks and thrown-fish impacts briefly daze/stun fighters with wobbling stagger/dizzy micro-animations and star particle cues (prototype Data/Textures/particles/FiveStar.dds).
- **Ours (`main` @ `3b37c0a`):** game/scripts/physics/active_ragdoll_fighter.gd defines only 4 hit tiers (LIGHT, HEAVY_STAGGER, LAUNCH, SWEEP_KNOCKDOWN) sampling 3 takes of hit_reactions with no dizzy/dazed idle micro-animation, no circling-stars VFX in game/scripts/vfx/combat_vfx.gd, and no fish-impact stun animation in game/scripts/modes/capture_the_fish_mode.gd or throwable_mode.gd.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Poses/StaticPoseData.xml (HurtHigh, HurtMid, HurtLow); Data/Textures/particles/FiveStar.dds; research/06-ui-ux-presentation-footage.md §3 (IGN E3 2008 fish stun); /workspace/plastic-dojo-rebuild/main/research/motion/taunts_victory/study.md ('In defeat the hips stop falling a full eight source frames before the head reaches maximum tilt'); /workspace/plastic-dojo-rebuild/main/research/motion/getup_supine/ and getup_

### GAP-231 [P1] No last-ten-seconds countdown cue (timer.last_ten) wired to the match timer
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** The final ten seconds of a timed round have a dedicated periodic probe-tone cue (f0 ~165/349/667 Hz bands, captured from YtO 180.414 s) in sync with the HUD timer; the HUD digits blink once the clock is low.
- **Ours (`main` @ `3b37c0a`):** game/assets/audio/ui/timer.last_ten.wav is registered in game/assets/audio/voice/voice_manifest.json and game/scripts/audio/audio_bank.gd (VOICE_KEYS), but timer.last_ten is never called anywhere in game/scripts/ui/combat_hud.gd, game/scripts/challenges/solo_hud.gd, game/scripts/matches/glade_match.gd, game/scripts/modes/mode_base.gd, or game/scripts/challenges/solo_challenges.gd. In addition, combat_hud.gd:142 and solo_hud.gd:103 only begin blinking at seconds_left < 8 instead of <= 10, completely silently.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/audio/v2_voice_spec/timer.last_ten.json ('Final ten seconds of a timed round', YtO 180.414 s); /workspace/plastic-dojo-rebuild/main/research/audio/v2_voice_spec/index.md L63; /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md s.9 ('Countdown expiration to winner reveal ~2 s', 4RphqKqOZOE 01:12-01:14); game/assets/audio/ui/timer.last_ten.wav; game/assets/audio/voice/voice_manifest.json; research/spec/ui_hud.md §8 (cO.250-257); game/s

### GAP-232 [P1] No rotating yin-yang spinner or Saving / Registering Highscore / Creating Save Game progress dialogs
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), Gemini Neon (agy)
- **Original (console):** A small rotating yin-yang sits in the bottom-right corner (px 1132,643,39x39) of every loading card. Editor exit -> Saving uses a centered yellow-orange panel with the same yin-yang progress indicator and a power/PS-button/HDD warning; challenge completion chains Registering Highscore (cO.500) -> Saving Game (cO.501) -> Loading (cO.508) -> Challenges (cO.509); first boot shows 'Creating Save Game' (white on black, lower-right yin-yang) and 'Adjust Screen Size'.
- **Ours (`main` @ `3b37c0a`):** No spinner or progress dialogs. game/scripts/ui/character_editor.gd:accept() (L373-395) saves synchronously via save_preset() and immediately plays VoiceBank.cue(&"editor.save") then show_slots(); _draw_dialog() (L622) only draws the exit-choice dialog. game/scripts/challenges/solo_hud.gd (L223) draws a 'Highscore' heading in the results panel but there is no Registering/Saving/Loading sequence. The only first-run screen is 'Adjust Screen' in game/scripts/ui/controller_settings.gd (L7, L107); there is no 'Creating Save Game' screen. Audio cue post.save is in audio_bank.gd VOICE_KEYS but never called.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/09-deathmatch.jpg (Yin-yang 1132,643,39,39 per ui_hud.md table); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L13 (Creating Save Game / Adjust Screen Size), L229 (cO.575-576 exit dialog -> saving panel), L507 (cO.498-509 Registering Highscore / Saving Game / Loading sequence), 4F.405 Saving Game dialog 228,196,824,330; /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md s.1 'Exit confirmation and saving

### GAP-233 [P1] Taunt & Victory Pose Lock Torso/Head Yaw to 0°, Clip Guard Arm & Overblow Taunt Sternum VFX
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Taunt and victory poses twist torso ±35-45° toward the gesturing side with head yaw ±25-30°, sweep the extended arm horizontally (+10° to +25°), fold the opposite guard arm cleanly in front (+Z) of the sternum/chin (~115° elbow bend), and bend knees 15-25° with weight shift; taunts emit subtle golden sparkles with clean overhead glyph prompts rather than a blinding torso orb.
- **Ours (`main` @ `3b37c0a`):** One shared clip for all fighters: game/scripts/physics/active_ragdoll_fighter.gd _special_pose() L2349-2350 samples Motion.TAUNT (game/scripts/physics/motion_keypose_v2.gd L47, TAUNT_ARMS L54, VICTORY_ARMS L66) for both taunt and victory (+57 tick offset). docs/ui/small_anims.md s.2A scores Taunts/Victory at 5.8/10 vs 8.0 target and lists locked 0 deg torso/head yaw, drooping arm and -Z guard-arm clipping as open bugs. WINDOWS taunt Vector3i(12,24,21) (fighter L56).
- **Evidence:** docs/ui/small_anims.md §1 & §2.A (taunts_victory score 5.8 vs 8.0+ target); research/motion/taunts_victory/study_v6.md (1ueveCIqD-Q 37.10 s, cOZJkHw1MEw 261.73 s); /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section 2.A (compare/gameplay_sbs/v6/taunt-chi/09_grab_throw_taunt.mp4); /workspace/plastic-dojo-rebuild/main/research/motion/taunts_victory/study.md (hill taunt K take 1ueveCIqD-Q 37.10-38.04 s, ticks 0-56); /workspace/plastic-dojo-rebuild/main/research/motion/taunts_victory

### GAP-234 [P1] Victory Spotlight Framing Too Close, Fast Sunburst Spin, Short Hold & Missing Reason Ribbon / Defeat Poses
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** At match end, a ~2.0 s arena close-in precedes the WINNER! spotlight (4RphqKqOZOE 1:11-1:14, cOZJkHw1MEw 4:15.9-4:17.9), pulling back enough to frame the full figure + arena backdrop against a gently spinning bright golden-yellow 24-ray sunburst, WINNER! arched header, player name, and conditional orange reason ribbon (Score Limit Reached in 23-winner.jpg) held ≥3 s before Finished slides in; defeated fighters show slumped/knocked-out states.
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_match.gd holds only 0.5 s (ArenaCamera.WINNER_HOLD = 30.0/60.0) before cutting to a tight camera (distance = 4.28 in _follow_winner), spins game/scripts/vfx/winner_rays.gdshader at 78°/s (~3-4x too fast), auto-exits at _reset_delay = 3.0 s, and freezes non-winners in place via PROCESS_MODE_DISABLED with no defeat poses. game/scripts/ui/combat_hud.gd (_draw_result) omits the Score Limit Reached / Time Up orange ribbon.
- **Evidence:** docs/ui/small_anims.md §2.A.2; docs/ui/original_ui_spec.md §2 row 11; research/spec/ui_hud.md §9 (frames/ui/23-winner.jpg, cO 255.9-257.9 s); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §4 (4RphqKqOZOE 1:11-1:17); /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section 2.A.2 (23-winner.jpg); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/23-winner.jpg; /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md s.4 (4RphqKqOZOE 01:14 ra

### GAP-235 [P1] 'Go!' / 'FIGHT!' start banner never shown in real matches
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** On match start a sunburst 'Go!' burst pops at screen center (17-go.jpg), synchronized with the gong/announcer; HUD then goes to the persistent state.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd defines BANNERS {"Go!","FIGHT!","KO"} (L16) and _draw_banner() (L270-281), but game/scenes/matches/glade_match.tscn L36 sets show_start = false and glade_match.gd calls hud.show_banner() only for "KO" (L365). Same show_start=false in game/scenes/challenges/solo_challenges.tscn L25. So audio (arena_voices.gd L34-36 round.go + announcer 'round'/'fight') plays with no visual banner; 'FIGHT!' is never used.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/17-go.jpg; /workspace/plastic-dojo-rebuild/main/REVIEW.md L610/L717 (Go! sunburst compared against console 17-go); /workspace/plastic-dojo-research-frames/reports/audio_combat.md s.5 row 4RphqKqOZOE 00:10-00:12 ('Combat begins ... gong')

### GAP-236 [P1] Character Editor Missing Distinct Tab-Switch Sound, Locked-Item Feedback & Exit-Without-Saving Cue
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** In the Character Editor (cOZJkHw1MEw 08:40-09:20), moving across tiles plays sharp dry plastic 'tok/tak' taps, switching clothing category tabs plays a distinct lower resonant 'bloop', and equipping parts plays a soft rounded bubble-like 'plop/pop'.
- **Ours (`main` @ `3b37c0a`):** In game/scripts/ui/character_editor.gd (_unhandled_input, lines 473-499), L1/R1 category tab switches (ui_previous/ui_next) and Square Rewards (ui_rewards) both play the identical editor.move tap as grid navigation rather than a distinct tab-switch bloop. Furthermore: pressing ui_accept on a locked padlock item returns false from equip() silently with no denied/locked sound; selecting 'Exit without saving' on Page.EXIT (line 387) plays no sound at all; and moving cursor on Page.EXIT plays editor.move instead of menu.cursor.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md §2 (cOZJkHw1MEw 08:40-09:20); game/scripts/ui/character_editor.gd:238-244, 369-388, 473-499

### GAP-237 [P1] Character Editor Theme Song Missing Iconic Comedic Vocals, Chinese-Opera Verse, Vinyl Scratches & Shouts
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** The Character Editor plays the game's signature vocal theme song (UXdyNcgL028, cOZJkHw1MEw 08:34-09:20): a 95-100 BPM pop-funk loop with sweet female English chorus + layered 'Plastic Dojo' call-and-response harmonies, abrupt 'wicka-wicka' vinyl-scratch breakdowns, rhythmic male 'Ha! Huh!' kung fu shouts, comical squeaks, and an exaggerated nasal Chinese-opera-style second verse.
- **Ours (`main` @ `3b37c0a`):** game/assets/audio/music/editor.ogg (synthesized via game/tools/gen_music.py) uses only a wordless formant synth ('The singer remains wordless' per research/audio-music.md), lacking the 'Plastic Dojo' vocal hook, layered call-and-response chorus, vinyl-scratch breakdown cuts, kung fu exclamation chops, and operatic verse.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md §3 (UXdyNcgL028 0:00-1:30); research/audio-music.md (Wave 5 listening pass · Editor, Neon v3 score 5.0/10)

### GAP-238 [P1] Chi Lightning Ball, Chi Slam & Firefly Dash Pose, Aura & Recovery Micro-Animation Deltas
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Lightning Ball cups the orb tightly between both hands at center abdomen, leans back -25° into a 50° knee crouch, and whips overhand; Chi Slam raises arms into a high overhead V before driving down into a capped 3D hemispherical cobalt shockwave dome that crumples opponents; Firefly Dash launches horizontally like a torpedo with glowing limbs, a golden comet tail, blossom burst, and smooth tucked landing recovery.
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_ready_stance.gd (_gesture) holds a single static frontal arm cup for lightning_ball while _action_tick <= 18; game/scripts/vfx/combat_vfx.gd (_draw_burst &"slam") uses a flat 2D billboard DOME mask that fades abruptly without a 3D hemispherical cap; _firefly() renders a blue cloud without glowing fighter limbs or golden comet tail; and game/scripts/physics/active_ragdoll_fighter.gd (lines 1023-1031) transitions Firefly post-contact into a passive SWEEP_KNOCKDOWN tumble rather than a tucked landing recovery.
- **Evidence:** docs/ui/small_anims.md §1, §2.B & §2.C.2 (chi_lightning_slam 5.8, chi_meditate_firefly 5.6 vs 8.0+ target); research/motion/chi_lightning_slam/study_v6.md; research/motion/chi_meditate_firefly/study_v6.md; research/06-ui-ux-presentation-footage.md §3

### GAP-239 [P1] Eight Authored UI & Sting Audio Assets Completely Unwired in Gameplay/Menu Scripts
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Distinct UI and feedback cues accompany tutorial card appearance (lesson.show), shifting focus to the Game Mode column (menu.mode_focus), browsing fighters in Select Character (menu.fighter_cycle), arena reveal (round.reveal), target scoring (score.target), all-challenges completion trophy unlock (reward.all_challenges), post-match save (post.save), and Connect Online/Ranking Board prompts (menu.online_prompt).
- **Ours (`main` @ `3b37c0a`):** All 8 files exist under game/assets/audio/ui/ and are registered in game/assets/audio/voice/voice_manifest.json, yet zero scripts outside audio_bank.gd/voice_bank.gd ever dispatch them: solo_tutorial.gd (_show_card) never calls lesson.show, mode_level_select.gd (accept) uses generic menu.accept instead of menu.mode_focus, solo_challenges.gd never triggers score.target or reward.all_challenges, and menu.fighter_cycle, round.reveal, post.save, and menu.online_prompt are completely dead assets.
- **Evidence:** game/assets/audio/ui/ (lesson.show.wav, menu.mode_focus.wav, menu.fighter_cycle.wav, round.reveal.wav, score.target.wav, reward.all_challenges.ogg, post.save.wav, menu.online_prompt.wav); game/assets/audio/voice/voice_manifest.json; research/audio-call-ui-v4.md (noting solo host has no separate All Challenges unlock)

### GAP-240 [P1] Firefly dash small-anim polish: not a horizontal torpedo, no comet tail / blossom-burst fidelity, stiff landing
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Firefly launch aligns the body along the flight vector (arms swept forward, legs trailing), leaves a golden comet tail, ends with a blossom burst plus regular disc fragments on contact, then a smooth tucked landing recovery.
- **Ours (`main` @ `3b37c0a`):** fighter 'firefly' pose = Motion.MEDITATE ticks 239-321 (active_ragdoll_fighter.gd L2368-2372) with WINDOWS firefly Vector3i(4,22,12). small_anims.md s.2.C.2 reports an inverted tree-hugging stall drop, no signature comet tail, irregular fragments and stiff plank landing.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section 2.C.2; /workspace/plastic-dojo-rebuild/main/research/motion/chi_meditate_firefly/study_v6.md

### GAP-241 [P1] Free Pose Restricted to King of the Hill Only, Lacks Walking Free-Pose & Full-Body Puppet Control
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Holding L2 or R2 with analog sticks enables Free Pose in any multiplayer mode (accelerating points on the Hill in KOTH and acting as expressive puppet taunting anywhere), supporting both standing full-limb posing (StandingPoseFreePosing controlling hands and feet) and walking while free-posing (FreePosingWalk).
- **Ours (`main` @ `3b37c0a`):** game/scripts/matches/glade_match.gd (_pose_input, line 506) hard-returns if mode_name != "King of the Hill", completely disabling Free Pose in Deathmatch, Capture the Fish, and Dodgeball. Line 404 zeroes movement during free_pose (blocks walking while posing), and game/scripts/physics/active_ragdoll_fighter.gd (lines 2842-2846) only maps stick angles to upper/rear_upper arms with rigid ±12° elbow offsets instead of independent forearm/hand/foot puppetry.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Poses/StaticPoseData.xml (StandingPoseFreePosing, FreePosingWalk); research/06-ui-ux-presentation-footage.md §1.11 & §2; research/spec/gameplay/cam_input_ai_audio_deep.md (Inputs and timing: Free Pose)

### GAP-242 [P1] Intro fighter voices exist as assets but are never used for the match introduction
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Each fighter gets a comically prolonged rising/falling martial-arts cry during their introduction shot (high nasal squeals vs. deep throaty grunts), layered over the stage-intro music before the gong.
- **Ours (`main` @ `3b37c0a`):** game/assets/audio/voice/intro.{burble,chatter,falsetto,hip,mask_growl,nasal,rising_vowel,bao,trill}_*.ogg and VOICE_KEYS entries intro.* (game/scripts/audio/audio_bank.gd L45-46) are present, but the only caller is game/scripts/audio/arena_voices.gd L105-110, which re-uses intro.hip/mask_growl/trill/chatter as the TAUNT/victory grunt (poses[i]). No intro sequence triggers intro.burble/falsetto/nasal/rising_vowel/bao. Match start plays only round.go + announcer 'round'/'fight' (arena_voices.gd L34-36).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md row cOZJkHw1MEw 01:04-01:10 (individual fighter introductions); /workspace/plastic-dojo-research-frames/reports/audio_combat.md s.5 rows 4RphqKqOZOE 00:05-00:10 (fighter introductions with character gibberish); /workspace/plastic-dojo-research-frames/reports/audio_combat.md 'Fighter personalities' takeaway

### GAP-243 [P1] Lightning-ball charge/throw and slam wind-up small anims below target
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Lightning ball: orb cupped between both hands at abdomen (elbows ~100 deg, knees ~30 deg), lean back -25 deg into ~50 deg crouch then overhand whip with follow-through, tight electric-blue trail. Slam: arms raise overhead then drive down; capped hemispherical shockwave dome; opponent crumples.
- **Ours (`main` @ `3b37c0a`):** active_ragdoll_fighter.gd L2352-2361 samples Motion.LIGHTNING; docs/ui/small_anims.md s.2.B scores 5.8/10 and lists one-handed hip hold, underhand scoop, inverted arms/frog squat, premature flat white ground blast and capless dome as open.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section 2.B (08_chi_moves__lightning_ball.png / __slam.png); /workspace/plastic-dojo-rebuild/main/research/motion/chi_lightning_slam/study_v6.md

### GAP-244 [P1] Missing Loading-Screen Transition Hit & Spacious Stage-Intro Musical Cue Before Combat Groove
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Confirming into a match plays a low resonant transition hit while menu music fades rapidly to silence over the loading card (cOZJkHw1MEw 0:57-1:00), then enters a spacious theatrical Chinese-style string and cymbal shimmer intro cue during stage/fighter introductions (cOZJkHw1MEw 1:00-1:04, 4RphqKqOZOE 0:00-0:05) before the percussion-driven combat groove kicks in at the Go! gong (4RphqKqOZOE 0:10-0:12).
- **Ours (`main` @ `3b37c0a`):** game/scripts/main.gd (_start_match, lines 156 & 185) calls music.set_context(&"loading") and music.play_match() synchronously back-to-back, producing an instant 0.22 s crossfade from menu.ogg straight into full-tempo combat music with no loading transition hit, no fade-to-silence gap, and no separate spacious stage-introduction cue.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md §1 (cOZJkHw1MEw 0:57-1:04); /workspace/plastic-dojo-research-frames/reports/audio_combat.md §5 (4RphqKqOZOE 0:00-0:12); game/scripts/main.gd:156, 185; game/scripts/audio/music_director.gd:126-144

### GAP-245 [P1] Missing Selection Highlight Easing, Active Editor Tab Scale-Pop & Boot White Fade / Title Text Tilt
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Boot shows a packaged Bao card and warning screen fading through white into the Title screen (sD.1, sD.13, sD.17); Main Menu lines gently tilt baseline across selections (sD 17.5/26.5 s); the magenta selection pill eases smoothly (~0.08 s spring) between Level/Mode/Challenge rows; and the active Character Editor category tab enlarges ~1.18x with white rim glow.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen.gd has no boot splash, warning screen, white fade-in, or oscillating menu baseline tilt; game/scripts/ui/mode_level_select.gd (ROW_Y[selected] - 5) and game/scripts/challenges/solo_hud.gd (167 + 44 * selection) snap the pink selection bar instantaneously with no easing; and game/scripts/ui/character_editor.gd swaps pre-rendered TABS tiles with zero scale-spring animation.
- **Evidence:** docs/ui/original_ui_spec.md §2 (Selection highlight & timing targets); research/spec/ui_hud.md §1 (sD.1, sD.13, sD.17), §2 (sD 17.5 & 26.5 s), §5 (11-editor.jpg)

### GAP-246 [P1] Missing Stage Preview Camera Swoop & Mechanical Hub-and-Rod Mode Icon Carousel
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** On the Multiplayer Level/Mode screen, entering or switching stages opens on sunburst rays and sweeps the stage preview through a tilted 3D-like view settling over ~0.6 s (cO 17.75-18.35 s); switching Game Modes pivots orange white-outlined illustrated icons on thin mechanical rods around a bottom-notch hub so outgoing and incoming silhouettes rotate simultaneously (n7a2gDxcmUo 3216-3221 s).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/mode_level_select.gd (_draw, _process) swaps static 2D preview_*.png images with a simple linear canvas angle decay (_tilt = signi(step) * 1.25) and flips a single static ICONS sprite (_turn = signi(step) * PI) with no mechanical support rods, no hub pivot, no simultaneous outgoing+incoming dual-icon overlap, and no 3D camera swoop.
- **Evidence:** research/spec/ui_hud.md §3 (Moving mode icons: n7a2gDxcmUo 3216-3221 s; Motion: cO 17.75-18.35 s, 29.05-29.75 s)

### GAP-247 [P1] No 'Finished' scoreboard panel / FINISHED! callout between timer expiry and WINNER!
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** At time-up a 'Finished' panel appears over the darkened arena: a yellow plastic card with a small Bao icon, 'Player / Score' table sorted with a crown on the leader and colored triangle markers, and footer 'Triangle Details / Circle Ok'. Then the WINNER! spotlight. (~2 s time-up -> reveal, >=3 s winner hold.)
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd:show_result() (L~124-133) and _draw_result() (L284-303) draw only 'WINNER!'/'TIE!' text + 'Player N' over the radial aperture; there is no Finished table, crown/triangle rows or Details page (the Details/Statistics page exists only in game/scripts/challenges/solo_hud.gd). arena_voices.gd:_finish() (L129-144) plays the announcer 'finish' call and finish_cheer with no corresponding on-screen callout.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/24-finished.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L471 (Small Bao and Finished 570,126,130,108); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md s.4 (4RphqKqOZOE 01:11-01:17: ~2 s to winner graphic, >=3 s hold)

### GAP-248 [P1] No screen wipe / slide transitions between menu cards (title -> menu -> scenes)
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Menu cards transition with an authored wipe: the outgoing panel retracts upward in ~0.20 s, a warm yellow-to-orange horizontal glow band holds ~0.40 s, then the incoming card snaps/slides in over ~0.15 s (cO 56.25-57.05 s). Settings / AI Setup sheets slide down (~0.18 s ease-out) and retract upward (~0.15 s ease-in); active pill eases between rows (~0.08 s spring) and the active editor tab scales ~1.18x with a white rim.
- **Ours (`main` @ `3b37c0a`):** All scene changes are instantaneous visibility swaps: game/scripts/ui/title_screen_flow.gd:_select() (L100-109) calls title.hide() then menu.show()/host._open_scene(); game/scripts/main.gd:_open_scene() (L76-91) does menu.hide() + add_child(screen) and _close_scene() (L101-108) queue_free + home(). No wipe node, glow band, tween or shader exists (grep for tween/wipe/curtain in game/scripts returns nothing UI-related). Only intra-card motion exists: mode_level_select.gd _tilt/_turn/_slide (L65-68, L206-211).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md 'Transitions & Motion Timing Targets' (cO 56.25-57.05 s wipe; modal 0.18/0.15 s; pill 0.08 s; tab 1.18x); /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L155 (cO.49 settings sheet retracts upward while slots flash) ; /workspace/plastic-dojo-research-frames/reports/audio_menus.md rows cOZJkHw1MEw 00:17-00:18 and 00:36-00:37 (each confirm coincides with a card transition)

### GAP-249 [P1] No stage preview / mode pictogram on the pre-match card; stage intro is a hard cut into live arena
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** After the loading card the stage appears with a theatrical stage-introduction (Chinese-style strings/cymbal shimmer cue) while the camera successively centers each fighter with large bottom player labels (~2 s each, ~8 s for four players) before the gong. The loading card itself shows the mode pictogram (two fighters + ball arc for Dodgeball) rather than a stage render.
- **Ours (`main` @ `3b37c0a`):** game/scripts/main.gd:_start_match() instantiates the arena and the match begins immediately; game/scripts/matches/glade_match.gd:_spawn_fighters() (L264-300) sets camera.hold_opening only for 2P Glade Deathmatch and camera.frame_opening() (arena_camera.gd L93-103) simply cuts to the shared composition for 3-4P. No introduction pans, no player-name labels, no mode pictogram art (mode icons exist only as menu textures game/scenes/ui/modes_0.png, modes_1.png used in mode_level_select.gd L21).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md s.3/9 (4RphqKqOZOE 00:02-00:08 per-player intro ~2 s, 00:02-00:10 four-player intro ~8 s, labels near bottom); /workspace/plastic-dojo-research-frames/reports/audio_menus.md rows cOZJkHw1MEw 01:00-01:04 'Stage introduction' and 01:04-01:10 'Individual fighter introductions'; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L116 (Dodgeball pictogram '5b.275')

### GAP-250 [P1] No stage-intro cue / intro->groove music layering at match start; menu BPM differs
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Match audio: after the loading hit, a spacious theatrical Chinese-style stage-introduction cue (cymbal shimmer, sustained strings, ornamented melody, birds) plays during fighter intros, then a firmer rhythmic pulse with low drum and snare enters beneath the gong and the bouncy groove runs; on winner hold combat noise drops to delicate melody + chirps. Menu music: twangy bending riff (00:07-00:14) then full funk groove (00:14) ~95-105 BPM [Uncertain]; theme song ~95-100 BPM.
- **Ours (`main` @ `3b37c0a`):** game/scripts/audio/music_director.gd:play_match() (L115-116) picks one pooled loop (STAGE_POOLS L9-18) and crossfades in 0.22 s at menu->match; main.gd L160 fades menu out over 1.25 s ('loading' L139-143) and then there is silence until play_match(). There is no separate intro stinger, no on-gong layer entry, and results context simply holds the cue (L137-138). Menu loop is menu.ogg at 120 BPM / 80 s (game/assets/audio/music/music_manifest.json), vs ~95-105 BPM estimate; editor.ogg 92 BPM.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_combat.md s.5 rows 4RphqKqOZOE 00:00-00:12 and 01:14-01:18; /workspace/plastic-dojo-research-frames/reports/audio_menus.md rows cOZJkHw1MEw 00:07-00:18, 00:57-01:04 and s.3 Theme Song (95-100 BPM [Uncertain]); /workspace/plastic-dojo-rebuild/main/research/audio-music.md L17 (loading context fades out)

### GAP-251 [P1] Settings sheet retracts upward only in spec; ours snaps shut (no retract animation, no AI-setup modal flash)
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Back/accept on the Settings card retracts the sheet upward while the character wells flash their player colors (blue, yellow, red at cO 49 s); the AI Setup modal (None/Easy/Medium/Hard/Expert/Master) slides over the wells with the same motion; Settings drops in with ease-out.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/mode_level_select.gd:accept() sets _slide = 1.0 (L135-141) so the sheet drops in (drawn in _draw_settings() L253-258 as -640*_slide^2), but back() (L145-160) and the Page.SETTINGS->confirm path simply change `page` with no reverse _slide, so the sheet vanishes instantly. There is no AI Setup modal or per-seat color flash; CPU choice lives in the Players lobby (controller_menu.gd L125-132, controller_panel.gd _draw_players) as a left/right difficulty text.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/docs/ui/original_ui_spec.md 'Settings / AI Setup modal' timing; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L155 ('The settings sheet retracts upward as the slots flash blue, yellow and red (cO.49)'); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/07-ai.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/05-settings.jpg

### GAP-252 [P1] Several authored UI cues are shipped but never triggered (silent in game)
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Original menu/UI layer has distinct sounds for: stage preview focus, mode focus, fighter browse ticks, online prompt, save completion, lesson card appearing, target score, winner reveal and countdown. Menu browsing has per-context timbres: crunchy mechanical rattle on stage list, brief percussive step + rounded swoop on mode, dry 'tak-tak-tak' on settings, hard-edged ticks on fighter browse, woody/plastic taps on AI setup.
- **Ours (`main` @ `3b37c0a`):** Assets and VOICE_KEYS exist (game/scripts/audio/audio_bank.gd L35-52; files game/assets/audio/ui/*) but no script ever plays: menu.fighter_cycle(_2).wav, menu.mode_focus.wav, menu.online_prompt.wav, post.save.wav, lesson.show.wav, score.target.wav, round.reveal.wav, round.winner_roll.ogg, timer.last_ten.wav. A repo-wide grep of game/scripts finds these keys only in audio_bank.gd. Legacy CUES gong_start/gong_ko/menu_click (audio_bank.gd L8-19) are also never played. Stage/mode/settings do use menu.arena / menu.mode_cycle / menu.cursor (mode_level_select.gd L95, L120).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md rows cOZJkHw1MEw 00:18-00:28 (stage rattles), 00:28-00:30, 00:30-00:36 (tak-tak-tak), 00:37-00:42 (fighter ticks), 00:44-00:49 (AI setup taps); /workspace/plastic-dojo-rebuild/main/research/audio/events_voice_ui.json (event definitions incl. timer.last_ten at L7704)

### GAP-253 [P1] Solo Results Fanfare Reuses Single Silver Clip for All Tiers & Drops No-Medal / Queued-Award Cues
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P1`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Solo Challenge results screens play crowd/fanfare responses with rattle across Bronze, Silver, Gold, Plastic, and even below-Bronze panels (rAC 03:51.190, cOZ 08:14.970, n7a 24:34.550, 14Z 03:35.750), and in-run unlocks can queue a second reward sting when a meta-trophy unlocks alongside a challenge medal (6sVX6rUR6i0 01:53.355).
- **Ours (`main` @ `3b37c0a`):** In game/assets/audio/voice/voice_manifest.json, all five results.* entries (results.bronze, results.silver, results.gold, results.plastic, results.no_medal) point to the exact same single file amb/results.silver_1.ogg. Additionally, game/scripts/audio/voice_bank.gd (results, lines 349-353) skips results.no_medal when tier == 0, and game/scripts/challenges/solo_challenges.gd (_award) has no queued secondary unlock chime.
- **Evidence:** game/assets/audio/voice/voice_manifest.json; game/scripts/audio/voice_bank.gd:349-353; research/audio-study-voice-ui.md (Awards and results: 6sVX6rUR6i0 01:53.355, rAC 03:51.190, cOZ 08:14.970, 14Z 03:35.750)

### GAP-254 [P2] Frozen Static 3D Figures on Title Screen & Challenges Menu and Missing Idle Head-Tracking / Fidgets
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy), Claude Sonnet 5.5 (agy)
- **Original (console):** Front-end hero compositions (Title/Main Menu 01-start.jpg, Challenges 13-challenges.jpg) present lively action-figure staging, and in-match idle breathing features buoyant plastic-puppet sway, subtle bobbing fists, and slight head tracking toward opponents rather than a frozen statue look.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen.gd (_studio, line 41) sets figures.render_target_update_mode = SubViewport.UPDATE_ONCE and game/scenes/challenges/solo_challenges.tscn (line 25) sets Figures render_target_update_mode = 1 (UPDATE_ONCE), rendering Master Bao and the flanking fighters once as completely frozen statues with zero breathing or menu gestures. In-match, game/scripts/physics/active_ragdoll_fighter.gd loops one fixed 49-tick idle_stance clip with no opponent head-tracking in game/scripts/matches/glade_ready_stance.gd and no long-idle fidgets.
- **Evidence:** docs/ui/small_anims.md §2.D; game/scripts/ui/title_screen.gd:41; game/scenes/challenges/solo_challenges.tscn:25; game/scripts/matches/glade_ready_stance.gd:371; /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section D; /workspace/plastic-dojo-rebuild/main/research/motion/idle_stance/; /workspace/plastic-dojo-rebuild/main/research/motion/menu_editor_poses/study.md ('rhythmic teaching stance', no random motion in holds)

### GAP-255 [P2] Ambient Bird/Trill Beds & Stage Hazard Motion Audio Assets Unwired
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Quiet stage intervals, introductions, and post-match winner holds let delicate naturalistic bird chirps and subtle stage environmental character emerge cleanly alongside arena ambience (4RphqKqOZOE 0:00-0:05, 1:16-1:18).
- **Ours (`main` @ `3b37c0a`):** game/assets/audio/amb/bed.chirps_1.ogg, bed.chirps_2.ogg, bed.shared_trill_1.ogg, and game/assets/audio/ui/hazard.pendulum.wav, hazard.sails.wav, and hazard.wheel.ogg are all defined in voice_manifest.json, yet neither game/scripts/audio/arena_voices.gd (which only starts a single bed.<stage> loop) nor any stage script in game/scripts/stages/*.gd ever triggers them. combat_sound.gd only fires windmill_overlap/lion_pendulum on damage, not ambient stage motion.
- **Evidence:** game/assets/audio/amb/bed.chirps_1.ogg; game/assets/audio/ui/hazard.*.wav; game/assets/audio/voice/voice_manifest.json; game/scripts/audio/arena_voices.gd:31; /workspace/plastic-dojo-research-frames/reports/audio_combat.md §4-5 (4RphqKqOZOE 0:00-0:05, 1:16-1:18)

### GAP-256 [P2] Character Editor Preview Freezes Motionless After Initial Orbit & Lacks Per-Category Swap Reactions
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** The Character Editor 3D blister case (11-editor.jpg) keeps the displayed action figure feeling alive inside its showcase, pairing part swaps with a pale-blue wash (cO 530.38-530.88 s) and responsive showcase presentation, while the Slots screen (10-slots.jpg) frames the inset between two flanking fighters.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd (_process, _pose) renders the preview SubViewport with UPDATE_ONCE; after the one-shot TURN orbit finishes at tick 301 (~3.3 s), the figure freezes completely motionless with zero idle breathing, equipping any part in equip() resets to the single static INSPECT pose with no category-specific preview reaction, and the flanking busts on Page.SLOTS (show_slots) are single-frame frozen renders.
- **Evidence:** game/scripts/ui/character_editor.gd:227-235, 286, 305-327; research/spec/ui_hud.md §5 (10-slots.jpg, 11-editor.jpg, cO 530.38-530.88 s); research/motion/menu_editor_poses/study.md

### GAP-257 [P2] Editor slot-confirm flash, fade-under-wash and saving transitions are partial
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** On slot select the figure hides behind a white flash, new top fades in under a pale blue wash while the case stays fixed (cO 530.38-530.88 s); exit dialog washes the editor toward white, then a saving panel replaces it in the same rectangle with a power/HDD warning.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd:_process() L305-320 implements the slot flash (_fade 1.0 -> pose CONFIRMED at tick 65 -> _browse at tick 101) and _fade .42 on equip (L231); the exit dialog is a plain overlay (L622 _draw_dialog) with no white wash, no saving panel replacement, no power-warning copy, and show_slots() follows immediately after save_preset() (L388-392).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L210 (cO 530.38-530.88 s fade under pale blue wash), L229 (exit dialog wash + saving panel cO.575-576); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/11-editor.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/10-slots.jpg

### GAP-258 [P2] Editor tab switch and preview refresh use the same tick as cursor movement; no category 'bloop' or springy refresh pop
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Editor cursor movement = dry 'tok' ticks; changing category/head/clothing tab = lower, more resonant 'bloop'; applying/previewing an item = soft bubble-like pop, sometimes a deeper springy pop with the preview refresh; costume equip is audibly distinct from browse.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/character_editor.gd:_unhandled_input() L511-512 plays editor.slot (slots page) or editor.move for ALL non-accept actions, including ui_previous/ui_next tab changes and ui_rewards; equip() plays editor.apply (L242) only on confirm. No separate tab cue, no rewards-open cue, no cue on turntable rotate; show_rewards()/back from rewards play only the generic menu.back.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md rows cOZJkHw1MEw 08:40-08:44 'tok tok tok', 08:44-08:49 'lower, more resonant bloop', 08:49-08:54 'soft bubble-like pops', 08:54-09:00 'deeper, springy pop'; /workspace/plastic-dojo-research-frames/reports/audio_menus.md s.4 'Costume equip'

### GAP-259 [P2] Lock-in/'AI fighters appear' sound layering is simplified: no CPU-appear laugh/yell cue, lock-in fires on pad claim not on fighter confirm
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** P1 lock-in = forceful impact + rushing sound + high 'Yeah!' (cOZJk 00:42-00:44). Choosing/adding AI fighters = punchy confirmation impact + sharp martial-arts yell + conspicuous deeper male 'ha-ha-ha-ha!' laugh with overlapping character voices (00:49-00:51).
- **Ours (`main` @ `3b37c0a`):** game/scripts/audio/voice_bank.gd:ready_voice() (L362-365) plays menu.ready + voice.yeah/ready_roar/ready_giggle/ready_laugh by seat; it is called on pad claim/join (title_screen.gd L108, controller_menu.gd L69, controller_overlay.gd L141), not on a character confirm because no select screen exists. CPU seat difficulty changes in controller_menu.gd L129-132 play only menu.cursor; there is no CPU-appear laugh/yell cue (voice.ha_pair/ready_laugh are not routed to CPU seats).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md rows cOZJkHw1MEw 00:42-00:44 and 00:49-00:51; /workspace/plastic-dojo-research-frames/reports/audio_menus.md s.4 key findings 'Confirm / Select'

### GAP-260 [P2] Master Bao menu animations are frozen: title salute is a one-shot render, Bao selector shader unused in menus
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Master Bao appears in menus with motion: enters from screen right with a snapping forearm and foot plant, then holds a two-fist teaching guard with rhythmic knee bob and grinning open mouth; speech cards show Bao full-height at right facing the pupil; loading card shows his portrait with fish overhanging the rays.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/title_screen.gd:_studio() (L36-62) renders three rigs into a SubViewport with render_target_update_mode = UPDATE_ONCE (L38) and _salute() (L65-80) hard-sets a static pose on Bao, so the title figures never animate. game/scenes/characters/master_bao_showcase.tscn + master_bao_selector.gdshader are referenced by no menu script. The tutorial speech card (game/scripts/challenges/solo_hud.gd speech L28, L202-203) has no Bao portrait entry/exit gesture.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/motion/menu_editor_poses/study.md L83 (Bao enters from screen right, foot lands ~1581) and L109 (teaching stance); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/15-speech.jpg (Bao cropped at right 976,80,304,640); /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/14-tutorial.jpg; /workspace/plastic-dojo-rebuild/main/research/spec/frames/ui/01-start.jpg

### GAP-261 [P2] Missing AI-Join Multi-Voice Burst & Character-Matched Lock-In Ready Voices
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Locking in a fighter plays a forceful impact + rushing sound followed by a character battle cry ('Yeah!'/'Yah!', cOZJkHw1MEw 0:42-0:44), and confirming AI Setup spawns all CPU fighters simultaneously with a punchy confirmation impact, sharp martial-arts yell, and conspicuous deeper male 'ha-ha-ha-ha!' overlapping voices (0:49-0:51).
- **Ours (`main` @ `3b37c0a`):** In game/scripts/ui/controller_menu.gd (_party_input), cycling CPU difficulty plays only a single dry menu.cursor click and confirming plays menu.launch with zero overlapping AI-join vocal burst. game/scripts/audio/voice_bank.gd (ready_voice, lines 356-359) hard-maps seats 0-3 to four fixed clips regardless of selected character costume and is only called on human seat join, not on character lock-in.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md §1 (cOZJkHw1MEw 0:42-0:51); game/scripts/ui/controller_menu.gd:55-68, 121-125; game/scripts/audio/voice_bank.gd:356-359

### GAP-262 [P2] Missing Animated In-Match Score!/Multiplier Popups & Lower-Right Medal Unlock Toast Slide-Ins
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** Multiplayer KOTH and Capture the Fish display animated yellow 'Score!' callouts and glowing yellow/pink '2x'/'3x' floating multiplier popups near fighters (19-fish.jpg, 20-hill.jpg); Solo Challenges slide in a lower-right yellow rounded unlock plaque ('Challenge N: Bronze/Silver/Gold/Plastic' + award fist/item thumbnail + unlock text) ~264 ms after the medal chime (21-challenge-hud.jpg, XWpCd-M4ljI 0:09-0:11).
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/combat_hud.gd has no floating Score! or 2x/3x multiplier popups for multiplayer modes at all (only solo_hud.gd draws a solo combo label), and game/scripts/challenges/solo_hud.gd never draws or animates the lower-right yellow reward/unlock toast plaque when game/scripts/challenges/solo_challenges.gd (_award) crosses a medal threshold.
- **Evidence:** docs/ui/original_ui_spec.md §2 row 9; research/spec/ui_hud.md §8 (frames/ui/19-fish.jpg, 20-hill.jpg, 21-challenge-hud.jpg); research/audio-study-voice-ui.md (Awards and results: 264 ms median lead); /workspace/plastic-dojo-research-frames/reports/ui_camera_physics.md §3 (XWpCd-M4ljI 0:06-0:11)

### GAP-263 [P2] No 'back/cancel' whoosh or editor-exit/saving stinger differentiation; cancel is a single generic cue
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Back is available on all screens; original cancel sound could not be isolated, but the confirm is a heavy impact + descending hollow swoosh while editor save/exit flows follow an exit-dialog -> saving panel with its own progress timing.
- **Ours (`main` @ `3b37c0a`):** menu.back is used for every cancel in title_screen.gd L113, mode_level_select.gd L152, character_editor.gd L398 (including the PARTS->exit dialog open, which should arguably be confirm-like), controller_menu.gd L58-76, solo_challenges.gd L320/L354. back() in character_editor.gd plays menu.back even when merely opening the Exit dialog. No exit-dialog open/close or save-complete cue besides editor.save.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md s.4 'Cancel: [Uncertain] No clean isolated example' and 2. Character Editor last row; /workspace/plastic-dojo-rebuild/main/research/spec/ui_hud.md L229

### GAP-264 [P2] No dedicated loading/transition sting asset; menu confirm 'ka-CHUNK-whoop' reused for scene entry
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Entering Multiplayer and accepting settings both play a loud compact impact + sweeping hollow 'ka-CHUNK-whoop' / heavy low thump + crunchy attack + quick downward swoosh; the loading screen starts with a low resonant transition hit while menu music fades quickly. The prototype audio bank also ships a dedicated Loading_Screen sound plus Time_Bonus, Well_Done, Player_Spawn and Death jingles.
- **Ours (`main` @ `3b37c0a`):** game/assets/audio/ui has menu.accept(_2), menu.launch.ogg, menu.back etc. but no loading.* or transition-hit asset (ls game/assets/audio/ui: no loading file). Scene entry from the title menu re-uses menu.accept (title_screen.gd L117); match launch re-uses menu.launch (mode_level_select.gd L132, controller_menu.gd L151). Time_Bonus/Well_Done-style completion stings are not present; results use reward.*/results.* medal stingers only (voice_bank.gd L351-359). Music fades 1.25 s silently (music_director.gd L141).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_menus.md rows cOZJkHw1MEw 00:17-00:18, 00:36-00:37, 00:57-01:00; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Audio/Audio.xml (Loading_Screen, Time_Bonus, Well_Done, Player_Spawn, Death) and Audio/SoundEffects/*.mp3; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Sounds (Menu_Step.wav, Menu_Select.wav, Menu_Return.wav, _43_loading screen.wav)

### GAP-265 [P2] Prototype pose data has no taunt/meditate/victory/menu poses; all small-anim keyposes are reverse-measured from video only
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The leaked prototype Poses folder holds only combat/locomotion poses (aimCircle*, blockCircle*, grabCircle*, holdPot*, kickFoot*Circle*, punchCircle*, walkLwL*, jump*, helper*Rotation*, defaultHands) with AnimationPoseData.xml/StaticPoseData.xml in DOJOPrototype/Data/Poses; no authored taunt, meditate, victory, idle fidget, loading or menu poses exist there.
- **Ours (`main` @ `3b37c0a`):** Small-anim keyposes in game/scripts/physics/motion_keypose_v2.gd and character_editor.gd STANDING/CONFIRMED/INSPECT (L34-52) are derived from video studies in research/motion/*/keyposes.json. There is therefore no ground-truth timing for taunt/meditate/victory; docs/ui/small_anims.md acknowledges targets are scored visually (taunt 5.8, chi 5.8, meditate 5.6) and remain below 8.0.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/Poses (aimCircle*, blockCircle*, grabCircle*, holdPot*, kickFoot*, punchCircle*, walkLwL*, Jump_pre, defaultHands) and _Temporary/Pose/BlendAnimation0.xml; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Poses/AnimationPoseData.xml; /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section 1

### GAP-266 [P2] Taunt/victory have no taunt-specific SFX/voice; taunt silently re-uses intro cries
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Taunts are performed with Bao-style comic exertions and the winner pose is followed by individual win shouts (mask roar/high/babble, Bao rise). Per-fighter personalities are strongly separated in pitch.
- **Ours (`main` @ `3b37c0a`):** active_ragdoll_fighter.gd emits moving_cue 'taunt' (L622-623) but game/scripts/audio/combat_sound.gd has no 'taunt' handler (no match); the voice comes only from arena_voices.gd L105-110 (intro.hip/mask_growl/trill/chatter by seat index) and victory win.* voices; fighters 3-4 share the same clip with only different cry. No distinct taunt whoosh/clack or camera ping; taunt VFX per small_anims.md is a blinding sternum-orb flash instead of a subtle sparkle + overhead glyph.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_combat.md 'Fighter personalities' / 'Master Bao' takeaways; /workspace/plastic-dojo-rebuild/main/docs/ui/small_anims.md section 2.A.3

### GAP-267 [P2] UI Cue Mix Masking Over Music, Unwired win.tang_reply & Gated Announcer Calls
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** UI navigation taps and reward chimes cut cleanly above the funk menu music and stage combat groove (cOZJkHw1MEw 0:17-0:49, 08:40-09:20), and Master Bao delivers a distinctive vocal answer during extended victory holds (cOZJkHw1MEw 04:22.330).
- **Ours (`main` @ `3b37c0a`):** research/audio-call-ui-v4.md documents mix balance gaps in the installed bank where menu.cursor sits only +0.6 dB above title music in 500-4200 Hz, reward.bronze sits -0.5 dB below forest music, and reward.plastic spikes +6.2 dB above it. Additionally, voice/win.tang_reply_1.ogg is never dispatched in game/scripts/audio/arena_voices.gd, and all 9 synthesized call.* announcer assets remain disabled by default (spoken_calls := false in game/scripts/audio/voice_bank.gd:17).
- **Evidence:** research/audio-call-ui-v4.md (Third v4 review masking check); research/audio-study-voice-ui.md (cOZ 04:22.330 win.tang_reply); game/scripts/audio/voice_bank.gd:17, 338-340; game/scripts/audio/arena_voices.gd:103-110, 141-143

### GAP-268 [P2] Winner reveal boom/crowd swell layering incomplete (round.reveal, round.winner_roll unwired; Bao reply unused)
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Time-up -> crowd 'YEEAAAH!' swell -> huge low boom 'BA-DOOOOM' with rolling thunder tail as the golden radial reveals (01:13-01:16); then combat noise drops away to delicate melody and birds under the held winner pose (01:16-01:18).
- **Ours (`main` @ `3b37c0a`):** arena_voices.gd:_finish() plays round.finish_cheer (delay 100 ms), announcer finish/winner and round.winner_hit at +1500 ms (L133-141), plus a winner voice at +1970 ms. round.reveal.wav, round.winner_roll.ogg and win.tang_reply_1.ogg exist (game/assets/audio/ui, game/assets/audio/voice) but are never played; there is no explicit 'drop out the combat bed to quiet melody + chirps' state for the winner hold (MusicDirector.set_context('results') at main.gd L193 just returns current_cue, music_director.gd L137-138).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/audio_combat.md s.4 rows 4RphqKqOZOE 01:13-01:14, 01:14-01:16, 01:16-01:18; /workspace/plastic-dojo-research-frames/reports/audio_combat.md 'Victory' takeaway

### GAP-269 [P2] Winner-Hit Audio Desynced 1.0 s Late vs Sunburst Reveal & Combat Music Fails to Drop to Quiet Ambience
- **Area:** Area 6: Small Animations, Taunts, Transitions, Loading & UI Sounds
- **Priority:** `P2`
- **Found by:** Gemini Neon (agy)
- **Original (console):** At match end, the crowd 'YEEAAAH!' cheer is followed ~1.40 s later by the thunderous sub-heavy 'BA-DOOOOM!' winner hit synchronized with the radial sunburst reveal (cOZJkHw1MEw 04:15.910 -> 04:17.310, 4RphqKqOZOE 01:11.515 -> 01:12.920), after which combat percussion drops away to delicate arena melody and bird chirps (4RphqKqOZOE 01:16-01:18).
- **Ours (`main` @ `3b37c0a`):** game/scripts/audio/arena_voices.gd (_finish, lines 126-138) fires round.finish_cheer at +100 ms and round.winner_hit at +1500 ms, while game/scripts/matches/glade_match.gd (_physics_process, line 340) triggers _reveal_winner() and the sunburst after only ArenaCamera.WINNER_HOLD = 0.5 s, leaving the big winner hit desynced 1.0 s late behind the visual reveal. Meanwhile game/scripts/audio/music_director.gd (set_context &"results", line 137) keeps full combat music playing unchanged through the victory pose instead of dropping to quiet melodic ambience.
- **Evidence:** game/scripts/audio/arena_voices.gd:126-138; game/scripts/matches/glade_match.gd:340; game/scripts/camera/arena_camera.gd:33; game/scripts/audio/music_director.gd:137; /workspace/plastic-dojo-research-frames/reports/audio_combat.md §4-5 (4RphqKqOZOE 01:11-01:18); research/audio-study-voice-ui.md (Multiplayer timing)

## Area 7: Levels, Items, Weapons, Hazards & Props (37 items)

### GAP-270 [P0] Loose pots, crates, weapons and noodles never spawn in human-only matches (spawner is bot-gated and test-only)
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P0`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Breakable containers (clay pots, gold pots/vases, weapon crates) fall into or sit in the arena during ordinary combat and are the main source of weapons, noodles and Chi. Footage shows pots lying on the floor and airborne in live matches. The prototype Deathmatch.xml has four independent pot spawners (potSpawnRateRandom / potSpawnRateEmpty / potSpawnRateHealth / potSpawnRateWeapon, 30 s each). The Survival guide tells players to break containers and reach the contents first. research/03 'Falling containers and consumables': PSX Extreme describes falling urns and vases as random.
- **Ours (`main` @ `3b37c0a`):** The only spawner is /workspace/plastic-dojo-rebuild/main/game/scripts/ai/bot_pickups.gd (class Pickups, ITEMS, POOLS, tick()). /workspace/plastic-dojo-rebuild/main/game/scripts/matches/glade_match.gd (~L375) calls it only inside 'if bot_seats:', so a human-only 2P/4P match has no loose props at all. No stage scene (game/scenes/stages/*.tscn) instances any prop, so no pot, crate or noodle is pre-placed either. Even with bots it is an 'estimated' schedule (first drop 2.4 s, then 12-18 s, max 2 loose items, spawned 0.75 m above a floor ray rather than falling in from above). The file's own header says 'The order, contents and 2.4 s / 12-18 s schedule are estimates'.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/GameModes/DeathMatch.xml (potSpawnRate* = 30); /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s4.3 (VrqiVEV3JlU 00:22-00:28 intact yellow vessels + scattered fragments; UMZvqgxK3S8 00:56 Village pots on ground; 1ueveCIqD-Q 00:43 City Park loose vessels; cOZJkHw1MEw 01:26-01:37 Windmill vessels + red-and-white pickup); modes_and_items.md s4 (Clay Pots, Crates rows); /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md 'Falling containers and consumables'.

### GAP-271 [P0] No prop dressing placed inside any stage scene
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P0`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Every console arena is scattered with loose objects: pale ceramic pots and tipped vessels on the ground (Village, Lion Temple), yellow vessels and red-and-white pickups near the Windmill shed, portable glowing objects on the Whale Restaurant dock and shelves, and pots/throwables on Ninja Hideout ledges.
- **Ours (`main` @ `3b37c0a`):** Zero prop instances are embedded in any stage scene: grep 'props/' over game/scenes/stages/*.tscn returns no matches. Props (staff, nunchaku, shuriken, clay_pot, gold_pot, crate, fish, noodles) only exist as standalone scenes in game/scenes/props/ and are spawned generically by mode/arena code (game/scripts/modes/capture_the_fish_mode.gd FISH const, game/tests/physics_gameplay_1to1_test.gd line 669), so no arena has its authored per-shelf/dock scatter.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 95 (Whale dock pickups), 217 (Glade pots/throwables), 329 (Village pots), 459 (Windmill vessels), 543 (Ninja Hideout ledge objects); /workspace/plastic-dojo-research-frames/stills/

### GAP-272 [P1] Glade rope-hung wooden training dummies are baked scenery with no swing, hit or collision
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), MiMo v2.6 Flash (opencode)
- **Original (console):** Two cylindrical wooden training dummies with projecting pegs hang on long ropes, one each side of the central tree. In several views the left rope is at an angle, indicating movement. They are a signature Glade landmark and may be struck or grabbed (rules Unknown). The prototype Glade level has a rope material (LMMiddleground_RopeTexture), and an in-world mSurpriseBox breakable.
- **Ours (`main` @ `3b37c0a`):** game/scenes/stages/glade.tscn contains only Scenery, lights, Floor, Walls, LowerDeck, UpperDeck and spawns. game/scripts/stages/glade_stage.gd has no dummy node, joint or pendulum code. The dummies appear only as baked geometry in assets/stages/glade/glade.glb (COMPARE_VIEWS.md mentions 'both dummy rims'), so they never move or react to hits. The sibling stage Lion Temple has a working pendulum, but Glade has no equivalent.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.3 and s4.1 (UMZvqgxK3S8 01:04, 4RphqKqOZOE 00:42-00:44); research/09c-content-completeness.md row 3 (DPV9FJpk3FY, qrnCbBZ-pWc t=1710s); prototype .../Ragdoll/Data/LevelData/Glade/Materials/LMMiddleground_RopeTexture.xml.; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 214-216 (evidence UMZvqgxK3S8 01:04, 4RphqKqOZOE 00:42-00:44); /workspace/plastic-dojo-research-frames/stills/

### GAP-273 [P1] Ninja Hideout connecting ropes and lanterns missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** MiMo v2.6 Flash (opencode), Claude Sonnet 5.5 (agy)
- **Original (console):** Thin sagging lines connect the two towers at different heights with small lanterns near the anchors. Coloured paper lanterns hang under the right tower roof, and stone lanterns stand on the cliff shoulders. The prototype NinjaHideout level has BellRope, bellGold, WallBuddha, LanternPaper01-03 and LanternHouse materials, i.e. a rope-hung bell, which may be a strikable prop. The acrobatics footage shows grabbable or swingable balconies (outlined highlights), and whether every cable supports grabbing is Unknown.
- **Ours (`main` @ `3b37c0a`):** game/scripts/stages/ninja_hideout_stage.gd builds only the floor, outer rock shelves and four one-way tower decks (FLOOR, SHELVES, _bar()). Cables, lanterns, bell and rope are baked in assets/stages/ninja_hideout/ninja_hideout.glb and have no physics, no sway and no sounds. The stage has no interactive element beyond the platforms and open lateral fall (kill_x 7.6, kill_y -2.0).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 539-542 (evidence UMZvqgxK3S8 00:33, 4E_mzoBrWxg 00:00-00:10, 4E_mzoBrWxg 05:04-05:06); /workspace/plastic-dojo-research-frames/stills/; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.8 (UMZvqgxK3S8 00:33; A_m6GoQq-tA 00:20-00:30; 4E_mzoBrWxg 05:04-05:06); prototype .../Ragdoll/Data/LevelData/NinjaHideout/Materials/{LMMiddleground_BellRope,LMMiddleground_bellGold,LMMiddleground_WallBuddhaMateria

### GAP-274 [P1] Only 4 of 9 challenges exist, so the stage/prop setups for Capture the Fish, King of the Hill, Way of the Firefly, Cleaning Up and Kung Fu Juggling (frog figure) are missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), MiMo v2.6 Flash (opencode)
- **Original (console):** The challenge list is Tutorial, Survival, Sharpshooter, Capture the Fish, Acrobatics, King of the Hill, Way of the Firefly, Cleaning Up, Kung Fu Juggling. They re-use stages with specific props: Whale Restaurant for the CTF solo trial with Hip's crew and the basket; Ninja Hideout for Acrobatics highlighted ledges and Cleaning Up throw-off-cliff; Village for Firefly suspended targets and Juggling with a frog figure. Tutorial uses Glade with pots, a staff and targets.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_challenges.gd enum Mode { TUTORIAL, SURVIVAL, SHARPSHOOTER, ACROBATICS = 4 } with STAGES = {SURVIVAL: city_park, SHARPSHOOTER: staring_forest, ACROBATICS: ninja_hideout}. solo_hud.gd lists the names 'King of the Hill', 'Way of the Firefly', 'Cleaning Up', 'Kung Fu Juggling', but no mode code or scenes back them. There is no frog prop (game/assets/props has none) and no Firefly suspended target, no Cleaning Up throwing arena, no solo CTF with the Whale basket, no solo KOTH. Only Sharpshooter targets (scripts/challenges/solo_targets.gd) exist.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s3 challenge cross-reference (cOZJkHw1MEw 04:52-04:54, 5bfIZyc1oE0, A_m6GoQq-tA 02:20-02:29, 4E_mzoBrWxg 05:05-05:08, LNPhuwhiZAw 00:00-00:06); research/03-characters-arenas-items.md Village ('Way of the Firefly adds suspended targets... Kung Fu Juggling uses a frog figure').; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 93 (Whale dock basket, LNPhuwhiZAw 02:25-02:32), 155 (Lion Temple wall baske

### GAP-275 [P1] Stage-to-mode availability matrix is bypassed in the shipping scene, so original 'faded' combinations are playable
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), MiMo v2.6 Flash (opencode)
- **Original (console):** The multiplayer Level screen only enables supported modes per stage. Capture the Fish is faded on Glade and City Park. King of the Hill is faded on Village. Dodgeball is faded on City Park and Ninja Hideout. Whale Restaurant, Lion Temple, Staring Forest and Windmill support all four modes.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/mode_level_select.gd defines the correct bitmask const AVAILABLE := [15,15,11,15,13,3,15,7], but game/scenes/main.tscn sets 'all_modes_on_merged_stages = true' on ModeLevelSelect, which makes is_mode_available() return true for all 4 modes on all 8 stages. This lets the player start CTF on Glade, City Park and Ninja Hideout, KOTH on Village, and Dodgeball on City Park and Ninja Hideout. Those combinations have no verified geometry. Glade's CTF basket at Vector3(1.46,3.04,0) in capture_the_fish_mode.gd GOALS and Village's KOTH deck in king_of_the_hill_mode.gd DECKS are invented to support them.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s1.2 matrix (cOZJkHw1MEw 00:19-00:28); /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md stage table rows 3, 5, 6, 8; docs/ui/original_ui_spec.md Multiplayer Level/Mode rows (filtered by stage compatibility).; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 27-42 (matrix, cOZJkHw1MEw 00:19-00:28); /workspace/plastic-dojo-research-frames/reports/modes_and_items.md lines 21-34

### GAP-276 [P1] Sword weapon absent from prop inventory
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** MiMo v2.6 Flash (opencode), Claude Sonnet 5.5 (agy)
- **Original (console):** The prototype Data/Objects has wpn_helmet.xml (type HELMET, hold=1, inflictDamage=10, size 60), wpn_rock.xml (type ROCK, hold=0, inflictDamage=20, size 30) and wpn_nunchuck.xml (multi-part, handles + 5 string segments), and the sprx has WorldObjectSword, 'damageSword', 'SwingSword' particles, sword and sword_icon materials. The test DropTable gives Sword 40%. Reference footage and the ESRB list only nunchucks, throwing stars and a staff (research/03 says nothing confirms a reference sword; 'Kendo stick' is a pre-release name). There is no reference Hammer, Mallet, Bomb or Katana. The only helmets are the dodgeball team helmets in the Select Character lobby and the Frog Helmet reward.
- **Ours (`main` @ `3b37c0a`):** game/scenes/props has staff, nunchaku, shuriken, clay_pot, gold_pot, crate, fish, noodles (+ dodgeball in scenes/modes). WeaponProp.kind handles those only. There are no sword, helmet, rock, hammer or bomb scenes. This matches the reference footage (so no sword/hammer/bomb should be added), but the prototype-only helmet/rock/sword are undocumented in-repo decisions. FIDELITY_GAPS.md does not record them as intentionally omitted.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/DropTables/test.xml; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/ParticleSystems/SwingSword.xml; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Objects/{wpn_helmet,wpn_rock,wpn_nunchuck}.xml; .../Data/Materials/{sword,sword_icon,nunchuk_chain,nunchuk_handle,shuriken}.xml; .../Ragdoll/Data/Items/Sword/; .../Ragdoll/Data/_Temporary/DropTabl

### GAP-277 [P1] Whale Restaurant has open ends (no side edge walls), while the original has side walls
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy), MiMo v2.6 Flash (opencode)
- **Original (console):** The trophy guide notes side edge walls at the stage ends, and footage shows rocks and a leaning pole closing the dock at both sides. The dock is meant to be enclosed laterally, with the water below.
- **Ours (`main` @ `3b37c0a`):** game/scenes/stages/whale_restaurant.tscn has no Walls StaticBody3D, unlike Glade, Lion Temple, Village, Staring Forest, City Park and Windmill. The collision nodes are Floor, LeftShelf, Balcony, RightLower, RightUpper and WaterHazard. game/scripts/stages/whale_restaurant_stage.gd (kill_x=16.0, is_out_of_bounds) and assets/stages/whale_restaurant/COMPARE_VIEWS.md say 'The two ends remain open.' A fighter can walk off the dock end or be thrown past the rocks and then die to the kill_x or water plane.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md row 1 (PST trophy guide #11556 'side edge walls'); /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.1 Left boundary (gZvqGoZZ3Ys 07:15-07:17 large rock and leaning pole).; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md line 92 (evidence 5bfIZyc1oE0 03:01-03:20); /workspace/plastic-dojo-research-frames/stills/

### GAP-278 [P1] Capture-the-Fish baskets and KOTH hills missing for Staring Forest, Ninja Hideout and City Park (fall back to generic default positions)
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Ninja Hideout: the Hill crown sits on the projecting left end of the right tower's balcony. The CTF target is a hanging net out over the left cliff abyss, with the fish spawning near the right tower. Staring Forest: the Hill is on the suspended central barred platform, and CTF is enabled with an unknown basket position. City Park: the Hill is the low central stone lane with a glowing strip and floating crown. CTF is not available there.
- **Ours (`main` @ `3b37c0a`):** game/scripts/modes/capture_the_fish_mode.gd GOALS has entries only for WhaleRestaurant, LionTemple, Windmill, Village and Glade. Staring Forest and Ninja Hideout fall through to Vector3(0,2,0), a basket floating at the stage origin. game/scripts/modes/king_of_the_hill_mode.gd DECKS has entries only for Glade, LionTemple, WhaleRestaurant, Windmill and Village. Staring Forest, Ninja Hideout and City Park fall through to Vector3(0,0,3), a 3-height-wide strip at the ground origin. For Ninja Hideout that puts the hill in the middle of the open lower crossing instead of the right-tower balcony. For Staring Forest it ignores the beam.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md stage table rows 4, 6, 8 (qrnCbBZ-pWc t=1830s, 7e9uzJ1p0DY t=120s, 15XpiA3d4AU, ItGUEhym2Q0); /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.4, s2.6, s2.8; /workspace/plastic-dojo-research-frames/reports/modes_and_items.md s3.2.

### GAP-279 [P1] Chi statue (glowing Chi pickup) exists only as a Village-only hanging stage gimmick, not as a general pot/vase drop
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The Tutorial says 'pick up the glowing statue for full Chi'. A vase can supply it, so it is a general consumable alongside the health noodles. It is a small portable item, much smaller than the background statue.
- **Ours (`main` @ `3b37c0a`):** game/scripts/stages/village_stage.gd (_hang_statue, PULSES, _collect, _struck, _open_roofs, _pulse) builds a one-off kind=&'chi_statue' prop from gold_pot.tscn, hangs it on a PinJoint3D in Village only, and grants Chi in 5 pulses when it is broken. bot_pickups.gd explicitly skips kind 'chi_statue' and has no statue scene or POOLS entry. No other stage, pot or crate can yield Chi. The mesh is built from SphereMesh primitives rather than a prop GLB (game/assets/props has no chi statue).
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md 'Glowing statue or Chi pickup' row (uJ0tUckya2k t=140s, rACwTMDssIE t=120s); /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.5 Village (no hanging item or moving feature verified).

### GAP-280 [P1] Distinct HealthPickup drop missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** The prototype DropTable rolls 'Items/HealthPickup/HealthPickup' at 60% chance as a dedicated health pickup separate from food.
- **Ours (`main` @ `3b37c0a`):** Only health source is the noodles food prop (game/scenes/props/noodles.tscn, consumed via game/scripts/props/weapon_prop.gd and bot_equipment logic in game/tests/bot_equipment_test.gd line 263); no HealthPickup item or chance-based drop table exists.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/DropTables/test.xml

### GAP-281 [P1] Helmet item (wpn_helmet) missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Prototype object database ships wpn_helmet.xml as an equippable object alongside wpn_nunchuck.xml.
- **Ours (`main` @ `3b37c0a`):** No helmet prop, scene or kind anywhere in game/scenes/props/ or game/scripts/props/weapon_prop.gd; the closest wearable is handled only by the character editor.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Objects/wpn_helmet.xml

### GAP-282 [P1] No data-driven DropTable / typed pot system; pot contents are hard-coded guesses and there is no 'empty' or 'random' pot
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The prototype defines weighted drop tables (Ragdoll/Data/_Temporary/DropTables/test.xml: HealthPickup chance 0.6, Sword chance 0.4) and four pot variants in Deathmatch.xml (random effect, empty, health, weapon), plus a SurpriseBox breakable (_Temporary/Breakables/SurpriseBox.dae, material mSurpriseBox in every level). Reference research: vases hold health (noodles) or Chi, weapon crates hold nunchucks, and the Tutorial pot drill uses plain pots. Gold vs clay may or may not map to separate loot tables (Unknown).
- **Ours (`main` @ `3b37c0a`):** WeaponProp (game/scripts/props/weapon_prop.gd) has a single exported 'contents: PackedScene' per prop. bot_pickups.gd hard-codes gold_pot -> shuriken, clay_pot -> noodles, crate -> nunchaku. These mappings are invented, because nothing in the footage shows a gold pot holding shuriken. There is no weighted table, no empty pot, no random-effect pot, no staff-from-crate, and no Chi-statue content. No DropTable resource or XML equivalent exists anywhere under game/.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/DropTables/test.xml; .../Ragdoll/Data/Settings/GameModes/DeathMatch.xml; .../Ragdoll/Data/_Temporary/Breakables/{Pot,SurpriseBox}.dae; /workspace/plastic-dojo-rebuild/main/research/03-characters-arenas-items.md 'Boxes and crates' / 'Pots, jars, vases and urns' rows; research/09c-content-completeness.md (First Aid noodle award).

### GAP-283 [P1] Staring Forest central platform is a plain static beam plus invented stepping branches, not the barred/suspended cage frame
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** A barred, suspended cage or platform hangs in a rectangular wooden frame above the dipping stone floor, in front of the giant carved faces. It is also the KOTH platform and Sharpshooter perch. The footage shows the beam at differing inclinations, so suspension or sway is possible but unverified. The floor is a dipped segmented stone basin with raised ledges at both ends.
- **Ours (`main` @ `3b37c0a`):** game/scripts/stages/staring_forest_stage.gd builds a single one-way StageContacts.platform($Beam, BEAM[0], BEAM[1], 0.62) at pixel y=201 and states it is static (assets/stages/staring_forest/COMPARE_VIEWS.md: 'The beam is static and one-way on layer 2'). It adds two invented CylinderMesh 'LeftBranch' and 'RightBranch' platforms via _branch() so players can reach the beam. Those branches are not in the original. There are no chains, no sway and no barred cage collision or visual separate from the baked GLB. The faces' eyes are static GLB geometry.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.4 (cOZJkHw1MEw 05:15, 06:03-06:05 beam at differing inclinations); /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md row 4 (Hanging Cage / Suspended Platform, ItGUEhym2Q0, uJ0tUckya2k t=3110s).

### GAP-284 [P1] Throwable rock (wpn_rock) missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Prototype object database ships wpn_rock.xml as a throwable weapon object (distinct from ceramic pots).
- **Ours (`main` @ `3b37c0a`):** No rock prop exists; game/scenes/props/ has clay_pot.tscn as the only small thrown object besides shuriken.tscn, and weapon_prop.gd kinds contain no 'rock'.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Objects/wpn_rock.xml

### GAP-285 [P1] Village invents a stage mechanic: breaking the hanging statue spawns two one-way tiled roof awnings
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P1`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Village is an open grassy bowl with rising ends. The footage establishes no separate elevated combat platform, no swinging or rotating hazard and no water. The large seated statue and gate are background scenery. Village is Deathmatch / Capture the Fish / Dodgeball only (KOTH dim).
- **Ours (`main` @ `3b37c0a`):** game/scripts/stages/village_stage.gd _open_roofs() calls _roof('LeftRoof', Vector2(-3.7,1.62), 3.6) and _roof('RightRoof', Vector2(0.35,3.04), 3.4), adding StageContacts one-way decks with tile and trim BoxMeshes after the player breaks the hanging 'chi_statue'. These platforms and the awning meshes are not in the original. The code comment calls the charm 'a playable extension'. The scene file scenes/stages/village.tscn has only Floor, Walls and spawns, so any traversal beyond the grass lane is invented.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.5 'Elevated platforms: none established' (VrqiVEV3JlU 00:37-00:39, UMZvqgxK3S8 00:54-00:56) and s7 geometry table; /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md row 5 Village ('Few elevated platforms'); /workspace/plastic-dojo-rebuild/main/research/reference/FIDELITY_GAPS.md owner directive (no invented content).

### GAP-286 [P2] Prototype boosters (Banana +50, Mushroom +20 speed, Orange) have no counterpart
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy), MiMo v2.6 Flash (opencode)
- **Original (console):** The prototype Objects/boost_banana.xml (Booster type BANANA, value 50, size 35) and boost_mushroom.xml (type MUSHROOM, value 20), the materials item_bananas.xml and item_orange.xml, the sprx symbols WorldObjectBananas, WorldObjectOrange, 'maxMushroomPower' and 'reduceMushroomSpeed', and the GameModePotJumping modes show a pre-release collectible/booster system. None of these appears in reference footage or the reference item lists (reference consumable is the noodle carton and Chi statue).
- **Ours (`main` @ `3b37c0a`):** No banana, orange or mushroom prop or booster exists, and none should be added for reference parity. The repo has no record of a decision on these items, and there is no prototype 'PotJumping' game mode (modes are only Deathmatch, KOTH, CTF, Dodgeball in game/scripts/modes/*). Listed for completeness so future work does not mistake them for missing reference features.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Objects/boost_banana.xml, boost_mushroom.xml; .../Data/Materials/item_bananas.xml, item_orange.xml; strings in .../DOJOPrototype/Bin/DOJOPrototype.ppu.sprx (WorldObjectBananas, WorldObjectOrange, GAME_MODE_POTJUMPING).; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Objects/boost_banana.xml; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Objects/

### GAP-287 [P2] Chance-based drop table system absent
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Original pick-ups are governed by a DropTable with per-item probabilities (HealthPickup 0.6 / Sword 0.4 in test.xml), i.e. randomized item drops per spawn.
- **Ours (`main` @ `3b37c0a`):** No drop-table data or chance-weighted spawn exists anywhere in game/ (no DropTable file, no chance logic in game/scripts/modes/ or game/scripts/props/); item spawns are fixed lists (e.g. game/tests/phase_d_mass_qa_bot_replay_test.gd ITEMS const).
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/_Temporary/DropTables/test.xml

### GAP-288 [P2] Dodgeball ball start and arena specifics are generic on Staring Forest / Windmill / Glade (no stage-specific launch or ball landmarks)
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Dodgeball is enabled on Whale, Lion Temple, Glade, Staring Forest, Village and Windmill. A single glowing blue ball starts near the centre on the ground, with bright trail and impact flashes. The Windmill ball interacts with the rotating assembly, and Glade play is under and around the branches.
- **Ours (`main` @ `3b37c0a`):** game/scripts/modes/dodgeball_mode.gd (extends throwable_mode.gd) spawns one dodgeball.tscn ball (SphereMesh x0.42, glow trail) via build() and respawn(), with no per-stage start point table equivalent to GOALS / DECKS in the other two modes. Unverified for Staring Forest and Windmill; 4P arena entry at Glade (four_player_opening flag) is the only per-stage dodgeball logic found.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.3, s2.7 (5bfIZyc1oE0 04:55-05:33, 06:04-06:19); modes_and_items.md s3.4 (J9AukvdDzvQ 00:00-00:30).

### GAP-289 [P2] Glade background bird figures missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Small bird-like figures with colored beaks cluster among the roots and moss of the Glade central tree, and a distant body of water, steep cliffs and isolated rock are visible through the trees.
- **Ours (`main` @ `3b37c0a`):** grep 'bird|distant|silhouette' over game/scripts/stages/*.gd matches only whale_restaurant_stage.gd; glade_stage.gd/glade.tscn contain no bird props or cliff vista layers (only bark/dirt/leaf/moss/plaque/sky/stone/timber/water textures).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 224 (5bfIZyc1oE0 06:01) and 226 (UMZvqgxK3S8 00:58)

### GAP-290 [P2] KOTH scoring pace (2 pts/s) conflicts with footage and prototype timing (~0.8 pts/s, 1 pt per 3 s interval)
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** In the City Park duel P2 gains 7 points in about 9 s (about 0.8/s). The prototype SettingsScene.xml sets KOH_MinimumTimeToBeginScoring=0.75, KOH_ScorePerInterval=1, KOH_TimeOfInterval=3, KOH_MatchTimeLimitSeconds=180 and KOH_MatchScoreLimitPoints=100. Reference match length observed is 1:30.
- **Ours (`main` @ `3b37c0a`):** game/scripts/modes/king_of_the_hill_mode.gd: @export var points_per_second := 2.0 and pose_multiplier := 2.0 (comment: 'estimates (09b 3.7)'). The hill zone is also rendered with an open-hand emblem (game/scripts/modes/hill_zone.gd 'palm' + four finger spheres) rather than the observed floating cyan crown marker over a floor strip.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md s3.2 (1ueveCIqD-Q 00:00-00:17, 'Hill crown' row s4); /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Config/SettingsScene.xml (KOH_* attributes).

### GAP-291 [P2] Lion Temple background props (broken lion, warrior and dragon statues, flags, houses on hills) are static; no per-stage prop animation
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The prototype Lion Temple level lists StatueLionBroken, StatueWarrior / StatueWarriorMonster / StatueLady / StatueDragon, a FlagMaterial, red and brown hill houses and a foreground pink-flower material. Reference footage shows pink petals drifting across the foreground, and a distant pagoda framed by the central staircase.
- **Ours (`main` @ `3b37c0a`):** The pendulum is correctly animated and rebuilt as a gameplay hazard (lion_temple_stage.gd: SWING 53 deg, PERIOD 2.836 s, pendulum_impulse 1.1, pendulum_damage 12). Everything else (flags, statues, petals) is baked in assets/stages/lion_temple/lion_temple.glb with only shader-side look variants ('petals', 'gong', 'bronze'). There are no moving flags or petal particles.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/LevelData/LionTemple/Materials/{LMBackground_FlagMaterial,LMBackground_StatueLionBrokenMaterial,LMMiddleground_StatueWarriorMonsterMaterial}.xml; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.2 (UMZvqgxK3S8 00:43, VrqiVEV3JlU 00:41-00:42).

### GAP-292 [P2] Lion Temple breakable yellow vase set dressing missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Intact yellow vase-like objects appear on the Lion Temple tiled floor alongside scattering pale breakage fragments during combat.
- **Ours (`main` @ `3b37c0a`):** Only clay_pot.tscn/gold_pot.tscn exist as generic props with no stage-authored vase spawns in lion_temple.tscn (grep 'props/' over stages = 0 matches), so the temple floor has no authored breakable vessels.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md line 157 (VrqiVEV3JlU 00:22-00:28)

### GAP-293 [P2] Lion Temple distant pagoda backdrop missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** A distant pagoda is framed by the central staircase against an intensely illuminated cream-gold sky in Lion Temple.
- **Ours (`main` @ `3b37c0a`):** grep 'pagoda' over game/scenes/stages/*.tscn returns no matches; game/scripts/stages/lion_temple_stage.gd builds floor/shelves/bridge/pendulum surfaces and shader only.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md line 165 (evidence VrqiVEV3JlU 00:41-00:42)

### GAP-294 [P2] Mode objects (fish, dodgeball) are respawned correctly but loose-item pools reuse fish as a generic weapon on Whale and Lion Temple
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The green fish is the single CTF objective item and respawns after a score. The blue glowing dodgeball is the single mode ball. Neither is documented as a random world pickup in non-CTF modes.
- **Ours (`main` @ `3b37c0a`):** bot_pickups.gd POOLS include &'fish' for WhaleRestaurant and LionTemple, so a Deathmatch / KOTH / Dodgeball bot match can drop a fish as a random weapon pickup. The file only substitutes gold_pot when a basket mode is active ('if kind == &fish and basket in arena.mode'). The reference fish is documented only as a CTF mode object (plus a hit-able throwable), so this is an invented pool entry.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/modes_and_items.md s4 (Fish row: 'Large green objective item'); research/03-characters-arenas-items.md 'Capture the Fish fish' row.

### GAP-295 [P2] Ninja Hideout challenge platform highlight outlines missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** The Acrobatics traversal challenge lights platforms with bright cyan/violet/blue rectangular outlines and dashed strips that change as the player moves, with score/multiplier feedback.
- **Ours (`main` @ `3b37c0a`):** game/scenes/stages/ninja_hideout.tscn and game/scripts/stages/ninja_hideout_stage.gd have no platform-outline highlighting (no outline/indicator nodes); challenge plumbing lives only in game/scripts/challenges/solo_arena.gd without per-platform glow states.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 547-549 (A_m6GoQq-tA 00:00-00:40, 01:28-01:32); /workspace/plastic-dojo-research-frames/stills/

### GAP-296 [P2] No ambient environment particle systems in any stage (leaves, petals, birds, fireflies, fog, chimney smoke, rain)
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The original uses authored environment particle systems: the prototype ParticleSystems and Particles/containers list FallingLeavesGlade, FogGlade, Birds01, FirefliesArea / FirefliesPoint / NightFireflies, FallingLeafs, ChimneySmoke, SmokeWindmill, AtmosphereDandelionWindmill, AtmosphereDustMountain, FogMountain, RainMountain / RainLight / RainHeavy and CandleLight. Footage shows pink petals drifting across the Lion Temple foreground, drifting leaves in Glade, small glowing particles in Staring Forest and bird-like figures near the Glade roots.
- **Ours (`main` @ `3b37c0a`):** A search for GPUParticles3D / CPUParticles3D under game/scripts/stages, game/scenes/stages and game/assets/stages finds only the one-shot water splash in whale_restaurant_stage.gd (and chips in props/prop_debris.gd). Petals, leaves, fireflies and birds exist only as static baked geometry or shader detail (e.g. 'petals' uniform in lion_temple_stage.gd is a flower-mesh look, not drifting). Stages are therefore visually still.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s6.1 'Environmental particles' (UMZvqgxK3S8 00:43, 4RphqKqOZOE 00:42-00:56, UMZvqgxK3S8 01:08-01:09, UMZvqgxK3S8 00:58); prototype .../USRDIR/Ragdoll/Data/Particles/containers/*.xml and .../USRDIR/DOJOPrototype/Data/ParticleSystems/{FallingLeafs,Fireflies01,envFireflies01,ChimneySmoke,AtmosphereDust}.xml.

### GAP-297 [P2] No evidence of cannons, bouncy roofs, moving platforms or kill pits in the original beyond the 5 verified mechanisms. Confirm nothing is invented and record the hazard list
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Verified mechanisms (stages_and_hazards.md s4.1 and 09c): four-sail rotating windmill (rideable), Lion Temple pendulum weight, Glade hanging dummies (rules Unknown), Whale Restaurant water/wheel/rigging (rules Unknown), Ninja Hideout open cliff edges (lethal, Cleaning Up), Staring Forest suspended beam, hill-zone strip. The report found no open pit in Lion Temple, Glade, City Park or Windmill, no cannons, no bouncy roofs and no elevator/moving platforms.
- **Ours (`main` @ `3b37c0a`):** game/ has no cannon, trampoline, elevator or bouncy-roof code (verified by grep of game/scripts and game/scenes). The implemented hazards are Windmill sails (windmill_stage.gd), Lion Temple pendulum (lion_temple_stage.gd), the Whale water plane (whale_restaurant_stage.gd) and kill_x / kill_y out-of-bounds in each stage script. Parity is good here. The gaps are the missing Glade dummy, Whale wheel/rigging, Ninja cables, Windmill gantry weight, and the invented Village awnings and Forest branches listed above. docs/ and research/reference/FIDELITY_GAPS.md are stale: they still list only 5 of 8 stages and a 'Lantern Courtyard', although all 8 stage scenes now exist in game/scenes/stages.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s4.1 'Major stage mechanisms' and s7 'Geometry and hazard summary'; /workspace/plastic-dojo-rebuild/main/research/reference/FIDELITY_GAPS.md (P0-1..P0-3, stale).

### GAP-298 [P2] Per-level depth-of-field/bloom parameters from the original LevelSettings are not data-driven; stages use hand-tuned overlay approximations
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Each original level has LevelSettings.xml with its own BrightPass, DOFPass (fNearPlane / fFarPlane / fNearFullBlur / fFarFullBlur) and FinalPass bloom. For example Glade DOF 100-130, bloom 2.5; Windmill DOF 4-250, bloom 1.5; Lion Temple (WhaleMill camera) 10-250; WhaleMill 110-350 / far blur 20; Ninja Hideout has its own mid-gray 1.5. Footage shows soft, out-of-focus foreground grass and background architecture.
- **Ours (`main` @ `3b37c0a`):** Stage scenes use ad-hoc overlays: a CanvasLayer 'Lens/Diffusion' ColorRect (glade, lion_temple, ninja_hideout, staring_forest) or a 'Camera3D/Lens' mesh (city_park, village, windmill, whale_restaurant), with shader parameters hand-tuned per COMPARE_VIEWS.md. There is no shared per-stage config object holding the original DOF and bloom values.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/LevelData/{Glade,LionTemple,NinjaHideout,WhaleMill,Windmill}/Settings/LevelSettings.xml; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s5.2 and s2.7 (5bfIZyc1oE0 04:55-05:14 soft foreground).

### GAP-299 [P2] Repo gap docs are stale or inconsistent with the 8-stage implementation (stage naming, 'WhaleMill' vs 'Whale Restaurant')
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Reference names are Whale Restaurant, Lion Temple, Glade, Staring Forest, Village, City Park, Windmill, Ninja Hideout (menu order). The prototype internal folder for the Whale level is 'WhaleMill' (camera files WhaleMill/EntityFrame_WhaleMill.xml). Lion Temple's prototype LevelSettings even references the WhaleMill camera.
- **Ours (`main` @ `3b37c0a`):** game/scripts/ui/mode_level_select.gd STAGES uses the correct 8 names in the right order, and bot_pickups.gd POOLS keys by stage node name (WhaleRestaurant, LionTemple, ...). However research/reference/FIDELITY_GAPS.md (P0-1..P0-3) still claims an invented 'Lantern Courtyard' default stage, 'Nin Bin Cliff' / 'Tree Glade' names, and that only 5 of 8 stages exist, which is no longer true. docs/ui/original_ui_spec.md and the P1-10 tutorial text are likewise out of date. This risks misleading future audits.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/reference/FIDELITY_GAPS.md; /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/Ragdoll/Data/Settings/Cameras/WhaleMill/EntityFrame_WhaleMill.xml; /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s1.1.

### GAP-300 [P2] Spawned items appear in place instead of dropping in; no spawn telegraph, no despawn timer, and a deterministic order on Windmill
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** Falling urns and vases are described as random drops during combat. The prototype spawns pots on a timer (potSpawn* 30 s, one per type) and uses PotBreak / PotBroken particles plus Pot_Break.wav on shatter and Munch.wav when noodles/pickups are eaten (also a 'Pickup' sfx entry in Audio.xml).
- **Ours (`main` @ `3b37c0a`):** bot_pickups.gd Pickups.tick() places the item 0.75 m above a ray-cast floor point with no drop-in animation, no shadow or telegraph, and only removes items that fall below y<-1. It has no despawn timer. For Windmill it uses 'choice := _drops % pool.size()' (a round-robin, test-friendly order) instead of random selection, and for other stages _rng.randi_range. A 'noodles' audio cue exists (WeaponProp.consume() emits audio_cue 'noodles') and ceramic_break/ceramic_scatter in game/scripts/audio/combat_sound.gd, but there is no dedicated pickup chime.
- **Evidence:** /workspace/plastic-dojo-rebuild-ref/prototype/DOJO00000/USRDIR/DOJOPrototype/Data/Sounds/{Pot_Break,Munch}.wav; .../DOJOPrototype/Data/ParticleSystems/{PotBreak,PotBroken}.xml; .../Ragdoll/Data/Audio/Audio.xml (Pickup, Pot_Break); research/03-characters-arenas-items.md 'Falling containers and consumables'.

### GAP-301 [P2] Staring Forest Sharpshooter target-size categories and shatter debris unverified/absent
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** The original challenge menu records large, medium and small targets destroyed, and targets shatter into multiple curved pieces with particles and fragments falling to the floor.
- **Ours (`main` @ `3b37c0a`):** game/scripts/challenges/solo_targets.gd and solo_challenges.gd implement targets, but there is no size-category scoring (large/medium/small counters) and no per-fragment shatter debris tied to targets (game/scripts/props/prop_debris.gd is only used for pots/props).
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 274-276 (cOZJkHw1MEw 04:53-04:54, 05:25-05:30); /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md line 277 (Shuriken named as challenge weapon)

### GAP-302 [P2] Village red torii gate backdrop missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Village has a red gate with two vertical posts and upper crosspieces standing behind the combat area, plus distant curved-roof buildings and tiered pagodas.
- **Ours (`main` @ `3b37c0a`):** game/scenes/stages/village.tscn contains the seated statue (grep 'statue' = 3 hits, and game/scripts/stages/village_stage.gd _hang_statue builds the ChiStatue) but grep 'gate' returns no matches, so the red gate landmark is absent.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md line 338 (evidence UMZvqgxK3S8 00:56) and line 339 (VrqiVEV3JlU 00:39)

### GAP-303 [P2] Whale Restaurant rope network for grabbing/swinging missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** A taut diagonal rope runs from the left leaning pole toward the roof and another extends toward the right-hand structure on the Whale Restaurant dock.
- **Ours (`main` @ `3b37c0a`):** grep 'rope' over game/scenes/stages/whale_restaurant.tscn returns 0 matches (only 3 'rope' hits exist across all stage scenes, in other files) and whale_restaurant_stage.gd has no rope bodies or grab/swing logic.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md line 91 (gZvqGoZZ3Ys 07:15-07:17); /workspace/plastic-dojo-research-frames/stills/

### GAP-304 [P2] Whale Restaurant waterwheel, diagonal rigging lines and hanging lantern are static; water is an instant-KO plane with no water audio
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** A large dark wooden waterwheel sits behind the dock (prototype WhaleMill has LMMiddleground_WaterWheel and a SplashingWater / AtmosphereWhaleMill02 particle). Taut diagonal ropes run from the left pole to the roof and to the right structure. A hanging lantern and sign hang at the restaurant. Whether the wheel turns, the ropes can be grabbed, or water drowns or just recovers fighters is Unknown in the footage.
- **Ours (`main` @ `3b37c0a`):** assets/stages/whale_restaurant/whale_restaurant.glb is wholly baked scenery. whale_restaurant_stage.gd has no wheel rotation, rope grab zones or lantern sway. Its only dynamic hazard is $WaterHazard (water_damage := 100, so touching water at water_level -1.38 is an instant KO via receive_hit) plus a 24-particle CPUParticles3D splash in _splash(). A search of game/scripts/audio/*.gd finds no splash or water cue, so the dunk is silent apart from generic hit sounds. The 'lethal water' behavior itself is an unverified assumption in the research.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.1 (5bfIZyc1oE0 03:01-03:20 waterwheel; gZvqGoZZ3Ys 07:15-07:17 rope network; s8 'Water interaction [Uncertain]'); prototype .../Ragdoll/Data/LevelData/WhaleMill/Materials/LMMiddleground_WaterWheel.xml and .../Ragdoll/Data/Particles/containers/{SplashingWater,AtmosphereWhaleMill02}.xml.

### GAP-305 [P2] Windmill distant windmill silhouettes and defocused foreground grass missing
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** MiMo v2.6 Flash (opencode)
- **Original (console):** Several smaller windmills appear as dark soft silhouettes on distant hills, and a soft out-of-focus foreground grass band can obscure fighters' feet.
- **Ours (`main` @ `3b37c0a`):** game/scripts/stages/windmill_stage.gd loads field/wheat/petal textures and builds floor/decks/sails, but grep 'silhouette|distant' in that file returns no matches — no background windmill instances and no defocused foreground grass overlay.
- **Evidence:** /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md lines 466 (f7fM3VLyGVg 01:42) and 468 (5bfIZyc1oE0 04:55-05:14)

### GAP-306 [P2] Windmill right-hand gantry weight/bucket, guy-line poles and background windmills are non-interactive baked scenery (no sway or hang)
- **Area:** Area 7: Levels, Items, Weapons, Hazards & Props
- **Priority:** `P2`
- **Found by:** Claude Sonnet 5.5 (agy)
- **Original (console):** The right-side shack and elevated horizontal gantry beam carry a hanging bucket or weight. Tall poles with diagonal guy lines mark the outer edges. Several small background windmills sit on distant hills. The prototype level has rope and 'RopeMaterial', WindmillWings and lion-statue assets, plus SmokeWindmill and AtmosphereDandelionWindmill particle systems. Short fence boards and debris decorate the ground, and their destructibility is Unknown.
- **Ours (`main` @ `3b37c0a`):** game/scripts/stages/windmill_stage.gd animates only the four rotating sails (degrees_per_second 51.77, sail_damage 8, sail_impulse 1.18, _carry_riders so fighters can ride a sail). Everything else (gantry bucket, guy ropes, fences, background mills, wheat) is static in assets/stages/windmill/windmill.glb. A search of game/scripts and game/scenes for 'bucket' or 'gantry' returns nothing. There is no dandelion or smoke ambient particle.
- **Evidence:** /workspace/plastic-dojo-rebuild/main/research/09c-content-completeness.md row 7 (ML4cwbS-XUo hanging bucket/weight); /workspace/plastic-dojo-research-frames/reports/stages_and_hazards.md s2.7 (f7fM3VLyGVg 01:42-01:51, cOZJkHw1MEw 01:04-01:15); prototype .../Ragdoll/Data/LevelData/Windmill/Materials/LMMiddleground_RopeMaterial.xml and .../Data/Particles/containers/{SmokeWindmill,AtmosphereDandelionWindmill}.xml.
