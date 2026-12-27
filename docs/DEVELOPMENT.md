# Developing CineCam 2.1.2

CineCam runs in VISE 0.9.8 on Windows with GTA VI 1.0.2.1 in story mode.
See the [player guide](../README.md#install) for installation and the
[roadmap](../README.md#roadmap-for-220) for proposals outside this release.

## Run a change locally

1. Work in `src/scripts`. VISE loads `cinecam.luau` as the entry point. Keep modules in `lib/`.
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
- `follow` integrates heading in radians over elapsed time. `cinema` handles Cinematic chase. `flight` owns drone and chopper views.
- `dynamics` supplies motion offsets. `fx` and `raster` draw the speed effects.
- `incidents` detects driving events. `crash` manages the impact shot and slow motion.
- `combat` decides when the game needs the camera. `scene` detects scripted sequences and fades.

### Route and interface

- `route` reads GPS points and identifies turns. `road` and `arrows` display them.
  `props` pools objects and handles surface placement. A player waypoint takes priority over a mission route.
- `config` validates values and key bindings. `presets` applies camera choices. `profile` manages saved startup settings.
- `menu` drives F2. `vise_menu` exposes the VISE Menu pages. Keep shared actions consistent across both.
- `hud` chooses the VISE overlay or the tick-based UI kit when the overlay is unavailable.
  Keep menu art and generated text sheets in `src/scripts/cinecam_ui/`.
- `diagnostics` gathers runtime state. `report` records a session on request.

### Translations

Keep text keys aligned across the seven languages. Use the `tools/i18n_*.txt` inputs and check the English dump.
Regenerate language modules before word positions and textures:

```powershell
python tools/write_cinecam_langs.py
python tools/make_cinecam_glyphs.py
python tests/run.py ui
```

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
3. **Return:** wait for normal time and stick release. Start one glide from the visible angle.
   Allow a longer arc near the rear. Reverse an F3 transition from the current pose, too.
4. **Phone:** distinguish a first-person phone or camera app from a notification or connected call.
   A call can keep `phone.is_open()` true for several seconds. Release the script handle after handing off.
5. **Impacts:** require a confirmed driver and an explicit negative mission check for `ctx.crash_safe`.
   Require normal time and a settled visible shot. Cancel on conflicting time control. Test Focus during an impact.

## Settings and vehicle selection

VISE stores settings in `scripts\.data\cinecam.json`. Close the game before editing.
Distances use meters, angles use degrees and colors use hex strings. Invalid types and out-of-range values fall back to defaults.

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

- Chase: `b:cinematic`, `b:street_chase`, `b:low_tight`, `b:coil_v15`
- Rider: `b:rider_close`, `b:rider_far`, `b:scooter`
- Flight: `b:fly_drone`, `b:fly_drone_dyn`, `b:chopper_chase`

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

- Match the entry point, menu, reports and version assertions. Update the player guides, listing copy and release notes.
- Run `python tests/run.py all` with the target native map. Record offline results separately from live observations.
- Compare a winding road and a bridge descent with F3 off and on. Repeat with Framing only and a close custom preset.
  Check for mesh or texture changes the simulated world cannot show.
- Try a side look during Focus, R3 alone, an in-car call and the phone camera. Verify one handoff per transition.
- Try an unsupported vehicle with an override active. Return to a car and verify the saved camera.
- Package the tested commit. Include the installer media and helper. Exclude local settings, recordings and tools.
  Verify ZIP integrity and compare both camera modules with the approved build before publishing.

## 2.2.0 design notes

See the [player roadmap](../README.md#roadmap-for-220). These are future checks.

- Share route prediction independently of the visible overlays. Test parallel roads, stacked junctions, loops and U-turns.
  Treat the GPS path as a hint until the driver commits to the turn.
- Keep Auto Drive global across both menus and independent of the active camera. Limit the first version to free-roam road cars with a waypoint.
  Verify VISE support for immediate manual takeover, a clean destination stop and cancellation without automatic restart.
- Keep hard-braking effects opt-in. Skip alternate shots without a safe window before the next maneuver.
- Test picture adjustments with a before/after switch. Restore the previous picture on disable and unload.
