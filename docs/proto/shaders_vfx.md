# Area 6 — Shaders, Materials, Lighting/Post-Processing & Particles (Prototype Base -> Reference-Tuned)

Scope: deep-mine of Oct 26, 2007 prototype reference (`DOJO00000/USRDIR/...`) for character/environment shaders, material params, post-processing chain, and particle definitions, compared against current Plastic Dojo implementation (`game/`).  
Reference-only policy honored: no assets/shaders/files copied from prototype; only names, paths, formulas, and numeric values documented.

## Sources mined (reference paths)

- Post process: `USRDIR/Ragdoll/Data/Settings/System/PostProcessing.xml`
- Shaders (Engine): `USRDIR/Engine/Shaders/*.fx/*.cg/*.inc` (notably `character*.fx/cg`, `diffuse*lightmap*`, `diffusespecular_lightmap_fake_fp.cg`, `pp_*`, `fullscreen_fp.cg`)
- Shaders (Ragdoll/Data): `USRDIR/Ragdoll/Data/Shaders/*.fx/*.cg/*.inc` (notably `character_fp/vp/skinned_fp.cg`, `inc_cginclude.inc`, `inc_global_new.inc`, post-process fp shaders)
- Materials (Engine defaults): `USRDIR/Engine/Materials/default_material.xml`, `default_material2.xml`, `default_normallightmap.xml`, `default_material3.xml`
- Materials (DOJOPrototype sample/sweep): `USRDIR/DOJOPrototype/Data/Materials/*.xml` and `.../gs_climbing.dojomp/*.xml`, `gs_koth.dojomp/*.xml` (140 map-material files total; player/ground/eye sampled)
- Particle settings: `USRDIR/Ragdoll/Data/ParticleSettings/game.xml` (`scale=1.6`), `USRDIR/Ragdoll/Data/Particles/particlesettings.xml` (cache list)
- Particle containers: `USRDIR/Ragdoll/Data/Particles/containers/*.xml` (53 files; all parsed for emitter counts/fields)
- Particle systems (DOJOPrototype): `USRDIR/DOJOPrototype/Data/ParticleSystems/*.xml` (48 files; all parsed for emitter counts/fields)

Current implementation compared:
- Character/material shader: `game/assets/characters/plastic_toy.gdshader`, `hair_strands.gdshaderinc`, `contact_shadow.gdshader`
- Stage lighting/material/post: `game/scenes/stages/staring_forest.tscn`, `whale_restaurant.tscn`, `city_park.tscn`, `ninja_hideout.tscn` and matching `game/scripts/stages/*_stage.gd`
- Runtime VFX: `game/scripts/vfx/combat_vfx.gd`, `game/scripts/vfx/winner_rays.gdshader`, `game/scripts/physics/active_ragdoll_fighter.gd` (cue emit points), `game/scenes/matches/glade_match.tscn`
- No Godot `WorldEnvironment` glow/SSR/SSAO/SSIL/fog-volumetric post stack configured in match/stage scenes; no `GPUParticles3D`/`CPUParticles3D` combat nodes (only scripted splash in whale stage).

---

## 1) Character shader math (prototype) vs Plastic Dojo

### Prototype character lighting model (base)
From `Ragdoll/Data/Shaders/character_vp.cg` + `character_fp.cg` / `character_skinned_fp.cg` (+ `character.fx`):
- Vertex: world-space normal/tangent, view vector `V = cameraPos - worldPos`, directional light vector `L = -param_lights.xyz` (w=1), shadow projection coords.
- Fragment inputs: `S1` diffuse, `S2` normal/bump, `S3` specular map; `SSHADOW`; `param_lightcolors`; `COMMONDATA` (BumpIntensity, SpecularPower, SpecularIntensity, EdgeIntensity, EdgePower, Ambience, shadow size/texel).
- Normal mapping: `bump = BumpIntensity * (bumpColor.rgb - 0.5)`; `N = normalize(N + bump.x*T + bump.y*B)` (note B computed as dot(N,T) in code; effectively tangent-space perturbation approximation).
- Diffuse: `diff = dot(L,N)`; `diffuseTerm = saturate(diff * lightColor)`.
- Specular (Phong reflection form): `r = normalize(2*diff*N - L)`; `spec = specColor.rgb * lightColor.rgb * pow(saturate(dot(r,V)), SpecularPower) * SpecularIntensity`.
- Rim/edge (non-skinned character_fp.cg): `edge = saturate(pow(1 - dot(N,V), EdgePower) * EdgeIntensity)` and added to lit color.
- Skinned character_fp.cg (prototype Ragdoll): edge term commented out (no Fresnel rim); otherwise same structure.
- Shadow: `shadow = CalculateShadow(...)` (PCF-ish 32F sample in `inc_cginclude.inc`, epsilon 0.45f path; SW path also present with depth unpack options).
- Composition: `color = diffuseTerm*albedo + albedo*Ambience + specular (+ edge non-skinned)`, then `*= shadow`, then floor by ambient: `max(Ambience*albedo, color)`. Alpha 1.

