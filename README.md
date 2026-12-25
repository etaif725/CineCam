<p align="center">
  <img src="docs/screenshots/readme/header-xmas.jpg" alt="CineCam logo with a Santa hat over palm trees strung with holiday lights" width="100%">
</p>

<h1 align="center">CineCam 2.1.1</h1>

<p align="center"><b>Take full control of your car camera in GTA VI.</b></p>

Drone shot, low chase cam or a wide street view. Put the camera exactly where you want it, swing it around with your controller, and drive with neon turn arrows and your route laid right on the street/water.

CineCam starts on **Cinematic chase**, a low long-lensed view. It turns on when you get in a vehicle. From there, every part of the shot is yours.

![CineCam gameplay](docs/screenshots/CineCam-demo.webp)

**Works with** VISE 0.9.8, on GTA VI 1.0.2.1. Story mode only.

<p align="center"><a href="https://github.com/etaif725/CineCam/releases/latest"><b>Download CineCam 2.1.1</b></a></p>

[What's new](#whats-new-in-211) · [Gameplay](#gameplay) · [Install](#install) · [Controls](#controls) · [Presets](#presets) · [Settings](#settings) · [FAQ](#faq) · [Changelog](CHANGELOG.md)

---

## What's new in 2.1.1

CineCam 2.1.1 is ready for VISE 0.9.8.

The installer looks for VISE. It asks language, input, start mode and camera. Controller is the default. Setup then shares those answers and the choices you made. CineCam collects no telemetry, hardware info, or IDs. Those shares are for analytics and for understanding the community, usage, and player feedback. The data is anonymous and goes only to HungryBamba, the official developer.

If a ride goes wrong, open More, then Debug. Press Record session, then Stop recording, then Send report. CineCam sends that recording while you stay in the game. Reports stay in English, whichever language the mod is using. The steps are on the [Report a bug](https://etaif725.github.io/cinecam-site/report.html) page.

New to mods? Open [START HERE.txt](START%20HERE.txt).

## What's new in 2.1.0

CineCam 2.1.0 is ready for VISE 0.9.8.

New animation engine, updated for VISE 0.9.x, with many bug fixes and quality of life changes. Cinematic chase now moves like a camera car.

Pure vanilla control for player input. CineCam doesn't alter your experience. Steering, gas, reverse, look, Focus, streaming and LOD stay with the game. CineCam owns the camera shot, lens collision and camera animations. Flying drone, Dynamic drone and Chopper chase keep CineCam's own shot, because those three are specific experiences.

Open Settings → Camera → Cinematic. Set Cinematic Vehicle Crash Frequency to 0. Set Idle Camera to Off. CineCam already covers both of those shots.

Pop-ins stay with the game. CineCam now leaves world streaming, the car LOD, focus, the HD area and the streaming frustum to the game. It writes the camera pose and lens.

CineCam is a controller-first console driving camera. Mouse and keyboard stay simulated either way. MKB support may be lacking for the time being. Better MKB support is planned for the future.

**Preset fixes**

- **Cinematic chase, Coil V15, Street chase, Low and tight, Rider close, Rider far, Scooter and saved user presets** keep your CineCam shot in reverse. With a controller, Reverse flip swings that shot around to the front, and gas brings it home. A mouse keeps its own angle. A bounce, a spin or a downhill roll leaves the chase shot where it is. Look-behind works from R3 or your own key, and letting go gives back the angle you had.
- **Street chase** rises before a short bridge or ramp so the road ahead stays in view. After a slight drop it eases back to the preset height.
- **Rider close, Rider far and Scooter** keep the rider framed through reverse, RS look-behind, hills and two-wheel follow.
- **Flying drone** keeps CineCam's own shot. Reverse, burnout, a 360 and look-around leave that shot alone. The drone still ducks under decks and slides out of a tree canopy.
- **Dynamic drone** keeps that same flight shot, with the live distance, height, lens and wander. Reverse, burnout and a 360 leave that shot alone.
- **Chopper chase** keeps CineCam's own shot. It sits on the right of the car at 85 to 115 ft. A building on that side cuts to the mirrored left side, then back when the right is clear. If both sides are blocked it zooms toward the car, then eases back. In a crash it stays put and zooms in with a slight tilt, in slow motion. Under a bridge or through a tunnel the heli holds elevation and stand-off.
- **Saved user presets** follow the same reverse rule as the chase looks. Reverse flip Off still leaves reverse to the game camera.

F2 still opens the menu when VISE is in frame-gen safe mode. LS+RS Focus and highlights keep the CineCam shot.

After a VISE update, rerun the installer if CineCam does not start. Your settings stay put.

## What's new in 2.0

Merry Christmas to all! 2.0 is a full overhaul, and the biggest update CineCam has had. If you're on ViceCam 1.3 or older, update. The installer replaces the old scripts in place and keeps your settings, so there's nothing to lose.

![CineCam 2.0 holiday update: Chopper chase, Flying drone and automatic vehicle framing on a rainy Vice City boulevard lit for Christmas](docs/screenshots/readme/christmas.jpg)

- **A new menu.** F2 opens on the Camera tab for the vehicle you're in, and every change moves the shot live. Camera, Navigation, Presets and More replace the old pages. On MKB you get a pointer that clicks, drags sliders and types preset names. In-game input stays frozen while it's open.
- **Three overlay themes.** Christmas is the default for the holidays. **New Year 2027** has gold fireworks. **CineCam** is the year-round look. Switch under **More > Overlay theme**.
- **Four new presets.** [Flying drone, Dynamic drone, Chopper chase and Scooter](#presets) bring the built-in list to ten. High drone and Arcade racer are retired.
- **Body framing.** CineCam reads the vehicle's body from the VISE catalog and measures its box, so one look frames a compact, a pickup and a yacht the same way. Bikes, electric scooters and fast boats come up on their own look.
- **New mechanics.** The [override preset](#override-preset) on Home, a Side slider, MKB input mode, Pin this vehicle and per-family burnout zooms.
- **Performance.** Every shot leaves world streaming, LOD, focus and the HD area to the game. CineCam only writes the camera pose and lens.
- **Knows when to stand down.** Garages, car shops, mod shops, passenger seats, truck beds and gunner seats run vanilla, including choppers, planes and boats. **More > Camera extras > CineCam as passenger** turns the driving camera on in those seats too. Story missions keep CineCam while you drive. A story mission vehicle fight hands the sequence to the game.
- **A long list of fixes.** Bridges, tunnels, hills, reverse and motorcycles all got reworked. Right-stick look feels closer to vanilla, and Focus leaves the shot where it is. The [changelog](CHANGELOG.md) has every one.

ViceCam is now **CineCam**. The scripts install as `cinecam.luau` and `lib\cinecam_*.luau`. The installer removes the old `vicecam` files and carries your settings over. Page Up and Page Down move to **F2** and **F3** unless you rebound them.

---

## Gameplay

**Street chase**

https://github.com/user-attachments/assets/b5c7d0d9-4c44-4a65-80ab-c05068c5dcc1

**Rider far**

https://github.com/user-attachments/assets/4487954b-c831-4a9c-976f-75790e594d17

**Rider close**

https://github.com/user-attachments/assets/fc9d7db2-bef7-477b-a15f-8a690d2c1d07

**Boat**

https://github.com/user-attachments/assets/ec66901f-f8ba-4086-8581-40ec23c5b8cf

**Chopper chase**

https://github.com/user-attachments/assets/dff8c789-96f5-47e4-aa46-85d9751e8784

**Dynamic drone, car**

https://github.com/user-attachments/assets/35c88065-a5b9-4902-b490-7b3cbc43aabf

**Dynamic drone, motorcycle**

https://github.com/user-attachments/assets/afbdbad9-deea-49d4-9496-5ef5a6b0ce2c

**Menu**

https://github.com/user-attachments/assets/ed70d04c-8ffb-4978-a184-fd19b3c596d3

---

## Features

### The shot is yours

<p align="center">
  <img src="docs/screenshots/readme/framing.jpg" alt="Automatic framing keeps a pickup in the same place in the shot as a sports car" width="49%">
  <img src="docs/screenshots/readme/reverse-flip.jpg" alt="The reverse shot while the car backs up" width="49%">
</p>

- **Place it anywhere.** Slide the camera from 4 ft behind you out to 66 ft, down to the bars or up to 30 ft high, and left or right of the ride. Pitch, field of view and how tightly it follows are live sliders, and every change glides into place.
- **Presets.** Ten built-in looks to start from, including two **Rider** views for motorcycles, a **Scooter** view for electric scooters, and flight views that move with speed and turns, plus ten slots for your own. The look you pick stays on cars. Motorcycles come up on Rider far. Electric scooters come up on Scooter. Motorboats, speedboats and jet skis come up on Rider close. CineCam then fits that shot to the vehicle you are in, so a bike sits closer, a compact tucks in, and a truck or yacht keeps the same place in the frame.
- **Look around.** Move the mouse or the stick and the shot follows the gameplay camera. The hidden camera also moves on a crash, a turn, or a brake, and that motion stays out of the shot. Mouse and stick look stay with the game, including on MKB without a right-click gate. **More > Input > Input mode** still picks Controller or MKB for the menu. Flying drone, Dynamic drone and Chopper chase keep CineCam's own shot for every input type. On MKB you can look back while driving forward, and the shot stays where the mouse left it. CineCam recenters on MKB only after the mouse has been still for more than 1.5 s, and only when the game camera has already returned. With the game's Vehicle camera auto-center Off, MKB never recenters. Hills lift and drop the camera with the road. A continuous climb keeps the usual height. Before a short bridge or ramp the chase camera rises so the road ahead stays in view. After a slight drop it eases back down to the preset height. The camera rises as the slope eases, so you can see over the crest.
- **Reverse.** Chase, rider, scooter and saved presets hand the screen to the game camera while you hold the brake and back up. The game turns toward the back of the car as it rolls, then comes home when you press gas. A crash bounce or a roll downhill leaves the chase shot where it is. Flying drone, Dynamic drone and Chopper chase keep CineCam's own shot.
- **Look behind.** On any preset and every vehicle, hold the right stick click. The rear view is there immediately, forward or backward, and height, distance, pitch and FOV stay the same. You can still look left, right, up and down. Let go and you are back behind the ride, even if the hidden gameplay camera stays on the rear heading. Automatic reverse waits until RS is released.
- **Any ride.** Car, bike, scooter or yacht, from the driver seat. CineCam reads the VISE vehicle list by body, so a boat stays a boat even when the game class is wrong. Every preset works on every measured car out of the box. Big vehicles get framed from outside, small rides sit closer, Height raises the camera, Pitch tilts the lens, and the camera slides in front of walls and low ceilings so it never ends up inside them. Traffic you weave past, a near miss and a car-to-car scrape don't knock it around or pop the model.
- **Bridges, walls and hills.** Chase shots duck under real bridges and overpasses, slide in front of walls, and lift over a crest so you can see the road beyond. A short bridge the car drives over is a climb, so the camera rises instead of dropping to the floor. A wall pulls the chase camera in over a few frames. Chopper chase sits on the right of the car and holds that elevation while the car runs under a bridge or through a tunnel. When a building blocks that side, it cuts to the mirrored left side, then cuts back when the right is clear. If both sides are blocked it zooms toward the car, then eases back to its height. In a crash it stays put and zooms in with a slight tilt, in slow motion. Nearby traffic stays solid, as in the game.

<p align="center">
  <img src="docs/screenshots/readme/bridge.jpg" alt="The chase camera dropping under a bridge deck" width="32%">
  <img src="docs/screenshots/readme/clearance.jpg" alt="The camera pulled in clear of a wall behind the car" width="32%">
  <img src="docs/screenshots/readme/crest.jpg" alt="The camera rising over a hill crest" width="32%">
</p>

- **Steady while you drive.** The camera stays in the world behind the car, so the picture stays clean at speed, in drifts and in hard corners. Motorcycles, scooters and bicycles keep a straighter yaw, so lean and small left or right corrections stay on the vehicle. While CineCam is on screen it keeps the lens outside the body and the near plane. Every shot leaves world streaming and the car LOD to the game.

### Turn arrows that live in the street

<p align="center">
  <img src="docs/screenshots/readme/waypoint.jpg" alt="Light blue waypoint route laid on the road" width="49%">
  <img src="docs/screenshots/readme/mission-turn.jpg" alt="Pink mission arrows at the next turn" width="49%">
  <img src="docs/screenshots/readme/road-line.jpg" alt="The road band following the GPS route down a boulevard" width="49%">
  <img src="docs/screenshots/readme/water-route.jpg" alt="The route band sitting just above the water behind a boat" width="49%">
</p>

Follow the blue trail on the asphalt. At the next intersection, a pulse sweeps across the raised arrows in the direction you need to turn.

- **Neon arrows.** Choose 1 to 4 pairs of chevrons. At a U-turn, they curve up and over to show which way to double back.
- **Planted on the road.** The row stands just past the corner, where your road meets the next one. Once it's there it stays put, like a real sign. Looking around or a wobbly GPS never moves it.
- **Above the traffic, under the bridges.** They float clear of car roofs and drop down to fit under an overpass. If there's no room, that turn skips them.
- **Road band.** Your whole route laid on the asphalt in the route color, the way the newest driving displays show it. Cars drive over it and cover it. On water it sits just above the surface. Use it with the arrows or on its own.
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
- **Burnout cam.** On any preset, hold gas and brake together for half a second. The camera drops low beside the rear tires so you see the smoke, then eases back when you let go. Cars keep that original close shot. Motorcycles, bicycles, quads and carts use a closer tire shot that matches the smaller body. Auto still puts SUVs, vans and pickups on Mid, and trucks and buses on Far. More can change the shot for one family, and those choices save with your settings. The 360 shot uses the same family choice.

<p align="center">
  <img src="docs/screenshots/readme/nitro.jpg" alt="Nitro with the lens punched wide and speed lines" width="49%">
  <img src="docs/screenshots/readme/burnout.jpg" alt="Burnout cam low beside the rear tire in the smoke" width="49%">
  <img src="docs/screenshots/readme/drift.jpg" alt="Drift cam watching the slide from the side" width="49%">
  <img src="docs/screenshots/readme/spin-360.jpg" alt="The high diagonal 360 shot over a spinning car" width="49%">
</p>

### It knows when to step aside

<p align="center">
  <img src="docs/screenshots/readme/drive-by.jpg" alt="The game's drive-by view taking over while aiming out the window" width="24%">
  <img src="docs/screenshots/readme/phone.jpg" alt="The phone view in a convertible" width="24%">
  <img src="docs/screenshots/readme/focus.jpg" alt="Focus mode using the game camera" width="24%">
  <img src="docs/screenshots/readme/shop.jpg" alt="A mod shop running on the vanilla camera" width="24%">
</p>

- **Drive-bys.** Aim out the window and the camera glides into the game's own drive-by view from the shot on screen. Stop shooting and CineCam slides back in the same way.
- **Phone.** Pull out your phone and the game's phone view takes over. Put it away and you're back in your shot.
- **Cutscenes.** Cutscenes, the game's in-engine scenes, mission camera shots and fades to black get the screen to themselves. CineCam drops its camera, the arrows, the road band and the speed effects on the first frame. About a second after the scene ends, it eases back in.
- **Quick Navigation.** Hold D-pad Down and the game camera comes back, so you can look at markers and set a destination. The cinematic camera hands off the same way.
- **Loadout.** Hold LB / Tab and the game camera comes back, so you can pick a weapon or item. A tap still holsters.
- **Focus.** Click both sticks together and the shot stays exactly where you had it. The same goes for a quick highlight. The right stick or the mouse still looks around. Click the right stick alone for a quick look behind.
- **Passenger seats and mission firefights.** CineCam runs when you're driving. Ride in a passenger seat, a truck bed, a rear-gunner seat, or a chopper, plane or boat passenger or gunner seat, and the game keeps its own camera. **More > Camera extras > CineCam as passenger** turns the driving camera on in those seats too. Story missions keep CineCam while you drive. In a story mission, shooting, aiming or a drive-by from the vehicle hands the whole sequence back to the game, and CineCam only returns after a few quiet seconds. Free-roam drive-bys still glide to the game camera and back.
- **Garages and mod shops.** Pull into a garage, a car shop or a mod shop and CineCam shuts off completely. The camera, the arrows and the speed effects all stand down, so the game runs those places as vanilla. Drive out and CineCam comes back. A tunnel you enter at road speed doesn't count as a garage. **More > Camera extras > Off in garages and shops** is on by default.

### Override preset

Pick one preset and force it on every vehicle. Bikes, scooters and boats stop switching to their own Rider or Scooter looks while it's on. Press **Home** on the keyboard to switch it on and off. Pick the forced preset under **Presets > Forced preset**. If you haven't picked one yet, the first press locks in the preset you're using.

### Drunk cam

For the GTA IV crowd. The camera sways and tilts like you had one too many. Dial in the intensity and the sway speed, or turn it off. It only kicks in on cars and bikes, so boats and aircraft stay steady.

<p align="center">
  <img src="docs/screenshots/readme/drunk-cam.jpg" alt="Drunk cam tilting the shot down a neon street" width="70%">
</p>

### Two ways to tweak it

- A clean in-game menu on **F2**, with Camera, Navigation, Presets and More. It comes in three themes: Christmas (the default this season), New Year 2027 and CineCam. **More > About** lists the credits and the disclaimer.
- The same settings inside **VISE Menu**, under **Extensions & Custom Menus**.
- Feet or meters, custom colors and rebindable keys for keyboard, mouse or controller. Everything saves on its own.
- **Save settings** pins your whole setup. Every time the game starts, CineCam comes up exactly like that.
- Full controller support in the menu: D-pad or either stick.


---

## Install

New to mods? Open [START HERE.txt](START%20HERE.txt). That page is the short install.

1. Install [VISE 0.9.8](https://github.com/letilav0/VISE/releases/tag/v0.9.8). Download **`VISE-Runner-Bundle-0.9.8-windows-x64.zip`**, extract it, and double-click **`Install-VISE.cmd`**. Leave scripts turned on.
2. Download **`CineCam-2.1.1.zip`** from the [latest release](https://github.com/etaif725/CineCam/releases/latest) and extract it anywhere.
3. Double-click **`Install CineCam.cmd`**. Pick a language and answer the setup questions. Controller is the default. The installer looks for VISE on this PC and shows the folder it found. Choose another folder, or drag the VISE `scripts` folder into the window, if that path is wrong. Setup shares the installer answers and the choices you made. CineCam collects no telemetry, hardware info, or IDs. Those shares are for analytics and for understanding the community, usage, and player feedback. The data is anonymous and goes only to HungryBamba. If a ride goes wrong, open More, then Debug. Press Record session, then Stop recording, then Send report. CineCam sends it while you stay in the game. The steps are on the [Report a bug](https://etaif725.github.io/cinecam-site/report.html) page.
4. Start story mode and get in a car. CineCam turns on by itself.

Mouse look: set the game's **Vehicle camera auto-center** to Off. In CineCam, press F2, open **More → Input → Input mode** and choose MKB. Close the menu and move the mouse.

CineCam is a controller-first console driving camera. Mouse and keyboard stay simulated either way. MKB support may be lacking for the time being. Better MKB support is planned for the future.

**Installer cannot find the scripts folder?** Drag the VISE `scripts` folder into the installer window, or choose that folder. Or point the installer at that folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Target "D:\VISE\scripts"
```

**Updating.** Run the installer again. A ViceCam 1.3.0 or older install is replaced, the old `vicecam` scripts are removed, and leftover ViceCam menu art is removed. Your settings and custom presets stay. It even works while the game is running.

**Uninstalling.** Delete `cinecam.luau`, the `lib\cinecam_*.luau` files, the `cinecam_fonts` folder and the `cinecam_ui` folder from your VISE `scripts` folder. Also delete `scripts\.data\cinecam_send` and the Startup shortcut `CineCam report helper.vbs`. Your settings live in `scripts\.data\cinecam.json`.

---

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| CineCam on or off (in a vehicle) | **F3** | |
| Open or close the menu | **F2** | |
| Look around | Move the mouse. The shot follows the game camera | Right stick. The shot follows the game camera |
| Input mode | **More > Input > Input mode**: MKB | Controller |
| Focus | | Click LS + RS (L3 + R3) together. The camera stays where it is |
| Look behind | | Hold right stick click |
| Loadout | Hold Tab | Hold LB / L1 |
| Override preset on or off | **Home** | |
| Move through the menu | Up / Down. MKB also moves the mouse pointer | D-pad, left stick or right stick up / down |
| Change a value | Left / Right. MKB can click the arrows or drag a slider | D-pad, left stick or right stick left / right |
| Select or open | Enter. MKB can left click | A |
| Back | Backspace. MKB can right click | B |
| Close | Esc | |
| Type a preset name or hex color | Keyboard | Enter keeps the suggested name |

F2, F3 and the aim key can be changed under **More > Hotkeys**. Any keyboard key, mouse button or controller button works. Home for the override preset can be rebound to another keyboard key.

Hold a stick to keep scrolling, and push it all the way to go faster. While the menu is open, every in-game control stays frozen. The arrows, D-pad and sticks drive the menu. The mouse pointer appears only when **Input mode** is **MKB**.

CineCam is a controller-first console driving camera. Mouse and keyboard stay simulated either way. MKB support may be lacking for the time being. Better MKB support is planned for the future.

Prefer it on all the time? Set **More > Camera extras > Mode** to **Auto** and CineCam turns on every time you get in a vehicle.

### Save your setup

F2 opens Camera for the vehicle you are in. Left and Right, or the mouse, change the preset or a slider live. **Save preset** asks for a name, then stores the current camera, effects, combat and setup rows as a user preset. Enter keeps the suggested Custom name. **Save settings** keeps that one live look, Input mode, Auto-center, the overlay theme and the per-family burnout zooms.

- **Load saved settings on start** switches that on or off. Off, CineCam starts where you left off.
- **Load saved settings now** takes you back to your save at any time.
- **Delete saved settings** forgets it.

The same options are in VISE Menu under **CineCam: Saved settings**.

---

## Presets

Pick one on the **Camera** tab or on **Presets**. The chosen look stays on cars. Motorcycles come up on **Rider far**. Electric scooters come up on **Scooter**. Motorboats, speedboats and jet skis come up on **Rider close**. Every vehicle you get into loads its class default. A preset you pick on a bike, scooter or boat lasts for that ride, and a preset you pick on a car becomes your global look. CineCam then fits that look to the measured car. The Distance, Height, Pitch and FOV sliders still show the preset values. Height moves the camera up and down. Pitch tilts the lens.

| Preset | The feel | Distance | Height | FOV | Effects |
| --- | --- | --- | --- | --- | --- |
| Coil V15 | The signature drone view, high and smooth | 30 ft | 18 ft | 62 | 0.7x |
| Street chase | Tight behind the car, wide lens, lots of speed. On a motorcycle that same 13 ft, 6 ft, -13 deg and 80 degree look stays | 13 ft | 6 ft | 80 | 1.0x |
| **Rider close** | Close look for motorcycles, bicycles, motorboats, speedboats and jet skis. Just over the shoulder, 0.2 ft left of the bike, pitched down 10 degrees, with a 45 degree lens and a quick follow (8.0). The span scales with the measured bike. Behind the stern on a boat | 9 ft | 4 ft | 45 | 1.0x |
| **Rider far** | Default look for motorcycles, petrol scooters and bicycles. Low and level, well back, with a 55 degree lens and a quick follow (8.0), so the whole bike and the road ahead stay in frame. The lens trails the path through a left-right steer or a turn, then comes round | 18 ft | 4.5 ft | 55 | 1.0x |
| **Scooter** | Default look for the Shift-E FAN-E and Maibatsu Boomazoom. Eye-level at the helmet, close enough to keep most of the deck in frame. The lens stays straighter while the scooter leans and corrects | 7 ft | 5 ft | 62 | 1.0x |
| **Cinematic chase** (default) | Low and long-lensed. It falls back on a launch, closes in under braking and turns into corners so the road stays in view. The full nitro show and the loosest drift cam | 25 ft | 6 ft | 50 | 1.5x |
| Flying drone | Low road follow, about a metre over the roof, with a little lift as speed rises. It stays under the band where signs, signal arms and most underpasses start, and never climbs past about 10 ft over the car. Looks down the lane ahead. Streaming focus stays on the car, so the world does not reload around the lens. Reverse, a 360, and burnout leave the shot alone. Street signs, lamps, poles and traffic lights do not duck the shot. Under a bridge or in a tunnel the drone keeps its own distance, lens and motion, and only drops as far as the deck forces. Look-ahead and the gap between spans grow with speed. Every preset passes under the deck. Hard turns, drifts and near misses keep the lens on the road ahead. Heading and lens yaw ease through a corner. In a tunnel it stays under the ceiling and keeps its own lens. A tree canopy slides the shot to the clearer side of the road, then back. CineCam keeps the shot. Look around stays off | 21 ft | 8 ft | 64 | 0.45x |
| Dynamic drone | Same road drone, with a live blend of distance, height, FOV, pitch and swivel. Slow cars mix toward Street chase. Cruise sits on Flying drone. Motorcycles mix Rider close, Rider far and a lower top view. The drone always drifts a little left and right and up and down. It pulls back as it climbs, comes in as it drops, and the lens opens as speed climbs. Time at speed animates the shot too. About 2.5 s over 54 mph climbs a little, pulls back and opens the lens. A long cruise pushes slowly in and out. A few seconds stopped or crawling comes in closer with a wider lens. Bridge, tunnel, sign and lamp rules match Flying drone. CineCam keeps the shot. Look around stays off | 21 ft | 8 ft | 64 | 0.45x |
| Chopper chase | News-heli stand-off at 100 ft on the right of the car. Height stays between 85 ft and 115 ft. Elevation and pitch stay put unless that band is crossed. A building on that side cuts to the mirrored left side, then back when the right is clear. If both sides are blocked the lens comes in toward the car, then eases back to its height. In a crash the heli stays put and zooms in with a slight tilt, in slow motion. A hard hit, a roll, or an engine that drops into yellow or red sets it off. Set Effects strength to zero to turn the slow motion off. Speed, turns and zoom keep the car in frame. Heading and lens yaw ease through a corner. A bridge or tunnel under the car leaves the heli at the same elevation and stand-off. Nearby traffic stays solid, as in the game. Reverse, a 360, and burnout leave the shot alone. CineCam keeps the shot. Look around stays off. A tree canopy slides the shot to the clearer side of the road, then back | 52 ft | 100 ft | 62 | 0.4x |
| Low and tight | Right on the bumper, snappy follow | 15 ft | 5 ft | 75 | 1.0x |

Built-in presets still set the camera look, **Effects strength** and **Drift freedom**. A user preset also stores the other effects, combat and setup rows.

**Make your own.** Set things up the way you like, then choose **Save preset** or **Save as new preset**. Type a name and press Enter. You get up to ten. **Save to** updates the one you're on, **Rename** changes its name, and **Delete** removes it. If you change something after loading a preset, the menu marks it "(modified)" so you know to save. Hex colors on **Navigation > Custom colors** take typed values such as FF69B4.

**Reset camera to Cinematic chase** takes you back to the default look any time. Your own presets stay.

| | | |
| :---: | :---: | :---: |
| ![Cinematic chase](docs/screenshots/readme/cinematic-chase.jpg)<br>**Cinematic chase** | ![Street chase](docs/screenshots/readme/street-chase.jpg)<br>**Street chase** | ![Low and tight](docs/screenshots/readme/low-tight.jpg)<br>**Low and tight** |
| ![Coil V15](docs/screenshots/readme/coil-v15.jpg)<br>**Coil V15** | ![Flying drone](docs/screenshots/readme/flying-drone.jpg)<br>**Flying drone** | ![Chopper chase](docs/screenshots/readme/chopper-chase.jpg)<br>**Chopper chase** |
| ![Rider close](docs/screenshots/readme/rider-close.jpg)<br>**Rider close** | ![Rider far](docs/screenshots/readme/rider-far.jpg)<br>**Rider far** | ![Scooter](docs/screenshots/readme/scooter.jpg)<br>**Scooter** |

![Rider close behind a jet ski](docs/screenshots/readme/jet-ski.jpg)


---

## Settings

Everything is in the F2 menu, and nearly everything is in VISE Menu too. Distances show in feet or meters, your choice.

<details>
<summary><b>Camera</b></summary>

| Setting | Default | Range | What it does |
| --- | --- | --- | --- |
| CineCam | On | On / Off | The camera itself |
| Mode | Auto | Hotkey / Auto | F3 to switch, or on every time you get in. Lives on More > Camera extras |
| Off in garages and shops | On | On / Off | On shuts CineCam off completely in garages, car shops and mod shops. Lives on More > Camera extras |
| CineCam as passenger | Off | On / Off | On runs CineCam in passenger, truck-bed, turret and gunner seats too, including choppers, planes and boats. Lives on More > Camera extras |
| Override preset | Off | On / Off | Forces the picked preset on every vehicle class. Home on the keyboard switches it. Lives on Presets |
| Forced preset | The preset on screen at the first press | Any built-in or custom preset | What the override loads. Lives on Presets |
| Preset | Cinematic chase | 10 built-in, 10 of your own | Loads a named look. Cars keep that preset. Motorcycles come up on Rider far. Electric scooters come up on Scooter. Motorboats, speedboats and jet skis come up on Rider close. Each measured vehicle frames that look |
| Overlay theme | Christmas | Christmas / New Year 2027 / CineCam | More switches the menu art and colors |
| Distance | 25 ft | 4 to 66 ft | How far behind the car |
| Height | 6 ft | about 1.3 to 30 ft, in 0.5 ft steps | How high above the car. Rider looks can sit down at the bars. Chopper chase uses 85 to 115 ft, default 100 ft. |
| Side | 0 ft | 7 ft left to 7 ft right, in 0.5 ft steps | Shifts the camera left or right of the ride. |
| Pitch | -6 deg | -45 to 18 deg | How steeply it looks down. Positive pitch looks up from a low shot |
| Field of view | 50 deg | 40 to 90 deg | Lens width |
| Drone auto-zoom | On | On / Off | More > Camera extras. Flying drone and Dynamic drone zoom with the road and the car speed. Off holds the preset lens |
| Drone zoom in | 48 deg | 40 to 90 deg | Tightest lens the drone may use. Lower FOV is more zoomed in |
| Drone zoom out | 82 deg | 40 to 90 deg | Widest lens the drone may use. Higher FOV is more zoomed out |
| Smoothing | 2.5 | 1 to 12 | How quickly it swings with the car. Higher is snappier |
| Reverse flip | On | On / Off | With a controller, backing up swings the chase shot to the front. A mouse keeps its own angle. Flying drone, Dynamic drone and Chopper chase keep their own shot |
| Input mode | Controller | Controller / MKB | Lives on More > Input. Controller uses the menu with the pad. MKB shows the mouse pointer. Look stays with the game in both modes |
| Look around | On | On / Off | Move the mouse or the stick and the shot follows the gameplay camera. A crash or a turn leaves that look alone. Auto-center stays the game's. Flying drone, Dynamic drone and Chopper chase keep CineCam's own shot. On MKB the mouse can look back while driving forward |
| Auto-center | Console | Console / Off / 1.5 s | The shot follows the game camera. Set the game's Vehicle camera auto-center for the return. MKB saves this row as Off. With that game row Off, MKB never recenters. A game return on MKB waits until the mouse has been still for more than 1.5 s |
| Close / Mid / Far family zoom | Close / Mid / Far | Close / Mid / Far | Auto still puts each vehicle on the right family. More can change the shot for one family. Those choices save with user settings |
| Camera collision | On | On / Off | Keeps the camera out of walls, hulls and low ceilings, with your car in the shot. A wall pulls the lens in over a few frames. Passing cars, trees, near misses and car-to-car hits do not pull it in or pop the model. It rises over the car when there's no room behind. At high speed those moves ease in more slowly. Chopper chase cuts to the other side of the car when a building blocks the view, with this on or off, and zooms in only when both sides are blocked |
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
| Return delay | 0.8 s | 0.3 to 3 s | How long after the last shot CineCam comes back |
| Aim intent key | Right Mouse | Any key, or off | Starts the handoff the moment you aim |
| Units | Feet | Feet / Meters | For every distance in the menus |
| Open menu | F2 | Any key | |
| Toggle CineCam | F3 | Any key | |

</details>

**In VISE Menu,** press **F4** or **Insert**, then open **Extensions & Custom Menus**. You'll find **CineCam: Camera**, **CineCam: Effects**, **CineCam: Arrows**, **CineCam: Combat & Keys**, **CineCam: Saved settings** and **CineCam: About**. Number settings appear as **-** and **+** rows. Changing a key opens the CineCam menu for you.


---

## FAQ

**F3 does nothing.**
You need to be in a vehicle. Check that **Camera enabled** is on. If the menu won't open either, CineCam isn't loading. Make sure VISE 0.9.8 is installed and scripts are on, then look for `cinecam: ready` in `vise.log` beside VISE. F2 still draws the menu when `vise.log` says VISE skipped the overlay for frame generation.

**I don't see any arrows.**
Turn arrows start off. Turn them on under **Arrows > Turn arrows**. Then set a waypoint on the map or start a mission, and drive toward it. Arrows show up within the **Appear within** distance of a turn and disappear before you take it. Each turn shows them once.

**Arrows show through buildings.**
They shouldn't anymore. The arrows and the road band are real objects in the game now, so anything in front of them covers them. If you still see it, take a screenshot of the **Debug** page and include it in your report. The **Objects** row there shows how many arrow objects CineCam has.

**The arrows or the road band never show up, even with a route.**
They need VISE 0.9.8, which can spawn objects from scripts. Open **F2 > More > Debug** and look at the **Objects** row. If it says "spawning off", check `vise.log` for a line that starts with `cinecam:` and include it in your report.

**The camera sways like crazy.**
That's the **Drunk cam**. Turn it off under **More > Camera extras**, or bring the intensity down.

**The mouse does not swing the camera.**
Close the menu first. While F2 is open, driving and look stay frozen. Then move the mouse or the right stick with **Look around** on. The shot follows the gameplay camera. Mouse and keyboard stay with the game, and vise-mnk stays in standby until you turn **Enable PC Mouse & Keyboard** on. If you do turn vise-mnk on, lock mouse look from that same VISE page. **F2** opens the CineCam menu, and vise-mnk also uses F2 for Mouse Look Lock. After you look around, **F2 > More > Debug** shows `look game` while the gameplay camera is moving, or `look held` if that camera stayed still. Debug also shows `input mkb` or `input controller`, and the pad backend when VISE reports one.

**The controller does nothing, or Focus never lets go.**
VISE `game_input_fallback` is `auto`, `on`, or `off` in `vise.ini`. DualSense needs `auto` or `on` when SDL3 and XInput see no pad. `off` is for JF `native_input.dll`. CineCam does not write `vise.ini`. The shot stays put even if those clicks stay reported down. **F2 > More > Debug** shows the pad backend on the camera row.

**The mouse feels sluggish while CineCam is on.**
CineCam changes the camera shot only. With F2 closed it leaves VISE mouse capture alone, keeps look enabled, and follows the same mouse the game already applied. Closing F2 gives look back on that tick. If the mouse still feels like a stick, check whether vise-mnk is on.

**Mouse look snaps back while I hold gas or reverse.**
That return is the game camera. Set the game's **Vehicle camera auto-center** to **Off** if you want the look to stay where you put it. The usual default for that row is Console.

**Look around centers too soon, or never comes back.**
The return belongs to the game camera. Set the game's **Vehicle camera auto-center**. Off keeps the look. On MKB, set that game row to Off. The mouse can look back while driving forward, and CineCam does not recenter. If the game camera does return, MKB waits until the mouse has been still for more than 1.5 s.

**The camera goes into a wall or loses the car.**
Open **F2 > More > Debug** right where it happens and take a screenshot. The **Collision** row says what stopped the camera and whether CineCam thinks the car is in view. Trees, bushes and leaves stay out of the probes. If a wall stops counting, try **Probes see foliage** on that page and tell us whether the camera still clears the wall.

**Nitro does nothing to the camera.**
Check **Effects > Nitro effects** and make sure **Effects strength** isn't at 0. Then open **Debug** while you boost. The **Motion** row should say "nitro on". If it stays off, take a screenshot of that page and include it in your report.

**Is there motion blur or a scenery warp?**
No. GTA VI 1.0.2.1 doesn't draw blur on a script camera, and it has no warp effect a script can play. CineCam's overlay draws on top of the picture, so it can't smear the scenery either.

**The effects are too much (or not enough).**
Move **Effects > Effects strength**. It scales everything at once, and saving the preset keeps it.

**Pressing arrow keys in the menu also does things in the game.**
Open the menu and try the arrows, the D-pad, gas and brake. Those presses belong in the menu now. If the phone, headlights, markers or the car still respond, say which key did it.

**Something else looks wrong.**
Open **F2 > More > Debug**, take a screenshot and include it with your report. It shows exactly what CineCam sees at that moment.

---

## Credits

- CineCam by HungryBamba ([@etaif725](https://github.com/etaif725)).
- [VISE](https://github.com/letilav0/VISE) by letilav0 and contributors, which CineCam runs on.

Want to build on CineCam? See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

ViceCam was created by PEVsufferer. CineCam is a separate mod that is not aimed for the same functions nor written in the same coding language.

<p align="center"><b>Happy holidays from CineCam.</b> New Year 2027 is one theme switch away under <b>More > Overlay theme</b>.</p>

CineCam is a fan-made mod for single-player use. It isn't affiliated with or endorsed by Rockstar Games, Take-Two Interactive or any vehicle manufacturer. "Coil" is the in-game brand name.

<!-- portwatch-verify-chy5ifkoglfp -->
