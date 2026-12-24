# Developing CineCam

CineCam is a set of Luau scripts that VISE loads and hot-reloads. Edit the files in `src/scripts`, run `install.ps1`, and the game picks up the change while it runs.

## Layout

| Path | What's in it |
| --- | --- |
| `src/scripts/cinecam.luau` | Entry script. VISE loads this one. Version 2.1.0 |
| `src/scripts/lib/cinecam_config.luau` | Settings, units, colors and key bindings |
| `src/scripts/lib/cinecam_presets.luau` | Built-in and custom camera presets |
| `src/scripts/lib/cinecam_vehicles.luau` | VISE model catalog. Body is used for burnout family, collision and behavior. `Vehicles.adapt_look` fits the named preset to the measured box. The Height slider moves the camera up. Pitch stays on the Pitch slider |
| `src/scripts/lib/cinecam_scenarios.luau` | Detected vehicle body, pin override and reserved future scenario slots |
| `src/scripts/lib/cinecam_profile.luau` | Saved settings, loaded on every fresh start |
| `src/scripts/lib/cinecam_camera.luau` | The driving camera. Flying drone, Dynamic drone and Chopper chase ignore reverse, 360, and burnout takeovers, and they keep CineCam's own shot. After a turn the yaw eases back behind the car. Look follows the gameplay camera on the other presets, and only while the stick or the mouse is moving. If `GET_GAMEPLAY_CAM_*` matches `GET_FINAL_RENDERED_CAM_*` while CineCam is rendering, look uses the stick and mouse instead of those samples. A crash, gas, brake, and the hidden camera reverse swing are not copied as look. Follow uses this frame's vehicle sample. Teleports still snap at 30 m. Chase, rider, scooter and saved presets keep CineCam in reverse. `cam_reverse_flip` swings them to the front on a stick, and a mouse keeps its own angle. Flying drone, Dynamic drone and Chopper chase keep CineCam's own shot. Hold RS and the rear view stays up forward or backward. Look-behind reads `INPUT_VEH_LOOK_BEHIND` and R3. The hidden camera's own 180 degree turn, in and out, is never copied as look. Stick and mouse are read directly until it ends, and release restores the look from before the press. On MKB the mouse can look back while driving forward. VODKA auto-center Off never recenters. A game return on MKB waits until the mouse has been still for more than 1.5 s. A high camera buried in trees eases to the clearer side of the road, then eases home |
| `src/scripts/lib/cinecam_flight.luau` | Flying drone, Dynamic drone and Chopper chase. Delayed follow, lift, look-at and zoom. Height and pitch follow the sliders. Flying drone sits closer and lower than the old 16 ft floor, and lower still on a motorcycle. Dynamic blends Street chase with Flying drone on cars, and Rider close, Rider far and a lower top view on motorcycles. Chopper chase holds elevation while the view is clear. Height stays between 85 ft and 115 ft, default 100 ft, and pitch stays on the slider. The heli sits on the right of the car. A building on that side cuts to the mirrored left side, then cuts back when the right is clear. If both sides are blocked the heli comes in along the line to the car, then eases back out. The crash zoom lives in `cinecam_crash.luau`. RS look-behind keeps height, pitch and FOV. Flight heading and lens yaw ease through turns. Drone elevation wanders 1 to 4 degrees. Drone auto-zoom follows the road and speed inside the zoom-in and zoom-out limits. Hard turns and drifts keep the lens on the road ahead. Free look stays off |
| `src/scripts/lib/cinecam_dynamics.luau` | Speed, nitro and drift, turned into camera offsets |
| `src/scripts/lib/cinecam_cinema.luau` | Cinematic chase motion: launch and braking dolly, corner lead and bank, crash and landing hits. Offsets only, and only for `b:cinematic` |
| `src/scripts/lib/cinecam_crash.luau` | Chopper chase crash shot: hit, roll and engine-warning detection, zoom, tilt and slow motion. The only file that writes the game clock. It starts from normal speed only, stops after 4 real seconds, and its guard runs in a separate tick callback so an error cannot leave the game slowed |
| `src/scripts/lib/cinecam_fx.luau` | Drawn nitro effects: 3D wind streaks and white speed lines |
| `src/scripts/lib/cinecam_combat.luau` | Handoffs for drive-bys, the phone, Focus, markers, the loadout and shops |
| `src/scripts/lib/cinecam_scene.luau` | Spots cutscenes, scripted scenes and fades, so everything stands down |
| `src/scripts/lib/cinecam_route.luau` | Reads the GPS route and finds turns |
| `src/scripts/lib/cinecam_arrows.luau` | The neon turn arrows |
| `src/scripts/lib/cinecam_road.luau` | The road band along the GPS route |
| `src/scripts/lib/cinecam_props.luau` | The pool of game objects the arrows and the road band use, plus ground, water and road-node queries |
| `src/scripts/lib/cinecam_raster.luau` | Draws the 3D wind streaks on the overlay |
| `src/scripts/lib/cinecam_menu.luau` | The F2 menu |
| `src/scripts/lib/cinecam_hud.luau` | Overlay draw when VISE HUD is live. When frame-gen safe mode skipped the overlay, the F2 menu draws with VISE 0.9.8 `ui_kit_draw` |
| `src/scripts/lib/cinecam_font.luau` | Bitmap font kept for older sprite experiments |
| `src/scripts/cinecam_ui/` | Christmas, New Year 2027 and CineCam logos and banners. `install.ps1` also picks up newer art from `docs/screenshots` and `docs/screenshots/CineCam-www/media`. The original files stay. When a picture is wider than 2048 px, install also writes a `*_fit.png` copy for VISE `picture_load`. The `cinecam_text_*.png` and `cinecam_words_*.png` sheets are generated, see below |
| `src/scripts/lib/cinecam_lang_*.luau` | Menu text per language. Edit `tools/i18n_<lang>.txt` and run `python tools/write_cinecam_langs.py` for every language except English |
| `src/scripts/lib/cinecam_glyphs.luau`, `cinecam_words_*.luau` | Letter and word positions on the menu sheets. Generated by `python tools/make_cinecam_glyphs.py`. Run it after any change to the menu text. The font is Manrope under the SIL Open Font License, in `tools/fonts` |
| `src/scripts/lib/cinecam_vise_menu.luau` | The CineCam pages in VISE Menu |
| `install.ps1` | Installer |
| `tests/` | Offline test harness and runner |

