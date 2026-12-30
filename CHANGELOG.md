# CineCam changelog

## CineCam V3

**OUT NOW!**

**Our biggest update yet.** Take a sports car out at dusk with a Street tuner dash and a low chase camera. Set a route and the car signals before each turn. Switch to a drone halfway across town and your dashboard stays put. When the streetlights come on, try Neon After Dark. You can do all of it from F2.

[Install or update](README.md#install) · [Take your first drive](README.md#first-drive) · [All releases](https://github.com/etaif725/CineCam/releases)

- **F2 now opens Studio.** Home puts camera and Picture choices beside the framing controls. Find Navigation under **HUD Studio → Navigation** and reports under **Settings → Help → Bug report**.
- **Vanilla close** is the new starting view. Class assignments still take priority. **Low and tight** has retired. Classes that used it fall back to your general preset.
- **Turn arrows and the vehicle HUD start on.** For a clear windshield, turn off **Vehicle HUD** in HUD Studio and switch off **Turn arrows** and **Road line** under Navigation. Your blinkers still work.
- **Framing only** now leaves height and angles to the game. Adjust distance and field of view in CineCam. Switch this mode off to use Picture or camera effects again.
- Back up `scripts/.data/cinecam.json` before you update. **Keep my current settings** preserves your choices. Some untouched older defaults move to V3 values. If an older setup returns at launch, check [Saved settings](README.md#save-your-setup).
- **[Uninstall CineCam.cmd](README.md#uninstall-cinecam)** opens the same Studio window as setup. Pick the VISE folder and review what will go. Keep your presets for next time or remove your saved data too.

### Blinkers that follow your route

- **Automatic indicators work while you drive.** They use the next turn on your waypoint or mission route. Approach faster and the car signals farther back. The dashboard shows the same side as the car.
- **Take the turn, skip it or change the route.** CineCam shuts off its signal once you’re through. Two close left turns across a median can share one continuous signal. Ordinary curves stay quiet.
- **Manual signals take priority.** CineCam leaves an existing signal alone. Cancel an automatic one and it stays off for that junction.
- **Hazards on arrival** can keep the car flashing after you get out at your destination. They clear when you pull away. Both lighting features start on and have separate switches under **Navigation → Vehicle controls**.

### Auto Drive and parking

Available on supported CineCam and VISE builds. [How to start a trip and take over](README.md#auto-drive-and-parking)

- **Set a free-roam waypoint and choose Start drive** from the driver’s seat of a supported road car. Change camera or pace without ending the trip. Steer or use either pedal with Studio closed to take over. **Stop drive** also hands control back.
- **Five driving profiles.** Sloth is the slowest. Try Chill or Standard for a cruise. Hurry is the default. Mad Max can ignore lights or use the oncoming lane to pass. Hurry and Mad Max can use nitrous on equipped cars.
- **A seven-second offer** can appear in a Coil Raiden or with the Coil V15 preset active. You can accept a waypoint or mission destination. Ignore the offer and you stay in control.
- **Stop at destination** looks for a space within 25 meters of your pin. It tries to reverse in first and can try a forward approach if the first maneuver won’t start. Switch it off for a handover before the destination.
- **Find parking** also works without a trip. Roll past parked cars and look for white chevrons. Stop beside a gap to choose **Reverse park** or **Park forward**. **Reverse out** checks behind you before it backs up.

### Picture works beyond the driver’s seat

- **Eight looks** work on foot and in vehicles. Original keeps the game’s colors. Try Night drive for brighter streets or Quarter Mile for harder contrast. [Compare all eight looks](README.md#picture).
- **Color & light** gives you temperature, saturation, exposure, contrast, tint, shadows, highlights and an HDR look. **Filmmaker Mode** can suppress motion blur, vignette and color fringing where supported.
- **Show original** lets you check your changes against the same scene. **End** switches Picture off and back on without losing slider positions. Your ten custom Picture slots are separate from your cameras.
- Picture follows the game’s weather and time of day. The HUD keeps its colors. No ReShade installation or extra full-screen shader pass is required.

### A dashboard for each vehicle

- **HUD Studio adds nine instrument kits.** Switch from a walnut dash in a classic to a digital display on a motorcycle. Boats and aircraft have their own instruments, even when the game controls the camera.
- **Build your own cluster.** Move or resize a gauge, swap compatible parts and change individual layer colors or opacity. Keep the chrome bezel but take the wear off the glass. Save up to ten custom HUDs.
- **Choose by vehicle class.** Force one HUD across cars with **Override HUD** and keep separate choices for bikes, scooters, boats and aircraft.
- **Keep your speed in sight.** The dashboard can stay up through calls, Focus and drive-by aiming. It steps aside for cutscenes, garages and shops. Turn off optional dials for a speed-only display.

### New camera angles and smoother transitions

- **Vanilla close, Vanilla normal and Vanilla far** bring the camera library to 12 built-ins. Park on level ground to [measure the game’s views for your car](README.md#cameras). CineCam remembers one model’s measurements at a time.
- **Cinematic chase** can cut to a front view, a side shot, a wide shot or a three-quarter angle on clear roads. Brake, look around or meet traffic and it returns to chase. Auto Drive adds outside-of-the-bend and overtaking shots.
- **Change your mind mid-shot.** Switch presets again, cancel a preview or toggle an override. The next move starts from the view on screen. Large height changes get more time, and opposite views swing around the car.
- **Corner strength** adjusts how far the camera looks into a turn. A GPS instruction by itself won’t pull the view sideways when you go straight. Optional **Braking FOV** narrows a speed-widened view under sustained braking.

### Burnouts, slides and impacts

- **Tire smoke follows the driven wheels.** A front-wheel-drive burnout smokes at the front, rear-wheel drive at the back and all-wheel drive at all four. A handbrake slide puts smoke at the rear. Unlisted cars use an estimate based on body type.
- **Choose Mist or Dense**, then give the left and right tires separate colors. Smoke starts off. **Color mix** starts at 0% for white smoke. Turn it up for color. Smoke darkens at night and disappears when you pause.
- **Neon and Ember trails** trace slides behind the rear tires. You can keep the drift camera off. Trails need some Effects strength, but colored smoke still works at zero.
- **Nitro has a new chase motion.** The car jumps ahead and the camera catches up while you hold boost. Release it and the view eases back over half a second. Vanilla views keep nitro rumble and streaks. Choose Classic, Pulse or Neon for the wind and edge streaks, or switch them off.
- **Crash slow-mo now works across presets.** The default is a 65% slowdown for up to one real second. Set the strength and duration separately, or disable it under **Camera → Effects → Crash slow-mo**.

### Studio, input and languages

- **Sidepanel, Compact and Blueprint** offer different ways to work. Pick a theme separately. Adjust text size, turn on **Reduce motion** or choose the button prompts you want to see.
- **Preview before you commit.** Browse Camera or Picture without changing your live setup. Back cancels a preview. Save changes to a named preset only when you want them to stick to that preset.
- **Mouse and keyboard** users can click rows, drag sliders, scroll with the wheel and right-click to go back. Mouse look stays available in reverse. Select **Settings → Input → Input mode → MKB**.
- **Seven new languages bring the total to 14.** Japanese, Korean and Traditional Chinese join Hebrew, Arabic, Persian and Urdu. The four right-to-left languages mirror all three layouts. Setup keeps English plus your chosen language.
- **Automatic units** use Imperial for English and Metric for the other languages. Pick a fixed system to keep it when you change languages.

### Fixes and performance

- **GPS:** improved route matching where ramps overlap and when the GPS briefly drops out. Turn chevrons and the road line keep their color and glow until they disappear. The final approach still turns red.
- **Camera:** corrected a small delay between car and camera during turns and free look in Framing only. Tight views ease back to the chosen distance once the roof clears the lens.
- **Getting out:** CineCam hands the view back to the game and clears driving effects when you leave a vehicle. It leaves shots the game already controls alone.
- **Studio:** long confirmations wrap above the answers. Hex color fields show the same swatch as the color list. Unsaved preset edits get a warning before you discard them.
- **Frame pacing:** the camera and driving features share motion and GPS readings. Smoke reuses particles. When a nitrous tank reading takes too long, the dashboard switches to an activation light for the rest of the session.

## [2.1.2](https://github.com/etaif725/CineCam/releases/tag/v2.1.2) · 27 December 2026

A smaller update. Bug fixes and performance work for the driving camera, plus groundwork for the V3 mods suite and ecosystem.

- **Bug fixes.** Stick drift no longer turns steering into a camera orbit. Phone and selfie views stay with the driver. Stopping a long diagnostic recording no longer freezes F2 and the camera.
- **Performance.** Cinematic chase settles sooner after turns and gear changes. Camera switches reverse from the view on screen. Uneven frame updates are less likely to hitch a bend.
- **V3 groundwork.** Look-around, class presets, Framing only, and the report helper set up the later Studio, Picture, HUD and Auto Drive work.

## Earlier releases

### [2.1.1](https://github.com/etaif725/CineCam/releases/tag/v2.1.1) · 24 December 2026

The installer gained a folder picker. You could record a problem from Debug and send a report without leaving the game.

### [2.1.0](https://github.com/etaif725/CineCam/releases/tag/v2.1.0) · 23 December 2026

Cinematic chase gained animated turns and landings. Chase and rider views stayed active in reverse. F2 added seven menu languages.

### [2.0.0](https://github.com/etaif725/CineCam/releases/tag/v2.0.0) · 21 December 2026

The live F2 menu brought camera previews and seasonal themes. New views included a scooter camera, two drones and Chopper chase.

### [1.3.0](https://github.com/etaif725/CineCam/releases/tag/v1.3.0) · 19 December 2026

Driving controls stayed with the game. Larger vehicles gained a wider burnout shot.

### [1.2.0](https://github.com/etaif725/CineCam/releases/tag/v1.2.0) · 18 December 2026

Turn arrows appeared over traffic, and the route turned red in the last 80 meters. The camera could duck under low ceilings.

### [1.1.0](https://github.com/etaif725/CineCam/releases/tag/v1.1.0) · 17 December 2026

Nitro gained a camera kick and wind streaks. The drift camera followed the slide so you could see the side of your car.

### [1.0.0](https://github.com/etaif725/CineCam/releases/tag/v1.0.0) · 17 December 2026

First public release of the driving camera and route guidance.

[Detailed history through 2.1.1](https://github.com/etaif725/CineCam/blob/v2.1.1/CHANGELOG.md)
