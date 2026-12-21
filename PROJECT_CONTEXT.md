# MCV City · Evening Shift

**Project handoff for the next developer or AI assistant**

MCV stands for Middle Class Vice City. This is a playable third-person game set in Gulabpur, a fictional tier-2 Indian city. The current milestone is a Windows x64 free-roam demo. The latest gameplay work added five tiers of vehicle damage against solid objects.

## Start here

| Goal | What to do after extracting the entire MCV folder |
| --- | --- |
| Play on Windows | Double-click [Play MCV.cmd](Play/Play%20MCV.cmd). Keep the EXE and LimboAI DLL together. |
| Continue development | Open this folder in your coding tool. Read this guide and [README.md](README.md), then inspect the relevant scripts and tests. |
| Edit in Godot | Import [Game/project.godot](Game/project.godot) with the included [Godot 4.5.1 editor](Tools/Godot_v4.5.1-stable_win64.exe). Allow the first import to finish. Press F5 to play from source. |
| Check the latest work | Double-click [Verify Project.cmd](Verify%20Project.cmd) to import and test the source. See [the test source](Game/perf/solid_check.gd) and [the tuning table](Game/config/solid_collision.json). |
| Review the damage visually | [Kamraz](Play/Damage-Kamraz.png) · [Auto](Play/Damage-Auto.png) · [Patrol](Play/Damage-Patrol.png) · [Severe impact](Play/Damage-Severe.png) |

**Prompt for a new session**

> Continue development of the existing MCV project. Read PROJECT_CONTEXT.md and README.md, inspect the affected code and run the relevant baseline tests. Preserve the existing gameplay contracts and keep work inside this project folder. My next task is [describe the change]. Explain what changed, how to test it, and any limitations.

The owner's latest explicit request takes priority over this snapshot. Check the source and configuration before relying on a number here. Historical screenshots in Play show different stages of development.

## Product direction and working preferences

- Build a downloadable native game for PC and eventually Android. The included project runs offline in single-player mode. Multiplayer, Android packaging, persistent saves and a complete story campaign remain future work. No web server is needed.
- Keep the stylized, grounded Indian setting. The protagonist is an ordinary working man in a blue checked shirt, jeans, brown shoes, backpack and office ID. Keep natural anatomy, hair, profile, neck shading, lighting and movement consistent across the game and character viewer. Preserve the existing rig and hand grip during visual-only changes.
- Develop the middle-class story through everyday details such as commuting, jobs, chai stalls, money pressures and public offices. Keep the world and characters original. Improve the feel of existing mechanics before expanding the map.
- Maintain the local identity of the vehicles, shops, crowds, police and Hindi/Hinglish dialogue. Keep the fictional Kamraz name and the existing debranded models. Preserve asset credits and review permissions before distributing new content.
- Work in small, playable steps. Keep low-end and mid-range hardware in mind. Use the existing Godot and LimboAI setup. Prefer simple changes that fit the existing controller and data files. Avoid unrelated rewrites.
- Keep installations, dependencies, generated files and temporary work inside the extracted project folder on the selected drive. Use the launchers and local Temp folder. Leave personal files, API keys, editor history and saved games out of handoffs.
- Hindi recordings are deferred. Existing melee sounds, traffic sounds and vehicle–character effects remain. The new solid-object damage path exposes signals for future audio. Keep it silent until the owner requests sound integration.

## Current game and controls

The demo starts on Station Road at 17:30, near a yellow Kamraz. The playable area is roughly 120 m square with exterior buildings. The minimap and Gulabpur name belong at top left. The clock and health bar belong at top right. Keep the free-roam HUD clear of the old Chai Run title and mission banner.

