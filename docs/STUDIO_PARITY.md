# CineCam Studio 2.2.0 verification

Target: Windows, GTA VI 1.0.2.1 story mode, VISE 0.9.8. The results below come from the Luau harness and temporary installer directories. Live acceptance remains open.

## Where the controls moved

- **Home:** camera selector, Override preset, optional Auto Drive start/stop, camera switch, distance, height, FOV and Picture selector. Down from the first row reaches Override preset. A second Down reaches Auto Drive on supported builds. Compact groups the framing sliders on one line. Left and Right browse a preset or adjust a field. Preview changes the rendered view until Back or Apply.
- **Presets:** My presets exposes Delete by name, even for inactive records. Save to changes the highlighted record. Edit starts a draft with a section selector. Actions holds Rename or Restore, plus class assignments for cameras. Apply to a car updates its class and the general fallback. Assign class and Clear assignment change only the selected mapping.
- **Camera:** Framing has the lens, position and follow controls. Override preset has the global switch and forced view. Vehicles holds pins, passenger behavior and burnout zoom. Camera controls covers activation, look and drone zoom. Effects has global crash slow-mo controls and links to Speed effects, Drift cam, Nitro effects and Drunk cam. Speed effects includes braking FOV. Combat has aim intent and return timing.
- **Picture:** switch the look or compare against the original here. Color & light contains the sliders, Filmmaker Mode and Reset. Manage presets opens the Picture library.
- **HUD Studio:** The HUD switch, HUD selector, size, height, Manage presets, Override HUD, HUD dials and Navigation. Override HUD has the global switch and the forced HUD for cars. Boats, planes, bikes and scooters keep their class HUD. Navigation opens the route tools. Turn arrows and Road line sit above Route style, Colors, Turn distances and Vehicle controls. Vehicle controls has turn signals and arrival hazards.
- **Auto Drive:** Supported builds have a dedicated tab for starting and stopping trips, speed profile, arrival behavior and parking. Opening it never starts a trip.
- **Settings:** Input and Display sit alongside Language & units, Saved settings and Help. Reset all lives under Saved settings. Help separates About, Debug and Bug report. The old `more` direct open lands on Language.

`tests/ui/studio_parity.luau` checks the semantic row inventory and native VISE command IDs independently of layout. It exercises the supported and unavailable Drive paths. VISE retains `cinecam.arrows` for HUD Studio and publishes trip and parking controls under `cinecam.drive`.

## Offline checks

- `python tools/import_studio.py` checks kit hashes, PNG decoding and dimensions, then runs the kit smoke test before it copies missing runtime files. A conflicting file stops the import. Keep only one copy of the runtime under `src/scripts`. Keep design JSON, source viewers and the 15 reference PNGs outside the player package.
- `python tests/run.py ui/studio_layout` checks 24,192 geometry combinations: three production layouts, three themes, seven root tabs plus the Navigation page, fourteen languages, three text sizes, four resolutions and both simulated HUD paths. Resolutions: 1280×720, 1920×1080, 3840×2160 and 3440×1440. It checks bounds and hit targets throughout. It draws a subset at 1920×1080. Apex and Contact Sheet stay in the kit as backup layouts.
- `python tools/make_cinecam_chevrons.py` rebuilds the four tintable PNGs outside the imported kit. `python tests/run.py ui/studio_chevrons route/arrow_row` checks menu icons and the separate road objects. Add `--themes` to the preview command below for all 45 Navigation layout, theme and text size combinations.
- `python tests/run.py ui/studio_navigation ui/studio_workspaces` checks tab orientation and wrap, nested Back paths, scroll restoration, held inputs, tool hit targets and draft editing across sections. The tests use simulated inputs. Check physical devices separately.
- `python tests/run.py ui/studio_controls` checks icon draws and text placement when the overlay reports incorrect widths. For an offline visual check, run `python tests/studio_preview.py "$env:TEMP\CineCam-220-controls-final"` in PowerShell. These previews replay Luau draw calls with the Studio fonts and textures. Live captures are still required.
- `ui/studio_flow` exercises Street chase, cancellation, Apply, live Height and Picture comparison in each layout on both simulated HUDs. It also checks interrupted draft preview and controller naming. `ui/studio_confirm` checks that confirmation cards stay compact, centered and clickable in English, German, Hebrew and Japanese, including Compact and 1280×720. `ui/menu_mouse_and_typing` exercises slider and tab clicks across layouts. `ui/vise_menu_pages` covers native profile confirmation.
- `ui/studio_library` exercises named Save, Restore and Delete through F2 and VISE. It checks both libraries in the production layouts, controller confirmation and reference cleanup after reload.
- `presets/studio_upgrade`, `presets/studio_actions` and `presets/studio_persistence` cover legacy saves, full libraries, scoped changes, immediate reloads and simulated storage failures. Run `python tests/run.py all` for the gameplay regressions.
- `powershell -NoProfile -File tests/studio_install.ps1` exercises the installer copy functions against temporary clean and upgrade targets. It checks the Studio file sizes and preserves the sample settings file byte for byte. It skips the installer UI, network submission and report helper.

## Live checks before release

Record the commit, game and VISE builds, HUD path, resolution, input device and language with each capture.

- [ ] Compare Home for Sidepanel, Compact and Blueprint against all three themed references at 1920×1080. Check the wordmark, artwork crop, typography, focus and active indicators. Repeat Home in Hebrew to confirm the mirrored layout.
- [ ] Repeat over bright and dark gameplay. Check F2 opening and closing, page transitions, Reduce motion, all three text sizes, long translations, disabled reasons, dialogs, name entry and focus after reflow. Verify normal text contrast of at least 4.5:1 and essential boundaries of at least 3:1.
- [ ] Exercise keyboard and mouse, a physical Xbox pad and a DualSense. Check prompt switching, remaps, held inputs, wheel, drag release, tab wrapping and navigation between panes. Confirm no driving input leaks while the menu owns input.
- [ ] Drive with both HUD paths. Confirm the preview strip clears the minimap and vehicle. Test class changes, death, phone, cutscenes and shops mid-preview. Verify camera recovery and exact Picture restoration.
- [ ] Measure the whole fallback frame with gameplay HUD, long text, warnings and toasts. Check missing textures and fonts. Replace old player screenshots only with verified game captures.
- [ ] Start Auto Drive from Home, stop it from the Auto Drive tab and repeat in reverse. Check manual takeover, arrival stopping and parking in the test build. `tools/build_release.py` rejects `LIVE_TEST = true` and packages a committed revision. Resolve the test-only feature gate before packaging a public build.