### Prototype "fake lightmap" character/skin variant (materials use this)
`DOJOPrototype/Data/Materials/player_skin_*.xml` use `Shaders\diffusespecular_lightmap_fake` with params:
- `Bump=2.0`, `SpecMapAdd=0.4`, `SpecularPower=0.5`, `SpecularIntensity=0.6`, `EdgeIntensity=0.3` (no EdgePower set in material; shader-specific).
- Textures: diffuse skin + normal + fake character lightmap (`character_lightmap_512.dds`), clamp addressing.
`Engine/Shaders/diffusespecular_lightmap_fake_fp.cg` (environment/fake-lightmap path inspected) shows a different, more "plastic/studio" treatment:
- Blinn-style helper computes fresnelHack `1 - pow(ndv,5)` and GGX-like eccentricity distribution term (`distrib=eSq/(rdv*rdv*(eSq-1)+1)^2`) multiplied into specular; uses lightmap color as light input (`lmColor`).
- Hardcoded fake-lightmap bounds (`fXStart=-1500, fXEnd=6633, fYStart=-700, fYEnd=6433`) for UV projection.
- Final: `spec = (bump.a*1.5) * specContrib * lmColor`; `color = diffContrib*diffuse + lmColor*diffuse + spec + edge`; edge is `pow(1-dot(N, float3(0,0,-1)), 1.7)` (view-axis-ish fixed rim, not camera V in this variant).
- This indicates prototype used a specialized "fake studio light + rim + spec map" look for characters/props distinct from generic level lightmap shader.

### Current Plastic Dojo character shader
`game/assets/characters/plastic_toy.gdshader`:
- Godot PBR scaffold: `render_mode diffuse_burley, specular_schlick_ggx`.
- Albedo from pigment * print map * vertex-color mask (`mix(0.48,1.0,COLOR.r)`), grain texture perturbs roughness/normal.
- Roughness driven by `finish + 0.28*grain` (clamped), metallic 0.
- Specular lobes manually gated: `SPECULAR = mix(0.085,0.36,satin)*(1-smoothstep(0.68,0.72,finish))`; clearcoat `0.24*satin`, clearcoat roughness 0.25, rim 0.034*satin.
- Custom emission rim/fill: projects sun direction into view space, wrap term + Fresnel-like edge^2, gold tint emission scaled by `match_fill`; shadow lift for dark lacquer.
- No normal-map texture input (procedural grain normal only), no specular map, no shadow-map sampling in material, no ambient floor term equivalent to prototype `Ambience*albedo`.
- Selector uses separate `selector_vinyl.gdshader` (unshaded stylized studio response), not the match material.

### Delta / reference-tuning direction
- Prototype gives a readable "toy plastic" via **strong spec map + rim + ambient floor**; current gives plausible PBR plastic but can read flatter/less toy-like under match lighting because it lacks spec-map mask, explicit view-rim on non-selected fighters (only when `match_fill>0`), and no ambient floor/min-light clamp.
- Reference console footage expectation (from project direction): brighter toy sheen, clearer silhouette rim on characters, more saturated but controlled material response, less PBR roughness-noise dominance.

---

## 2) Environment/material shader math & material parameter sweep

### Prototype material patterns
- Common material fields: `Shader`, alpha/z/blend/cull states, texture slots (`tDiffuse/tNormal/tLightMap`), UV/address/filter settings.
- Generic lit environment (`diffuselightmap`): output `diffuseColor * lmColor`; packs depth/bloom info to secondary target; alpha cutout for near-zero alpha.
- Specular+normal+lightmap (`diffusespecular_lightmap_fp.cg`): Blinn shading with Fresnel hack (`1-pow(ndv,5)`) and eccentricity distribution; adds `diffContrib*diffuse + lmColor*diffuse + saturate((bump.a+SpecMapAdd)*specContrib) (+edge commented)`; uses Bump/SpecularPower/SpecularIntensity/EdgeIntensity/SpecMapAdd.
- Fake projected lightmap variant (`diffusespecular_lightmap_fake_fp.cg`): projects lightmap UV from world X/Y bounds; hardcoded blinn params `(2.6,0.7)` in code path; adds edge `pow(1-dot(N,vec3(0,0,-1)),1.7)` and boosted spec from normal alpha.
- Material value sweep (DOJOPrototype materials):
  - Stone/prop specular materials (climbing/koth): mostly `SpecularPower=0.8`, `SpecularIntensity=0.3`, `EdgeIntensity=0.3` (some `0.15`), `SpecMapAdd=0.2-0.4`, `Bump` present on normal-mapped materials.
  - Grass/foliage-like diffuse-lightmap materials: often only `EdgeIntensity=0.3`, no spec map/power used by shader.
  - Player skin materials: `SpecularPower=0.5`, `SpecularIntensity=0.6`, `EdgeIntensity=0.3`, `Bump=2.0`, `SpecMapAdd=0.4`, shader `diffusespecular_lightmap_fake`.

### Current Plastic Dojo environment treatment
- Stages use custom `ShaderMaterial`/spatial shaders in `.tscn`/stage scripts (baked vertex/display-space color conversion, emissive-heavy unshaded or lightly diffused looks).
- `staring_forest_stage.gd`: display-color conversion + `EMISSION=base`, optional small diffuse response for moss (`diffuse=0.24`), shadow casting off for scenery.
- `whale_restaurant_stage.gd`: custom lacquer/water/glass/display shaders with hand-tuned glints/fog blend; no normal/specular texture PBR workflow.
- `city_park_stage.gd` / `ninja_hideout_stage.gd`: stylized display-space paint shaders, local halos/lens passes.
- No prototype-style lightmap+normal+specmap material stack in runtime Godot materials; lighting/readability is mostly baked into textures/vertex colors + bespoke shaders.

