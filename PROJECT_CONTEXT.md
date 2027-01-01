# Intropia · Evening Shift

**Project handoff for the next developer or AI assistant**

Intropia is a playable third-person game set in central Dublin, Ireland. The current milestone is a Windows x64 free-roam demo. The latest multiplayer milestone adds social gestures, shared tables, chat, passenger rides and ping.

## Loading the game

`Game/net/start.gd` loads the lobby, room, replica and world resources in the background. The native splash and progress overlay use `Game/net/island_dusk.png`. To regenerate the artwork, run `godot --path Game --script ../Pipeline/bake_loading.gd` on Windows, then reimport the project. Gameplay setup yields between stages and keeps the 3D world hidden until the vehicles, lighting and physics are ready. The loading overlay fades after the first frame. Standalone gameplay scenes and capture commands keep their synchronous setup.

Run `godot --headless --path Game --script res://perf/loading_check.gd` to exercise lobby entry, solo mode, repeated Play clicks, an interrupted room launch and a local retry.

## Zoya

Select **Female** and use the **Female Model** arrows to switch between Classic and Zoya. The avatar IDs are 0 for Male, 1 for Classic and 2 for Zoya. Zoya uses the same motion system as the existing characters. The hair, clothing and skin materials share one atlas. The sneakers retain their original colour.

The raw `Game/assets/Characters/female/Zoya.glb` stays local and is excluded from export. `Pipeline/zoya.py` is specific to that walking scan. It separates the arm and leg contact areas, restores a neutral pose and generates the skinned `ZoyaPlayable.glb`. The hair and some fingers are joined in the source, so they move together in places. See `Play/Characters-credits.txt` for attribution.

To rebuild from the project root, use Python with NumPy 2, SciPy and Pillow, and Node with `meshoptimizer@0.23.0` available to `require`. Run `python Pipeline/zoya.py`, then `godot --headless --path Game --import`, `godot --path Game --script ../Pipeline/appearance_previews.gd` and a final import. Run the gait, rest, hairstyle, loading and room checks in `Game/perf` before exporting.

LAN uses the avatar ID directly. The v7 WebSocket client sends the female ID plus `model=2` for Zoya. Updated servers return ID 2 to the room. Earlier servers use Classic for that profile. Deploy the server and dashboard changes together when updating the hosted service.

## Garden Café

The former Restaurant at (-40, 0, 139) is now a walk-in café. Its local +Z axis faces Spawn Plaza. The 24 by 18 m building sits on a 40 by 32 m plot. Follow the stone path from the southwest side of the plaza ring or open `Play/Visit Cafe.cmd` for a solo start facing the entrance with separate local data. The normal starting point is unchanged. See `Play/Cafe/Review.html` for in-game views.

`Game/island/cafe/GardenCafe.glb` contains the architecture, furniture, signage and terrace. `layout.json` stores local obstacles, seats, planting beds and light positions. `cafe.gd` places the model, connects the entrance to the pavement, and adds the island's optimized Jungle and Palm trees, grass pack and forest rocks. Keep the walking surfaces in `floor_y` aligned with the paving, entrance steps and side ramp when editing the mesh. The vehicle footprint lives in `Game/sandbox/island_physics.gd`.

C uses 36 indoor and 24 outdoor seats. All 48 chairs share one mesh and move individually. The service counter is decorative. Use matching game builds in a shared room because seat indices follow world construction order.

To regenerate the GLB and layout together, run `python Pipeline/cafe.py` with NumPy, Pillow and the Windows fonts Brush Script MT, Segoe Script and Georgia (regular and italic). Keep manual mesh edits separate. These dependencies are only used when generating the model. After generation, run the following from the project root with Godot 4.5.1 and the Windows export template installed.

```powershell
godot --headless --path Game --import
godot --headless --path Game --script res://perf/cafe_check.gd
godot --headless --path Game --script res://perf/cafe_check.gd -- solo cafe
godot --headless --path Game --script res://perf/rest_check.gd
godot --headless --path Game --export-release Windows ../Play/Intropia.exe
```

## Club Nova base mesh

