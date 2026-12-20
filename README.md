# ViceCam

**Take full control of your car camera in GTA VI.**

Drone shot, low chase cam or a wide street view. Put the camera exactly where you want it, swing it around with your mouse, and drive with neon turn arrows and your route laid right on the street.

ViceCam starts on **Cinematic chase**, a low long-lensed view. It turns on when you get in a vehicle. From there, every part of the shot is yours.

**[1.3.0](CHANGELOG.md):** ViceCam changes the driving camera shot and leaves Focus, markers, the loadout, shops, look, reverse and steering to the game. Defaults start on Cinematic chase. Burnout zoom pulls back for larger vehicles.

![ViceCam gameplay](docs/screenshots/ViceCam-demo.webp)

![ViceCam at the Neon Crossroads](docs/screenshots/ViceCam.webp)


**Works with** VODKA 0.7.x and VISE 0.7.0 or newer, on GTA VI 1.0.2.1. Story mode only.

[Install](#install) · [Controls](#controls) · [Presets](#presets) · [Settings](#settings) · [FAQ](#faq) · [Changelog](CHANGELOG.md)

---

## Features

### The shot is yours

- **Place it anywhere.** Slide the camera from 10 ft behind you out to 66 ft, and up to 30 ft high. Pitch, field of view and how tightly it follows are live sliders, and every change glides into place.
- **Presets.** Eight built-in looks to start from, including two **Rider** views for motorcycles, plus ten slots for your own. Switch while you drive. The preset you used last is the one you get next time you play.
- **Look around.** Swing the camera around the car with the mouse or right stick, including up and down, at the game's own look sensitivity. Let go while driving and the shot returns behind the car, including while you hold gas or reverse. Hills lift and drop the camera with the road. A climb dips for a moment, then the camera rises so you can see over the crest.
- **Reverse flip.** Back up and the camera glides around to the front. Look around and the reverse shot waits. Press gas and it eases back behind you.
- **Look behind.** On any preset, hold the right stick click while you are stopped or driving forward. The rear view is there immediately, and you can still look left, right, up and down. Let go and you are back behind the car. Backing up still uses the reverse flip.
- **Any seat, any ride.** Driver or passenger, car or yacht. Big vehicles get framed from outside, and the camera slides in front of walls and low ceilings so it never ends up inside them. Traffic you weave past doesn't knock it around.
- **Steady while you drive.** The camera stays in the world behind the car, so the picture stays clean at speed, in drifts and in hard corners.

### Turn arrows that live in the street

![Blue GPS chevrons on the asphalt and raised arrows pointing left across a nighttime intersection](docs/screenshots/7.JPG)

Follow the blue trail on the asphalt. At the next intersection, a pulse sweeps across the raised arrows in the direction you need to turn.

- **Neon arrows.** Choose 1 to 4 pairs of chevrons. At a U-turn, they curve up and over to show which way to double back.
- **Planted on the road.** The row stands just past the corner, where your road meets the next one. Once it's there it stays put, like a real sign. Looking around or a wobbly GPS never moves it.
- **Above the traffic, under the bridges.** They float clear of car roofs and drop down to fit under an overpass. If there's no room, that turn skips them.
- **Road band.** Your whole route laid on the asphalt in the route color, the way the newest driving displays show it. Cars drive over it and cover it. Use it with the arrows or on its own.
- **Pink on missions, light blue for your waypoint.** Or any color you like. When you set a waypoint during a mission, your waypoint wins, like on the minimap.
- **They belong to the world.** Both are real objects in the game, so buildings, people and passing cars cover them.
- **Final approach.** The road band and turn arrows fade toward red over the last 80 m (262 ft). Guidance clears when you arrive.
- **Once per turn.** The arrows appear once. They fade out before you start turning and never repeat, even on a loop ramp.
- **Your timing.** Choose how far ahead they appear, how long the fade takes, and how close to the turn they disappear.

### Feel the speed

- **Speed you can see.** The lens opens up as you go faster, with a light rumble at top speed.
- **Nitro hits like the movies.** Fire it and the lens punches wide, overshoots, then settles. The camera kicks back as the car pulls away, the picture shakes, and streaks of wind rush past you in 3D. White speed lines race outward toward the screen edges.
- **Drift cam.** Throw the car sideways and the camera follows where you're going, so you watch the whole slide from the side. Let go and it eases back behind you. Spin a 360 and the camera rises to a high diagonal aimed at the middle of the car, on the right if you drift right and on the left if you drift left. It eases in and back out the same way the burnout shot does.
- **Your call.** Every effect has its own switch, and one strength slider sets the whole package. Each preset brings its own level. **Cinematic chase** goes all in, and the drone views stay calm.
- **Burnout cam.** On any preset, hold gas and brake together for half a second. The camera drops low beside the rear tires so you see the smoke, then eases back when you let go. Cars and motorcycles keep that original close shot. Auto zoom pulls further out for SUVs, vans, pickups, trucks and buses. Close, Mid and Far in the Camera menu force one of those shots.

![Nitro with white speed lines](docs/screenshots/6.JPG)

![Burnout cam beside the rear tire](docs/screenshots/5.JPG)

### It knows when to step aside

- **Drive-bys.** Aim out the window and the camera eases into the game's own drive-by view. Stop shooting and ViceCam slides back in from the shot on screen.
- **Phone.** Pull out your phone and the game's phone view takes over. Put it away and you're back in your shot.
- **Cutscenes.** Cutscenes, the game's in-engine scenes, mission camera shots and fades to black get the screen to themselves. ViceCam drops its camera, the arrows, the road band and the speed effects on the first frame. About a second after the scene ends, it eases back in.
- **Quick Navigation.** Hold D-pad Down and the game camera comes back, so you can look at markers and set a destination. The cinematic camera hands off the same way.
- **Loadout.** Hold LB / Tab and the game camera comes back, so you can pick a weapon or item. A tap still holsters.
- **Focus.** Click both sticks together and the game camera comes back, so Focus look and highlights work the way they do in vanilla. Click the right stick alone for a quick look behind.
- **Mod shops.** Drive into a car shop or mod shop and the game camera takes over, so the shop menus and angles work. **Camera > ViceCam in mod shops** is off by default. Turn it on if you want ViceCam to stay while you customize. With the toggle off, **Home** still previews the car, and Home again gives the shop camera back.

### Drunk cam

For the GTA IV crowd. The camera sways and tilts like you had one too many. Dial in the intensity and the sway speed, or turn it off. It only kicks in on cars and bikes, so boats and aircraft stay steady.

### Two ways to tweak it

- A clean in-game menu on **Page Up**, styled to match VISE Menu, with a short tip on every row.
- The same settings inside **VISE Menu**, under **Extensions & Custom Menus**.
- Feet or meters, custom colors and rebindable keys for keyboard, mouse or controller. Everything saves on its own.
- **Save settings** pins your whole setup. Every time the game starts, ViceCam comes up exactly like that.
- Full controller support in the menu: D-pad or either stick.


---

## Install

1. In the **VODKA launcher**, open **Mods > VISE**. Install VISE (0.7.0 or newer) and make sure **vise-luau.asi** is enabled.
2. Download [ViceCam-1.3.0.zip](https://github.com/etaif725/ViceCam/releases/download/v1.3.0/ViceCam-1.3.0.zip) and extract it anywhere.
3. Double-click **`Install ViceCam.cmd`**.
4. Start the game and get in a car. ViceCam turns on by itself.

**Portable VODKA?** Point the installer at the `scripts` folder beside your `vodka.exe`:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Target "D:\VODKA\scripts"
```

**Updating.** Run the installer again. Your settings and custom presets stay. It even works while the game is running.

**Uninstalling.** Delete `vicecam.luau`, the `lib\vicecam_*.luau` files and the `vicecam_fonts` folder from your VODKA `scripts` folder. Your settings live in `scripts\.data\vicecam.json`.

---

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| ViceCam on or off (in a vehicle) | **Page Down** | |
| Open or close the menu | **Page Up** | |
| Look around | Mouse | Right stick |
| Focus | | Click LS + RS (L3 + R3) together. The game camera takes Focus look and highlights |
| Look behind | | Hold right stick click |
| Loadout | Hold Tab | Hold LB / L1 |
| Shop preview | **Home** | |
| Move through the menu | Up / Down | D-pad, left stick or right stick up / down |
| Change a value | Left / Right | D-pad, left stick or right stick left / right |
| Select or open | Enter | A |
| Back | Backspace | B |

Page Down, Page Up, Home and the aim key can all be changed under **Hotkeys**. Any keyboard key, mouse button or controller button works.

Hold a stick to keep scrolling, and push it all the way to go faster. While the menu is open, the arrows, D-pad and sticks drive the menu and stay out of the game. Gas and brake still work.

Prefer it on all the time? Set **Camera > Mode** to **Auto** and ViceCam turns on every time you get in a vehicle.

### Save your setup

ViceCam remembers every change on its own. But when the game starts, it puts your last preset back, so tweaks you never saved into a preset get dropped. To keep one exact setup, open the Page Up menu and choose **Save settings**. Every setting, colors and keys included, plus the preset you're on, gets saved. From then on, every game start or mod restart loads exactly that.

- **Load saved settings on start** switches that on or off. Off, ViceCam starts where you left off.
- **Load saved settings now** takes you back to your save at any time.
- **Delete saved settings** forgets it.

The same options are in VISE Menu under **ViceCam: Saved settings**.

---

## Presets

Pick one under **Camera > Presets**, then tweak it until it feels right.

| Preset | The feel | Distance | Height | FOV | Effects |
| --- | --- | --- | --- | --- | --- |
| Coil V15 | The signature drone view, high and smooth | 30 ft | 18 ft | 62 | 0.7x |
| Street chase | Tight behind the car, wide lens, lots of speed | 13 ft | 6 ft | 80 | 1.0x |
| **Rider close** | For motorcycles. Right over the helmet, the rider fills the frame | 10 ft | 5 ft | 60 | 1.0x |
| **Rider far** | For motorcycles. A step back, so you see the bike lean and the road ahead | 18 ft | 7 ft | 60 | 1.0x |
| **Cinematic chase** (default) | Low and long-lensed with a lazy follow. The full nitro show and the loosest drift cam | 25 ft | 6 ft | 50 | 1.5x |
| High drone | Big overview for busy streets | 39 ft | 30 ft | 70 | 0.5x |
| Arcade racer | Classic racing game framing | 23 ft | 10 ft | 80 | 1.2x |
| Low and tight | Right on the bumper, snappy follow | 15 ft | 5 ft | 75 | 1.0x |

Presets also save **Effects strength** and **Drift freedom**, so each look keeps its own feel at speed.

**Make your own.** Set things up the way you like, then choose **Save as new preset**. You get up to ten. **Save to** updates the one you're on, and **Delete** removes it. If you change something after loading a preset, the menu marks it "(modified)" so you know to save.

**Reset camera to Cinematic chase** takes you back to the default look any time. Your own presets stay.

![A high view over a busy intersection](docs/screenshots/1.JPG)

![Closer to the car, with the next turn still ahead](docs/screenshots/3.JPG)

![Rider close, just over the helmet](docs/screenshots/4.JPG)


---

## Settings

Everything is in the Page Up menu, and nearly everything is in VISE Menu too. Distances show in feet or meters, your choice.

<details>
<summary><b>Camera</b></summary>

| Setting | Default | Range | What it does |
| --- | --- | --- | --- |
| ViceCam | On | On / Off | The camera itself |
| Mode | Auto | Hotkey / Auto | Page Down to switch, or on every time you get in |
| ViceCam in mod shops | Off | On / Off | Off keeps the game camera in car shops and mod shops. On leaves ViceCam running there |
| Preset | Cinematic chase | 8 built-in, 10 of your own | Loads a saved look |
| Distance | 25 ft | 10 to 66 ft | How far behind the car |
| Height | 6 ft | 5 to 30 ft | How high above the car |
| Pitch | -6 deg | -45 to 0 deg | How steeply it looks down |
| Field of view | 50 deg | 40 to 90 deg | Lens width |
| Smoothing | 2.5 | 1 to 12 | How quickly it swings with the car. Higher is snappier |
| Reverse flip | On | On / Off | Glides to the front while you back up (never on boats) |
| Look around | On | On / Off | Mouse or right stick swings the camera. Auto-center decides when the shot returns behind the car |
| Auto-center | Console | Console / Off / 1.5 s | Match Keyboard vehicle controls. Console is vanilla. Off keeps the look. 1.5 s waits 1.5 seconds after you let go |
| Burnout zoom | Auto | Auto / Close / Mid / Far | Auto picks the burnout and 360 zoom for the vehicle. Close is cars and motorcycles. Mid is SUVs, vans and pickups. Far is trucks and buses |
| Camera collision | On | On / Off | Keeps the camera out of walls, hulls and low ceilings, with your car in the shot. It rises over the car when there's no room behind. At high speed those moves ease in more slowly |
| Drunk cam | On | On / Off | The woozy sway, cars and bikes only |
| Intensity | 0.5x | 0.1 to 2.0x | How hard it sways |
| Sway speed | 0.5x | 0.3 to 2.0x | How fast it drifts |

</details>

<details>
<summary><b>Effects</b></summary>

| Setting | Default | Range | What it does |
| --- | --- | --- | --- |
| Effects strength | 1.5x | 0 to 2.0x | One slider for every speed and nitro effect. Saved with presets |
| Speed FOV | +6 deg | Off to +15 deg | How much wider the lens gets at high speed |
| Speed rumble | On | On / Off | A light, fast rumble at top speed |
| Nitro effects | On | On / Off | Everything below, while nitro fires |
| FOV punch | +3 deg | Off to +25 deg | The most nitro widens the lens, at the peak of the punch, on any preset. It overshoots, then settles a little narrower |
| Camera kick | On | On / Off | The camera drops back and down as the car pulls away |
| Rumble | On | On / Off | A strong shake while boosting |
| Edge streaks | On | On / Off | White speed lines racing off the screen edges |
| 3D wind streaks | On | On / Off | Wind streaks in the world, rushing past the car |
| Drift cam | On | On / Off | Follows the slide so you see the side of the car |
| Drift freedom | 85% | 0 to 100% | How much of the slide shows. Saved with presets |

None of it applies on boats, and the drift cam is for cars, bikes and quads.

</details>

<details>
<summary><b>Arrows</b></summary>

| Setting | Default | Range | What it does |
| --- | --- | --- | --- |
| Turn arrows | Off | On / Off | The neon chevrons at your next turn |
| Road band | On | On / Off | Your route laid on the road |
| Mission color | Barbie Pink | Presets or any RGB | Color on mission routes |
| Waypoint color | Light Blue | Presets or any RGB | Color for your own waypoint |
| Brightness | 72% | 20 to 100% | How bright the chevrons glow |
| Arrows | 2 | 1 to 4 | How many arrows in the row. Each arrow is two nested chevrons |
| Glow | 1.0 | 0 to 2 | The neon light running along them. 0 turns it off |
| Road opacity | 100% | 30 to 100% | How solid the road band is. Below 100% the game dithers it |
| Appear within | 591 ft | 98 to 1640 ft | How far ahead the arrows start to show, in full with the animated glow. The road band reaches this far too, up to 315 ft |
| Fade length | 98 ft | 10 to 394 ft | How gradually they fade out on approach |
| Hide closer than | 49 ft | Off to 197 ft | Where they're gone before the turn. They stay full until close, then fade |

Arrows and the road band are separate switches, so you can run either one or both. The game draws anything see-through with a fine dither, so keep Road opacity at 100% for a clean band.

Color presets: Barbie Pink, Light Blue, Coil Blue, White, Cyan, Lime, Orange, Red, Purple and Gold. The **Colors** page also has red, green and blue sliders for any color you want.

</details>

<details>
<summary><b>Combat and hotkeys</b></summary>

| Setting | Default | Range | What it does |
| --- | --- | --- | --- |
| Hand off camera on aim | On | On / Off | Switch to the game's drive-by view while you shoot |
| Hide arrows in combat | On | On / Off | Fade the arrows while you shoot |
| Blend duration | 0.6 s | 0.3 to 1.5 s | How long the camera glide takes |
| Return delay | 0.8 s | 0.3 to 3 s | How long after the last shot ViceCam comes back |
| Aim intent key | Right Mouse | Any key, or off | Starts the handoff the moment you aim |
| Units | Feet | Feet / Meters | For every distance in the menus |
| Open menu | Page Up | Any key | |
| Toggle ViceCam | Page Down | Any key | |

</details>

**In VISE Menu,** press **F4** or **Insert**, then open **Extensions & Custom Menus**. You'll find **ViceCam: Camera**, **ViceCam: Effects**, **ViceCam: Arrows**, **ViceCam: Combat & Keys** and **ViceCam: Saved settings**. Number settings appear as **-** and **+** rows. Changing a key opens the ViceCam menu for you.


---

## FAQ

**Page Down does nothing.**
You need to be in a vehicle. Check that **Camera > ViceCam** is on. If the menu won't open either, ViceCam isn't loading. Make sure VISE is installed with **vise-luau.asi** enabled, then look for `vicecam: ready` in `vise.log` next to `vodka.exe`.

**I don't see any arrows.**
Turn arrows start off. Turn them on under **Arrows > Turn arrows**. Then set a waypoint on the map or start a mission, and drive toward it. Arrows show up within the **Appear within** distance of a turn and disappear before you take it. Each turn shows them once.

**Arrows show through buildings.**
They shouldn't anymore. The arrows and the road band are real objects in the game now, so anything in front of them covers them. If you still see it, take a screenshot of the **Debug** page and include it in your report. The **Objects** row there shows how many arrow objects ViceCam has.

**The arrows or the road band never show up, even with a route.**
They need VISE 0.7.0 or newer, which can spawn objects from scripts. Open **Page Up > Debug** and look at the **Objects** row. If it says "spawning off", check `vise.log` for a line that starts with `vicecam:` and include it in your report.

**The camera sways like crazy.**
That's the **Drunk cam**. Turn it off under **Camera**, or bring the intensity down.

**Look around centers too soon, or never comes back.**
Open **Camera > Auto-center** and match **Keyboard vehicle controls > Vehicle camera auto-center**. Console is vanilla. Off keeps the look. 1.5 s waits 1.5 seconds after you let go.

**The camera goes into a wall or loses the car.**
Open **Page Up > Debug** right where it happens and take a screenshot. The **Collision** row says what stopped the camera and whether ViceCam thinks the car is in view. If bushes keep pulling the camera in, try **Probes see foliage** off on that page and tell us whether walls still stop it.

**Nitro does nothing to the camera.**
Check **Effects > Nitro effects** and make sure **Effects strength** isn't at 0. Then open **Debug** while you boost. The **Motion** row should say "nitro on". If it stays off, take a screenshot of that page and include it in your report.

**Is there motion blur or a scenery warp?**
No. GTA VI 1.0.2.1 doesn't draw blur on a script camera, and it has no warp effect a script can play. ViceCam's overlay draws on top of the picture, so it can't smear the scenery either.

**The effects are too much (or not enough).**
Move **Effects > Effects strength**. It scales everything at once, and saving the preset keeps it.

**Pressing arrow keys in the menu also does things in the game.**
Open the menu and try the arrows and the D-pad. Those presses belong in the menu now. If the phone, headlights or markers still open, say which key did it.

**Something else looks wrong.**
Open **Page Up > Debug**, take a screenshot and include it with your report. It shows exactly what ViceCam sees at that moment.

---

## Credits

- [VISE](https://github.com/letilav0/VISE) by letilav0 and contributors, which ViceCam runs on.
- [VODKA](https://github.com/skuza-oss/vodka) by skuza.

Want to build on ViceCam? See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

ViceCam is a fan-made mod for single-player use. It isn't affiliated with or endorsed by Rockstar Games, Take-Two Interactive or any vehicle manufacturer. "Coil" is the in-game brand name.

<!-- portwatch-verify-chy5ifkoglfp -->