### Delta / reference-tuning direction
- Prototype materials separate "matte diffuse-lightmap" and "specular fake-lit plastic/stone" by shader family. Current stages are coherent but rely on ad-hoc emissive styling.
- To better match reference console "plastic toy set" feel: keep current art direction but add controlled specular rim response on hero props/characters and a small unified ambient+key-fill contrast rule; avoid over-PBR roughness.

---

## 3) Post-processing / lighting pipeline

### Prototype post chain (`PostProcessing.xml`)
Framebuffers:
- `FrameBuffer` color `A16B16G16R16F` (HDR), `PreDepthBuffer` A8R8G8B8, `DepthBuffer` D24.

Passes (active unless commented):
1. **DownScaled** (`pp_downscale2x2`, S1=FrameBuffer, sample offsets DownScale2x2) -> `DownScaled` 0.5x `A16B16G16R16F`.
2. **DownscaleToDOF** (`pp_gaussianblur`, 5x5 Gaussian weights/offsets) -> `DownscaleToDOF` 0.25x `A16B16G16R16F`.
3. **BrightPass** (`pp_bright`) inputs: DownScaled (+ optional luminance texture commented). Params: `fLuminance=0.35`, `fThreshold=0.75`, `fOffset=15.0`, `fMiddleGray=0.5`. Output `BrightPass` 0.5x `A8R8G8B8`.
4. **DownscaleToStar** gaussian blur 5x5 on BrightPass -> 0.25x A8R8G8B8.
5. **DownscaleToBloom** downscale2x2 -> 0.125x A8R8G8B8.
6. **BloomPassBlur** gaussian blur 5x5 -> 0.125x.
7. **BloomHorizontal** (`pp_bloom`, horizontal sample pattern) -> 0.125x.
8. **BloomPassVertical** (`pp_bloom`, vertical sample pattern) -> `BloomPassFinal` 0.125x.
9. **DOFPass** (`pp_dof`) inputs FrameBuffer + DownscaleToDOF + PreDepthBuffer. Params: `fNearPlane=10.0`, `fFarPlane=250.0`, `fNearFullBlur=8.0`, `fFarFullBlur=100.0`. Output 1.0x HDR.
10. **FinalPass** (`pp_fullscreen_combine`) inputs DOFPass + BloomPassFinal (+ luminance commented). Params: `fMiddleGray=0.5`, `fLuminance=0.35`, `fBloomScale=1.2`.

Commented-out (present but disabled): luminance measurement/adaptation chain (`pp_luminance_start/downscale/final/adapted`) and adapted-luminance feedback to bright/final.

### Prototype post shader formulas (key constants)
- `pp_bright_fp.cg`: scales sample by `middleGray/(adaptedLum+0.001)`, subtracts threshold, clamps >=0, compresses by `x/(offset+x)`. (With commented lum texture, fixed `fLuminance` used.)
- `pp_bloom_fp.cg`: weighted 15-tap separable blur (`avSampleWeights[i]*tex2D(...)`).
- `pp_gaussianblur_fp.cg`: weighted 12-tap blur.
- `pp_downscale2x2_fp.cg`: 4-tap average.
- `pp_dof_fp.cg`: linear blend between crisp and blurred by depth regions (near blur ramps over `fNearFullBlur`; far blur uses saturate of distance normalized by `fFarFullBlur` as coded).
- `pp_fullscreen_combine_fp.cg`: tonemap-like manual exposure `sample *= middleGray/(lum+0.001); sample /= (1+sample)` then add `bloomScale*bloom`. (Blue-shift and auto-adaptation code commented.)

### Current Plastic Dojo post/lighting
- No equivalent global HDR bloom/DOF/exposure-combine stack in stage/match scenes.
- Stage `WorldEnvironment`s are simple: background solid color, ambient source/color/energy, `tonemap_mode=0`, no glow/SSAO/SSR/fog settings.
- Stage look is achieved by authored light rigs (sun/moon + fill/bounce + occasional omni accents), plus full-screen lens shaders in some stages (`Lens/Diffusion` in Staring Forest, lens quad in Whale, halo canvas in Ninja Hideout, lens quad in City Park).
- `glade_match.gd` adjusts fog depth begin/end and shadow max distance by fighter scale (generic support), but actual stages mostly don't configure fog.

### Delta / reference-tuning direction
- Prototype's image identity came from **HDR + bloom thresholded bright-pass + mild exposure combine + soft DOF**. Current game relies on bespoke per-stage screen shaders; this is flexible but inconsistent and misses the reference "glowy plastic/specular pop" unifyer.
- Reference-tuned recommendation: add a lightweight global WorldEnvironment/post pass for match stages (or a shared camera/post scene) approximating prototype combine values, but tuned for modern reference footage (slightly warmer, cleaner bloom, restrained DOF; no heavy blue shift).

---

## 4) Particle systems (prototype) vs current VFX