The normal Windows launcher, solo and multiplayer all use Club Nova in the Nightclub district east of Spawn Plaza. `Play/Preview Club Nova.cmd` opens the same installed game in solo mode facing the entrance. It uses separate LocalData and the `-- solo club-base` spawn shortcut. The renders and plans are in `Play/ClubNova/Review.html`.

`Game/island/club_nova/ClubNova.glb` is in metres, Y up, with the entrance toward +Z. The slab is centred on the local origin and faces west in game at (172.5, 0, 36). The internal floor is 0.64 m above street level, the upper gallery is at 6.94 m, and the roof drum reaches 15 m. The 60 by 45 m footprint excludes external paving, canopies and balconies. Roof and overhead rings are separate groups 05 and 10. Materials, landscaping, service equipment and water features are provisional. E by the entrance boosts the illuminated floor rings. C uses 35 ground-floor seats and 28 gallery seats.

`Pipeline/club_nova.py` uses Python's standard library to generate the GLB, local obstacle list `blockout.json` and seating anchors `seats.json`. Save manual edits to a separate model before running the generator. Keep the stairs, level boundaries and stage in sync with `blockout.gd` and the route check. Keep the gallery limits in `blockout.gd` and `Server/server.js` aligned. Hosted multiplayer requires the updated server for gallery movement and seating. Use matching game versions for all players.

From the project root with Godot 4.5.1 and the Windows template installed, rebuild the game with these commands.

```powershell
python Pipeline/club_nova.py
godot --headless --path Game --import
godot --headless --path Game --script res://perf/club_base_check.gd
godot --headless --path Game --script res://perf/rest_check.gd
godot --headless --path Game --export-release Windows ../Play/Intropia.exe
```

## Island terrain

The island mesh, walking height and Jolt collision use one 2 m elevation grid. Keep the triangle diagonal and grid spacing in `Game/island/terrain.gd` and `Pipeline/bake_terrain.gd` in sync. The ground shader blends grass, earth and timber using the red, green and blue channels of `terrain_weights.png`. Roads and plaza paving use world coordinates. The pier has a separate deck over the sloping beach.

The generated assets ship with the project. After changing the island layout or park plan, regenerate the surface masks and radar first, then rebuild the mesh, collision shape and detail texture. From the project root run these commands with Godot 4.5.1.

```powershell
godot --headless --path Game --script ../Pipeline/bake_island.gd
godot --headless --path Game --script ../Pipeline/bake_terrain.gd
godot --headless --path Game --import
godot --headless --path Game --script res://perf/terrain_check.gd
```

## Nature Park

The northwest park uses the island's existing coastline, housing plots and avenues. Walking trails, glades, bridge profiles, islets and dry basins share world coordinates in `Game/island/park_plan.gd`. `Game/island/nature_park.gd` builds the landscape and registers furniture and obstacles. Both bridges and the gazebo have raised walking surfaces. The waterfall chute, lake, channels and pond are intentionally dry and walkable until water is implemented. The resort pool and ocean remain active.

The four unmodified source GLBs are in `Game/assets/Trees`. The local `.gdignore` keeps those large files out of Godot's resource import. The playable assets are under `Game/island/trees`. Each species uses two levels of detail, shared meshes and material instances, and the original base color maps. The 440 planted trees follow the written split of 132 jungle, 132 banyan, 88 orange and 88 palm. Attribution and triangle counts are in `Play/Tree-credits.txt`. The Windows preset skips the unused `assets/fountain_water_simulation*` source and maps. Remove that exclusion if the simulation is put into use.

The generated files are included. To regenerate after changing a source tree, run the following from the project root with Godot 4.5.1 and Python with NumPy, SciPy and fast-simplification 0.2.0. The Python dependencies are offline build tools only.

```powershell
python -X utf8 Pipeline/park_trees.py
godot --headless --path Game --script ../Pipeline/park_materials.gd
godot --headless --path Game --import
```

The nine grasses in `Game/assets/Bushes&Grasses` and three rocks in `Game/assets/Forest_rocks` are also kept as unmodified GLBs outside the import scan. Run `godot --headless --path Game --script ../Pipeline/park_groundcover.gd` and then the import command above to rebuild `Game/island/undergrowth`. The park shares one atlas across grass patches and uses simplified rocks with distance-based detail. Keep `Play/Groundcover-credits.txt` with the game when distributing it.