| Action | Input |
| --- | --- |
| Walk, sprint, jump | WASD, Shift, Space |
| Look and zoom | Mouse movement and wheel |
| Punch or swing | Left mouse button |
| Select weapon | 1 equips the bat. Slots 2–6 start empty. 0, an empty slot or the selected slot returns to fists. |
| Aim and throw | Hold right mouse button, release to throw. Press 0 to cancel. |
| Drop and retrieve | G drops the equipped bat. F retrieves a settled bat within reach. |
| Enter, exit or interact | E near a vehicle or chai stand |
| Drive | W accelerates, S brakes then reverses, A/D steer, Space brakes, H honks |
| Reset, quality, character viewer | R, F2, F3. In the viewer use F for portrait, Space for pose and T for slow motion. |
| Time, fullscreen, sound, pause | F6 advances one hour, F11 toggles fullscreen, M toggles sound, Esc pauses. Q quits while paused. |

One in-game hour takes three real minutes. A day lasts 72 minutes. Sky, windows, headlights and streetlights follow the clock. Health tops out at 100. Running and bat attacks cost stamina. Chai costs ₹20 and restores stamina and up to 35 HP. Witnesses can report crimes, police investigate and pursue, and X surrenders near an officer. Hospital and arrest fees are ₹500 and ₹1,000.

## Find the right code

All paths below start in [Game](Game/). Godot uses GDScript and the GL Compatibility renderer. `main.tscn` starts `main.gd`. Many actors are assembled at runtime, so inspect their factories as well as scene files.

| Area | Files and responsibilities |
| --- | --- |
| Player and camera | `main.gd`, `motion.gd`, `hero.gd`, `portrait.gd`, `wardrobe.gd`, `tailor.gd`, `hands.gd` and `fitting.gd` |
| City, clocks and HUD | `city.gd`, `kit.gd`, `stream/district.gd`, `day_cycle.gd`, `sky.gdshader` and `hud.gd` |
| Actors and gameplay events | `actors.gd`, `sandbox/world_event_bus.gd`, `sandbox/city_population_manager.gd`, `sandbox/player_physicality.gd` and `config/city_sandbox_config.json` |
| AI and police | `navigation/city_ai.tres`, `navigation/walker.gd`, `sandbox/pedestrian_brain.gd`, `sandbox/system_heat.gd`, `sandbox/patrol_car.gd` and `sandbox/respawn.gd` |
| Weapons | `combat.gd`, `bat.gd`, `melee/melee_combat_controller.gd`, `melee/combat_world.gd`, `melee/combat_impact_router.gd`, `melee/npc_combat_brain.gd` and `melee/npc_health_component.gd` |
| Traffic and vehicle access | `main.gd`, `sandbox/traffic_vehicle_ai.gd` and `sandbox/vehicle_hijack_controller.gd` |
| Dialogue and sound | `config/hindi_barks.json`, `sandbox/barks.gd`, `melee/audio_manifest.json` and `audio/vehicle/manifest.json`. Future clips use `audio/barks/<category>_<zero-based index>.ogg`, WAV or MP3. |

LimboAI 1.6.0 drives decisions alongside Godot Navigation. Movement remains under the game controllers. Let combat and knockdowns take control when appropriate, then restore walking, avoidance or pursuit. The six civilian models include an office woman, a man in a suit, an older man and woman, and a teenage boy and girl. The car drivers alternate between the two office professionals. The older man drives the autos.

The streamer loads 16 m cells. Detail radii are 30, 36 and 42 m. Prefetch extends 9 m and retention adds 6 m. Structural proxies, shared assets and bounded actor pools stay available. Preserve streamed streetlight breakage across unloading and reloading. Rebuild the city and walkways after geometry changes.

## Gameplay contracts to preserve

### Melee

Fists are the fallback outside the six slots. The active bat is a baseball bat. The earlier cricket bat asset and its credits are retained. Keep the crosshair, right-hand attachment, drop, pickup, direct strike and aimed throw. Movement and jump momentum should survive animation edits.