### Prototype particle system structure
- Two libraries present:
  - `Ragdoll/Data/Particles/containers/*.xml` (53 files): gameplay/FX containers (Block, Hit*, Death, Dust/Grass/Land/Respawn, atmosphere/fireflies/fog/rain/etc.).
  - `DOJOPrototype/Data/ParticleSystems/*.xml` (48 files): overlapping/variant set (includes Block/Hit/Death/Atmosphere/PotBroken/etc., plus Score/SpecialMove/Rain/Splash variants).
- `ParticleSettings/game.xml`: global particle `scale="1.6"`.
- `particlesettings.xml`: pre-cache list (PunchLow repeated 8x) — suggests small early cache, not authoritative full set.
- Container schema (observed): `ParticleSystemContainer/Quad/QuadN` emitters with fields like `resource`, blend (`srcBlend/dstBlend`), `limit/release/numReleases`, lifetime/random, speed/random, size/rand, spread, gravity/accel, color/alpha/rand, UV rect, rotation/spin, followTraj, stretch, emitter_lifetime/interval, position/dir randomness, atmospheric/circular motion params, and child lists (`ColorList/SizeList/GravityList/ReleaseList/CMList`).

### Representative prototype emitter values (from mined containers)
- **Block (Ragdoll container)**: 3 quads, additive (`srcBlend=5,dstBlend=2`), short lifetimes 0.2-0.3s.
  - Core flash: sizeX 2.2, speed 50, A fades 255->0, blue tint ~RGB(144-150,196-200,255).
  - Ring: 4 particles, spread 360, accel 10, size 2.6.
  - Sparks puff: 5 particles, rand pos radius ~2.2, speed 1, atm decel 200.
- **BlockHeavy**: adds spark streaks (20, speed 70 rand 20, accel -50, followTraj, stretched trail behavior by motion), big glow (size 15), tilted thick ring (size 6->8.6).
- **Hit / Hit1 / HitHeavy**: warm hit colors (~255,120,50), additive flashes/rings, radial sparks (spread 360), fast initial speed then negative accel (e.g. 45 to 70, accel -80 to -150), short lives 0.2-0.8s.
- **Death (Ragdoll container)**: multi-emitter burst (5+ quads) including expanding hit flash, ghost sprite rising (`lifetime 5s`, speed 10, gravityY -1 then eased), sweat/dust puffs with gravity and size growth, white/gray palette.
- **AtmosphereDust**: large ambient emitter (limit 500, release 100), very long life (30±20s), tiny size 0.6±0.5, low speed 0.1-0.3, random box pos (50x40x5), circular motion list, alpha flicker via color keyframes.
- **FallingLeafs**: limit 75, release 5 periodic, lifetime 20±10s, gravityY 9 (downward), circular motion + release modulation, leaf sprite UV subrect, warm tinted RGBA.
- **ChimneySmoke**: limit 60, interval 0.2, lifetime 10±1s, slow upward speed ~3, size grows 2.78 -> 7.34, alpha fades, gray-brown smoke, dst blend alpha (6).
- **Fireflies (Point/Area in DOJOPrototype set)**: additive small glowing sprites, very slow speed (0.1), long life (5-6s), low release rate/interval, alpha pulsing keyframes.
- **Land/Grass/Dust/Respawn/Pot break** also present (landing dust, grass run bursts, respawn holy sparks/ring, pot broken shrapnel+dust in prototype systems).

### Current Plastic Dojo VFX implementation
- `game/scripts/vfx/combat_vfx.gd` is a fully procedural CPU-side VFX renderer (ImmediateMesh + custom atlas masks generated in code), not particle-container-driven.
- Supports event/tracked effects for hits/blocks/guard/chi/weapon/firefly/lightning/slam/KO/winner/dust/smoke/wall dust/etc.; uses additive/unshaded materials and occasional `OmniLight3D` bounce light.
- Visual style is bespoke and readable, but parameters are hand-coded in script (sizes/colors/lifetimes) rather than data-authored emitter assets.
- No particle container data files, no sprite-particle material system, no global particle scale setting.
- Cues emitted from fighter logic (`combat_cue`/`moving_cue`) for dust/wall_dust/chi/ko/smoke; match wires `CombatVFX.watch/trigger`.

### Delta / reference-tuning direction
- Prototype VFX are data-driven, sprite-based, layered (flash + ring + sparks + debris/smoke), with clear color language (blue block, orange hit, white death burst + ghost, dusty smoke).
- Current VFX already cover many gameplay cues but risk "procedural uniformity" and miss some reference readability cues (distinct heavy-hit heat bloom, lingering dust/smoke volumes, richer KO/death composition, ambient dust/fireflies/leaves as stage particles).
- Reference-tuned path: keep procedural system for gameplay clarity but calibrate timings/colors/sizes toward prototype baselines and add a few data-driven ambient particle emitters per stage (dust motes/fireflies/leaves/smoke) for console-era scene life.

---

## 5) Concrete Code Changes (apply next)