After editing the trail or basin outlines, follow the island terrain steps above. Check routes, model counts, collision, elevation and seat access with the following commands. Run the park check without `--headless` to also verify individual grass positions.

```powershell
godot --headless --path Game --script res://perf/park_check.gd
godot --headless --path Game --script res://perf/rest_check.gd
```

## Current population

Only players appear on the island. Solo keeps six empty taxis and two extra cars parked along the avenues. Multiplayer keeps each player’s personal car. NPC models and the legacy population scenarios remain available for standalone development tests through `Game/perf/npc_fixture.gd` and are excluded from the Windows export. Earlier notes below describe historical NPC behavior.

## Character movement

`Game/motion.gd` is a local copy of MCV India’s movement controller. `Game/hero.gd` adapts its poses to the Male and Female skeletons, using each leg’s measured length and each boot’s sole dimensions. Intropia still uses Shift to sprint and Space to jump. The MCV license is in `Play/MCV-Motion-LICENSE.txt`.

Run `godot --headless --path Game --script res://perf/gait_check.gd` from the project root to check both rigs at 30, 60 and 120 Hz. `Play/Movement-Preview.mp4` shows walking, sprinting and jumping from the side and front.

## Sitting and reclining

C selects the closest free seat registered by `Game/island/builder.gd`. L cycles through sitting on open ground, reclining and standing. The poses in `Game/rest.gd` use the skinned rig and shared action timestamps. Keep the timing constants in sync with `Server/server.js`. Run `godot --headless --path Game --script res://perf/rest_check.gd` and `godot --headless --path Game res://perf/social_check.tscn` for the island and multiplayer checks. See `Play/Rest-Preview.mp4` for both characters.

## Start here

| Goal | What to do after extracting the entire project folder |
| --- | --- |
| Play on Windows | Double-click [Play Intropia.cmd](Play/Play%20Intropia.cmd). Keep the EXE and LimboAI DLL together. |
| Continue development | Open this folder in your coding tool. Read this guide and [README.md](README.md), then inspect the relevant scripts and tests. |
| Edit in Godot | Import [Game/project.godot](Game/project.godot) with the included [Godot 4.5.1 editor](Tools/Godot_v4.5.1-stable_win64.exe). Allow the first import to finish. Press F5 to play from source. |
| Check the latest work | Double-click [Verify Project.cmd](Verify%20Project.cmd) to import and test the source. See [the test source](Game/perf/solid_check.gd) and [the tuning table](Game/config/solid_collision.json). |
| Review the damage visually | [Kamraz](Play/Damage-Kamraz.png) · [Auto](Play/Damage-Auto.png) · [Patrol](Play/Damage-Patrol.png) · [Severe impact](Play/Damage-Severe.png) |

**Prompt for a new session**

> Continue development of the existing Intropia project. Read PROJECT_CONTEXT.md and README.md, inspect the affected code and run the relevant baseline tests. Preserve the existing gameplay contracts and keep work inside this project folder. My next task is [describe the change]. Explain what changed, how to test it, and any limitations.

The owner's latest explicit request takes priority over this snapshot. Check the source and configuration before relying on a number here. Historical screenshots in Play show different stages of development.

## Dublin map

- Use Game/dublin/map.gd for ground data, river banks, crossing locations, map coordinates and limits. The origin is on O'Connell Street with -Z towards the Spire. Playable bounds are +/-320 m. The baked apron keeps distant buildings visible. Game/city.gd adds landmark geometry, street furniture and lighting. Game/stream/bake.gd combines it with imported buildings. Coordinate changes also affect Game/net/player_state.gd, the traffic lanes, hangouts and spawn checks.
- Leave Play/Dublin-credits.txt with all copies. The two original OBJ tiles and matching Git LFS pointers belong in Temp/Dublin as D2.obj, D2.ptr, D3.obj and D3.ptr. For a fresh import use the revision in the credits, path Dublin/Tiles/Dublin Tile D2.obj and the equivalent D3 file. Save each LFS object as .obj and the corresponding Git pointer as .ptr. Run python -B Pipeline/dublin.py with NumPy, SciPy and OpenCV installed, then build.ps1. Normal builds work offline using Pipeline/dublin.dat and Game/stream/dublin_ground.bin and dublin_distance.bin.
- Run Verify Project.cmd to check spawns, solid buildings, water, pedestrian routing, cross-river driving, replication bounds and streaming. Game/perf/dublin_view.tscn captures street, bridge and skyline views. Previous/pre-dublin retains the old map files and screenshots. The previous Windows executable and multiplayer ZIP were removed.

