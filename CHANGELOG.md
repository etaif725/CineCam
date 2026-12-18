# Changelog

Every notable change to ViceCam lives here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [1.1.0] - 2026-12-17

Speed, nitro and drift.

### Release notes

Going fast finally feels fast. The lens opens up with speed, and nitro now hits like the movies, with a FOV punch, a camera kick, rumble, 3D wind streaks, and white speed lines at the screen edges. Motion blur is there too, as an opt-in. Throw the car sideways and the new drift cam follows the slide, so you see the side of the car. Cinematic chase was rebuilt as the showcase, and every other preset brings its own level.

### Added

**Speed**
- The lens widens as you go faster (Speed FOV), with a light rumble at top speed.

**Nitro**
- FOV punch. The lens widens when nitro fires, overshoots, then settles while you boost.
- Camera kick. The camera drops back and down as the car pulls away, then holds a little back.
- A strong, fast rumble while boosting.
- Motion blur that builds with speed and peaks on nitro. Off by default, because on some setups it makes the car render in blocky flickers.
- 3D wind streaks in the world that rush past the car with real depth.
- White speed lines racing off the edges of the screen.
- Every effect has its own switch, and they fade away during drive-by and phone handoffs.

**Drift cam**
- While the car slides, the camera follows the travel direction and loosens its follow, so the side of the car comes into view. It eases back once you straighten out.
- Drift freedom sets how much of the slide shows.

**Burnout cam**
- On Street chase, Low and tight, or Cinematic chase, hold gas and brake together for half a second. The camera drops low beside the rear tires so you see the smoke, then eases back when you let go.

**Saved settings**
- Save settings stores every setting and the current preset. While "Load saved settings on start" is on, every game start or mod restart comes up exactly like that.
- Load saved settings now, Delete saved settings, and a line that shows when you last saved. Also in VISE Menu under ViceCam: Saved settings.

**Controller**
- Both thumbsticks move through the ViceCam menu, on top of the D-pad. Holding repeats, and a full push repeats faster. While the menu is open, the right stick no longer swings the camera.

**Presets and menus**
- Effects strength and Drift freedom are saved with each preset.
- A new Effects page in the Page Up menu, and a ViceCam: Effects page in VISE Menu.
- Motion and Effects rows on the Debug page.

### Fixed
- The camera is placed in the world every tick again. Attaching it to the car made the whole driving picture look wrong, so that path is gone. Motion blur is also cleared unless you turn it on.
- Save settings no longer stops the camera and the menu. The save was asking for a clock the game scripts do not have.
- Cars and people passing between your vehicle and the camera (overtakes, near misses) no longer pull the camera in.
- Camera collision never pulls the camera right on top of your car anymore.
- The car stays steadier in the picture through left and right turns, and through drifts. The camera no longer copies every small heading twitch, and a turn no longer swings the shot off the car.
- Reverse flip still waits before it swings to the front, so a tap of reverse does not whip the view. Pressing gas brings the camera back behind the car in under a second.
- Camera collision pulls in as soon as a wall is found, so the camera stays out of the map.
- The camera rises and falls with hills. A climb dips for a moment, then the camera goes higher so you can see over the crest. Mouse and right-stick up or down leave the height alone.
- Holding D-pad Down for Quick Navigation hands the view back to the game, so you can look at markers and set a destination. The cinematic camera does the same.
- While the ViceCam menu is open, arrow keys, the D-pad and the sticks stay in the menu. The phone, radio, indicators and Quick Navigation no longer fire from those presses.
- A continuous 360 drift no longer makes the car hitch in the picture. The camera stays with the path while the car spins, then comes back behind it.

### Changed
- Cinematic chase: lower, longer lens and a lazier follow (25 ft back, 6 ft up, FOV 50), with the strongest effects (1.5x) and the loosest drift cam.
- Built-in presets carry their own effect levels: Coil V15 0.7x, Street chase 1.0x, both Rider views 1.0x, High drone 0.5x, Arcade racer 1.2x and Low and tight 1.0x.
- The nitro color grade and colored glow are out for now. Nitro keeps the white speed lines and the 3D wind streaks.

### Upgrading from 1.0
Run the installer again. Custom presets you saved in 1.0 pick up the default effect levels (0.7x, drift 50%).

### Known issues
- Nitro detection still needs a check on more cars in game. If boosting does nothing, the Debug page shows whether ViceCam sees it.
- A very quick tap of an arrow or the D-pad can still reach the game while the menu is open, when the press lands between script ticks.

[1.1.0]: https://github.com/etaif725/ViceCam/releases/tag/v1.1.0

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

- Tested on VODKA 0.7.7 with GTA VI 1.0.2.1. Other builds may behave differently.

[1.0.0]: https://github.com/etaif725/ViceCam/releases/tag/v1.0.0