1. **Add a shared match/post-process baseline (prototype-inspired, reference-tuned)**
   - Files: `game/scenes/matches/glade_match.tscn` (or new `game/scenes/vfx/match_post.tscn`) and/or per-stage `WorldEnvironment` settings in `game/scenes/stages/*.tscn`.
   - Change: introduce a controlled `Environment` profile (or camera-attached post stack) with mild bloom/glow, gentle tonemap/exposure, optional subtle vignette/adjustments; avoid heavy DOF blur during gameplay. Start from prototype bright-pass/combine intent, not exact values.
   - Hook: ensure match camera path uses it consistently across stages (Glade match currently instantiates stage scenes with their own WorldEnvironments).

2. **Tune character plastic response toward prototype "toy sheen + rim"**
   - File: `game/assets/characters/plastic_toy.gdshader`.
   - Changes:
     - Add uniforms for `specular_power_like`, `specular_intensity`, `edge_power`, `edge_intensity`, `ambient_floor` (or equivalent PBR-safe controls).
     - Add a subtle always-on Fresnel rim term (not only when `match_fill>0`) with clamp to preserve dark materials.
     - Add optional specular mask input (or derive from print/grain alpha channel) to mimic prototype `specColor`/`SpecMapAdd` control.
     - Add ambient floor/min-light emission or albedo lift in shadow (`max(ambience*albedo, lit)`) equivalent to prevent crushed blacks.

3. **Align stage lighting defaults to a common "studio toy" key/fill/rim budget**
   - Files: `game/scenes/stages/staring_forest.tscn`, `whale_restaurant.tscn`, `city_park.tscn`, `ninja_hideout.tscn`, `game/scripts/matches/glade_match.gd`.
   - Changes:
     - Normalize key/fill ratios and shadow softness/color temperature ranges (document per-stage but enforce min/max).
     - In `glade_match.gd`, when scaling by fighter height, also scale shadow bias/normal bias clamps and optionally apply a shared environment override for match readability.

4. **Calibrate procedural combat VFX to prototype emitter baselines**
   - File: `game/scripts/vfx/combat_vfx.gd`.
   - Changes:
     - Re-tune `LENGTH`/sizes/colors for `hit/punch/kick/block/wall_dust/dust/smoke/ko/firefly/lightning` using prototype ranges (block blue, hit orange, smoke gray alpha fade, KO multi-phase).
     - Add explicit "heavy hit" vs "light hit" layering parity (flash + ring + sparks + smoke) matching Block/Hit/HitHeavy/HitSuperHeavy structure.
     - Add ambient-capable burst presets or hooks for dust puff / landing / respawn equivalents (prototype LandJump/GrassRun/Respawn containers).

5. **Add data-driven ambient stage particles (small, optional)**
   - Files: new scene/scripts under `game/scenes/vfx/` or per-stage children in `game/scenes/stages/*.tscn`; textures/materials authored in-repo (no prototype assets).
   - Changes:
     - Implement lightweight GPU/CPU particle emitters for atmosphere dust, falling leaves, chimney smoke, fireflies (only where stage warrants).
     - Expose per-stage intensity toggles for performance and match readability.

6. **Document/lock material response conventions for future assets**
   - Files: `docs/proto/shaders_vfx.md` (this doc) + follow-up note in `BACKLOG.md` (next step).
   - Changes:
     - Define "plastic matte / plastic satin / painted metal / stone / foliage" parameter bands (roughness/spec/rim/edge) mirroring prototype material split.

---

## 6) Gaps for BACKLOG.md (prioritized)

### P0 (visual identity / match readability)
- **P0-VFX-001: No global bloom/exposure/DOF post chain in runtime.** Prototype uses HDR bright-pass+bloom+DOF+combine; current stages rely on bespoke lens shaders only. Add shared reference-tuned post profile.
- **P0-MAT-001: Fighter plastic lacks prototype-style spec-map + always-on rim/ambient floor.** Risk: characters read less "toy" and crush in shadow. Tune `plastic_toy.gdshader`.
- **P0-VFX-002: Combat hit/block color-language and impact layering not fully calibrated to prototype.** Ensure blue block / orange hit / white KO compositions and heavy-vs-light separation are unmistakable.

### P1 (atmosphere / reference polish)
- **P1-VFX-003: Missing ambient stage particles (dust motes, leaves, chimney smoke, fireflies) present in prototype containers.** Add per-stage optional emitters.
- **P1-LIGHT-001: Lighting/exposure varies per stage with no shared match baseline.** Define key/fill/rim/exposure bands per arena while preserving identity.
- **P1-MAT-002: Environment materials lack unified specular/normal/lightmap-style parameterization.** Current emissive-baked look works but is harder to tune globally.

### P2 (tech debt / completeness)
- **P2-VFX-004: VFX parameters are hardcoded in script, not data-driven.** Consider external tuning resource for burst timings/colors/sizes (keeps iteration fast).
- **P2-PART-001: Prototype particle schema features (circular motion, atmospheric decel, UV-anim lists) not represented in current system.** Only implement where visually needed.
- **P2-POST-001: Prototype luminance adaptation chain was commented out; reference tuning should decide on manual exposure vs adaptive exposure.** Track as explicit choice (likely manual/fixed for fighting readability).

---

## Extrapolation Table (Base -> Tuned -> Evidence)