## Social play handoff

- Keep working in this folder. Do not regenerate the full project ZIP unless requested. Share only the Windows player build with friends. All peers need the same network version.
- LAN version 8 supports six hair indices for Male and three for Female. Online version 7 carries the male hairstyle in an optional hairstyle field so older servers can still accept the profile. The Social node under Room manages interactions. The host measures ping with a periodic echo and shares a clock estimate. Game/net/social.gd owns invites, reservations and reliable action changes. Each movement packet carries a separate action revision. The host pins the foot pose during actions and keeps checking personal car motion. Release rebases the movement guard. Keep the cleanup paths for respawn, driver exit and disconnection.
- Game/net/hangouts.gd defines stable seat indices and batches the furniture. Game/net/social_view.gd handles input, chat, prompts and mounting after vehicle interpolation. Game/net/gestures.gd applies procedural poses to the current rig. The two-arm reach targets use model coordinates, a shared host timeline and the spacing in social.gd. No external clips are required.
- Game/perf/social_check.tscn checks network behavior on UDP 31996. Game/perf/social_view.tscn exercises the game and writes rendered checks to Temp on a graphical run using port 31992. Launch two instances of Game/perf/social_duo.tscn with -- host-test and -- guest-test on port 31993 to exercise actual inputs, chat, gesture acceptance and passenger driving. Use real time for the network checks.
- B and the number keys select gestures. Left and right arrows select a friend. Y accepts, N declines or cancels. T opens room-wide text chat. E sits, boards, exits or ends an action. Gold radar dots mark seats. The lobby and Tab list peer round-trip times.

## Multiplayer handoff

- [Play instructions](Play/Multiplayer.txt) and [lobby preview](Play/Lobby.png). Launch the same build on each PC. The host creates a room and shares a reachable address and UDP port (27960 by default). Friends paste the endpoint into Join a room. The host clicks Start game. The roster includes up to 20 players with late joining. Hold Tab to see the list and use Esc then Q to leave. Closing the host ends the room.
- The launch scene is `Game/net/start.tscn`. Its script keeps the service at a stable RPC path and creates the existing city on demand. `lobby.gd` and `skyline.gd` handle the menus. `avatar.gd` applies outfits, hair and skin tones to the preview, local rig, seated player and remote rigs. Male uses five black styles and Bald from `assets/Characters/male/hairstyles/styles.gd`. Female has three hair and hat color choices. Regenerate the 2D portraits with Godot using `--path Game --script ../Pipeline/appearance_previews.gd` after changing the models or appearance options. Run `--headless --path Game --script res://perf/hairstyle_check.gd` to verify switching and attachment. Keep appearance changes per instance.
- `Game/net/room.gd` uses Godot ENet. The host assigns slots, resolves duplicate names, validates admission and handles departures. Reliable messages carry membership, launch, reset and disconnect events. Unreliable updates carry player and car transforms, gait, jump timing and steering. Each client's simulation owns its movement. `player_state.gd` validates sequence, generation, finite numbers, bounds, speeds, displacement budgets and driving transitions. This is a lightweight trust model for friends.
- `Game/net/replicas.gd` interpolates remote characters, tags, wheels and parked cars outside the NPC and damage pools. Each player gets a personal Kamraz. Player-to-player collisions, PvP and shared combat, AI and damage are outside this milestone. Pedestrians, police and clocks are local. Ambient road traffic and the full vehicle selection are preserved in solo. No host migration, public listing or relay is provided.
- `Game/perf/room_check.tscn` runs loopback admission and replication checks with 20 participants. `room_view.tscn` exercises avatar changes, in-game replicas, leaving and solo fallback. Launch two separate instances of `duo_check.tscn` with `-- host-test` and `-- guest-test` to check walking, jumping and driving via the actual game inputs. Run network tests at real time and allow their local UDP ports (31971 through 31979, 31985 and 31989) to be free.

