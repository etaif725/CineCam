# Developing CineCam

CineCam is a set of Luau scripts that VISE loads and hot-reloads. Edit the files in `src/scripts`, run `install.ps1`, and the game picks up the change while it runs.

## Layout

| Path | What's in it |
| --- | --- |
| `src/scripts/vicecam.luau` | Entry script. VISE loads this one |
| `src/scripts/lib/vicecam_config.luau` | Settings, units, colors and key bindings |
| `src/scripts/lib/vicecam_presets.luau` | Built-in and custom camera presets |
| `src/scripts/lib/vicecam_vehicles.luau` | VISE model catalog. Body is used for burnout family, collision and behavior. `Vehicles.adapt_look` fits the named preset to the measured box. The Height slider moves the camera up. Pitch stays on the Pitch slider |
| `src/scripts/lib/vicecam_scenarios.luau` | Detected vehicle body, pin override and reserved future scenario slots |
| `src/scripts/lib/vicecam_profile.luau` | Saved settings, loaded on every fresh start |
| `src/scripts/lib/vicecam_camera.luau` | The driving camera. Flying drone, Flying drone (dynamic) and Chopper chase ignore reverse, 360, and burnout takeovers. After a turn the yaw eases back behind the car. Look recenter uses the same ease. A high camera buried in trees eases to the clearer side of the road, then eases home |
| `src/scripts/lib/vicecam_flight.luau` | Flying drone, Flying drone (dynamic) and Chopper chase. Delayed follow, lift, look-at and zoom. Height and pitch follow the sliders. Flying drone sits closer and lower than the old 16 ft floor, and lower still on a motorcycle. Dynamic blends Street chase with Flying drone on cars, and Rider close, Rider far and a lower top view on motorcycles. Chopper chase holds elevation. Height stays between 85 ft and 115 ft, default 100 ft, and pitch stays on the slider. RS look-behind keeps height, pitch and FOV. Flight heading and lens yaw ease through turns. Drone elevation wanders 1 to 4 degrees. Drone auto-zoom follows the road and speed inside the zoom-in and zoom-out limits. Hard turns and drifts keep the lens on the road ahead |
| `src/scripts/lib/vicecam_dynamics.luau` | Speed, nitro and drift, turned into camera offsets |
| `src/scripts/lib/vicecam_fx.luau` | Drawn nitro effects: 3D wind streaks and white speed lines |
| `src/scripts/lib/vicecam_combat.luau` | Handoffs for drive-bys, the phone, Focus, markers, the loadout and shops |
| `src/scripts/lib/vicecam_scene.luau` | Spots cutscenes, scripted scenes and fades, so everything stands down |
| `src/scripts/lib/vicecam_route.luau` | Reads the GPS route and finds turns |
| `src/scripts/lib/vicecam_arrows.luau` | The neon turn arrows |
| `src/scripts/lib/vicecam_road.luau` | The road band along the GPS route |
| `src/scripts/lib/vicecam_props.luau` | The pool of game objects the arrows and the road band use, plus ground, water and road-node queries |
| `src/scripts/lib/vicecam_raster.luau` | Draws the 3D wind streaks on the overlay |
| `src/scripts/lib/vicecam_menu.luau` | The F2 menu |
| `src/scripts/vicecam_ui/` | Christmas, New Year 2027 and CineCam logos and banners. `install.ps1` also picks up newer art from `docs/screenshots` and `docs/screenshots/CineCam-www/media` |
| `src/scripts/lib/vicecam_vise_menu.luau` | The CineCam pages in VISE Menu |
| `install.ps1` | Installer |
| `tests/` | Offline test harness and runner |

## Running the tests

The harness runs the real scripts against a stand-in for VISE and a small simulated world. No game needed.

```powershell
python tests/run.py                      # looks for .tools/luau.exe
python tests/run.py C:\path\to\luau.exe
```