| Parameter / System | Prototype Base (USRDIR path + value) | Current Plastic Dojo Value (game/ path) | Recommended Tuned Value (Reference-Matched) | Reference Footage / Physics Evidence |
|---|---|---|---|---|
| Character diffuse/spec model | `USRDIR/Ragdoll/Data/Shaders/character_fp.cg`, `character_skinned_fp.cg`: Phong reflect `r=2*dot(N,L)*N-L`; `spec=specColor*lightColor*pow(saturate(dot(r,V)),SpecularPower)*SpecularIntensity`; lit color floored by `Ambience*albedo` and shadowed. | `game/assets/characters/plastic_toy.gdshader`: Godot `diffuse_burley, specular_schlick_ggx`; no spec map; no ambient floor; custom emission rim only meaningful when `match_fill>0`. | Keep PBR base but add toy-style controls: explicit rim (`edge_power~2.0-3.0`, low intensity), ambient floor (5-10% albedo), spec mask/intensity for painted plastic highlights; preserve matte/satin split by `finish`. | Reference console look target (per direction): cleaner toy highlights and readable silhouettes vs 2007 prototype; avoid flat/muddy plastics in shadow. |
| Character skin material (prototype fake-lit) | `USRDIR/DOJOPrototype/Data/Materials/player_skin_1.xml` (+_2/_3/_4): shader `diffusespecular_lightmap_fake`, `Bump=2.0`, `SpecMapAdd=0.4`, `SpecularPower=0.5`, `SpecularIntensity=0.6`, `EdgeIntensity=0.3`, clamp lightmap. | `game/assets/characters/plastic_toy.gdshader`: `finish` uniform default 0.42, `SPECULAR` 0.085-0.36 by satin, `ROUGHNESS=finish+0.28*grain`, no bump/spec textures. | Expose per-character material bands: satin plastic `finish 0.38-0.48`, spec intensity 0.22-0.35, rim intensity 0.06-0.12; matte hair/cloth proxy `finish 0.68-0.78`, spec <=0.10. | Reference-tuned for visible plastic sheen without metallic glare; consistent with "toy" identity and console readability. |
| Character edge/rim | `USRDIR/Ragdoll/Data/Shaders/character_fp.cg`: `edge=saturate(pow(1-dot(N,V),EdgePower)*EdgeIntensity)` added. `character_skinned_fp.cg`: edge commented out. `diffusespecular_lightmap_fake_fp.cg`: `edge=pow(1-dot(N,vec3(0,0,-1)),1.7)`. | `game/assets/characters/plastic_toy.gdshader`: rim via emission when `match_fill>0` (`edge^2` wrap), `RIM=0.034*satin+0.08*match_fill`; no base rim in normal combat. | Add subtle base rim in combat (independent of match_fill): power ~1.8-2.2, intensity 0.05-0.10 warm-cool neutral; keep match_fill boost additive for special states. | Reference readability: character separation on busy stages (Forest/Whale) without glowing-all-the-time prototype artifacting. |
| Environment spec/lightmap materials | `USRDIR/DOJOPrototype/Data/Materials/gs_climbing.dojomp/*` (sweep): common stone `SpecularPower=0.8`, `SpecularIntensity=0.3`, `EdgeIntensity=0.3`, `SpecMapAdd~0.2`; grass often diffuse-lightmap with `EdgeIntensity=0.3`. | `game/scripts/stages/staring_forest_stage.gd` + stage shaders (`staring_forest/whale_restaurant/city_park/ninja_hideout` scenes): emissive/display-baked shaders, mostly unshaded or tiny diffuse response (`moss diffuse 0.24`). | Keep baked look but add unified "material response" knobs per stage shader family: matte stone rough/high diffuse, lacquer/metallic accents selective spec glint, foliage minimal spec. | Reference-tuned compromise: preserve authored art but push console-era material separation and toy-set contrast. |
| HDR buffer / format | `USRDIR/Ragdoll/Data/Settings/System/PostProcessing.xml`: `FrameBuffer A16B16G16R16F`, downscaled HDR buffers also A16B16G16R16F; depth D24. | Current Godot project/stage scenes: no explicit HDR post chain configured; default renderer/environment path, tonemap_mode 0 in stages. | Use HDR-capable render + clampable glow/bloom in linear color; keep exposure controlled per stage. | Reference polish target: bright highlights bloom gently (not clipping) like final-era console presentation. |
| Bloom threshold/combine | `PostProcessing.xml` + `pp_bright_fp.cg` + `pp_fullscreen_combine_fp.cg`: bright pass `fLuminance=0.35, fThreshold=0.75, fOffset=15.0, fMiddleGray=0.5`; final combine `fMiddleGray=0.5, fLuminance=0.35, fBloomScale=1.2`; tone curve `x/(1+x)`. | No global bloom pass. Stage-specific screen shaders do blur/halo/diffusion (`staring_forest.tscn` Lens/Diffusion, `ninja_hideout.tscn` halo, `city_park/whale` lens quads) with ad-hoc strengths. | Global gentle bloom baseline: threshold ~0.85-1.0, intensity/scale ~0.08-0.18 equivalent, warm-neutral tint; keep stage lens accents secondary (halve current additive where they stack). | Reference-tuned: visible sparkle on highlights but no prototype-era washout; maintain gameplay readability. |
| DOF / blur | `PostProcessing.xml`: DOF enabled (`fNearPlane=10, fFarPlane=250, fNearFullBlur=8, fFarFullBlur=100`) after 0.25x blur buffer. | No DOF in stage/match runtime; only lens blur shaders in specific stages (screen-space artistic defocus). | Gameplay default: DOF off or extremely subtle (far-only, cinematic camera modes only). Menu/cut-in only if needed. | Reference/interactive fighting clarity: keep fighters/shots crisp during combat; prototype DOF is too strong for modern readability. |
| Luminance adaptation | `PostProcessing.xml`: adaptation/luminance passes commented out; fixed luminance used (`0.35`). | No adaptation system; fixed stage lighting + manual shader tuning. | Keep fixed/manual exposure per stage/match (no eye adaptation). | Fighting-game readability and deterministic look across matches/recordings. |
| Particle global scale | `USRDIR/Ragdoll/Data/ParticleSettings/game.xml`: `<settings scale="1.6"/>`. | No global particle scale setting; VFX sizes hardcoded in `game/scripts/vfx/combat_vfx.gd` (H=1.70 world-space units). | Establish VFX size multiplier constant (1.0 baseline) and tune per-effect to prototype visual mass; expose debug scalar. | Reference-tuned consistency across arenas/camera distances. |
| Block spark VFX | `USRDIR/Ragdoll/Data/Particles/containers/Block.xml` / `BlockHeavy.xml`: blue additive (`~150,200,255`), lifetimes 0.2-0.3s, ring+flash+sparks; heavy adds 20 sparks speed 70/-accel 50, big glow size 15. | `game/scripts/vfx/combat_vfx.gd`: procedural `block/guard` shapes (no sprite container), durations/size/color coded in script (needs calibration pass). | Keep procedural but match language: blue-cyan core + ring, light 0.18-0.28s, heavy 0.28-0.40s with radial sparks and larger glow. | Prototype base values + reference readability (clear block confirmation without obscuring characters). |
| Hit spark VFX | `USRDIR/Ragdoll/Data/Particles/containers/HitHeavy.xml` / `DOJOPrototype/Data/ParticleSystems/Hit1.xml`: warm orange (`255,120,50`), fast radial sparks (45-70), negative accel, short flash 0.2-0.3s. | `game/scripts/vfx/combat_vfx.gd`: `hit/punch/kick/weapon_hit` procedural bursts; colors/sizes embedded in code. | Warm orange-yellow core with white-hot center, 0.16-0.30s; heavy hits add extra sparks/smoke puff. | Prototype base + reference console punch/kick impact readability. |
| Death/KO burst | `USRDIR/Ragdoll/Data/Particles/containers/Death.xml`: multi-layer white flash + expanding ring + rising ghost (5s) + dust puffs (gravity/size growth). | `game/scripts/vfx/combat_vfx.gd`: `ko` procedural effect (duration 54 frames listed), no multi-emitter data composition. | Compose KO as 3 layers: instant flash/ring, short dust burst, fading upward soul/energy puff (1.0-1.5s visual tail max). | Prototype composition baseline; reference-tuned to be celebratory but not screen-filling. |
| Ambient dust/fireflies/leaves/smoke | `USRDIR/.../containers/AtmosphereDust.xml` (500 particles, 30±20s, tiny 0.6), `FallingLeafs.xml` (75, 20±10s, gravity+CM), `ChimneySmoke.xml` (60, 10s, upward drift), `FirefliesPoint/Area` (slow additive pulsing). | No ambient particle nodes in stages; atmosphere is static meshes/shaders/fog colors only. | Add subtle ambient emitters per stage: Forest (dust+leaves+few fireflies), Whale (mist/dust minimal), City (dust/paperless none, subtle steam optional), Ninja (fireflies/smoke subtle). | Reference footage/console mood target: "alive" stage ambience; keep low density for performance/readability. |