## Product direction and working preferences

- Build a downloadable native game for PC and eventually Android. Play solo offline or join a player-hosted room over a direct network connection. Android packaging, persistent saves and a complete story campaign remain future work. No web server is needed.
- Keep the Dublin district and existing Indian cast. The protagonist is an ordinary working man in a blue checked shirt, jeans, brown shoes, backpack and office ID. Keep natural anatomy, hair, profile, neck shading, lighting and movement consistent across the game and character viewer. Preserve the existing rig and hand grip during visual-only changes.
- Develop the middle-class story through everyday details such as commuting, jobs, chai stalls, money pressures and public offices. Keep the world and characters original. Improve the feel of existing mechanics before expanding the map.
- Maintain the local identity of the vehicles, shops, crowds, police and Hindi/Hinglish dialogue. Keep the fictional Kamraz name and the existing debranded models. Preserve asset credits and review permissions before distributing new content.
- Work in small, playable steps. Keep low-end and mid-range hardware in mind. Use the existing Godot and LimboAI setup. Prefer simple changes that fit the existing controller and data files. Avoid unrelated rewrites.
- Keep installations, dependencies, generated files and temporary work inside the extracted project folder on the selected drive. Use the launchers and local Temp folder. Leave personal files, API keys, editor history and saved games out of handoffs.
- Hindi recordings are deferred. Existing melee sounds, traffic sounds and vehicle–character effects remain. The new solid-object damage path exposes signals for future audio. Keep it silent until the owner requests sound integration.

## Current game and controls

After the lobby the demo starts on O'Connell Street at 17:30, near a yellow Kamraz. The playable area is roughly 640 m square with exterior buildings. The minimap and Dublin name belong at top left. The clock and health bar belong at top right. Keep the free-roam HUD clear of the old Chai Run title and mission banner.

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
| Time, fullscreen, sound, pause | F6 advances one hour, F11 toggles fullscreen, M toggles sound, Esc pauses. Q returns to the lobby while paused. |

One in-game hour takes three real minutes. A day lasts 72 minutes. Sky, windows, headlights and streetlights follow the clock. Health tops out at 100. Players can sprint indefinitely. Bat swings have no stamina cost. Chai costs ₹20 and restores up to 35 HP. Witnesses can report crimes, police investigate and pursue, and X surrenders near an officer. Hospital and arrest fees are ₹500 and ₹1,000.

## Find the right code

All paths below start in [Game](Game/). Godot uses GDScript and the GL Compatibility renderer. The lobby loads `main.tscn`, which starts `main.gd`. Many actors are assembled at runtime, so inspect their factories as well as scene files.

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

The streamer loads 32 m cells. Detail radii are 86, 114 and 150 m. Prefetch extends 14 m and retention adds 6 m. Structural proxies, shared assets and bounded actor pools stay available. Preserve streamed streetlight breakage across unloading and reloading. Rebuild the city and walkways after geometry changes.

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

### Vehicle damage milestone · cumulative damage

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

Close the editor and demo before rebuilding. Use [Verify Project.cmd](Verify%20Project.cmd) after extraction to import and run gameplay, structural damage and multiplayer checks. It writes logs in `Temp`. The playable Windows EXE works independently of the editor import.

In PowerShell 7, run these commands from the project folder to rebuild the Windows release and then check structural damage.

```powershell
.\build.ps1
.\check-solid.ps1
```

The build imports assets, bakes `stream/dublin.bin` and `navigation/walkways.res`, then replaces `Play/Intropia.exe`. The export preset embeds game data and ships a separate LimboAI release DLL. If scripts are restricted, the equivalent direct commands below run in Windows Command Prompt from this folder.

```bat
set "APPDATA=%CD%\Temp"
set "LOCALAPPDATA=%APPDATA%"
set "TEMP=%APPDATA%"
set "TMP=%APPDATA%"
set "G=Tools\Godot_v4.5.1-stable_win64_console.exe"
"%G%" --headless --path Game --import
"%G%" --headless --path Game --script res://stream/bake.gd
"%G%" --headless --path Game --script res://navigation/bake_walkways.gd
"%G%" --headless --path Game --export-release Windows ../Play/Intropia.exe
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