## Running the tests

The harness runs the real scripts against a stand-in for VISE and a small simulated world. No game needed.

```powershell
python tests/run.py                      # looks for .tools/luau.exe
python tests/run.py C:\path\to\luau.exe
```

Get `luau.exe` from the [Luau releases](https://github.com/luau-lang/luau/releases) (`luau-windows.zip`).

Before the tests run, every native the scripts name is checked against VISE's native map for the game build (`profiles\natives.1.0.2.1.json` in the VISE runner bundle, or `%LOCALAPPDATA%\VODKA\profiles\natives.1.0.2.1.json` on an installed 0.9.8 host). The runner finds the sibling bundle when it sits next to this repository. Otherwise set `VISE_NATIVES` to the file. A name the game doesn't have fails the run, because the mock would answer for it and the game never will. `VISE::` natives are skipped, since VISE adds those itself.

A native that is in the map can still fault the game on a bad argument or while the world is loading. When a new one goes in, check `vise.log` in game. CineCam's scene checks log each native's name the first time they call it, so after a fault the culprit is the last CineCam line before VISE's "native trampoline faulted" error. `tests/vendor/menu_bridge.luau` is VISE's own menu bridge (MIT), included so the VISE Menu pages can be tested too. `tests/vendor/ui_kit_draw.luau` and `ui_kit_font.luau` are VISE 0.9.8's UI kit draw layer, included so the F2 menu can be tested when the overlay is skipped.

The harness also runs a model-pop oracle while CineCam is rendering. A tick fails if the camera sits inside the car, if the near plane plus a mesh margin reaches the body, if CineCam rewrites the car LOD, or if it steers streaming focus, the HD area, the streaming frustum, the LOD scale or far vehicle draw. `Camera.streaming()` stays false on every shot. While the phone has the view, the script camera is removed once the screen is handed back. Under a bridge or in a tunnel, Chopper chase holds its elevation and stand-off. Between buildings it zooms toward the car until the view is clear. Chopper chase leaves NPC traffic collision to the game. `tests/run.py` refuses `GET_CLOSEST_VEHICLE` and `GET_RANDOM_VEHICLE_IN_SPHERE`, which fault inside GTA VI 1.0.2.1. A wall pulls a chase shot in over a few frames. Catalog pose checks vary hull size inside each body, and look-up and look-down shots must keep the roof and belly in frame. The pop log records camera pose, distance to the body, near clip, LOD, focus, HD area, collision, preset and body. The same drive with CineCam off is the vanilla baseline, and that baseline must stay clear.

## Settings file

Settings save to `scripts\.data\cinecam.json` beside `vodka.exe`, one key per setting. Distances are stored in meters and colors as hex strings. Anything out of range or the wrong type falls back to its default when CineCam loads.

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

The named preset is global on cars. Motorcycles and off-road motorcycles come up on Rider far. Electric scooters come up on Scooter. Motorboats, speedboats and jet skis come up on Rider close. Every vehicle loads its class default when you get in. A pick on a bike, scooter or boat lasts for that ride. A pick on a car becomes the global preset. Entering another car never writes distance, height, pitch, FOV, smoothing, effects or the active preset. The camera applies `Vehicles.adapt_look` at pose time so that same preset fits the measured car. Distance and height scale from the box, the preset pose frames the body, and the Height slider then moves the camera up and down. Pitch stays on the Pitch slider. The roof and belly stay in frame. Rider close, Rider far and Street chase keep the preset distance, height, pitch and FOV on a motorcycle. On a motorboat, speedboat or jet ski they keep the Rider distance and only clear the stern. An electric scooter keeps the preset distance, height and pitch. If the box read fails, the body profile is the fallback. Body classification uses `cinecam_vehicles.luau` for the VISE list, then model-type natives, then `GET_VEHICLE_CLASS`, then size. The FAN-E and Boomazoom stay Electric scooter when the game lists them as bikes. Pin this vehicle reframes with the pinned body. Pinning a motorcycle body comes up on Rider far, the same as entering one. Old 2.0 `camera_scenarios` saves are ignored for the live camera. Built-ins are `b:coil_v15`, `b:street_chase`, `b:rider_close`, `b:rider_far`, `b:scooter`, `b:cinematic`, `b:fly_drone`, `b:fly_drone_dyn`, `b:chopper_chase` and `b:low_tight`. Flying drone, Dynamic drone and Chopper chase skip the sedan screen ratio. The flight solver owns live height and stand-off, and look-at keeps the car in frame. Chopper chase holds elevation and keeps height between 85 ft and 115 ft. Free look stays off on those views. Chopper chase leaves collision with nearby NPC cars to the game. Chopper chase can turn on a searchlight. `chopper_beam` is the toggle. `chopper_beam_delay` and `chopper_beam_sway` set the police-heli lag and hunt. Flying drone and Chopper chase keep following the car through a hard turn or drift. The drift lean and the 360 flank stay on the traditional chase shots. Motorcycles, scooters and bicycles follow the travel path, with a few degrees of yaw slack so lean and bar corrections stay on the vehicle. Chase collision ducks every preset under real bridges and overpasses. A short bridge the car drives onto is a climb, so the chase camera rises before the deck instead of dropping to the floor. Street signs, lamps, poles and traffic lights do not count as cover. Under a bridge or in a tunnel the drone keeps its own shot and only drops as far as the deck forces. Look-ahead and the gap between spans grow with driving speed. Chopper chase keeps its elevation and stand-off when an overpass sits between the lens and the car. In a tunnel, Flying drone drops just over the roof, tighten the lens by about 5 to 6 degrees, and keep the road ahead in the shot. Rider looks can sit below eye level, look up, and shift left or right with the Side slider. The FAN-E (`eboost`) and Boomazoom (`mobilityscooter`) use the Electric scooter body. Custom presets are `u:<id>`. Rename a custom preset in the F2 menu, or edit its `name` while the game is closed. `ui_theme` is `xmas` or `cinecam`. Christmas is the 2.0 default. Look around reads the right stick from `vise.input.pad_axis`, then mouse look from `GET_CONTROL_UNBOUND_NORMAL` and `GET_CONTROL_NORMAL`. Stick input keeps the 0.12 dead zone. Mouse look uses a much smaller dead zone. While CineCam renders with the menu closed, look stays enabled so VODKA keeps 1:1 mouse. Chase look copies the hidden camera when that camera moves. A still hidden camera does not rebuild look from the stick or the mouse. If the gameplay getters match the script camera, look uses the stick and mouse. Mouse look is applied on the same tick. Focus reads LS+RS, `PLAYER::IS_SPECIAL_ABILITY_ACTIVE`, and `PLAYER::_IS_PLAYER_INTERACTIVE_FOCUSING`. A chord-only hold with a normal clock is capped, then ignored until both clicks lift. `vise.input.pad_backend`, `pad_type`, and `pad_name` are the VISE 0.9.8 pad helpers. Debug shows the pad backend when the helper exists. F2 draws on the VISE overlay when `vise.ui.available()` is true. When VODKA frame generation leaves VISE in safe mode, the same menu draws on the tick with VISE 0.9.8 `ui_kit_draw`. Closing F2 re-enables the controls the menu held. `cam_input` is `controller` or `mkb`, on **More > Input**. Controller keeps Console auto-center and the chase return after gas or reverse. MKB forces `cam_autocenter` to `off`, keeps the same chase distance, height, pitch and FOV, and looks around while right click is held. Left click is the controller right trigger. On MKB, right click does not start the aim handoff. The F2 menu reads the mouse before it freezes look. The pointer draws only when `cam_input` is `mkb`. Controller mode hides it. The pointer follows `INPUT_CURSOR_X` and `INPUT_CURSOR_Y` across the full viewport when those controls report a screen position, including 0-1, pixel and 0-255 values. Mouse buttons come from `vise.input`. If the cursor stays locked, look deltas move the pointer. vise-mnk mouse look on `RX` / `RY` moves the pointer the same way.