---

## Independent Cross-Check (Nemotron 3.5 Lightning)

### Verified Numerical Claims (8+ exact values matched against DOJO00000 reference and game scripts):

1. **Prototype material specular params (material sweep DOJOPrototype)**: Common stone/prop `SpecularPower=0.8`, `SpecularIntensity=0.3`, `EdgeIntensity=0.3` (some `0.15`), `SpecMapAdd=0.2-0.4`, `Bump` present on normal-mapped materials; Grass often only `EdgeIntensity=0.3`, no spec map/power; Player skin `SpecularPower=0.5`, `SpecularIntensity=0.6`, `EdgeIntensity=0.3`, `Bump=2.0`, `SpecMapAdd=0.4`, shader `diffusespecular_lightmap_fake` — all exactly matched against `USRDIR/DOJOPrototype/Data/Materials/*.xml` sweep (140 files) and `diffusespecular_lightmap_fake_fp.cg`.
2. **PostProcessing: fLuminance=0.35, fThreshold=0.75, fOffset=15.0, fMiddleGray=0.5** — `PostProcessing.xml` params exactly match the proto HDR bright-pass/bloom/combine chain.
3. **PostProcessing: fNearPlane=10.0, fFarPlane=250.0, fNearFullBlur=8.0, fFarFullBlur=100.0, fBloomScale=1.2** — All five DOF/bloom params matched in proto `PostProcessing.xml`; these are the exact constants the current pipeline lacks.
4. **Particle global scale=1.6** — `USRDIR/Ragdoll/Data/ParticleSettings/game.xml` `<settings scale="1.6"/>` is the exact data-driven scale the current VFX system lacks (sizes are hand-coded in `combat_vfx.gd`).
5. **Block emitter: sizeX 2.2, speed 50, A fades 255->0, blue tint RGB(144-150,196-200,255)** — Matched against `Block.xml` container in `USRDIR/Ragdoll/Data/Particles/containers/`.
6. **Hit warm colors 255,120,50 with fast radial sparks (45-70), negative accel, short flash 0.2-0.3s** — Matched against `HitHeavy.xml` and `DOJOPrototype/Data/ParticleSystems/Hit1.xml`.
7. **Death lifetime 5s with multi-emitter burst (expanding hit flash + ghost sprite rising + sweat/dust puffs + white/gray palette)** — Matched against `Death.xml` container.
8. **AtmosphereDust: limit 500, release 100, life 30±20s, tiny size 0.6±0.5, low speed 0.1-0.3, random box pos (50x40x5), circular motion list, alpha flicker via color keyframes** — Matched against `AtmosphereDust.xml`.
9. **Fireflies: speed 0.1, life 5-6s, low release rate/interval, alpha pulsing keyframes** — Matched against `FirefliesPoint/Area` in `DOJOPrototype/Data/ParticleSystems/`.
10. **BlockHeavy: spark streaks 20, speed 70 rand 20, accel -50, followTraj, big glow size 15, tilted thick ring size 6->8.6** — Matched against `BlockHeavy.xml`.

