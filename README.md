# CineCam V3

gta6repo-claim-f8b1c7588f45cf

**OUT NOW!**

**[Download from Releases](https://github.com/etaif725/CineCam/releases) · [What changed in V3](CHANGELOG.md) · [Gameplay clips](#gameplay-clips)**

GTA VI story mode on Windows x64 · Game 1.0.2.1 · [VISE 1.x or later](https://github.com/letilav0/VISE/releases/latest)

Set a waypoint across town after dark. Switch to **Cinematic chase** and try **Night drive**. Your blinker comes on before the turn. You see it on the dash, too. Pull up at the pin, get out and the hazards keep flashing. Drive away and they switch off.

**V3 is CineCam’s biggest update yet.** One install puts a camera rig, a custom dashboard, GPS lighting and color grading in the same F2 menu. On supported builds, hand the wheel to **Auto Drive** and watch the trip from above with **Chopper chase**.

[Install](#install) · [First drive](#first-drive) · [Blinkers](#blinkers-and-navigation) · [Auto Drive](#auto-drive-and-parking) · [Picture](#picture) · [Cameras](#cameras) · [HUD Studio](#hud-studio) · [Controls](#controls) · [Help](#help)

## Install

1. Already using VISE 1.x or later with Luau scripts enabled? Skip to step 2. Otherwise, download the Windows x64 **Runner Bundle** from the [latest VISE release](https://github.com/letilav0/VISE/releases/latest). Extract it, run **Install-VISE.cmd** and leave Luau scripts enabled.
2. If you’re reading this inside the extracted V3 folder, you’re ready for setup. Otherwise, get the **CineCam ZIP** under [Releases → Assets](https://github.com/etaif725/CineCam/releases) and extract the entire ZIP. Skip the source archives.
3. Run **Install CineCam.cmd**. Confirm the VISE folder you play with, or drag its `scripts` folder into the window. Pick your language, choose **Next**, review the options and click **Install**.
4. Start story mode, get in a car and press **F2**. **F3** switches between CineCam and the game camera for this ride.

**Updating?** Back up `scripts/.data/cinecam.json` first. Run the installer over your existing setup and leave **Keep my current settings** on. Editing a setup option switches that choice off. New features and some untouched defaults pick up V3’s settings.

Setup shares a limited set of answers automatically and installs a background report helper. [What gets sent](#privacy-and-bug-reports)

## First drive

1. **Pick a view.** Open **F2 → Home**. Highlight the camera preset and use Left or Right to find **Cinematic chase**. Press **Space / Y / Triangle** to preview it. **Enter / A / Cross** applies it. **Backspace / B / Circle** cancels the preview.
2. **Try a night look.** On **Picture**, preview **Night drive** and apply it. Press **End** to see the difference on the same street. Press it again to bring the look back.
3. **Give the car a destination.** Close Studio with **Esc** and set a waypoint. Follow the blue line or take a different turn. Watch what happens to the blinker when you pass the junction.

![Sidepanel concept with Street chase selected and a diagram beside the camera height slider](docs/screenshots/readme/v3-sidepanel.webp)

*Studio concept: Sidepanel in Classic. The mockups in this guide show earlier menu labels. In V3, Navigation lives inside HUD Studio.*

## Blinkers and navigation

**You can drive the whole route yourself.** The car’s actual indicators follow GPS turns even with the CineCam camera off. A bend in the road alone won’t trigger them.

- **Coming up to a junction:** the signal starts a few seconds before the turn. At higher speed it starts farther back. U-turns signal left.
- **Crossing a divided road:** two close turns in the same direction can share one signal. It stays on across the median.
- **Changed your mind?** Drive past the turn and the signal clears. Cancel it yourself and CineCam leaves it off for that turn. If you already have a blinker on, CineCam leaves it alone.
- **At the destination:** stop near the pin and your hazards come on. They can stay on while you’re out of the car. Pull away to clear them.

Switch **Auto turn signals** and **Hazards on arrival** independently under **F2 → HUD Studio → Navigation → Vehicle controls**. Both start on.

On **Navigation**, choose **Turn arrows**, **Road line** or both. Your waypoint takes priority over a mission route. The defaults are light blue for your pin and pink for missions. The route turns red over the last 80 meters. Open **Colors** to pick a swatch or enter a hex value.

## Auto Drive and parking

**The Auto Drive tab appears only on supported CineCam and VISE builds.** Try it in a road car in free roam. Bikes, boats and aircraft can’t start trips.

1. Take the driver’s seat and set a nearby waypoint. Release the steering and pedals.
2. Open **F2 → Auto Drive → Speed profile**. Try **Chill** for a first trip. **Hurry** is the default. **Sloth** and **Standard** give you two more paces. **Mad Max** can run lights and pass in the oncoming lane.
3. Choose **Start drive** and close Studio. Change camera presets or switch pace mid-trip. Try **Cinematic chase** for a shot from outside a bend or alongside an overtake.
4. **Take over** with steering, throttle or brake while Studio is closed. You can also select **Stop drive**. GTA handles the steering and can make mistakes. Keep other driving assistants off.

**Driving a Coil Raiden?** A GPS route can bring up a seven-second offer to drive there. The **Coil V15** preset does the same in other eligible cars. This offer can also use a mission destination. Only **Yes** starts a trip. Let the timer expire to keep driving yourself.

### Park near the pin

Leave **Stop at destination** on to let CineCam slow down and look for a space near your destination. It tries reverse parking first. With the switch off, you take over on the approach.

You can also park without a waypoint. Select **Find parking** and drive past parked cars below **25 km/h (15 mph)**. The brightest white chevron marks the nearest candidate. Stop beside it, release the pedals and choose **Reverse park** or **Park forward**. The scan estimates gaps along the curb, so check the space yourself. **Reverse out** backs up a short distance if there’s room.

## Picture

**F2 → Picture** changes the look of the game on foot and behind the wheel. Use **Show original** to compare a look against the game on the same street. Your adjustments stay put.

- **Original** starts you with the game’s own picture. **Vanilla Enhanced** adds warmth and richer color.
- **Night drive** brightens dark streets. **Neon After Dark** pushes the blues and deepens shadows.
- **The One** gives the city a muted green cast. **Saturday Hue** turns up the color in daylight.
- **Quarter Mile** makes shadows much darker and highlights brighter. **Cape Hour** gives you bold color with a lighter touch on the shadows.

Open **Color & light** to fine-tune exposure or pull detail back into the highlights. **Filmmaker Mode** reduces motion blur, darkened corners and color fringing where supported. Choose **Save as new picture** in the Picture library to keep your version.

### Do I need ReShade?

No. Picture adjusts the game’s own color and lighting controls as the weather and time change. It keeps the HUD colors intact and adds no extra full-screen shader pass. The camera and driving tools also share vehicle and route readings to keep the work per frame down. FPS impact depends on your hardware and what’s on screen.

## Cameras

**Vanilla close** is the starting camera on a fresh setup. Your vehicle class can have its own view. Pick from **12 built-ins** on Home:

- **Vanilla close**, **Vanilla normal** and **Vanilla far** keep a centered view at different distances. For the game’s own motion with just distance and field of view adjusted, use **Camera → Framing → Framing only**. This pauses Picture and camera effects.
- **Cinematic chase** follows your line through a turn. On a clear stretch it can cut to a side shot or look back at you from ahead. Brake or look around to come back to chase.
- **Street chase** gives you room to see nearby traffic. **Coil V15** looks farther up the road from a higher angle.
- **Rider close** puts you just behind the rider or near the stern of a speedboat. **Rider far** shows the whole bike. **Scooter** puts the view near helmet height.
- **Flying drone** holds a level horizon. **Dynamic drone** banks and pulls back as you pick up speed. **Chopper chase** follows from high above and can switch sides around buildings.

![Blueprint concept showing a side view of the camera’s position and field of view behind a sports car](docs/screenshots/readme/v3-blueprint.webp)

*Studio concept: Blueprint with the New Year theme. Raise Height to see over traffic. Increase Distance to fit more of the car into the shot.*

<details>
<summary>Match a Vanilla preset to your car’s actual game camera</summary>

Park on level ground with open space behind you. Choose a Vanilla preset, switch **Framing only** off and close Studio. Press **F3** to give the game the camera. Cycle through its three third-person views. Let each settle for a second without moving the car or looking around.

Press **F3** again. CineCam keeps the last complete set of measurements for one model. Saved edits take priority. If the game already has the matching view, it can keep control until you adjust a slider.

</details>

### Tire smoke, nitro and crashes

Open **Camera → Effects → Drift cam**. Set **Tire smoke** to **Mist** or **Dense**. A front-wheel-drive burnout smokes at the front. Pull the handbrake into a slide and smoke comes off the rear tires. Under **Smoke colors**, pick a color for each side and raise **Color mix** above 0% to see it. Leave it at zero for white smoke.

Try **Neon** or **Ember** drift trails with **Effects strength** above zero. In **Nitro effects**, switch off **Camera kick** if you like the streaks but want the car to stay the same distance away.

For less motion after a hit, turn off **Camera → Effects → Crash slow-mo**. It has its own switch across camera presets. Lowering **Effects strength** alone won’t disable it.

## HUD Studio

Want just your speed? Open **F2 → HUD Studio → HUD dials** and switch off RPM, fuel and nitrous. Want a dashboard that matches the car? Start with one of **nine kits**:

- **Sedan ABS**, **Street tuner**, **Formula carbon** or **Walnut classic** for cars.
- **Bike analog** or **Bike OLED** for motorcycles, plus **Scooter LCD**.
- **Marine** for boats and **Aviation** for aircraft.

Open **HUD Studio → Manage presets → Edit preset**. Move a gauge, resize it or change a layer such as the needle or bezel. Choose **Save as new HUD** to keep the original. **Override HUD** can put one dash in all your cars while your bike and boat keep theirs.

The HUD starts on for supported drivers. It can stay on during a phone call, Focus or a drive-by. Shops and cutscenes hide it. Some vehicles lack individual readings, and bicycles have no dashboard.

## Save your setup

Each library has **10 custom slots**. Camera and Picture share the **Presets** tab. HUDs have their own library under **HUD Studio → Manage presets**.

**Example: give SUVs a higher view.** Start with Street chase and raise **Height**. In **Presets**, choose **Save as new preset** and name it. Open **Actions → Assign class**, select **SUV** and confirm. Your sedan can keep the original. You can set up all 21 classes without hunting down each vehicle.

Slider changes autosave separately from named presets. Saving over a built-in changes it for every class that uses it. **Actions → Restore factory values** puts that preset back.

**An old setup keeps coming back?** Open **Settings → Saved settings**. Choose **Save settings** to update your startup copy, or switch off **Load saved settings on start** to resume where you left off.

## Controls

**F2** opens Studio. **F3** toggles the driving camera. **Home** toggles your camera override across classes. **End** toggles Picture. Rebind them in **Settings → Input → Hotkeys**. Home and End actions use keyboard keys only.

- **Keyboard:** arrows move and adjust. Tab and Shift+Tab switch tabs. Space previews a camera or look. Enter applies, R resets a field and M opens the selected library. Backspace goes back. Esc closes Studio.
- **Controller:** use the D-pad and shoulder buttons. Y / Triangle previews, A / Cross accepts and B / Circle goes back. X / Square resets a field. Click the right stick on a selector to manage presets. While driving in chase view, hold the right stick button to look behind.
- **Mouse:** choose **Settings → Input → Input mode → MKB**. Click a row, drag a slider or scroll with the wheel. Right-click goes back. Mouse input is simulated. To hold a side view, disable vehicle camera auto-center in the game.

### Layouts and languages

Under **Settings → Display**, pick **Sidepanel** for help beside each control, **Blueprint** for a large camera diagram or **Compact** for a smaller menu in the corner. Choose Classic, Christmas or New Year separately. You can also change text size or turn on **Reduce motion** for menu transitions.

<details>
<summary>See the Compact concept with the Christmas theme</summary>

<img src="docs/screenshots/readme/v3-compact.webp" width="375" alt="Compact Studio concept with a Christmas skyline and camera height selected">

</details>

Setup offers **14 languages**: English, Spanish, Russian, Ukrainian, French, German, Portuguese, Hebrew, Arabic, Persian, Urdu, Japanese, Korean and Traditional Chinese. Hebrew, Arabic, Persian and Urdu use mirrored layouts.

Setup installs English plus your chosen language. Run it again to install a different one. **Settings → Language & units** lets you keep Metric or Imperial across language changes. Auto uses Imperial for English and Metric for the other languages.

## Help

**F2 won’t open.** Check that VISE has Luau scripts enabled and that you installed CineCam into the same VISE folder you launch. If setup can’t decode artwork, update **WebP Image Extensions** in the Microsoft Store and run setup again.

**I keep getting the game camera.** Try F3 in a car outside a garage. Stunt jumps and shop previews use the game camera. Planes and some heavy work vehicles keep it even with an override. If the wrong preset loads instead, check the **Home** override and your class assignment.

**Picture looks unchanged.** Check that **Framing only** is off and **Show original** is off. Apply **Night drive** instead of Original. Picture requires VISE support for the game’s lighting controls.

### Privacy and bug reports

After a successful install, setup automatically shares the version, language and install mode. For each setup option, it says whether you chose it, kept an existing value or used the default. Only options you explicitly chose include their values. Custom presets appear as `custom`. Setup sends no folder paths, saved preset contents or gameplay.

Open **F2 → Settings → Help → Debug** for live readings. If a feature stays off, look for the reason beside its name. For example, Framing only blocks Picture. You can also open Debug in VISE Menu.

To report a problem, choose **F2 → Settings → Help → Bug report → Record session**. Reproduce it and choose **Stop recording**. CineCam saves your current settings and the recording on your PC. The report includes feature decisions, camera timing and script error categories. It leaves out custom names, raw inputs, video and map coordinates. Older details drop out as the recording fills up. Starting another recording replaces the previous one.

Choose **Send report** to queue it. Setup adds a helper to Windows Startup that retries queued reports if delivery fails. [Report guide](https://etaif725.github.io/cinecam-site/report.html)

## Uninstall CineCam

Close GTA VI and double-click **Uninstall CineCam.cmd** beside the installer in your extracted V3 folder. Check the VISE folder, choose **Review**, then **Uninstall**.

**Keep settings and presets** is on by default. Turn it off before you confirm to delete your CineCam presets, settings and local reports. The uninstaller removes the report helper for that installation and leaves VISE and your other mods alone.

## Gameplay clips

These earlier clips show the camera angles. Studio and the dashboard have changed since then.

[Street chase](https://github.com/user-attachments/assets/b5c7d0d9-4c44-4a65-80ab-c05068c5dcc1) · [Rider far](https://github.com/user-attachments/assets/4487954b-c831-4a9c-976f-75790e594d17) · [Rider close](https://github.com/user-attachments/assets/fc9d7db2-bef7-477b-a15f-8a690d2c1d07) · [Boat](https://github.com/user-attachments/assets/ec66901f-f8ba-4086-8581-40ec23c5b8cf) · [Chopper chase](https://github.com/user-attachments/assets/dff8c789-96f5-47e4-aa46-85d9751e8784) · [Dynamic drone on a car](https://github.com/user-attachments/assets/35c88065-a5b9-4902-b490-7b3cbc43aabf) · [Dynamic drone on a bike](https://github.com/user-attachments/assets/afbdbad9-deea-49d4-9496-5ef5a6b0ce2c)

[Release history](CHANGELOG.md) · [VISE](https://github.com/letilav0/VISE) · [License](LICENSE)

CineCam is a single-player fan project. No game files are included.
