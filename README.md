# Intropia • Evening Shift

A standalone Windows x64 gameplay demo set in Dublin, Ireland. Use **Play/Play Intropia.cmd** to keep Godot user data and temporary files next to the game on D:. Solo play works offline. Multiplayer uses a player-hosted ENet room over a direct UDP connection. The executable works directly too, but Windows may use the default user profile for its shader cache.

## Multiplayer lobby

Launch **Play/Play Intropia.cmd** on each PC. Choose a name and use the three selectors under the rotating character for 60 appearance combinations. Open **Host a room**, choose a room name and **Create room**. Copy the appropriate local IPv4 address and UDP port from the waiting room. Friends use **Join a room** and paste that endpoint. The host selects **Start game**. See [Multiplayer.txt](Play/Multiplayer.txt) for setup, controls and troubleshooting.

The room holds up to 20 players including the host. Late joining is supported. Each player controls their own character and assigned Kamraz. Hold Tab for the roster. Esc and Q return to the lobby. The host leaving ends the room. Multiplayer uses direct IP entry and has no matchmaking service. Other players and cars are visual replicas. Pedestrians, combat, police, world damage, vehicle damage and day cycles run locally. Ambient road traffic and access to the entire fleet are available in solo mode.

## Social play

Use matching Windows builds. The lobby and Tab show ping to the host. Press **B** on foot for the social menu. Use **1 to 6** for wave, namaste, dance, clap, laugh or ground sit. Use **Left / Right** to choose a nearby friend and **7, 8, 9, 0** for handshake, hug, high-five or fist bump. The recipient has ten seconds to press **Y** or **N**. Either player can end the action with **E**.

Gold dots on the minimap mark the street benches and the four-seat tables at Liffey Chai and Liffey Dhaba. Press **E** near an open spot to sit and again to stand. **T** opens room-wide text chat. **Enter** sends and **Esc** closes it. Each Kamraz carries the driver and up to three friends. The owner gets in first, then passengers use **E** next to the stopped car. Stop to exit.

## Explore central Dublin

Start facing the Spire on O'Connell Street. Head north to see the GPO portico. Turn around at the start and head south for about 130 m, keeping to one side of the monument, to reach O'Connell Bridge. Cross the Liffey there or follow the quays west to the Ha'penny footbridge or east to Rosie Hackett Bridge.