- Tune `melee/combat_config.json` and `melee/surface_impact_matrix.json`. The default NPC has 120 HP. Punches deal 10 and bat hits 24. On a fresh target the exact thresholds are 12 punches or five bat hits.
- Use windup, active swing, recovery and self-recoil. Preserve the 150 ms recovery buffer, alternating punches, hand and bat sweeps, one hit per target per swing and one self-damage charge per swing. Hard surfaces cost 5 player HP with fists and 0 with the bat.
- Keep retaliation after the first surviving hit, the third-hit threshold for blood and pain, directional reactions, crime events and disabled hurtboxes on death. The current rigs use fall poses and impulses. Full joint ragdolls and a dedicated facial speech controller are future improvements.

### Three independent vehicle collision paths

Keep the custom Node3D controller, manual throttle, braking, steering, vehicle entry and exit, and the 120 km/h forward limit. A blocked AI driver should warn, wait, check clearance, reverse if necessary, steer around the obstacle and merge smoothly. Preserve the checks for a second obstacle interrupting a pass.

| Contact | Rules and implementation |
| --- | --- |
| Vehicle against another vehicle | `sandbox/world_event_bus.gd` computes closing speed along the contact normal. `config/city_sandbox_config.json` gives the Kamraz 300 HP, auto 200 and patrol car 350. Respect the 3 m/s safe speed, 750 ms contact cooldown and 20% maximum HP loss per impact. A collision-disabled vehicle stalls and smokes. Avoid spontaneous explosions. |
| Vehicle against a person | `sandbox/vehicle_impact_sensor.gd` sweeps committed motion using relative speed. Exclude spawns and pooled repositioning. Keep the 450 ms vehicle–victim cooldown and front/side distinction in `config/vehicle_collision_tiers.json`. Preserve human driving control. AI can brake or flee. `character_impact_controller.gd` handles falls and one secondary wall strike. `vehicle_impact_effects.gd` handles effects. Both are under `sandbox/`. |
| Vehicle against scenery | `sandbox/solid_contact.gd` supplies contact normals. `sandbox/vehicle_damage_system.gd` inherits `sandbox/solid_damage.gd`. `sandbox/zone_visuals.gd` updates the body and lights. Keep these four health pools separate from vehicle-pair HP. Use `config/solid_collision.json` and the three `config/*_damage.tres` profiles. |

### Latest milestone · cumulative damage

Use the magnitude of relative velocity projected onto the surface normal, in km/h. Scraping takes priority when the normal component is below 12 and the tangent above 20. Charge 2–5 zone HP per second, independent of frame rate. End the scrape with one inactive event. Ignore other contacts below 3 km/h. Breakable poles and props use 42% effective speed and cap an individual hit at tier 2.

| Tier | Normal speed in km/h | Zone loss | Base trauma | Engine-end loss |
| --- | --- | --- | --- | --- |
| 1 | 3 to below 30 | 8 | 0–2 | 0 |
| 2 | 30 to below 51 | 20 | 3–8 | 10 |
| 3 | 51 to below 71 | 38 | 10–20 | 25 |
| 4 | 71 to below 91 | 60 | 25–45 | 55 |
| 5 | 91 and above | 95 | 50–85 | 100 |

