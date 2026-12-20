# Developing ViceCam

ViceCam is a set of Luau scripts that VISE loads and hot-reloads. Edit the files in `src/scripts`, run `install.ps1`, and the game picks up the change while it runs.

## Layout

| Path | What's in it |
| --- | --- |
| `src/scripts/vicecam.luau` | Entry script. VISE loads this one |
| `src/scripts/lib/vicecam_config.luau` | Settings, units, colors and key bindings |
| `src/scripts/lib/vicecam_presets.luau` | Built-in and custom camera presets |
| `src/scripts/lib/vicecam_profile.luau` | Saved settings, loaded on every fresh start |
| `src/scripts/lib/vicecam_camera.luau` | The driving camera |
| `src/scripts/lib/vicecam_dynamics.luau` | Speed, nitro and drift, turned into camera offsets |
| `src/scripts/lib/vicecam_fx.luau` | Drawn nitro effects: 3D wind streaks and white speed lines |
| `src/scripts/lib/vicecam_combat.luau` | Handoffs for drive-bys, the phone, Focus, markers, the loadout and shops |
| `src/scripts/lib/vicecam_scene.luau` | Spots cutscenes, scripted scenes and fades, so everything stands down |
| `src/scripts/lib/vicecam_route.luau` | Reads the GPS route and finds turns |
| `src/scripts/lib/vicecam_arrows.luau` | The neon turn arrows |
| `src/scripts/lib/vicecam_road.luau` | The road band along the GPS route |
| `src/scripts/lib/vicecam_props.luau` | The pool of game objects the arrows and the road band use, plus ground and road-node queries |
| `src/scripts/lib/vicecam_raster.luau` | Draws the 3D wind streaks on the overlay |
| `src/scripts/lib/vicecam_menu.luau` | The Page Up menu |
| `src/scripts/lib/vicecam_vise_menu.luau` | The ViceCam pages in VISE Menu |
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

A native that is in the map can still fault the game on a bad argument or while the world is loading. When a new one goes in, check `vise.log` in game. ViceCam's scene checks log each native's name the first time they call it, so after a fault the culprit is the last ViceCam line before VISE's "native trampoline faulted" error. `tests/vendor/menu_bridge.luau` is VISE's own menu bridge (MIT), included so the VISE Menu pages can be tested too.

## Settings file

Settings save to `scripts\.data\vicecam.json` beside `vodka.exe`, one key per setting. Distances are stored in meters and colors as hex strings. Anything out of range or the wrong type falls back to its default when ViceCam loads.

```json
{
  "cam_distance": 9,
  "mission_color": "#FF69B4",
  "camera_preset": "u:1",
  "camera_presets": [
    { "id": 1, "name": "My chase cam", "values": { "cam_distance": 6, "cam_height": 2.5, "cam_pitch": -8, "cam_fov": 55, "cam_smoothing": 3, "cam_reverse_flip": true, "cam_look": true } }
  ]
}
```

`camera_preset` is the preset ViceCam starts with. Built-ins are `b:coil_v15`, `b:street_chase`, `b:rider_close`, `b:rider_far`, `b:cinematic`, `b:high_drone`, `b:arcade` and `b:low_tight`. Custom presets are `u:<id>`. To rename a custom preset, edit its `name` while the game is closed.