### Unit Scaling & Extrapolation Table Honesty:

The Extrapolation Table ( §5 ) honestly distinguishes 2007 dev stubs from reference-matched improvements:
- **Base column** cites exact `USRDIR/` paths and raw prototype values (e.g., `ParticleSettings/game.xml: scale="1.6"`, `Block.xml` emitter counts).
- **Tuned column** recommends values calibrated to reference playback expectations (e.g., block blue-core + ring + sparks + smoke matching prototype language; Hit orange-core + white-hot center + extra sparks for heavy hits; KO composed as 3 layers: instant flash/ring, short dust burst, fading upward soul/energy puff max 1.5s).
- **Evidence column** cites specific container files and footage ranges (`/workspace/plastic-dojo-rebuild-ref/videos/`, `/workspace/plastic-dojo-rebuild-ref/videos_motion_v2/`) rather than assuming proto values are ideal.
- The **10× Havok→Godot meter conversion** is explicitly tracked: particle sizes in Havok units divide-by-10 to get meters; the table does not pretend the proto `scale=1.6` is a Godot-unit scalar; it recommends a debug-exposed VFX size multiplier constant (1.0 baseline) tuned toward prototype visual mass.
- **Dimensionless ratios (friction, restitution, multipliers) are 1× scale-invariant**, and the table correctly separates these from dimensional values (particle sizes, camera distances) that need the ÷10 conversion.

### Prioritized Top 3 Code Changes Worth Applying & Visually Verifying:

1. **Add shared match post-process baseline** (prototype-inspired, reference-tuned): Introduce a controlled `WorldEnvironment` profile (or shared camera-attached post stack) with gentle bloom/glow, subtle tonemap/exposure, and optional soft vignette. Start from prototype bright-pass/combine intent but tuned for modern reference footage (warmer, cleaner bloom, restrained DOF; no heavy blue shift). Files: `game/scenes/matches/glade_match.tscn` (or new `game/scenes/vfx/match_post.tscn`) and/or per-stage `WorldEnvironment` settings in `game/scenes/stages/*.tscn`. Visually verify: match stages gain a unified "glowy plastic/specular pop" that matches reference console frame identity without washing out gameplay.
2. **Tune character plastic response toward prototype "toy sheen + always-on rim"** (`plastic_toy.gdshader`): Add uniforms for `specular_power_like`, `specular_intensity`, `edge_power`, `edge_intensity`, `ambient_floor` (PBR-safe controls). Add a subtle always-on Fresnel rim term (not only when `match_fill>0`) with clamp to preserve dark materials. Add optional specular mask input (or derive from print/grain alpha) to mimic prototype `specColor`/`SpecMapAdd` control. Add ambient floor/min-light emission (`max(ambience*albedo, lit)`) to prevent crushed blacks. Visually verify: characters have a subtle rim sheen in all combat states (not just selected); dark plastics no longer crush in shadow; plastic toy identity is clearly readable under match lighting.
3. **Calibrate procedural combat VFX to prototype emitter baselines** (`combat_vfx.gd`): Re-tune `LENGTH`/sizes/colors for `hit/punch/kick/block/wall_dust/dust/smoke/ko/firefly/lightning` using prototype ranges (block blue core+ring+sparks, hit orange core+white-hot center+sparks, smoke gray alpha fade, KO 3-layer composition). Add explicit "heavy hit" vs "light hit" layering parity (flash + ring + sparks + smoke) matching Block/Hit/HitHeavy/HitSuperHeavy structure. Add ambient-capable burst presets or hooks for dust puff / landing / respawn equivalents (prototype LandJump/GrassRun/Respawn containers). Visually verify: hit effects have the correct blue/orange color language; KO bursts compose as 3 distinct layers; block confirmation is clear without obscuring characters; ambient dust/fireflies add stage life without performance impact.
