# Developing CineCam 2.2.0 Studio

CineCam runs in VISE 1.x.x on Windows with GTA VI 1.0.2.1 in story mode.
See the [Studio quick start](../README.md#studio-quick-start) for controls and
[Studio parity](STUDIO_PARITY.md) for offline coverage and outstanding game checks.
The published 2.1.2 ZIP predates this development build.

## Run a change locally

1. Work in `dist/V3/src/scripts` for CineCam 3.0.0. The root `src/scripts` tree is 2.2.0. VISE loads `cinecam.luau` as the entry point. Keep modules in `lib/`.
2. Run the relevant offline tests before loading a change into a running game.
3. Use **Install CineCam.cmd** to install the working tree. Confirm the target VISE `scripts` folder.
   For subsequent script-only edits, copy the changed modules and assets first, then update the entry script last to trigger a reload.
4. Check `vise.log` for `cinecam: ready` and the expected version. Check F2 and F3 in a vehicle.

### Offline tests

Use Python 3 and the Windows [Luau CLI](https://github.com/luau-lang/luau/releases).
Place `luau.exe` in `.tools/` or pass its path as the first argument.
The runner looks for the native map in the adjacent VISE bundle. To use another copy:

```powershell
$env:VISE_NATIVES = 'C:\path\to\VISE\profiles\natives.1.0.2.1.json'
```

Run from the repository root:

```powershell
python tests/run.py                         # list tests and sections
python tests/run.py handoff/phone           # one scenario
python tests/run.py look presets            # two sections
python tests/run.py ui presets effects/picture effects/picture_presets
python tests/run.py ui/studio_layout        # print the sampled fallback sprite peak
powershell -NoProfile -File tests/studio_install.ps1
python tests/run.py C:\path\to\luau.exe look
python tests/run.py all                     # release check
```

`tests/world.luau` provides the simulated world and VISE calls. Each scenario runs the actual scripts.
Add a regression under `tests/<section>/` with the smallest drive that reproduces the problem.
The VISE menu bridge and UI kit in `tests/vendor` also cover rendering without the normal overlay.

The runner checks game native names against the map. VISE supplies its own `VISE::` calls.
A valid name can still fault with the wrong arguments or during world load.
Check `vise.log` for the first scene probe before a native fault.
Keep `GET_CLOSEST_VEHICLE` and `GET_RANDOM_VEHICLE_IN_SPHERE` out of this build. Both fault on 1.0.2.1.

## Find the right module

The names below omit `src/scripts/lib/cinecam_` and `.luau`.

### Camera and vehicle

- `camera` owns the script camera, pose calculation and transitions. `collision` constrains the finished shot.
- `vehicles` resolves the body and adapts the pose to its size. `scenarios` handles a manual body pin.
- `follow` integrates heading in radians over elapsed time. `cinema` handles the Cinematic chase home shot. `director` selects its cutaways. `flight` owns drone and chopper views. `catch` lets the car pull ahead of Vanilla, drone and Chopper chase while nitro is held, then brings the shot back.
- `motion` estimates travel for navigation and camera intent. `dynamics` supplies motion offsets. `fx` and `raster` draw the speed effects.
- `wheel_fx` draws drift trails and feeds `smoke`. Smoke follows measured slip, the game burnout flag, a held foot-brake burnout and a handbrake burnout. The camera burnout hold is separate, so look-behind and drone shots still smoke. `drivetrain` names the driven wheels and splits slip between the axles.
  1.0.2.1 has no drive-bias native and VISE's handling table has no such field, so the layout is a model table with a
  body fallback. F2 debug shows `(assumed)` for the fallback. The table follows earlier GTA handling and real cars. Check it in game.
- `smoke` is an overlay effect, so it has no scene depth or lighting. A ray against the measured box stands in for
  the car body, and the clock sets the tint. Walls and other cars never hide it. The overlay replays its last frame
  when ticks stop, so `world_running` in `cinecam.luau` gates every driving effect. Rebuild the art with `tools/make_cinecam_smoke.py`.
  Each puff remembers its side. `Smoke.paint` mixes that side's color with white, then the time-of-day tint multiplies it.
  The game's own smoke has no color native, so colored puffs have to cover it. `vivid` runs from 0 for white to 1 for a strong color and makes
  puffs wider, longer lived and more opaque. Effect strength softens white smoke only. Tune the cover with `STYLE.cover`, `BIG` and `LONG`.
  The colors stay out of camera presets, like the route colors, so an older preset can't turn them white.
- `tools/probes/cinecam_wheel_probe.luau` logs wheel bones and their rotation. Nothing in the mod calls the rotation native yet.
- `picture` holds color temperature, saturation, exposure and contrast on the game timecycle.
- `picture_presets` stores built-in and custom picture looks. Live sliders autosave. The named preset updates on Save.
- `incidents` detects driving events. `crash` manages the impact shot and slow motion.
- `combat` decides when the game needs the camera. `scene` detects scripted sequences and fades.

### Route and interface

- `route` matches the vehicle to a GPS segment and previews turns. `road` and `arrows` display them.
  `props` pools objects and handles surface placement. A player waypoint takes priority over a mission route.
- `signals` switches the game's own indicators on before a route turn and off after it. It sends one call per turn,
  and up to two more if the light never reads back as on. A light that is already on, or gets cancelled, is left
  alone for that turn. A turn needs a junction entrance within 30 m, a 60 degree corner, or a U-turn (always left).
- `hazards` switches the hazard light on once the route ends within 30 m of the car and it is below 4 m/s. Getting out
  within 30 m also counts. The lights stay on through scenes and a script reload. They go off when the player drives
  that car again, or moves 40 m or passes 8 m/s without getting out. The light name `0x45497C0D` still needs a visual
  check in game. The log reads all three lights back two seconds after arrival and two seconds after getting out.
- `config` validates values and key bindings. `presets` applies camera choices. `profile` manages saved startup settings.
- `menu` owns F2 input, capture and the page stack. `menu_pages` defines semantic IDs.
  `menu_session` tracks candidates, drafts, naming and confirmations. `menu_preview` holds temporary render values.
  `menu_layout` measures the targets used by `menu_render` and pointer input. `menu_prompts` resolves device glyphs.
- `vise_menu` keeps the published VISE page IDs. Both interfaces use `preset_actions` for library writes.
  A failed write triggers a best-effort rollback before the new library state becomes visible.
- `hud` chooses the VISE overlay or the tick-based UI kit when the overlay is unavailable.
  Keep menu art and generated text sheets in `src/scripts/cinecam_ui/`.
- `hud_parts` is generated by `tools/import_hud_parts.py` from `installer_media/New Concept 2.2.0/Parts` only.
  VISE rejects a required module over its source-size limit, so the generator splits the art tables across `cinecam_hud_parts_*.luau` and keeps each file under 140000 bytes. `tests/run.py` fails if any module passes 200000.
  Each layer is stored at three sizes because neither draw path has mipmaps, and each kit has its own atlases.
  VISE keeps an image by path until the game closes. Each atlas is named after a hash of its file, so new art always gets a new path. `tests/run.py` checks the names.
  Run `python tools/render_hud.py OUT_FOLDER` after any HUD change and look at the sheets. It rebuilds the picture from the real draw calls.
  `python tools/render_menu.py OUT_FOLDER [layout] [lang]` does the same for the HUD Studio pages.
  `instruments` composites those layers for the driving HUD. `hud_presets` stores built-in and custom HUDs, the class assignments, and the car-only HUD override.
- `diagnostics` gathers runtime state. `report` records a session on request.

### Translations

Keep text keys aligned across every language. Use the `tools/i18n_*.txt` inputs and check the English dump.
Regenerate language modules before word positions and textures:

```powershell
python tools/write_cinecam_langs.py
python tools/make_cinecam_glyphs.py
python tools/make_cinecam_script_glyphs.py
python tests/run.py ui
```

Production Display offers Sidepanel, Compact and Blueprint. Apex and Contact Sheet stay in the Studio kit as backup layouts. Hebrew, Arabic, Persian and Urdu mirror those three layouts.

Commit the matching `cinecam_lang_*` modules, glyph and word maps, and generated PNGs together.
Remove stale sheets only after checking the new maps. Test the longest labels in both menus.

## Camera behavior

### Cinematic chase

Use the path of travel for small corrections. A quick change of nose heading can precede a change of direction.
`Cinema.steer` tightens the follow when the path agrees with the turn.
Apply lead to the boom and the lens together. Budget their combined pan so the spring cannot snap through accumulated lag.

- Hold horizontal distance and FOV through ordinary acceleration, braking and traffic.
  The speed response lowers the camera by up to 0.32 m where roof clearance allows.
- Keep the bank on the horizon. A 25°/s turn at factory strength produces about 1.38° of bank.
  Flying drone should stay level. Keep Dynamic drone’s separate speed response.
- Preserve distinct nitro, impact and landing effects. Test normal driving without them first.
- Keep the preset pitch on climbs. On descents, compensate for the lift needed to clear the road behind the car.

```powershell
python tests/run.py steering_comfort cinematic_pursuit street_chase_short_bridge
```

Compare both turn directions at 30, 60 and 120 FPS and alternating 12/28 ms intervals.
Measure the **final** yaw and the projected position of the car. Check a target 25 m ahead too.
Run linked bends with factory sway and rumble, then isolate the steering response with both off.
Repeat traffic passes with and without an entity handle.

### Clearance and flight

- Keep the near plane and its mesh margin outside the body. Test overhead cover separately from a deck the vehicle climbs onto.
- A receding wall or an open span must not pull chase forward. Preserve hard clearance on every side.
  Ignore street furniture as overhead cover.
- Under a low span, lower the drone only as far as necessary. In tunnels keep a view down the lane.
  Chopper chase holds its elevation over bridges and adjusts for buildings. Leave nearby traffic collision to the game.
- Flight owns height and distance. Skip car framing ratios, manual rear view and the reverse flip.
  `chopper_beam`, `chopper_beam_delay` and `chopper_beam_sway` control the searchlight.
- `Camera.streaming()` must stay false. Never force vehicle detail or change streaming focus to hide a framing problem.
  The collision tests check those writes as well as the camera position.

### Input and camera ownership

Read the pad with `vise.input.pad_axis`. Keep steering independent of right-stick look.
Use the hidden gameplay camera when it provides an independent angle. If it echoes the script camera, use the input deltas.
In mouse mode, apply look on the current tick. Read the menu pointer before freezing look and restore controls on close.

```powershell
python tests/run.py cinematic_sticks driving_highlight focus_and_highlights phone phone_camera_apps
```

1. **Focus entry:** distinguish LS+RS from R3 alone. Check the ability and interactive Focus signals.
   A chord at normal speed must time out until both clicks lift. Check elapsed game time over 150 ms windows when flags lag.
2. **Game ownership:** log one `camera handoff (focus)`. Allow up to 250 ms for the game’s blend.
   Keep the outgoing handle alive but stop writing poses. Skip the blend if the game already owns the screen.
3. **Return:** `focus_ended` needs 200 ms of normal game time after a real slowdown, and the stick released.
   Then start one 250 ms glide from the visible angle, whatever the turn. After Dead Eye in a drive-by, wait 100 ms
   for aim flags that blink. Aim without Focus keeps `return_delay` and `blend_seconds`. Reverse an F3 transition from the current pose, too.
4. **Phone:** distinguish a first-person phone or camera app from a notification or connected call.
   A call can keep `phone.is_open()` true for several seconds. Release the script handle after handing off.
5. **Impacts:** require a confirmed driver and an explicit negative mission check for `ctx.crash_safe`.
   Require normal time and a settled visible shot. Cancel on conflicting time control. Test Focus during an impact.

## Settings and vehicle selection

VISE stores settings in `scripts\.data\cinecam.json`. Close the game before editing.
Distances use meters, angles use degrees and colors use hex strings. Invalid types and out-of-range values fall back to defaults.

Studio profile version 3 includes layout, theme, text size, reduced motion and prompt style.
Language and profile autoload stay local. Older profiles keep the current interface theme.
Camera and Picture presets never include display preferences. Profiles save the camera fallback and class map,
both sets of built-in overrides and the Picture user library. Custom camera records live in `camera_presets`.

Startup loads a pinned profile first. Otherwise `camera_live_preset` and `picture_live_preset` identify
the sources of the autosaved sliders. Legacy saves without those markers use the existing preset startup path.
`studio_choices` distinguishes deliberate values such as 62° FOV from historical defaults.
Failed slider writes stay dirty for the next quiet interval. Preview, draft and Show original never enter a profile.

### Example settings

```json
{
  "cam_distance": 9,
  "mission_color": "#FF69B4",
  "camera_preset": "u:1",
  "camera_presets": [
    {
      "id": 1,
      "name": "My chase cam",
      "values": {
        "cam_distance": 6,
        "cam_height": 2.5,
        "cam_pitch": -8,
        "cam_fov": 55,
        "cam_smoothing": 3,
        "cam_reverse_flip": true,
        "cam_look": true
      }
    }
  ],
  "ui_theme": "xmas",
  "cam_input": "controller",
  "cam_autocenter": "console",
  "burnout_zoom_close": "close",
  "burnout_zoom_mid": "mid",
  "burnout_zoom_far": "far"
}
```

### Resolution order

1. An active Home override wins. It must leave all class assignments intact.
2. A deliberate player choice updates `camera_class_presets` for the selected class.
   Automatic loads must never write the class map.
3. Without an assignment, use Rider far for motorcycles, Scooter for electric scooters and Rider close for motorboats and jet skis.
   Cars use the global fallback. Ignore legacy `camera_scenarios` for live selection.
4. Resolve `b:*` values through `camera_builtin_overrides` or factory values. Resolve `u:<id>` through `camera_presets`.
   A new copy gets its own ID. Restoring a built-in should leave the custom copy alone.

Built-in IDs:

- Chase: `b:cinematic`, `b:street_chase`, `b:coil_v15`
- Stock framing: `b:vanilla_close`, `b:vanilla_normal`, `b:vanilla_far`
- Rider: `b:rider_close`, `b:rider_far`, `b:scooter`
- Flight: `b:fly_drone`, `b:fly_drone_dyn`, `b:chopper_chase`

`b:movie_edit` is now `b:cinematic`. `RENAMED` in `cinecam_presets` moves its class picks, override and saved
tweaks, and those tweaks win over older `b:cinematic` ones. `b:low_tight` is retired. Its class picks fall back
to the global preset, and an Override preset that pointed at it turns off.

### Fit the shot without changing the save

Resolve the catalog model first, then model-type natives, vehicle class and size.
Keep `eboost` and `mobilityscooter` in the electric scooter body even when the game reports a bike.
A pin changes the body used for framing.

Apply `Vehicles.adapt_look` at pose time. Fall back to the body profile when dimensions are unavailable.
Height and pitch are independent. Check the roof and belly at both look limits.
Rider and Street chase views preserve bike preset geometry. On water, clear the stern without scaling the whole view.

## Diagnostics and installer

### Diagnosing jitter

Pair each camera read with the vehicle sample from its own write. In one recorded drive all 1,694 distinguishable
reads matched the previous write. This does not establish when the game draws the car.
Avoid a blanket one-frame prediction. Only replace a repeated coordinate when an independent transform confirms motion.

Compare the current-frame case against the post-tick control in the motion tests.
The control produces a 3.12 m gap change at 30 m/s. The current-frame case should stay steady.
For a visible jump, capture a short recording and note the time of the jump.

### Recording and sending

`install.ps1` and the installer UI locate VISE and copy the runtime. Installer answers are shared separately from debug reports.
The installer copies `send_report.js` to `scripts\.data\cinecam_send` and registers the desktop helper.

Keep capture, stop and send separate. Measure immutable entries during capture and omit `_bytes` from the output.
Recounting the full session inside `Report.stop` previously exceeded the 120,000-step callback budget.
After a long recording, stop and reopen F2. Confirm the camera still follows before requesting a send.

## Release checklist

- Complete the [live Studio checks](STUDIO_PARITY.md#live-checks-before-release). Keep the `LIVE_TEST` packaging guard intact.
- Match the entry point, menu, reports and version assertions. Update the player guides, listing copy and release notes.
- Run `python tests/run.py all` with the target native map. Record offline results separately from live observations.
- Compare a winding road and a bridge descent with F3 off and on. Repeat with Framing only and a close custom preset.
  Check for mesh or texture changes the simulated world cannot show.
- Try a side look during Focus, R3 alone, an in-car call and the phone camera. Verify one handoff per transition.
- Try an unsupported vehicle with an override active. Return to a car and verify the saved camera.
- Package the tested commit. Include the installer media and helper. Exclude local settings, recordings and tools.
  Verify ZIP integrity and compare both camera modules with the approved build before publishing.

## Development build: driving and camera logic

### Motion and navigation

`cinecam.luau` samples motion before `Route.tick`, then passes `Route.preview()` to the trip controller and camera.
Keep pose placement on the existing transform path. The motion estimate uses successive displacements over a minimum
1/30 s window. A repeat adds elapsed time, not a zero-speed sample. After a stop, the previous road match can
bridge the first 120 ms of motion only on the same branch. A scene handoff discards that history.

`Route.project` stays geometric for arbitrary points. The player match also accounts for travel direction and
recent progress. The preview is immutable. Its horizon is independent of the arrow distance. Hiding both overlays
suppresses drawing, but an active camera or a pending trip can still request GPS reads. Never use the last point
of a capped prefix for arrival. A partial route can describe nearby bends without proving distance to the destination.

### Camera consumers

- `Traffic.manualView` uses a 45 m forward sweep with two rays 0.65 m either side of center. `Drive.roadView`
  reuses the trip's existing sweep. Both publish frozen scalar observations after `Drive.tick`. Expire hits after
  240 ms. A missing probe cannot clear a cut. Only the driving controller calls `Traffic.sample` or writes a task.
  A light means the car or queued lead reports a signal stop. The rays can miss a pedestrian between samples.
- `corner_strength` is saved per preset. Zero turns off the extra cue. Cinematic chase adjusts the timing of its
  existing centered 3.8° pan. Other chase rigs limit lens lead to available horizontal space. Flying drone shares
  one heading spring, Dynamic drone holds pursuit through a brief lift, and Chopper moves only its aim.
- `brake_fov` defaults off. Only speed widening can be reduced. Keep nitro punch separate and leave fixed-lens
  and flight views alone.
- `cinecam_catch` lets the car pull ahead for a random 120 to 210 ms on each nitro burst. The gap shrinks during a sustained
  boost and closes over 500 ms after release or depletion. With both rumble switches on,
  `cinecam_dynamics` briefly raises vibration at the start of the return. It leaves distance and FOV alone.
  Drone cruise lag stays off while that catch is live, so boost acceleration does not open a second gap.
  Chopper chase keeps its speed-based pursuit. Look-behind, reverse, look-around and Framing only skip the catch-up.
  `python tests/run.py nos_catch vanilla_boost_timing nos_return_rumble`
- Cinematic chase solves the home shot every frame before deciding whether to replace the final pose. A candidate needs a
  clear sightline. Ordinary cuts reserve a braking margin before the next turn. Only confirmed Auto Drive can
  take the outside of a gentle bend or track the `alongside` pass phase. Recheck the side and clearance each tick.
  `Director.status()` reports the move or reason for staying home. Check gas takeover as well as steering and brake.
- `cinecam_vanilla` stores one complete model-specific set under `camera_vanilla`. Compare all four pose values
  on a level road with F3 off. Verify a matching view stays in gameplay, a different choice uses the measured
  pose without a second body scaling pass, and a saved override wins. The 1.0.2.1 native map has no verified
  vehicle view index pair. Do not use the ped selector or guess override signatures. No native index is written
  or restored. Keep live measurements separate from the mock camera values in `tests/presets/vanilla.luau`.
- Countersteering keeps the same spin side through recovery. The camera follows a continuous orbit so it never
  interpolates across the roof when the two headings oppose each other. An interrupted cutaway returns
  around the car before collision correction. Braking and manual look still take priority.

```powershell
python tests/run.py motion_windows late_position uneven_frames corner_cue corner_framing steering_comfort brake_lens
python tests/run.py route movie_edit movie_drive road_awareness oversteer per_frame_cost vanilla
python tests/run.py drive drive_settings
```

Offline comparison on the 36 m/s delayed-position replay: at 60 FPS the peak speed error fell from
3.24 to 1.84 m/s. At alternating 12/28 ms it fell from 5.35 to 3.11 m/s. Neither replay triggered
a false turn or brake response. The delayed-probe Cinematic chase drive made four cuts in the first 15 seconds
with no framing misses at 30, 60 and 120 FPS or at alternating 12/28 ms. These checks measure the simulated
world, not game performance.

### Auto Drive: local test build

`LIVE_TEST` in `cinecam_drive` enables the VISE adapter for testing. Disable it before packaging a public release.
Both menus check `Drive.available()` after native resolution. Look for `cinecam: Auto Drive test:` in `vise.log`.
Start drive issues one vehicle coordinate task. Stop remains available during the one-second confirmation window.
The live build can report `task=true vehicle=false` for a moving car. Confirm engagement from the coordinate task.
On release, withdraw both switches. If the issued task is still active, clear the vehicle task tree and check
both flags. An unconfirmed active task keeps Stop available. Do not claim control returned from a flag alone.

Start refreshes the shared GPS reader immediately. A live endpoint with a missing or inconsistent preview
can wait up to 0.8 s for a match. No task runs during the wait. A changed pin or driver cancels the request.
Look for `waiting for GPS preview` and `GPS rejected:` in `vise.log`. On routes over 400 nodes, require
an intact prefix and a separate read of the true endpoint. Limit the plan to the known prefix and keep
arrival disabled until the whole remaining route fits in the cache.

A fresh waypoint can start a trip even when the camera cannot match the road. The adapter checks
the live endpoint each frame. During a mismatch it skips turn predictions and caps pace at 9 to 26 m/s by profile.
Outside the last 30 m, a missing HUD preview can fall back for up to 0.5 seconds only while the active
waypoint and its live endpoint still match. Removing the waypoint releases the task immediately.
It uses the larger of projected road distance and direct distance to the destination for the approach.
Look for `starting on waypoint without turn prediction` and the reason in `vise.log`. Once the road matches,
the selected profile resumes. The cruise setters address the driver. Entering or leaving Mad Max also
refreshes the owned coordinate mission without clearing it first. Within Mad Max, a change of passing
permission or a new vehicle speed target can refresh that mission. Ordinary speed changes use the ped setters.

Mad Max applies the route cap even below 9 m/s. A short approach can reduce the vehicle target to 20 m/s.
For a square junction, the braking window or the final 24 m switches the task to 10.5 m/s. The driver
keeps that target through rotation even if the arrow disappears early. Check `corner entry` and `corner release`
in `vise.log`. The next bend can limit the exit. A matched new straight can release a stale heading after
1.5 s, with a 3 s timeout if the old turn disappears. Run `python tests/run.py corner_control` to replay
the 99 km/h approach and two right turns 52 m apart. Only a live drive can verify native steering.

`Route.drivePlan` walks the current matched waypoint polyline every drive tick. It splits the first
25 ft (7.62 m) into two segments, then samples every 25 ft. The horizon covers the braking distance
plus 1.5 s of travel and another sample. It also covers the pass or boost search, up to the endpoint.
Each bend limits the current pace based on the distance left to brake. An offset over 1.5 m or a heading
change of about 14 degrees ends the straight available for a merge or boost. A shallow curve can do
that without a turn arrow. Recheck with the overlays off and reroute to the same endpoint. The old
plan must disappear on a bad match. The planner reads no extra GPS nodes from the game.

`cinecam_handling` keeps estimates for the current Mad Max trip. Each 0.4 s of sustained straight-line
acceleration or braking updates the approach margin or stopping distance. Stable cornering and sustained
slip adjust the grip estimate. Repeated positions, airborne motion, collisions, boost, off-road travel and deliberate slides
do not train the estimates. Switching profiles resets them. Above 18 m/s a measured turn rate over
0.42 rad/s can lower pace on a ramp even if the GPS shows a straight.

Mad Max uses nine bumper rays. Six interior rays shift between sweeps to help detect narrow objects.
The 45 m sweep extends with speed to cover a stop plus latency, up to 580 m. At 60 m/s this needs
about 315 m initially. The sweep also covers 3.2 seconds of travel up to 150 m for early passes.
Confirm the effective probe range in game. Each ray measures from the bumper at read time. Extrapolate only
after that read, not from the probe launch. A failed sweep or one older than 0.24 s interrupts passes
and limits pace to at most 26 m/s until a reliable reading arrives.
Inside 8 m the next sweep starts after 25 ms. The 0.46 m target applies
only to stationary aligned traffic. Request zero pace inside 0.60 m. Moving leads keep a 1.7 m buffer.
Test a stopped queue and an opposing car separately. Sloth
through Hurry suppress passing at a detected signal and reset only the jam timer (index 3). The live log recorded vehicle
jumps even with that reset. Compare `vehicle jump` with the camera probe before drawing conclusions.

For the 10 ft stop, start 3.05 m behind a stationary car. Mad Max checks the space between the bumpers
and asks for at most 1.05 m/s. After three centre-confirmed sweeps and at least 0.30 s it can request
the experimental vehicle drive flag. It withdraws the request after 1.25 s without 8 cm of progress
or 4 s of assistance. Check `queue roll` and `Mad Max stop:` in `vise.log`. Compare the detected gap
and `pace` with actual `speed`. A gap of -1 means there was no fresh measured hazard. An unknown
vertical surface still gets the 3 m obstacle margin. The offline fixture models both an accepting
and an unresponsive task. Only the game can confirm whether the flag moves the car.

`cinecam_maneuver` checks both cross streets and the path ahead for vehicles and pedestrians. Sloth through
Hurry relax signal and sign compliance after two clear scans and restore it on an occupied or unknown reading.
Mad Max uses Coil FSD v2.3.0 Race's 60 m/s vehicle target. Cruise uses `0x04109032` without
the vehicle steer-around flags. Only a checked pass enables those flags. GTA owns all steering.
During a sustained probe outage `0x04109033` adds native following until three good sweeps.
Signal compliance stays off for the current vehicle.
Check `Mad Max vehicle traffic rules off` on engagement and verify restoration after takeover.
It requests full driver ability. Aggression drops from 1.0 to 0.6 near a turn of at least 30 degrees
or during rapid rotation and holds for 0.5 s after the last detection. It drops to 0.35 during a committed turn, 0.6 off asphalt
and to 0.75 during a straight pass. On leaving Race, aggression
returns to zero. This build has no getter for the previous driver stats. The approach ramp starts
inside 120 m. The vehicle mission switches to 11.1 m/s inside 80 m and resets beyond 100 m.
Mad Max requests 1.0 every eligible frame on a readable named vehicle accelerator channel.
`_TRY_GET_VEHICLE_CONTROL_INPUT_VALUE` must return a normalized value before the first write.
No PAD accelerator injection is allowed. The player's physical pedals still cancel navigation.
`Mad Max throttle` reports the channel value before renewal at 250 ms and every five seconds.
This does not establish engine torque. `GPS cruise only` means the channel was unavailable.
Check `python tests/run.py throttle` for sustained demand, real pedal takeover and release.
Mad Max recomputes its speed cap every tick. Overspeed can request `SET_VEHICLE_BRAKE` (float 1.0, release 0.0) before turn-in
or behind a slower car. Verify its effect on the live task and check release on takeover and profile changes.
If the call fails, the task keeps its normal speed cap. Check actual bumper gaps on both level and sloped roads.
Renew brake pressure each tick until release. With under two seconds to contact and little measured response
after 0.2 s of hard braking, `brake response low` records a temporary 7 m/s vehicle target. A lower cruise
limit still applies. The vehicle-scoped `_REQUEST_AUTOPILOT_DRIVE_FLAG` is off during braking and turn-in.
After 240 ms without a usable sweep, expire the previous contact. Failed sweeps cannot renew the
7 m/s target. Allow 250 ms for the hold to release. Without fresh data the blind cap still applies.
If the engine rejects concurrent rays, split traffic and material queries over successive frames.
If individual handles still expire, try same-frame probes. Limit them to one forward and one
ground ray per frame. Failure still blocks full throttle and passing.
At a standstill the queue and crossing checks take over. A clear crossing can request up to 1.5 s.
Verify actual movement in game. A two-second stop with no lead car retries the speed and style.
If bumper rays have expired, a separate road and occupancy check must find a clear path before
a single GPS task refresh. Run `python tests/run.py steady_lane` for the intermittent sensor replay.

`cinecam_pass` normally requires three centre readings of the same car within 1.05 m of the lane axis.
Conflicting vehicle hits veto a pass. On a straight, the gap must shrink
by at least 0.75 m over at least 0.22 s for a moving car or 0.35 s for a stationary target.
The search range scales from 40 to 150 m. Below 5 m/s a stationary queue can qualify after 0.4 s
without gap closure. A single vehicle on a bumper edge needs three sweeps plus confirmed lane overlap.
Replay `python tests/run.py staggered_queue` for the live 5.47 m stop. Check `stop policy:` in the log.
Check up to 240 m for a merge. Test the diagonal itself for a median even if both lane centres are clear.
The intended departure spans 5–60 m according to the gap. A queue that reaches the corner can use the
turn side if the approach and GPS exit line up and the inside arc and crossing are clear. Look for
`turn lane: released to GPS exit`. If the GPS continues straight but the passing lane ends, verify both
cross-street approaches and the diagonal back to the original lane. These are geometric estimates, not
lane marking reads. A blocked partial departure should yield or fall back behind the queue. Look for `pass
yielding` and `pass aborted` separately from successful overtakes.
The native driver owns steering during passes. No lateral force is applied.
A checked straight pass uses `0x0414903E` on the right or `0x0414923E` on the left.
Losing the centre target before lateral movement revokes permission. During departure track that
vehicle's position and velocity in the original lane even if the rotating bumper rays miss it.
Hold the current pace only with enough time and distance to match the moving lead's speed.
Oncoming traffic revokes permission. Track the return after
the original vehicle is at least 9 m behind and two scans find room in the original lane. Compare
`pass attempt`, `pass return` and `pass complete` in `vise.log`. Completion requires a measured return to
within 45 cm of the entry lane centre. Check that takeover and a newly occupied side release the wheel.
Check both adjacent lanes behind the car before departure. If a stopped queue moves during a partial
departure, look for `queue moving` and a checked retreat. An uncertain sweep should withdraw
passing permission while preserving the original lane for a later return. Occupancy probes
cannot establish the speed of a vehicle behind us. No external radar plugin is required.

`cinecam_surface` casts downward rays under the car, ahead, beside the projected path and at a nearby GPS exit.
The material native takes five separate output buffers. A road node alone cannot distinguish dirt from asphalt.
Check `Auto Drive surface` in `vise.log` against known pavement and dirt on this build. `asphalt=nil`
means the hash is unknown. `inferred=true` only applies to the current stretch. It requires a matched
GPS straight and the same material on mapped road under the car and ahead. For hashes other than
`0xA50FE0B2` from the reported straight, also require a matching mapped lane beside it for three scans
and at least 2 m of travel. Neither a known non-asphalt material nor a drift exit qualifies for inference.
Expect a 22 m/s cap for a non-asphalt approach and an 18 m/s mission target under the car.
Two positive reads clear the latter. Missing data blocks aggressive maneuvers and cannot clear the off-road latch.
Compare `Mad Max pace` actual, mission and cruise values to identify how the game responds to requests.

Mad Max can request one handbrake tap of up to 240 ms per clear 45–112 degree corner at 8–25 m/s.
Check the actual arc and require road 2.6 m either side of the approach and exit. Slip of 12 degrees,
loss of grip or takeover cancels the tap. A new obstacle can switch to the service brake in the same tick.
For a GPS reversal of at least 165 degrees, check the return arm and a left semicircle before turn-in.
An eligible approach targets 11 m/s within 24 m. Only measured left rotation can trigger a handbrake
tap 2–8 m before the apex. It lasts at most 440 ms. Wrong-way rotation, 28 degrees of slip or loss of clearance
cancels the assist. Compare `left U-turn: drift request` with `left U-turn: exit aligned` in the log.
Run `python tests/run.py left_reversal brake_recovery` to replay the controller inputs.

Hurry and Mad Max attempt to resolve `input_veh_nitrous` or `input_veh_nitro` on equipped cars.
Neither name is verified on the live coordinate task. Never send `0x63A0D258` (horn).
Only `IS_NITROUS_ACTIVE` feedback produces `NOS active confirmed`. If lookup fails, the input is
rejected or activation stays unconfirmed for 0.25 s, Mad Max can use a +0.32 torque delta for the
rest of a 1.25 s burst. `SET_VEHICLE_CHEAT_POWER_INCREASE` resets to 0.0 on this build.
Check `turbo torque off` after interruption or takeover. The usual cooldown is 3.25 s. A checked pass
or aligned drift exit can start a fresh burst early. No refill or nitrous capacity changes are made.

`python tests/run.py race handling road_decisions moving_pass surface` checks the simulated control sequence.
For live verification, drive the same straight and wide bend in two cars without NOS. Compare the
`5s max pace` request with actual speed. Look for `service brake on`, `service brake off`, one tap,
`handbrake off` with peak slip and `exit aligned`. Check that both a pedal and steering cancel the run.
Only independent vehicle feedback can confirm full throttle. A tap alone does not confirm a drift.

`python tests/run.py drive` checks the requests against simulated motion. In game, compare a queue before
a straight crossing with left and right GPS turns at the same intersection. Record the actual turn line,
brake release and NOS behavior separately. Offline tests cannot prove how the native driver will steer.

The final approach cancels navigation before requesting a bounded vehicle halt. If GPS disappears, only a
recent approach within 30 road metres and 25 physical metres on the same level can request braking.
Elsewhere GPS loss releases control immediately. Stop, steering or a pedal also cancels the halt.
Arrival requires 0.6 seconds below 0.25 m/s within 5 m of the endpoint. A five-second timeout gives up braking.

`cinecam_parking` combines parked rows from asynchronous rays with one curb cross section per tick.
The curb search follows the approach heading. It checks the road edge at both ends of the car and
can extend across an unmarked flat strip to a raised sidewalk. These are geometric estimates. The
game does not report painted bay lines or whether parking is allowed. A direct forward or reverse
command at a standstill can search for up to 2.5 s within 12 m. Find parking only previews candidates.

With automatic arrival enabled the final 35 m start a waypoint-centred sweep on both world axes.
Only bay centres within 25 m on the same level qualify. A clear, sustained stop inside that radius
can start the handoff before the GPS line retires. Check a red light separately. Release the native
halt and recheck occupancy before requesting reverse. If status remains idle and the car never moves,
automatic arrival can try forward once after 1.25 s. Never change the user's explicit direction.
Look for `parking scan:`, `parking target:` and `parking request` in `vise.log`. Compare `parking refused`
or `stalled` with the live task status. Test both headings and actual movement in game. The requests
use script task 212 for parking and 219 for temporary reverse.
On cancellation only that script task number is cleared. Reverse is limited to 4 m or 3 seconds.

Compare a 30-second red light with a car physically blocking the lane. In the latter case 20 seconds of
stationary blockage offers a player-commanded reverse. No timer orders a reset or starts a reverse.
CineCam checks for a newly registered stuck-vehicle warp during the trip and removes it only when the
vehicle had no such registration before starting. Existing checks and unrelated game recovery can
still move the vehicle. Monitor the `vehicle jump` log to verify behavior on the running game.

Test with all other auto-driving features off. The live adapter rejects a busy car but has no native task ID.
It cannot detect a replacement on the same car if the task stays active. The vehicle clear can affect other
vehicle tasks on that car. Only the extra offline fixture
models that identity check. Do not treat the fixture as proof of live ownership or successful takeover.

Before release, verify these cases on the supported build:

1. A free-roam driver with a complete waypoint can engage exactly once. Reject an existing autopilot or unknown mission state.
2. Check speed changes and Race mission refreshes on a bend, a red light and a resumed queue. Do not infer
   passing behavior from the speed request.
3. Changing presets, disabling the camera or hiding navigation leaves the trip intact. Steering, either pedal and
   Stop return control immediately. Removing the waypoint, leaving the vehicle or reloading releases only CineCam's task.
4. Arrival requires a sustained stop near the real endpoint on the correct road level. Verify early handover separately.
   Never clear unrelated player tasks or force vehicle velocity to make a test pass.

Compare the same road with manual driving first. Verify the installed F2 and VISE menus and check `vise.log` after each handoff.
Keep live results separate from simulated tests.

### Picture controls: CineCam V3

Work in `dist/V3/src/scripts/lib`. Install with `dist/V3/Install CineCam.cmd`. Check for `v3.0.0` and `cinecam: picture controls ready` in `vise.log`. V3 ships its own `cinecam_lang_*.luau` files. The root language generator targets 2.2.0.

Fresh installs and Reset picture use Original. Original clears all overrides. Show original releases them temporarily. Vanilla Enhanced is 5500 K, 125% saturation, −0.3 EV, 110% contrast. Night drive keeps its cooler, brighter night values.

The named looks are The One, Saturday Hue, Quarter Mile, Cape Hour and Neon After Dark. The One follows the 1999 Matrix simulation: Natural 6500 K, full green tint, 80% saturation, −0.20 EV and 122% contrast. It does not use the cold blue grade of that film's real world. The ten custom slots are separate. Older presets use zero for each new slider. Saved Sunset, Filmmaker Mode and High Beam choices fall back to Vanilla Enhanced.

`cinecam_picture.luau` reads the pre-override game value with `VISE::_GET_TIMECYCLE_VAR`. Slider changes apply immediately. Stable looks refresh every 0.5 s to follow weather and resend every 2 s to recover lost overrides. Neutral multipliers are 1 and neutral offsets are 0, regardless of startup settings. A failed read or rejected write releases the affected channel and logs its name once. An incomplete RGB band releases all three components. The first-use crash guard still applies.

F2 → Picture → Color & light and VISE Menu share these controls:

- Temperature uses `postfx_color_grading_global_gain_r/g/b` and the alternate pass. 6500 K leaves global gains alone. Colder temperatures fade the game's `color_temperature_target` and `color_temperature_tint`. Tint adds a green-to-magenta offset.
- Saturation (0–300%), exposure (−3.5 to +3 EV) and contrast (20–250%) adjust `postfx_desaturation`, `postfx_exposure` and `postfx_contrast_amount`.
- Shadow color and Highlight color run from teal to amber. They use the `shadows_gain_*` and `highlights_gain_*` channels under `postfx_color_grading_` and `postfx_color_grading_alt_` where available.
- HDR look raises shadow gains and lowers highlight gains. It also adjusts `postfx_exposure_lowlights_percent`, `postfx_exposure_highlights_percent` and `postfx_contrast_pivot`. The game's display output mode stays unchanged.

From the repository root, run the offline checks against V3 explicitly. Without `--scripts-root` the runner still tests 2.2.0.

```powershell
python tests/run.py --scripts-root dist/V3/src/scripts picture picture_presets config_validation studio_persistence studio_parity studio_navigation studio_flow studio_library language vise_menu_pages
```

End on the keyboard switches picture controls on and off. The sliders stay put. Keyboard only, same as Home for the override preset.

Live acceptance: record the same scene with Original, Vanilla Enhanced and each new look. Compare frame times with Picture on and off. Check day, night and a weather change. Look for `skipping unavailable picture channel` in `vise.log`. Check Show original, Reset, End, F3 off, on foot, shops, cutscenes and unload. The mock accepts unknown timecycle names, so offline passes cannot establish native support, visual results or frame cost.
