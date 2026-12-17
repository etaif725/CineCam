# ViceCam

**Take full control of your car camera in GTA VI.**

Drone shot, low chase cam or a wide street view. Put the camera exactly where you want it, swing it around with your mouse, and drive with glowing 3D turn arrows that sit right in the street.

ViceCam starts on **Coil V15**, a drone view inspired by the newest in-car driving displays. Press Page Down and you're in. From there, every part of the shot is yours.

<!-- SCREENSHOT: hero shot. The ViceCam view behind the car, pink chevrons at a turn ahead.
![ViceCam in action](docs/screenshots/hero.jpg)
-->


**Works with** VODKA 0.7.x and VISE 0.7.0 or newer, on GTA VI 1.0.2.1. Story mode only.

[Install](#install) · [Controls](#controls) · [Presets](#presets) · [Settings](#settings) · [FAQ](#faq) · [Changelog](CHANGELOG.md)

---

## Features

### The shot is yours

- **Place it anywhere.** Slide the camera from 10 ft behind you out to 66 ft, and up to 30 ft high. Pitch, field of view and how tightly it follows are live sliders, and every change glides into place.
- **Presets.** Eight built-in looks to start from, including two **Rider** views for motorcycles, plus ten slots for your own. Switch while you drive. The preset you used last is the one you get next time you play.
- **Look around.** Swing the camera around the car with the mouse or right stick. Let go and it drifts back behind you, like the vanilla camera.
- **Reverse flip.** Back up and the camera glides around to the front.
- **Any seat, any ride.** Driver or passenger, car or yacht. Big vehicles get framed from outside, and the camera slides in front of walls and low ceilings so it never ends up inside them.

### Turn arrows that live in the street

- **3D chevrons** appear on the far side of your next turn, with a soft pulse that sweeps toward the exit.
- **Pink on missions, light blue for your waypoint.** Or any color you like.
- **They belong to the world.** Buildings, pillars and passing cars cover them the way a real object would be covered.
- **Once per turn.** The arrows appear once and stay locked in place. They fade out before you start turning and never repeat, even on a loop ramp.
- **Your timing.** Choose how far ahead they appear, how long the fade takes, and how close to the turn they disappear.

### It knows when to step aside

- **Drive-bys.** Aim out the window and the camera eases into the game's own drive-by view. Stop shooting and ViceCam slides back in.
- **Phone.** Pull out your phone and the game's phone view takes over. Put it away and you're back in your shot.
- **Focus mode.** Dead Eye leaves your shot exactly as it is. It won't cut into a drive-by either.

### Drunk cam

For the GTA IV crowd. Turn it on and the camera sways and tilts like you had one too many. Dial in the intensity and the sway speed. It only kicks in on cars and bikes, so boats and aircraft stay steady.

### Two ways to tweak it

- A clean in-game menu on **Page Up**, styled to match VISE Menu, with a short tip on every row.
- The same settings inside **VISE Menu**, under **Extensions & Custom Menus**.
- Feet or meters, custom colors and rebindable keys for keyboard, mouse or controller. Everything saves on its own.

<!-- SCREENSHOT: the Page Up menu open on the Camera page.
![The ViceCam menu](docs/screenshots/menu.jpg)
-->


---

## Install

1. In the **VODKA launcher**, open **Mods > VISE**. Install VISE (0.7.0 or newer) and make sure **vise-luau.asi** is enabled.
2. Download `ViceCam-x.y.z.zip` from the [latest release](../../releases/latest) and extract it anywhere.
3. Double-click **`Install ViceCam.cmd`**.
4. Start the game, get in a car and press **Page Down**.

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
| Move through the menu | Up / Down | D-pad up / down |
| Change a value | Left / Right | D-pad left / right |
| Select or open | Enter | A |
| Back | Backspace | B |

Page Down, Page Up and the aim key can all be changed under **Hotkeys**. Any keyboard key, mouse button or controller button works.

Prefer it on all the time? Set **Camera > Mode** to **Auto** and ViceCam turns on every time you get in a vehicle.

---

## Presets

Pick one under **Camera > Presets**, then tweak it until it feels right.

| Preset | The feel | Distance | Height | FOV |
| --- | --- | --- | --- | --- |
| **Coil V15** (default) | The signature drone view, high and smooth | 30 ft | 18 ft | 62 |
| Street chase | Tight behind the car, wide lens, lots of speed | 13 ft | 6 ft | 80 |
| **Rider close** | For motorcycles. Right over the helmet, the rider fills the frame | 10 ft | 5 ft | 60 |
| **Rider far** | For motorcycles. A step back, so you see the bike lean and the road ahead | 18 ft | 7 ft | 60 |
| Cinematic chase | Low and calm, like a film crew car | 20 ft | 8 ft | 55 |
| High drone | Big overview for busy streets | 39 ft | 30 ft | 70 |
| Arcade racer | Classic racing game framing | 23 ft | 10 ft | 80 |
| Low and tight | Right on the bumper, snappy follow | 15 ft | 5 ft | 75 |

**Make your own.** Set things up the way you like, then choose **Save as new preset**. You get up to ten. **Save to** updates the one you're on, and **Delete** removes it. If you change something after loading a preset, the menu marks it "(modified)" so you know to save.

**Reset camera to Coil V15** takes you back to the default look any time. Your own presets stay.

<!-- SCREENSHOT: the same street in two or three presets, side by side.
![Presets side by side](docs/screenshots/recipes.jpg)
-->


---

## Settings

Everything is in the Page Up menu, and nearly everything is in VISE Menu too. Distances show in feet or meters, your choice.

<details>
<summary><b>Camera</b></summary>

| Setting | Default | Range | What it does |
| --- | --- | --- | --- |
| ViceCam | On | On / Off | The camera itself |
| Mode | Hotkey | Hotkey / Auto | Page Down to switch, or on every time you get in |
| Preset | Coil V15 | 8 built-in, 10 of your own | Loads a saved look |
| Distance | 30 ft | 10 to 66 ft | How far behind the car |
| Height | 18 ft | 5 to 30 ft | How high above the car |
| Pitch | -18 deg | -45 to 0 deg | How steeply it looks down |
| Field of view | 62 deg | 40 to 90 deg | Lens width |
| Smoothing | 4.0 | 1 to 12 | How quickly it swings with the car. Higher is snappier |
| Reverse flip | On | On / Off | Glides to the front while you back up (never on boats) |
| Look around | On | On / Off | Mouse or right stick swings the camera |
| Camera collision | On | On / Off | Keeps the camera out of walls, hulls and low ceilings |
| Drunk cam | Off | On / Off | The woozy sway, cars and bikes only |
| Intensity | 1.0x | 0.1 to 2.0x | How hard it sways |
| Sway speed | 1.0x | 0.3 to 2.0x | How fast it drifts |

</details>

<details>
<summary><b>Arrows</b></summary>

| Setting | Default | Range | What it does |
| --- | --- | --- | --- |
| Turn arrows | On | On / Off | The 3D chevrons |
| Mission color | Barbie Pink | Presets or any RGB | Color on mission routes |
| Waypoint color | Light Blue | Presets or any RGB | Color for your own waypoint |
| Opacity | 72% | 20 to 100% | How see-through they are |
| Chevrons | 4 | 2 to 6 | How many in a row |
| Size | 1.00x | 0.5 to 2.0x | How big they are |
| Glow | 1.0 | 0 to 2 | The soft glow behind them |
| Appear within | 591 ft | 98 to 1640 ft | How far ahead they start to show |
| Fade length | 98 ft | 10 to 394 ft | How gradually they fade in and out |
| Hide closer than | 49 ft | Off to 197 ft | Where they're gone before the turn |
| Hide behind objects | On | On / Off | Buildings and cars cover them |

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

**In VISE Menu,** press **F4** or **Insert**, then open **Extensions & Custom Menus**. You'll find **ViceCam: Camera**, **ViceCam: Arrows** and **ViceCam: Combat & Keys**. Number settings appear as **-** and **+** rows. Changing a key opens the ViceCam menu for you.

<!-- SCREENSHOT: VISE Menu open on the ViceCam: Arrows page.
![ViceCam in VISE Menu](docs/screenshots/vise-menu.jpg)
-->


---

## FAQ

**Page Down does nothing.**
You need to be in a vehicle. Check that **Camera > ViceCam** is on. If the menu won't open either, ViceCam isn't loading. Make sure VISE is installed with **vise-luau.asi** enabled, then look for `vicecam: ready` in `vise.log` next to `vodka.exe`.

**I don't see any arrows.**
Set a waypoint on the map or start a mission, then drive toward it. Arrows show up within the **Appear within** distance of a turn and disappear before you take it. Each turn shows them once.

**Arrows show through buildings.**
Check that **Arrows > Hide behind objects** is on. If they still do, take a screenshot of the **Debug** page and include it in your report.

**The camera sways like crazy.**
That's the **Drunk cam**. Turn it off under **Camera**, or bring the intensity down.

**Pressing arrow keys in the menu also does things in the game.**
That's expected for now. The game reads those keys too.

**Something else looks wrong.**
Open **Page Up > Debug**, take a screenshot and include it with your report. It shows exactly what ViceCam sees at that moment.

---

## Credits

- [VISE](https://github.com/letilav0/VISE) by letilav0 and contributors, which ViceCam runs on.
- [VODKA](https://github.com/skuza-oss/vodka) by skuza.

Want to build on ViceCam? See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

ViceCam is a fan-made mod for single-player use. It isn't affiliated with or endorsed by Rockstar Games, Take-Two Interactive or any vehicle manufacturer. "Coil" is the in-game brand name.
