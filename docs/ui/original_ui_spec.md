# Original UI, Menus, HUD & Character Customization Specification
*Plastic Dojo — 1:1 Clean-Room Recreation of Plastic Dojo: Plastic Dojo (console, 2009) with 2005 PC Original Comparison*
*Compiled Dec 23, 2026 — builds on `research/spec/ui_hud.md`, `research/02-modes-challenges-progression.md`, `research/06-ui-ux-presentation-footage.md`, and 25 extracted console reference frames in `research/spec/frames/ui/01-start.jpg`–`25-medal.jpg`.*

---

## 1. Character Customization: Exact Findings (console 2009 vs. PC 2005)

### A. console *Plastic Dojo: Plastic Dojo* (2009, Plastic Dojo / publisher) — **Primary Target**
Yes — the console game has a dedicated **Character Editor** accessible from the Main Menu, plus **5 persistent custom character slots** selectable in both Multiplayer and Solo Challenges:

- **5 Save Slots (`10-slots.jpg`):** `Custom 1*` through `Custom 5` stored on HDD (`"Select Character on HDD"`). Slot 1 is starred (`*Challenge Character`) and is the character used in Solo Challenges. The slot screen shows a yellow inset panel flanked by two cropped fighters, the 5 slot labels on the left, a burgundy chevron pointing right, and a miniature blue blister-pack preview case on the right.
- **7 Pictorial Customization Tabs (`11-editor.jpg`, `cO.534`–`cO.549`):**
  1. **Head / Face** (skin tone, facial features, ninja masks, Master Bao / Master Kaito / Santiago Velasquez heads)
  2. **Torso / Top** (martial arts gi, jackets, vests, Master Bao's Finery, Master Kaito Black Outfit, ninja tops)
  3. **Hands / Gloves / Arms** (wraps, fingerless gloves, sleeves, cuffs)
  4. **Legs / Trousers** (kung fu pants, shorts, gi trousers)
  5. **Feet / Shoes / Boots** (martial arts slippers, sandals, boots, bare feet)
  6. **Eyewear / Face Accessories** (sunglasses, glasses, headbands/masks)
  7. **Headgear / Hair / Hats** (afro, ponytail, bald, straw conical hat, ninja hood, headbands, helmet)
- **Editor Layout & Controls (`11-editor.jpg`):**
  - Top-left: arched game logo badge; top-center: red-purple-white outlined `Character Editor` header on bright yellow plastic toy-box frame.
  - Left side: 7 pictorial tab icons (active tab enlarges, turns orange-red with bright white rim), 4-column × 3-row item grid with magenta/pink selection border, vertical yellow/magenta scrollbar, locked items shown as yellow sticky-note tiles with padlock icon.
  - Right side: large recessed blue blister-pack 3D preview case showing the live rotatable 3D figure.
  - Bottom bar: `L1 Previous`, `R1 Next` (switch tabs), `○ Select` (or `×` in NA/Xbox swap), `× Back`, `□ Rewards`.
- **Unlockables / Rewards System (`12-rewards.jpg`):**
  - Parts unlock via **Tutorial** and **8 Solo Challenges** at **Silver**, **Gold**, and **Plastic** (above Gold) medal tiers.
  - Verified examples visible in `12-rewards.jpg`:
    - *Tutorial: Silver* — Master Bao Action Figure
    - *Tutorial: Gold* — Master Bao Fishing Garb
    - *Tutorial: Plastic* — Master Bao's Finery
    - *Challenge 2: Silver* — Blue Ninja Gear
    - *Challenge 2: Gold* — Master Kaito Black Outfit
    - *Challenge 2: Plastic* — White Ninja Gear
    - *All Plastic Medals* — Santiago Velasquez Bald Head & full reward set (IGN Cheats, PlayStationTrophies).
  - **Team Hats:** In Team Play, players are assigned matching **red or blue hats** (GameFAQs #57271).
- **Sources:**
  - PlayStation.Blog (Apr 7, 2009): *Plastic Dojo: Plastic Dojo Customization Video* (Mattias Nygren, GDC 2009)
  - Kotaku (Apr 7, 2009): *Character Customization In Plastic Dojo*
  - YouTube `cOZJkHw1MEw` (frames `10-slots.jpg`, `11-editor.jpg`, `12-rewards.jpg`), `rACwTMDssIE` (*Tutorial and Customization features*)
  - GameFAQs Guide #57271 (Chillaxative7), SuperCheats console Walkthrough, PlayStationTrophies Guide, IGN Cheats.

### B. PC *Plastic Dojo* (2005, Santiago Velasquez / Qi Creations) — **Historical Comparison**
- The 2005 mouse-puppetry PC original allowed players to **paint/draw custom skin textures** and **import custom face photos/images** onto their ragdoll's head/body, alongside selecting preset kung fu archetypes (Eurogamer PC review, Steam store page).
- **Design Decision for Plastic Dojo:** Follow the **2009 console Plastic Dojo 7-tab mix-and-match plastic action-figure Character Editor + 5 Custom Slots** 1:1, AND make all 5 Custom Slots directly selectable and visibly rendered on the 3D ragdoll fighters in Multiplayer matches and Solo Challenges.

---

## 2. Complete Screen-by-Screen Flow, Layouts, Palette & Timings (console 1:1)

All coordinates are referenced to 1280×720 from `research/spec/ui_hud.md` and `research/spec/frames/ui/`.

| # | Screen | Ref Frame | Layout & Visual Signature | Controls & Flow |
|---|---|---|---|---|
| 1 | **Title / Start** | `01-start.jpg` | White blister-card package window with sloped top & hanger notch, yellow-ochre rotating sunburst rays, arched red/black/yellow logo at top-center, 3 figures (afro fighter with red staff left, Master Bao center, Kaito right), `PRESS START BUTTON` over Bao's clasped hands, legal copy along bottom. | Any controller Start/Confirm claims P1 and transitions to Main Menu. |
| 2 | **Main Menu** | `02-menu.jpg` | Same blister-card cover; prompt replaced by 5 centered stacked lines: `MULTIPLAYER`, `CHALLENGES`, `TUTORIAL`, `CHARACTER EDITOR`, `OPTIONS`. Selected item is larger & orange; unselected are pale lavender with dark outline. (Plastic Dojo also keeps Quick Match / Players couch accessibility cleanly integrated.) | D-pad/Stick Up/Down, Confirm, Back to Start. |
| 3 | **Multiplayer: Level** | `03-level.jpg` | Yellow plastic rounded frame, arched mini-logo top-left, `Multiplayer` title top-center. Left column: `Level` (8 stages: Whale Restaurant, Lion Temple, Glade, Staring Forest, Village, City Park, Windmill, Ninja Hideout) with magenta/pink active pill bar. Center: framed 3D-style stage diorama preview on sunburst. Right column: `Game Mode` preview list. | Up/Down cycles stages; Confirm advances to Game Mode. |
| 4 | **Multiplayer: Mode** | `04-mode.jpg` | Pink highlight bar moves to right column `Game Mode` (Deathmatch, King of the Hill, Capture the Fish, Dodgeball — filtered by stage compatibility matrix). | Up/Down cycles compatible modes; Confirm advances to Settings; Back returns to Level. |
| 5 | **Multiplayer: Settings** | `05-settings.jpg` | Settings card slides down over center: `Time Limit` (03:00, etc.), `Score Limit` (up to 5, etc.), `Team` (No/Yes), `Damage Scoring` (No/Yes). | Up/Down row, Left/Right value, Confirm advances to **Select Character**; Back retracts sheet upward. |
| 6 | **Select Character (4P Simultaneous)** | `06-join.jpg`, `07-ai.jpg`, `08-ready.jpg` | **4 recessed yellow plastic wells side-by-side** (P1–P4; each 232×450 px at y=140, x=68/374/680/986). Top-right: two small stage & mode badges. Empty seats show `Player N / Press ○`. Joined seats show live 3D fighter + `< —●— >` character slider cycling presets AND `Custom 1`–`Custom 5` slots! Confirm locks seat: well flashes player color (P1 Green, P2 Blue, P3 Yellow, P4 Red) and fighter strikes a martial arts ready pose (`08-ready.jpg`). `△ Dummy AI` opens `AI Setup` modal (`07-ai.jpg`) for P2–P4 (`None`, `Easy`, `Medium`, `Hard`, `Expert`, `Master`). When ≥2 combatants ready, `PRESS START BUTTON` pulses at bottom-center (518, 592). | **Simultaneous independent input** for all 4 pads + keyboard! Start launches match with each seat's exact chosen character/custom parts. |
| 7 | **Character Editor: Slots** | `10-slots.jpg` | Yellow inset panel between two cropped fighters; `Select Character on HDD`, `Custom 1*`–`Custom 5`, `*Challenge Character` footnote, burgundy chevron, miniature blue preview case. | Up/Down slot, Confirm opens Parts Editor, Back returns to Main Menu. |
| 8 | **Character Editor: Parts & Rewards** | `11-editor.jpg`, `12-rewards.jpg` | 7 pictorial tabs, 4×3 grid, pink cursor, vertical scrollbar, large blue 3D blister case (rotatable). `□ Rewards` opens 2×3 gold/yellow reward cards (`12-rewards.jpg`). Saves to `user://` and immediately reflects in Select Character & Matches. | L1/R1 tabs, D-pad grid, Confirm equips/saves, Right-stick rotates 3D preview, Back returns to Slots. |
| 9 | **In-Match HUD & Popups** | `17-go.jpg`, `18-deathmatch-hud.jpg`, `19-fish.jpg`, `20-hill.jpg` | Top row: 4 player slots (colored downward pointer triangle, `Player N`, yellow→orange→red health bar with trailing damage flash, score digit, 5 Chi orbs filling blue-glowing left-to-right, gold crown on leader). Bottom-center: white-outlined `MM:SS` clock. Center burst: sunburst `Go!` (`17-go.jpg`). Mode popups: `2x`/`3x` pink/gold KOTH/combo popups (`20-hill.jpg`), yellow `Score!` fish callout (`19-fish.jpg`). Floating player triangles above fighters. | Live updates at 60/120 Hz. |
| 10 | **Pause / Options** | `22-pause.jpg` | Centered yellow plastic rounded modal over dimmed live arena: `Pause/Options` header in burgundy/red, 4 centered stacked items (`Resume`, `Controls`, `Record`, `End Session`), selected in orange, bottom `Select` legend. | Start/Esc toggles; any active player can pause; Resume/End Session works with pad & keyboard. |
| 11 | **Winner & Finished** | `23-winner.jpg`, `24-finished.jpg`, `25-medal.jpg` | `FINISHED!` callout at match end (`24-finished.jpg`), then `WINNER!` spotlight (`23-winner.jpg`) with radial yellow-black sunburst behind the victorious fighter striking their victory pose, `WINNER!` magenta/white arched header, `Player N`, and reason banner (`Score Limit Reached` / `Time Up`) with Rematch / Menu prompts. | Start/Confirm rematches or returns to Select Character / Menu. |

### Transitions & Motion Timing Targets
- **Screen wipe (`cO 56.25–57.05s`):** Outgoing panel retracts upward in ~0.20 s, leaving a warm horizontal yellow-to-orange glow band for ~0.40 s, then incoming card snaps/slides in over ~0.15 s.
- **Settings / AI Setup modal:** Slides down into place (~0.18 s ease-out), retracts upward (~0.15 s ease-in) while character wells flash player colors.
- **Selection highlight:** Magenta/pink pill bar eases smoothly between rows (~0.08 s spring), active tab icon scales ~1.18× with white rim glow.
- **Palette (sampled from console frames):** Plastic frame yellow `#FFE600`–`#FFC800`, recessed well amber `#FFB800`, active pill magenta `#FF1E8E`, header burgundy `#8E1438` with white outline, selected text orange `#FF7A00`, blister-case blue `#6EA3CE`–`#4D7FA8`, P1 Green `#2EE64B`, P2 Blue `#2979FF`, P3 Yellow `#FFE033`, P4 Red `#FF2E2E`.