Get `luau.exe` from the [Luau releases](https://github.com/luau-lang/luau/releases) (`luau-windows.zip`).

Before the tests run, every native the scripts name is checked against VISE's native map for the game build (`profiles\natives.1.0.2.1.json` in the VISE runner bundle). The runner finds it when the bundle folder sits next to this repository. Otherwise set `VISE_NATIVES` to the file. A name the game doesn't have fails the run, because the mock would answer for it and the game never will. `VISE::` natives are skipped, since VISE adds those itself.

A native that is in the map can still fault the game on a bad argument or while the world is loading. When a new one goes in, check `vise.log` in game. CineCam's scene checks log each native's name the first time they call it, so after a fault the culprit is the last CineCam line before VISE's "native trampoline faulted" error. `tests/vendor/menu_bridge.luau` is VISE's own menu bridge (MIT), included so the VISE Menu pages can be tested too.

The harness also runs a model-pop oracle while CineCam is rendering. A tick fails if the camera sits inside the car, if the near plane plus a mesh margin reaches the body, if the HD mesh LOD drops, or if `SET_ENTITY_LOD_DIST` rewrites a mesh that is already held. Streaming depends on the shot, and `Camera.streaming()` says which applies. Close shots leave streaming to the game, and the oracle fails a close tick that holds streaming focus, an HD area or `_UPDATE_SCRIPTED_STREAMING_FRUSTUM`. Far shots are the Flying drones, Chopper chase and any look over `FAR_STREAM_ON` (6 m, released below 5 m). They feed the frustum, and the oracle fails a far tick if streaming focus leaves the car, if the HD radius leaves the 40-80 m range, or if the HD area misses the car or the road 10 ft ahead of it. Only Chopper chase moves streaming focus onto the script camera, raises the LOD scale and turns on far vehicle draw. While the phone has the view, nothing is held, and the script camera is removed once the screen is handed back. Under a bridge or in a tunnel, Chopper chase eases into a street-chase shot and eases back out after the span. Catalog pose checks vary hull size inside each body, and look-up and look-down shots must keep the roof and belly in frame. The pop log records camera pose, distance to the body, near clip, LOD, focus, HD area, collision, preset and body. `GET_ENTITY_LOD_DIST` can lag behind `SET`, GET can stay stuck on the default, and the mock can reset LOD the way town streaming does. The same drive with CineCam off is the vanilla baseline, and that baseline must stay clear.

## Settings file

Settings save to `scripts\.data\vicecam.json` beside `vodka.exe`, one key per setting. Distances are stored in meters and colors as hex strings. Anything out of range or the wrong type falls back to its default when CineCam loads.

```json
{
  "cam_distance": 9,
  "mission_color": "#FF69B4",
  "camera_preset": "u:1",
  "camera_presets": [
    { "id": 1, "name": "My chase cam", "values": { "cam_distance": 6, "cam_height": 2.5, "cam_pitch": -8, "cam_fov": 55, "cam_smoothing": 3, "cam_reverse_flip": true, "cam_look": true } }
  ],
  "ui_theme": "xmas",
  "cam_input": "controller",
  "cam_autocenter": "console",
  "burnout_zoom_close": "close",
  "burnout_zoom_mid": "mid",
  "burnout_zoom_far": "far"
}
```

The named preset is global on cars. Motorcycles and off-road motorcycles come up on Rider far. Electric scooters come up on Scooter. Motorboats, speedboats and jet skis come up on Rider close. Every vehicle loads its class default when you get in. A pick on a bike, scooter or boat lasts for that ride. A pick on a car becomes the global preset. Entering another car never writes distance, height, pitch, FOV, smoothing, effects or the active preset. The camera applies `Vehicles.adapt_look` at pose time so that same preset fits the measured car. Distance and height scale from the box, the preset pose frames the body, and the Height slider then moves the camera up and down. Pitch stays on the Pitch slider. The roof and belly stay in frame. Rider close, Rider far and Street chase keep the preset distance, height, pitch and FOV on a motorcycle. On a motorboat, speedboat or jet ski they keep the Rider distance and only clear the stern. An electric scooter keeps the preset distance, height and pitch. If the box read fails, the body profile is the fallback. Body classification uses `vicecam_vehicles.luau` for the VISE list, then model-type natives, then `GET_VEHICLE_CLASS`, then size. The FAN-E and Boomazoom stay Electric scooter when the game lists them as bikes. Pin this vehicle reframes with the pinned body. Pinning a motorcycle body comes up on Rider far, the same as entering one. Old 2.0 `camera_scenarios` saves are ignored for the live camera. Built-ins are `b:coil_v15`, `b:street_chase`, `b:rider_close`, `b:rider_far`, `b:scooter`, `b:cinematic`, `b:fly_drone`, `b:fly_drone_dyn`, `b:chopper_chase` and `b:low_tight`. Flying drone, Flying drone (dynamic) and Chopper chase skip the sedan screen ratio. The flight solver owns live height and stand-off, and look-at keeps the car in frame. Chopper chase holds elevation and keeps height between 85 ft and 115 ft. Free look stays off on those views. Chopper chase can turn on a searchlight. `chopper_beam` is the toggle. `chopper_beam_delay` and `chopper_beam_sway` set the police-heli lag and hunt. Flying drone and Chopper chase keep following the car through a hard turn or drift. The drift lean and the 360 flank stay on the traditional chase shots. Motorcycles, scooters and bicycles follow the travel path, with a few degrees of yaw slack so lean and bar corrections stay on the vehicle. Chase collision ducks every preset under real bridges and overpasses. Street signs, lamps, poles and traffic lights do not count as cover. Under a bridge or in a tunnel the drone keeps its own shot and only drops as far as the deck forces. Look-ahead and the gap between spans grow with driving speed. Chopper chase drops to a street shot when an overpass sits between the lens and the car. In a tunnel, Flying drone drops just over the roof, tighten the lens by about 5 to 6 degrees, and keep the road ahead in the shot. Rider looks can sit below eye level, look up, and shift left or right with the Side slider. The FAN-E (`eboost`) and Boomazoom (`mobilityscooter`) use the Electric scooter body. Custom presets are `u:<id>`. Rename a custom preset in the F2 menu, or edit its `name` while the game is closed. `ui_theme` is `xmas` or `vicecam`. Christmas is the 2.0 default. Look around reads the right stick from `vise.input.pad_axis`, then mouse look from `GET_CONTROL_UNBOUND_NORMAL` and `GET_CONTROL_NORMAL`. Stick input keeps the 0.12 dead zone. Mouse look uses a much smaller dead zone. While CineCam renders with the menu closed, look stays enabled so VODKA keeps 1:1 mouse. Chase look copies the hidden camera when that camera moves, and falls back to the look controls only when the hidden camera is still. Mouse look is applied on the same tick. Closing F2 re-enables the controls the menu held. `cam_input` is `controller` or `mkb`, on **More > Input**. Controller keeps Console auto-center and the chase return after gas or reverse. MKB forces `cam_autocenter` to `off`, keeps the same chase distance, height, pitch and FOV, and looks around while right click is held. Left click is the controller right trigger. On MKB, right click does not start the aim handoff. The F2 menu reads the mouse before it freezes look. The pointer draws only when `cam_input` is `mkb`. Controller mode hides it. The pointer follows `INPUT_CURSOR_X` and `INPUT_CURSOR_Y` across the full viewport when those controls report a screen position, including 0-1, pixel and 0-255 values. Mouse buttons come from `vise.input`. If the cursor stays locked, look deltas move the pointer. vise-mnk mouse look on `RX` / `RY` moves the pointer the same way.
