# CineCam updates

## [2.1.2](https://github.com/etaif725/CineCam/releases/tag/v2.1.2) · 27 December 2026

### Cinematic chase

- **Turns.** A quick steering correction used to send the camera out to the side. It now follows the path the car takes. In a tight bend the view turns around the car so you can see the exit without the car sliding across the screen.
- **Lane changes and drifts.** The camera levels out sooner as you straighten up. Countersteering out of a slide no longer throws the horizon the other way. At its default strength, Drunk cam adds a little tilt without moving the car from side to side.
- **Speed.** Removed the pullback on launch and the push toward the bumper under braking. On a clear road, the camera holds its distance and field of view through gear changes. At speed it rides up to 32 cm lower, depending on roof clearance.
- **Traffic.** Passing an SUV or driving away from a wall behind you no longer makes the camera rush forward. A solid wall in the way still brings the view closer.
- **Nitro and landings.** Nitro keeps a short kick and a smaller push while you hold it. A hard landing still dips the camera. These effects stay separate from normal acceleration.
- **New crash shot.** A hard impact or rollover in free roam can briefly slow time. The camera dips once and recovers. Braking hard on its own won’t trigger it. Set Effects strength to zero to disable the shot on Cinematic chase.
- **Uneven frame rates.** Reduced the pause followed by a double turn when the game updates the car’s position late. This was especially visible on bends with the phone active.

### Look around and switch cameras

- **Left and right sticks.** Small amounts of right-stick drift no longer turn steering into a camera orbit. Fixed cases where Cinematic chase stopped responding to the right stick in either direction.
- **Hold a side view.** Keep looking down a street while you steer through the junction. With auto-center off, the view stays where you left it. When auto-center is on, the return starts from the angle you can see.
- **Custom cameras.** A small movement of the mouse or stick now starts from your chosen angle. Looking up and down no longer pulls a low camera toward the game’s usual height.
- **Look behind.** Hold R3 alone for the rear view. If you were already looking to the side, releasing R3 brings back that angle without a second swing.
- **F3 transitions.** Switching back halfway through a camera change now reverses the move from the position and zoom on screen. Looking across the rear of the car no longer sends the return the long way around.

### Driving Focus and the phone

- **Focus outside combat.** Click L3 + R3 together. The game gets the right stick immediately as the view blends into the highlight. Releasing the clicks or getting back on the gas won’t cut it short.
- **Coming out of Focus.** Keep panning when normal speed returns and CineCam waits for you. Release the stick and it glides back once from the angle you picked. A rear view takes a wider arc around the car. You can still aim or use R3 afterward.
- **In-car phone.** First-person phone views now take over while the car is moving. This fixes the outside shot of an apparently empty driver’s seat with a hand holding a phone. The camera and selfie apps also work with combat handoff turned off.
- **Messages and calls.** Text banners and unanswered calls leave chase alone. Once you’re talking, you can keep driving in the same view, including during missions.

### Presets and Framing only

- **21 vehicle classes.** A camera you choose on a bike or boat now comes back on the next one. Your car keeps its own choice. Cars without an assignment use your last general car preset.
- **Assign a view before you get in.** In F2 → Presets → Assign class, move left or right to a class and confirm. Clear class assignment removes just that choice. In VISE Menu you can assign the class you’re driving.
- **Edit all ten built-ins.** Save to updates the selected preset for every class that uses it. Restore factory values puts that built-in back. Save as new preset makes a separate copy in one of ten custom slots.
- **Saved settings.** Class assignments and edits to built-ins now travel with your saved setup. Deleting a custom preset clears its class assignments and switches off any forced view that used it.
- **Framing only.** Open F2 → More → Camera extras or the Camera page in VISE Menu. Choose distance, height, pitch and field of view. The game handles look and terrain. If CineCam can’t read the game’s own angle reliably, it gives the view back to the game.

### Flying drone and Dynamic drone

- **Flying drone** stays level at your chosen height on a clear road. It follows your path through a bend without drifting sideways. With Drone auto-zoom on, speed changes the lens and steering alone leaves it steady.
- **Dynamic drone** keeps its banking turns and sideways movement. It still reacts to slides and glides in and out on a long cruise. Removed the extra bob that pushed the camera away whenever it rose.
- **Elevation.** Both drones follow the vehicle up and down long hills. Passing street signs and traffic lights are less likely to make the camera duck.
- **Switching to chase.** Leave Dynamic drone at speed and the move starts from its actual position in the air, even when it has pulled far behind the car.

### Bridges, parking garages and water

- **Low ceilings.** Look around under a concrete beam and the camera checks the space above your view as well as above the car. It follows ramps between floors and eases back to your chosen height outside.
- **Short bridges.** Street chase stays on the approach until the car starts climbing onto the deck. When you go underneath a bridge with enough room, Cinematic chase holds its distance.
- **Steep roads.** Climbs keep your chosen pitch. On a steep descent, a low camera lifts clear of the road behind you and tilts just enough to keep the vehicle in frame.
- **Walls and close views.** The camera moves in more gradually as a wall comes into view. Close shots and camera changes now check the space around the vehicle throughout the move to reduce clipping through the body.
- **Boats and jet skis.** Turn the view all the way around on choppy water. The camera clears the stern and follows the waves without an extra lift on every crest. Looking up or down keeps the height you picked.

### When the game takes over

- **Stunt jumps.** The game gets the camera and controls from the start of the stunt. F2 closes if it’s open. Held buttons and hotkeys can’t pull you back to chase halfway through the jump.
- **Shops and garages.** Paint previews keep their own camera even when the car moves between bays. CineCam waits for the exit shot to finish before returning.
- **Vehicle support.** Planes, commercial trucks and heavy equipment such as bulldozers and forklifts now use the game camera even with passenger mode or a forced preset on. Pickups, buses and helicopters still support CineCam.
- **Slow motion.** Switching vehicles or handing control to Focus clears the previous crash effect. CineCam leaves the game’s own slow motion alone.

### Reporting a camera problem

- **Long recordings.** Fixed a freeze that could stop both the camera and F2 when you chose Stop recording after a long drive.
- **Camera history.** A recording now includes what happened just before and after a camera switch. It can show a sudden jump, a long frame or a vehicle that went out of view. It excludes video and map coordinates.
- **How to send one.** Open F2 → More → Debug → Record session before the problem. Choose Stop recording soon afterward. It stays on your PC until you choose Send report. You can keep playing.

### Updating from an earlier version

Extract [CineCam-2.1.2.zip](https://github.com/etaif725/CineCam/releases/download/v2.1.2/CineCam-2.1.2.zip) and run **Install CineCam.cmd**. Your settings and custom presets stay in place. [Installation guide](README.md#install)

## Planned for 2.2.0

These are plans for 2.2.0. They aren’t in 2.1.2. Auto Drive needs in-game checks for manual takeover and stopping before it can ship.

- **Auto Drive** Set a waypoint in free roam and start a trip from Navigation. Choose Sloth, Chill, Standard, Hurry or Mad Max. Change cameras without interrupting the trip. Steer, press either pedal or choose Stop to take over. Trips should slow for bends and stop at your destination.
- **Picture controls** Try a warmer sunset or bring out detail in dark streets. Adjust color, exposure and contrast inside CineCam. Compare the result with the original picture and reset it in one step. No extra installation planned.

[See the full roadmap, including camera and navigation plans](README.md#roadmap-for-220)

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
