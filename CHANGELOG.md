# Changelog

Every notable change to ViceCam lives here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [1.0.0] - 2026-12-17

The first public release.

### Release notes

ViceCam gives you full control of the car camera in GTA VI. Put it anywhere from bumper-close to a high drone, swing it around with your mouse, and follow your route with glowing 3D turn arrows that sit right in the street. It starts on the Coil V15 drone view, and from there the shot is yours.

- Eight built-in camera presets, including two close-up Rider views for motorcycles, plus ten slots for your own
- 3D turn arrows in mission pink or waypoint blue, covered by the buildings and cars in front of them
- Smooth handoffs to the game's own drive-by and phone views
- A GTA IV-style drunk cam for cars and bikes
- An in-game menu on Page Up, with the same settings in VISE Menu

Needs VODKA 0.7.x and VISE 0.7.0 or newer with vise-luau.asi enabled, on GTA VI 1.0.2.1.

### Added

**Camera**
- Drone-style driving camera that follows behind and above the vehicle, from every seat.
- Live controls for distance, height, pitch, field of view and follow smoothing. Changes glide into place.
- Eight built-in presets: Coil V15 (default), Street chase, Rider close, Rider far, Cinematic chase, High drone, Arcade racer and Low and tight.
- Rider close and Rider far, two motorcycle views with a narrow 60 degree lens. Close sits just over the helmet. Far steps back to show the bike and the road.
- Up to ten custom presets with save, overwrite and delete. The preset you last loaded or saved is the one you start with.
- Look around with the mouse or right stick. The camera recenters on its own once you let go, and the minimap turns with it.
- Reverse flip. The camera swings to the front while you back up.
- Hotkey and Auto modes. Auto turns the camera on every time you get in a vehicle.
- Automatic framing for big vehicles such as yachts, buses and trucks.
- Camera collision for walls, hulls and low ceilings, which also keeps the camera out of the rider on jet skis and bikes.
- Height capped at 30 ft so the camera stays under bridges and overpasses.

**Turn arrows**
- Solid 3D chevrons on the far side of every turn of your GPS route, with shading, glow and a sweeping pulse.
- Mission pink and waypoint light blue, with ten color presets and custom RGB.
- Buildings, pillars and passing cars cover the parts of the arrows behind them.
- Shown once per turn, locked in place, and faded out before the turn begins. Loop ramps and U-turns included.
- Settings for opacity, chevron count, size, glow, how far ahead they appear, fade length and how close they disappear.

**Stepping aside**
- Aiming or shooting from a vehicle eases into the game's drive-by view, then glides back when you stop.
- Taking out the phone hands the screen to the game's phone view.
- Focus mode (Dead Eye) leaves your shot exactly as it is, and it won't cut into a drive-by.

**Drunk cam**
- A woozy GTA IV-style sway with intensity and sway speed settings. Cars, motorbikes, quads and bicycles only.

**Menus and setup**
- In-game menu on Page Up, styled after VISE Menu, with a tip for every row.
- ViceCam pages in VISE Menu under Extensions & Custom Menus.
- Feet or meters, rebindable keys for keyboard, mouse and controller, and automatic saving.
- Debug page for bug reports.
- Double-click installer (`Install ViceCam.cmd`), with portable VODKA support through `install.ps1 -Target`.

### Upgrading from a pre-release

Early test builds were called CoilCam. The installer removes the old CoilCam scripts and carries your settings over the first time you run it.

### Known issues

- Arrow keys and the D-pad also reach the game while the menu is open.
- Tested on VODKA 0.7.7 with GTA VI 1.0.2.1. Other builds may behave differently.

[1.0.0]: https://github.com/etaif725/ViceCam/releases/tag/v1.0.0