This is a stylized, level district around the river. Building shapes and heights come from [Building City Dashboards](https://github.com/BuildingCityDashboards/Building-City-Dashboards-3D-City-Models). Roads, shopfronts, landmarks and routes are simplified for play. The original cast, vehicles, chai stalls and rupee economy carry over. Traffic concentrates on the main boulevard. Keep [the map credits](Play/Dublin-credits.txt) with every build. All room members need the Dublin build (network version 3).

## Living city

- Hold Shift to sprint for as long as you like. Bat swings have no stamina cost. Press E at the chai stand (west of the central road at x -16.7, z 4.9) for Rs 20 to recover up to 35 HP.
- Block a driver to hear honks. Taking an occupied vehicle ejects the driver. The driving HUD shows vehicle HP. Cars have 300 HP, autos 200 and patrol sedans 350. Vehicle-to-vehicle impacts cost at most 20% of maximum HP per collision. Loss of that HP leaves a stalled, smoking vehicle. Wall strikes affect the four body zones and engine separately. See Solid object damage below.
- Bystanders report crimes within 25 m if they have a clear view. Leave range before the four-second call ends to prevent Heat. Hide from pursuing units for 15 to 30 seconds. X surrenders near an officer at low speed. Staying cornered for 2.5 seconds also leads to arrest.
- A hospital visit costs Rs 500. Arrest costs Rs 1,000 and removes carried weapons. Cash never falls below zero.
- Start Play/Combat Debug.cmd and press F8. F4 sets rush hour, F5 late night, F7 brings an available traffic car, F9 brings the chai stand, F10 raises Heat. F6 advances the clock in either build.
- Tune Game/config/city_sandbox_config.json and Game/config/hindi_barks.json. Optional recordings go under Game/audio/barks with the category, underscore and zero-based index, for example bump_light_0.ogg. Rebuild to include recordings.
- Run the console editor with --headless --path Game res://sandbox/verification.tscn for city tests. The visual_check.tscn scene in that directory saves a debug frame to Temp/city.png.

## Clock and health

Each session starts at 17:30. One game minute takes three seconds, so a full day takes 72 minutes. Press **F6** during play to skip one hour. Pause and character inspection freeze time. Streetlights, windows and vehicle lights fade on at dusk and off at dawn.

The heart under the clock shows health out of 100. Hard car crashes cost health. After six seconds without damage you regain five points per second. At zero you return to the nearest hospital with full health.

## Free roam

You start on O'Connell Street with your yellow Kamraz crossover. The Dublin minimap in the top left shows your heading in white and your parked car in mint. Explore on foot or press E near the car to drive.

- WASD moves relative to the camera on foot. Hold Shift to sprint and press Space to jump.
- Move the mouse to look around. Scroll to change camera distance.
- E enters or exits a nearby vehicle. Exiting at 10 km/h or faster costs health.
- W accelerates, S brakes then reverses, A/D steer, Space brakes and H honks.
- R resets your position and car while keeping your current task.
- F2 switches between high, low and medium graphics. F11 toggles fullscreen. M toggles sound.
- Esc pauses local controls and releases the mouse. Press Esc again to continue or Q while paused to return to the lobby.

## Scope

This is a single-player and direct multiplayer mechanics demo with a roughly 640 m square play area. Buildings are exteriors. Traffic follows simple lanes. Pedestrians patrol and retaliate when struck. Collision uses simplified road, stall and vehicle shapes. Suspension is a visual spring on the car body. There is no persistent save or Android export in this build.

## Development

Game contains the Godot 4.5.1 project and Tools contains the portable Windows editor and release templates. Close the demo before rebuilding. From PowerShell in this folder run ./build.ps1. To check mechanics run the console editor with --headless --path Game --quit-after 8 -- verify and look for PASS. Use the Play launcher to run the Windows build.

Game models, geometry, sky and sounds are generated locally. Godot Engine is distributed under the MIT license. See Play/Godot-LICENSE.txt and Play/Godot-COPYRIGHT.txt for engine and dependency notices.

## Character update

Press F3 in the game to inspect the playable character from three angles. Move the mouse horizontally to rotate and vertically to change the framing. Scroll to zoom. Space cycles through idle, walk, sprint and jump. R resets the framing. F3 or Esc returns to play. Street pedestrians retain the simpler models.

Previous retains earlier player renders, source files and assets used by the model conversion scripts. Historical executables and build ZIPs have been removed. The new body is generated by Game/hero.gd with the profile mesh tools in Game/tailor.gd. Game/fitting.gd contains the interactive inspection view.

## Face and hair update

In the F3 character viewer, press F to switch between the three-body view and the portrait close-up. Move the mouse to rotate and pan, scroll to zoom, or use R to centre the current view. F3 or Esc returns to the game. The portrait meshes in Game/portrait.gd are shared by all inspection views. Previous/v021 holds the earlier character preview and scripts.

## Movement update

Walk with WASD, hold Shift to accelerate into a run, and tap Space to jump. Release Shift to slow to walking speed. Starting a jump at a run carries the takeoff speed into the air. Steering in midair is limited. The car and buildings still block travel while airborne. R resets the player.

In F3, Space cycles through idle, walking, sprinting and a repeating jump. T switches between real time and 30% speed. Motion and foot placement are procedural. The character is designed for this level's flat streets and shallow kerbs. See Play/movement.mp4 for a recorded preview.

## Combat and equipment

On foot, aim using the mouse. The reticle turns teal when it points at a character and flashes gold on contact. The first strike triggers retaliation. NPCs have 120 HP. Punches deal 10 damage and the baseball bat deals 24. Punching a hard surface costs 5 HP.

- Left-click to punch or swing. Fists are always available outside the six slots.
- Press 1 to equip the bat. Keys 2–6 start empty. Press 0, an empty slot or the equipped slot to return to fists.
- Hold the right mouse button with the bat equipped for an estimated trajectory. Release to throw. Press 0 before releasing to cancel.
- G drops the equipped bat. Walk to the pink radar mark and press F to retrieve the settled bat. R returns you to spawn and recovers a lost bat nearby.
- On foot only. Pausing, driving and the F3 viewer disable weapon input.

The active weapon is a wooden baseball bat. The previous cricket bat asset and its attribution are retained in the project.

### Melee development

Start Play/Combat Debug.cmd and press F8 for HP, phase, target and surface information. The overlay is disabled in the release build. The verification scene runs the six scenarios and additional collision tests with the same controller as normal gameplay.

From the project folder, run the following in PowerShell.

```powershell
& .\Tools\Godot_v4.5.1-stable_win64_console.exe --headless --path Game res://melee/combat_verification.tscn
```

Game/melee/combat_config.json controls damage, attack timing, ranges and AI. Game/melee/surface_impact_matrix.json maps surfaces to sounds, particles and marks. Set a path in audio_manifest.json to an imported res:// WAV or OGG and rebuild to replace a generated sound. Missing files use the synth settings. The signal combat.router.crime_committed_event carries the first impact for future listeners. The nine-bone models use a directional fall and a root-relative head zone. NPCs with a set_expression method can receive Mouth_Open and Angry weights. The current models have no facial animation controller.


## Kamraz and street traffic

Press E near any car or auto-rickshaw to take the driver seat. Brake and press E again to get out. Vehicles you leave stay parked until you press R to reset the fleet. Two traffic cars share O'Connell Street with the auto-rickshaws. The suited man and office woman drive the cars, and the village elder drives all six autos. The player appears behind the wheel of the playable Kamraz when driving. The city has six civilian character models. See Play/Citizen-credits.txt for attribution. The playable Kamraz and both civilian traffic cars share a compact crossover adapted from RahulD's CC BY 4.0 model. Keep Play/Vehicle-credits.txt with the build. Run python Pipeline/kamraz.py from this folder with the original GLB at Temp/kamraz-source.glb to regenerate the asset. Earlier screenshots and recordings may show the previous vehicle and retain the earlier licensing conditions in Previous/pre-kamraz-swap/Vehicle-credits.txt.

## Police response

Start Play/Combat Debug.cmd and press F8 then F10 to trigger Heat. The first unit takes a marked sedan when a clear off-camera approach is available. It uses a looping spatial siren and flashing roof bar. The driver gets out to continue on foot at close range or if the road is blocked. Further officers arrive on foot. Use E to enter the patrol sedan. Keep Play/Police-credits.txt with distributed copies of the game.

Pipeline/crowd.py Temp officer and Pipeline/patrol.py convert the original GLBs stored by Sketchfab ID under Temp. The latter uses fast-simplification 0.2.0. The game needs neither a network connection nor a Sketchfab credential.

## Streaming and performance

The play area uses 32 m cells. F2 cycles through Low (86 m), Medium (114 m) and High (150 m) detail ranges, measured to the nearest edge of each cell. The game reads another 14 m ahead on a background thread and retains cells for 6 m beyond that to avoid reloading on small direction changes. F8 in the debug launcher shows the radius, resident cell count and unloads. Structural geometry, collision proxies, shared assets and a bounded actor pool stay available. Nearby pedestrians and traffic get full updates. Distant traffic updates at about 10 Hz and ordinary ambient actors recycle beyond 68 m. Police resources are requested on demand.

After editing city.gd or the kit geometry, regenerate Game/stream/dublin.bin with the Godot console using --headless --path Game --script res://stream/bake.gd. The Windows build script runs this automatically. Use --headless --path Game res://perf/stream_check.tscn for the four-lap residency test or --path Game res://perf/route.tscn for the 400-frame rendered benchmark with VSync disabled. Neither scene ships in the release.

## LimboAI and Godot Navigation

Run Play/Navigation Test.cmd to watch a civilian and an officer take opposite paths around the fruit cart. Esc exits. The test uses the existing actors and movement collision checks. It runs separately from the normal city simulation. The main game uses Game/navigation/city_ai.tres for civilian and police decisions. Active walkers use Godot paths and local avoidance. Stable patrol and pursuit decisions run at 10 Hz, with movement updated every physics step. Combat takes control of the pose and uses the path for steering. Officers share the last reported or observed position and search there when sight is lost.

LimboAI 1.6.0 is installed in Game/addons/limboai for Windows x64 and Android. The official GDExtension ZIP in Temp has SHA-256 20e2559d4000efee4495a2e361b0c3cc1d0c51d38a9cc062d335e020de1a405f. Keep the LimboAI licence notices with releases. Windows builds require liblimboai.windows.template_release.x86_64.dll alongside Intropia.exe.

Open Game/navigation/patrol.tres in the editor to inspect the behaviour tree. Game/navigation/walker.gd connects the tree to NavigationAgent3D and the existing NPC movement layer. Game/navigation/walkways.res is a baked pedestrian map. The bake includes fixed obstacles and starting prop locations. It does not update paths around moving traffic or removed props yet. The build script regenerates this map after the city bake.

For automated verification use the portable console editor from this folder with --headless --path Game --fixed-fps 60 --quit-after 3000 res://navigation/navigation_test.tscn -- nav-test. Also run --headless --path Game --fixed-fps 60 --quit-after 1400 res://perf/live_ai.tscn for the integrated crowd and search test. Check for PASS and no script errors.

## Vehicle impacts

The shared driving controller has a 120 km/h forward limit. Each accepted Node3D move sweeps the chassis against nearby actors in relative coordinates. Repositioning a pooled car does not count as a move. The vehicle and character pair has a 450 ms cooldown. Damage, distance, timing, braking, reaction and speed thresholds live in Game/config/vehicle_collision_tiers.json. Normal traffic keeps its local cruising speed.

Use Play/Combat Debug.cmd on Windows. On foot on an open north-south street, press F8, then [ or ] to select 20, 40, 60, 80 or 110 km/h. Press F12 to send a test car down a clear approach. The test temporarily bypasses anticipatory braking for that car until contact or the end of the run. The ordinary collision and recovery systems handle the result. The debug panel shows current speed, last contact, tier, HP loss, secondary damage and braking. R resets traffic. The overlay and launcher keys are disabled in the release executable.

The nine-bone actors and player use timed knockdown and recovery poses with swept horizontal travel, gravity arcs and bounce damping. Normal AI resumes after the recovery. The Compatibility renderer uses pooled surface meshes for road and wall marks and per-vehicle shaders for car damage. Rickshaws use simplified impact marks. Gameplay pauses the victim pose during hitstop while player steering and pedal input remain live.

Vehicle sounds are listed in Game/audio/vehicle/manifest.json. Keep Play/Vehicle-audio-credits.txt, Play/Oculus-Audio-License.txt and Play/PlinkFX-LICENSE.txt with redistributed builds. Hindi dialogue displays as subtitles until clips are added to Game/audio/barks. For each key in Game/config/hindi_barks.json, use the key and zero-based line index, for example collision_light_0.wav or collision_pain_1.ogg. WAV, OGG and MP3 are supported. Rebuild after adding files.

The automated scene res://perf/vehicle_impact_verification.tscn covers the six collision cases, speed boundaries, controller behaviour and alternate physics rates. Run res://perf/live_ai.tscn for the LimboAI handoff, res://perf/crash_check.tscn for vehicle durability and res://perf/traffic_check.tscn for passing behaviour.

## Solid object damage

Launch **Play/Play Intropia.cmd**, press **E** beside the yellow Kamraz, and use **WASD** to drive. A wall hit shows the weakest zone and engine HP above the speedometer. Vehicle HP is the existing durability pool for vehicle collisions and melee. Press **E** to leave and **R** to reset the demo. A single vehicle can be restored with `city.damage[vehicle].repair_vehicle()`.

From a PowerShell prompt in the project folder, run `.\check-solid.ps1`. The script runs the headless test, checks the log for errors and the final pass marker, and restores your environment variables. The log is in Temp/solid-check.log. For a visual review, run the scene `res://perf/solid_view.tscn` in Godot. It saves four frames to Temp/solid1.png through Temp/solid4.png.

| Normal speed | Tier | Zone loss | Occupant HP | Engine loss on engine end |
| --- | --- | --- | --- | --- |
| 3 to below 30 km/h | 1 | 8 | 0 to 2 | 0 |
| 30 to below 51 | 2 | 20 | 3 to 8 | 10 |
| 51 to below 71 | 3 | 38 | 10 to 20 | 25 |
| 71 to below 91 | 4 | 60 | 25 to 45 | 55 |
| 91 and above | 5 | 95 | 50 to 85 | 100 |

The normal speed comes from the relative velocity projected onto the contact normal. At less than 12 km/h normal and above 20 km/h tangential, scraping takes precedence and costs 2 to 5 HP per second. Other impacts below 3 km/h are ignored. Streetlights and movable props use 42% of normal speed and cap the individual hit at tier 2. Each zone has a 320 ms cooldown.

Each zone starts at 100. With taps spaced over 320 ms apart, taps 4, 8 and 11 cross the strict 70, 40 and 15 HP boundaries. Every intermediate visual transition runs once. Engine damage is charged once per direct engine-end impact. A tier 3 radiator leak drains 0.65 HP/s. Tier 4 stalls the engine for 2.5 seconds. Below 20 HP the smoke darkens. Zero engine HP or a tier 5 rear rupture starts one six-second countdown. The countdown ends with a disabled burning vehicle. It causes no blast or chain reaction. The exit-delay flag is available to gameplay code and E stays responsive. The player takes trauma once. NPC seats expose the per-occupant amount through the event.

### Signal API

Connect to the VehicleDamageSystem instance in `city.damage[vehicle]`. Zones are FRONT (0), BACK (1), LEFT (2) and RIGHT (3). Coordinates are in world space. A scrape emits one final false update. The engine states are ok, stalled and dead. The fire signal marks the start of the countdown. No new sound assets or playback are used.

```gdscript
signal impact_processed(zone: int, impact_tier: int, visual_tier: int, effective_kmh: float, world_contact_point: Vector3, occupant_trauma: float)
signal scrape_updated(active: bool, zone: int, tangent_speed_kmh: float, world_contact_point: Vector3)
signal zone_visual_tier_changed(zone: int, old_tier: int, new_tier: int)
signal wheel_blown_out(wheel_node: Node3D, zone_side: int)
signal engine_state_changed(state: StringName, engine_hp: float)
signal vehicle_fire_started(zone: int, world_position: Vector3)
```

### Implementation and mesh notes

Paths below are relative to Game. The implementation uses Godot 4.5.1, the existing custom Node3D handling and the existing LimboAI integration.

- New tuning and per-instance profiles live in `config/solid_collision.json`, `config/car_damage.tres`, `config/patrol_damage.tres`, `config/auto_damage.tres` and `sandbox/vehicle_damage_profile.gd`. All three face local -Z. The car and patrol engines are at the front. The auto engine is at the rear. Exposure for the open cabin is 1.35 times the front and side trauma. Tier 5 side intrusion adds a factor of 1.15 to all models.
- New `sandbox/solid_contact.gd`, `sandbox/solid_damage.gd` and `sandbox/zone_visuals.gd` handle contact normals, the damage rules, signals, breakage and repair. Integration touches `main.gd`, `hud.gd`, `actors.gd` and the sandbox scripts for vehicle damage, world events, coasting, traffic, patrols and population recycling.
- The vehicle impact effects and body/glass shaders share overrides with pedestrian impacts. The new `sandbox/rickshaw_damage.gdshader` preserves the textured body. The single auto mesh has no authored damage tiers. It uses all five tiers with measured FrontCenter, RearLeft and RearRight anchors. The front tire locks at tier 4. Only the rear tire on the struck side can blow out on a side hit. There are no side glass, mirror or door effects on this profile.
- The two enclosed models use shader cutouts of the original panels on short-lived rigid bodies. The collision shapes are approximate. For authored replacements, split the front and rear bumpers, hood, trunk, doors, mirrors, grille, exhaust, lamp lenses, panes and auto wheels into independently pivoted nodes. Add deformed variants for the frame, canvas, suspension and rims. The current controller simulates drift, spin and wheel lock on the road plane. It has no rigid-body rollover simulation.
- `city.gd`, `stream/district.gd`, `day_cycle.gd`, `melee/combat_world.gd` and `sandbox/breakable_prop.gd` keep breakable streetlight meshes, light sources and collision proxies in sync across streamed cells. The build regenerates `stream/dublin.bin` and the navigation resource.
- New verification and rendering scenes and scripts live in `perf/solid_check.*` and `perf/solid_view.*`. The Windows export excludes the test scenes.