- Transform each contact into the rotated vehicle frame and normalize by half-extents. Current models face local -Z. Front, rear, left and right each start at 100 HP and have independent 320 ms cooldowns. Tiers can rise when HP falls strictly below 70, 40 and 15. Apply every crossed visual step once. A series of tier 1 taps promotes on hits 4, 8 and 11. Restore via `city.damage[vehicle].repair_vehicle()` or a full reset.
- Cracked lamps remain functional at tier 1 and fail at tier 2. Severe damage can cause glass breakage, debris, pull, tire failure, axle lock and reduced grip. Engine damage can cause a leak, a 2.5-second stall and reduced top speed. Below 20 engine HP the risk flag activates. Engine death or a tier 5 rear rupture starts one six-second countdown ending in a burning, disabled vehicle.
- Kamraz and patrol have front engines. The auto uses a rear engine, one central front lamp, one front wheel and two rear wheels. It has no side mirror, door or side glass damage. Front and side trauma use a 1.35 multiplier. Severe front strikes lock the centre wheel. Side blowouts affect only the matching rear wheel. Keep all five mechanical tiers.
- All six signal signatures are in [the implementation](Game/sandbox/solid_damage.gd) and [the README](README.md#signal-api). Connect to `city.damage[vehicle]` for `impact_processed`, `scrape_updated`, `zone_visual_tier_changed`, `wheel_blown_out`, `engine_state_changed` and `vehicle_fire_started`.
- Current visual limits include shader-based panel cutouts with simplified debris colliders, three measured wheel anchors on the auto’s combined mesh, and planar handling without full physical rollover. The door delay is a flag. NPC trauma is exposed to listeners. Future art can add separately pivoted panels, wheels, glass, lamps and suspension.

## Verify and rebuild

Close the editor and demo before rebuilding. Use [Verify Project.cmd](Verify%20Project.cmd) after extraction to import and run the main gameplay and structural damage checks. It writes logs in `Temp`. The playable Windows EXE works independently of the editor import.

In PowerShell 7, run these commands from the MCV folder to rebuild the Windows release and then check structural damage.

```powershell
.\build.ps1
.\check-solid.ps1
```

The build imports assets, bakes `stream/gulabpur.bin` and `navigation/walkways.res`, then replaces `Play/MCV-City.exe`. The export preset embeds game data and ships a separate LimboAI release DLL. If scripts are restricted, the equivalent direct commands below run in Windows Command Prompt from this folder.

```bat
set "APPDATA=%CD%\Temp"
set "LOCALAPPDATA=%APPDATA%"
set "TEMP=%APPDATA%"
set "TMP=%APPDATA%"
set "G=Tools\Godot_v4.5.1-stable_win64_console.exe"
"%G%" --headless --path Game --import
"%G%" --headless --path Game --script res://stream/bake.gd
"%G%" --headless --path Game --script res://navigation/bake_walkways.gd
"%G%" --headless --path Game --export-release Windows ../Play/MCV-City.exe
```

Use the same console editor for additional tests. With the variables above, run `"%G%" --headless --path Game --fixed-fps 60 --quit-after 1850 res://perf/traffic_check.tscn`. Substitute another scene from this list as needed. Check the final PASS messages and review any script errors even when the process returns zero.

| Test under Game | Coverage |
| --- | --- |
| `sandbox/verification.tscn` and `melee/combat_verification.tscn` | City interactions, police, recovery, attacks and hit counts |
| `perf/traffic_check.tscn` and `perf/crash_check.tscn` | Passing, reversing, crash limits, coasting and disabled cars |
| `perf/live_ai.tscn` and `perf/stream_check.tscn` | AI handoff, police search, cell residency and repeated route memory |
| `perf/vehicle_impact_verification.tscn` | Swept character hits, driver control, reactions and secondary impacts |
| `perf/solid_check.tscn` | Thresholds, scrapes, cooldowns, auto layout, engine, debris, props and repair |

For interactive inspection, use [Combat Debug.cmd](Play/Combat%20Debug.cmd) and F8 after import. F5 sets night, F10 raises Heat, and the bracket keys plus F12 select and launch a vehicle–character test. The debug overlay is disabled in release. The [Navigation Test](Play/Navigation%20Test.cmd) runs separately.

## Package scope

The archive includes the editable Godot project, game-ready models and textures, audio, LimboAI binaries, portable Windows editor and release templates, Windows build, licenses, credits and optional Pipeline conversion scripts. Normal play, import, testing and export require no API key or original model downloads.

Git history, older builds, the earlier browser prototype, local runtime data, editor caches and private source downloads are omitted. The historical references to Previous and Temp in README.md explain earlier work. Some Pipeline scripts need original models, older versions or additional Python packages, and can overwrite game-ready assets. Use them only for an intentional asset conversion. The included Android extension libraries alone do not produce an APK.
