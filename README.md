<img src="docs/screenshots/readme/00-Cover.png" alt="CineCam chase view on a wet boulevard at sunset" width="100%">

gta6repo-claim-f8b1c7588f45cf

# CineCam 2.1.2

**[Download CineCam-2.1.2.zip](https://github.com/etaif725/CineCam/releases/download/v2.1.2/CineCam-2.1.2.zip)** · Windows · GTA VI 1.0.2.1 story mode · [VISE 0.9.8](https://github.com/letilav0/VISE/releases/tag/v0.9.8)

CineCam lets you put the driving camera where you want it. Ride low behind the bumper, watch a bike lean into a bend or follow a chase from above. Press **F2** to try a view while you drive. **F3** takes you back to the game camera.

[Install](#install) · [Controls](#controls) · [Presets](#presets) · [Navigation](#navigation) · [Gameplay](#gameplay) · [Help](#help) · [2.2.0 roadmap](#roadmap-for-220)

## What’s new in 2.1.2

### Cinematic chase follows the line you drive

Make a quick lane change. The nose of the car turns first, but the camera waits for the car to change direction. On a tight bend it swings around the car to show the exit. The horizon leans into the corner and levels out as you straighten up. That keeps the car near the center when you go straight from a left turn into a right.

**The old push and pull is gone.** Brake behind traffic, pass an SUV and get back on the gas. The camera holds its distance and field of view. At speed it drops up to 32 cm closer to the pavement where there’s room. Nitro still kicks the camera back. A hard landing still dips the shot.

In free roam, a hard crash or rollover can briefly slow time and dip the view once. Set **Effects strength** to zero to turn that shot off for Cinematic chase.

<img src="docs/screenshots/readme/03-Animation.png" alt="Cinematic chase camera movement" width="100%">

### Keep looking while you steer

- **Left stick:** small steering corrections no longer swing the view sideways when the right stick rests slightly off center.
- **Right stick or mouse:** look down a side street as you turn. The camera holds the direction you picked. Looking up or down starts from your preset’s angle, even with a very low custom view.
- **Driving Focus:** click **L3 + R3** together. The game takes the right stick immediately. Keep looking around after slow motion ends and CineCam waits. Let go and it glides back from the angle on screen, even if you’re looking backward.
- **Phone:** open the phone in the car to switch to first person. The camera and selfie apps get the whole screen. A text banner, a ringing phone or a connected call leaves you in chase view.

### Give each vehicle class its own camera

Choose **Street chase** on a motorcycle and it’ll be there on your next bike. Your car keeps its own view. You can set up all **21 vehicle classes** from the car you’re in.

Open **F2 → Presets → Assign class**. Use left and right to find the class, then confirm to assign the preset on screen. You can now edit a built-in preset without spending a custom slot. [How to save or undo a change](#save-your-setup)

**Want the game’s own camera movement?** Turn on **F2 → More → Camera extras → Framing only**. You set distance, height, pitch and field of view. The game handles looking around and following the terrain. CineCam’s extra motion and speed effects sit out.

### Choose how much the drone moves

**Flying drone** holds a level horizon and stays at the height you picked on a clear road. With **Drone auto-zoom** on, speed changes the lens. Steering alone doesn’t.

**Dynamic drone** still leans and moves across the lane. It widens the view for a hard turn or slide and glides closer on a long cruise. The old up-and-down bob that also pushed the camera back and forth is gone.

### Less camera switching

Drive into a parking structure and the view ducks under low beams, even when you look sideways. Drive out and it eases back to your chosen height. In a shop, the game keeps the camera through the paint preview and exit shot. It also controls stunt jumps from takeoff until the stunt ends.

[All 2.1.2 changes, including boat cameras and vehicle support](CHANGELOG.md)

## Install

1. Install [VISE 0.9.8](https://github.com/letilav0/VISE/releases/tag/v0.9.8) if you don’t have it yet. Extract `VISE-Runner-Bundle-0.9.8-windows-x64.zip`, run **Install-VISE.cmd** and leave scripts enabled.
2. Download [CineCam-2.1.2.zip](https://github.com/etaif725/CineCam/releases/download/v2.1.2/CineCam-2.1.2.zip) and extract the entire folder. Choose the named ZIP under **Assets**, not a source archive.
3. Run **Install CineCam.cmd**. Confirm the VISE folder you play with. You can drag its `scripts` folder into the window if the installer picks the wrong one.
4. Start story mode and get in a car. Press **F2** to choose a view. **F3** switches between CineCam and the game camera.

**Updating?** Run the same installer over your current setup. Keep your settings and custom presets. If a VISE update stops CineCam from loading, run the CineCam installer again.

**Privacy.** Setup automatically shares anonymous answers to the installer questions, including your input and camera choices. Setup doesn’t send a recording of your drive. Bug reports are separate and only go out when you choose Send report.

<img src="docs/screenshots/readme/09-Installer.png" alt="Choose your VISE folder in the installer" width="100%">

**Recommended game settings:** In **Settings → Camera → Cinematic**, set **Cinematic Vehicle Crash Frequency** to **0** and **Idle Camera** to **Off**. This keeps the game from cutting to its own shots while you drive.

## Controls

- **F2** opens the menu. Use the D-pad or arrow keys to move. Press **A / Enter** to choose and **B / Backspace** to go back. **Esc** closes the menu. The game won’t respond to driving inputs while the menu is open.
- **F3** toggles the camera. To start each ride with the game camera, set **More → Camera extras → Mode** to **Hotkey**.
- **Right stick** looks around in chase and rider views. Hold **R3** to look behind and release to return. Click **L3 + R3** together for Focus.
- **Home** toggles the **Forced preset** you chose under **Presets**. Switch it off to use each vehicle’s usual camera.
- **LB / Tab** opens your loadout. The game takes over for the wheel, drive-bys and cutscenes.

**Mouse and keyboard:** Set **More → Input → Input mode** to **MKB**. Move the mouse to look around. In F2 you can click rows and drag sliders. To keep your last angle, turn **Vehicle camera auto-center** off in the game. Controller support is more complete.

Change your keys under **More → Hotkeys**. In **VISE Menu → Camera**, you can assign the current class or restore a built-in preset. Use F2 to browse other classes.

<img src="docs/screenshots/readme/07-Reverse.png" alt="Rear view while reversing" width="100%">

## Presets

Open **F2 → Camera** in a vehicle. Move left or right on the preset row to preview the view. Start here:

- **Cinematic chase** starts low behind your car. It banks through turns and holds its distance when you brake.
- **Street chase** gives you a wide view of nearby traffic. **Low and tight** puts you close to the bumper.
- **Rider far** shows the whole bike. **Rider close** puts you just behind the rider or near the stern on a speedboat. **Scooter** sits near helmet height.
- **Coil V15** gives you a high, wide view of the road.
- **Flying drone** looks down the lane from above the roof. **Dynamic drone** pulls back as you pick up speed and comes closer when you crawl. Find **Drone auto-zoom** under **More → Camera extras**.
- **Chopper chase** follows from high above. If a building blocks the view, the camera can switch sides.

The two flying drones and Chopper chase handle their own angles. Choose a chase or rider preset if you want to look freely with the stick.

<img src="docs/screenshots/readme/05-Rider.png" alt="Rider view on a motorcycle" width="100%">

### Save your setup

Say you like **Street chase** in a sedan but want it higher in an SUV. Raise **Height** until you can see over the roof. Use **Pitch** to tilt the view down the road. Then open **Presets**.

- **Just for SUVs:** choose **Save as new preset** and name it. Use **Assign class** to put that copy on **SUV**. The sedan keeps the original. You have ten custom slots.
- **Everywhere you use Street chase:** choose **Save to Street chase**. The built-in keeps its name and every class that uses it gets your changes.
- **Undo a change:** choose **Restore factory values** to reset the selected built-in for all its users. To forget just the SUV choice, select **SUV** on **Assign class**, then choose **Clear class assignment**.

**More → Saved settings → Save settings** now includes class choices and edits to built-ins. If an older setup keeps coming back, update that save or turn off **Load saved settings on start**.

<img src="docs/screenshots/readme/08-Presets.png" alt="Camera sliders and custom presets" width="100%">

### Want less camera movement?

Try **Framing only** first. If you like the chase motion but want less sway, turn off **Drunk cam** and **Speed rumble**. Lower **Effects strength** to soften the remaining motion. On Cinematic chase set it to zero to disable the free-roam crash shot. **Speed FOV** affects other chase views. Cinematic chase keeps its lens steady at speed.

For a more dramatic run, use nitro for a short kick and wind streaks. Try a burnout in chase view for a shot beside the tires. Chopper chase has its own crash shot with a tilted horizon.

<img src="docs/screenshots/readme/04-Chopper.png" alt="Chopper chase during an impact" width="100%">

## Navigation

Set a waypoint on the map and open **F2 → Navigation**. The **Road band** paints your route on the road or water. Enable **Turn arrows** if you’d rather watch the next junction. Use either one or both.

Your waypoint is light blue by default. Mission routes are pink. If you set a waypoint during a mission, your waypoint wins. The route fades toward red over the final 80 m. Change either color under **Custom colors**.

<img src="docs/screenshots/readme/06-Navigation.png" alt="A waypoint route across the water" width="100%">

## Help

**F2 won’t open.** Get in a car in story mode and check that scripts are enabled in VISE. If you have several installs, run setup again and choose the `scripts` folder for the one you launch.

**I’m getting the normal game camera.** Try F3 in a car outside a garage. Planes, commercial trucks and some heavy equipment use the game camera even with a forced preset. Helicopters and pickups still work. **Framing only** also falls back to the game if it can’t follow the game’s camera angle. Switch it off to return to full CineCam movement.

**A different camera loads whenever I change cars.** Check **Presets → Assign class** and the **Home** override. An edited built-in affects every class that uses it. Save a custom copy if you want to change just one.

**The camera jumped. How do I report it?** Open **F2 → More → Debug → Record session**. Reproduce the problem, then choose **Stop recording** soon afterward. Choose **Send report** when you’re ready. You can stay in the game.

Reports now show what happened just before and after a camera switch, including whether the vehicle went out of view. They include settings and errors. They don’t include video, phone messages or map coordinates. Setup installs a background helper so you can send from the menu. [Report guide](https://etaif725.github.io/cinecam-site/report.html)

<img src="docs/screenshots/readme/10-Debug.png" alt="How to record and send a session from Debug" width="100%">

**How do I remove CineCam?** Close the game. In the VISE `scripts` folder remove `cinecam.luau`, `lib/cinecam_*.luau`, `cinecam_ui`, `cinecam_fonts` if present and `.data/cinecam_send`. Remove `CineCam report helper.vbs` from the Windows Startup folder (`shell:startup`). Keep `.data/cinecam.json` if you want to use your settings again.

## Roadmap for 2.2.0

These are plans for 2.2.0. They aren’t in 2.1.2. Auto Drive needs in-game checks for manual takeover and stopping before it can ship.

### Auto Drive

Set a waypoint in free roam and start a trip in a road car from Navigation in either menu. Choose Sloth, Chill, Standard, Hurry or Mad Max. Change cameras without interrupting the trip. Steer, press either pedal or choose Stop to take over immediately. Trips should slow for bends and stop at your destination. You decide when to start again.

### Picture controls

Try a warmer sunset or bring out detail in dark streets. Adjust color temperature, saturation, exposure and contrast inside CineCam. Compare the result with the original picture and reset it in one step. No extra installation planned.

### Also planned

- **A better view into bends** Chase and flight cameras should look into a corner only when you commit to it. A quick steering correction or a GPS turn you skip should leave the shot alone.
- **Route preview** Let the camera read the road ahead even when you hide both the arrows and the road band.
- **More accurate directions** Keep the route on your level at stacked junctions. Tell a genuine U-turn from a nearby lane that heads the other way.
- **Steadier motion** Keep a repeated frame from looking like a sudden stop and restart. The camera should still respond as soon as you move.
- **Optional braking effect** Try a subtle lens change under sustained hard braking. Leave it off by default and skip it when you coast or change gear.
- **Shot timing experiment** Try a brief alternate angle on a clear straight only if there’s time to return before the next turn. Skip the shot if the road gets busy or you move the stick.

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

## Links

[Features](https://etaif725.github.io/cinecam-site/features.html) · [VISE](https://github.com/letilav0/VISE) · [All releases](https://github.com/etaif725/CineCam/releases) · [Development guide](docs/DEVELOPMENT.md) · [License](LICENSE)

CineCam is a fan project for single-player use. No game files are included.
