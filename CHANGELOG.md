# Changelog

Every notable change to CineCam lives here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [2.1.1] - 2026-12-24

### Release notes

CineCam 2.1.1 is ready for VISE 0.9.8 on GTA VI 1.0.2.1 in story mode. If you run 2.1.0, update.

The installer looks for VISE, asks the setup questions, and shares those answers and the choices you made. Debug records a session only after you press Record session. Stop recording keeps it ready. Send report sends it while you stay in the game. Reports stay in English, whichever language the mod is using.

### Added

- `START HERE.txt` is the short install page for a first CineCam setup.
- The installer finds VISE, asks language, input, start mode and camera, then copies the scripts. Controller is the default.
- After install, setup shares the installer answers and the choices you made. CineCam collects no telemetry, hardware info, or IDs. Those shares are for analytics and for understanding the community, usage, and player feedback. The data is anonymous and goes only to HungryBamba, the official developer.
- More > Debug records a bug report only after Record session. Stop recording keeps it ready. Send report sends it from the menu while you stay in the game.

### Changed

- The installer is a window now. Language names, including Russian and Ukrainian, use Segoe UI. The window uses the Christmas, New Year, and CineCam themes, and it asks you to confirm the VISE folder, choose another one, or drag it in. Each setup step says what the choice does. The left panel uses a soft sunset glow behind the palms.
- Install notes talk about the VISE scripts folder. The old VODKA path is gone from the first-run steps.
- About no longer lists VODKA.

## [2.1.0] - 2026-12-23

### Release notes

CineCam 2.1.0 is ready for VISE 0.9.8 on GTA VI 1.0.2.1 in story mode. New animation engine, updated for VISE 0.9.x, with many bug fixes and quality of life changes. Pure vanilla control for player input. CineCam doesn't alter your experience. Steering, gas, reverse, look, Focus, streaming and LOD stay with the game. CineCam owns the camera shot, lens collision and camera animations. Flying drone, Dynamic drone and Chopper chase keep CineCam's own shot, because those three are specific experiences.

Pop-ins stay with the game. This release finishes that fix on the CineCam side. Every shot leaves world streaming, the car LOD, focus, the HD area and the streaming frustum to the game. CineCam writes the camera pose and lens. Follow uses this frame's vehicle sample, so the car stays locked in the shot.

CineCam is a controller-first console driving camera. Mouse and keyboard stay simulated either way. MKB support may be lacking for the time being. Better MKB support is planned for the future.

- F2 draws the CineCam menu with the VISE 0.9.8 UI kit when VISE is in frame-gen safe mode and the overlay HUD is skipped. The original banner and logo stay in the header.
- LS+RS Focus starts on the chord and comes back after the clicks lift. A stuck pad report cannot leave CineCam on the game camera. Focus start logs the pad backend, pad type, and LS/RS. Debug shows the pad backend on the camera row.
- VISE `game_input_fallback` is `auto`, `on`, or `off`. DualSense needs `auto` or `on` when SDL3 and XInput see no pad. `off` is for JF `native_input.dll`. CineCam does not write `vise.ini`.
- After a VISE update, rerun `Install CineCam.cmd` if CineCam does not start. Settings stay in `scripts\.data\cinecam.json`.
- Look follows the gameplay camera while you move the stick. CineCam does not delay, curve, or rebuild that look.
- Chase, rider, scooter and saved presets keep your CineCam shot in reverse. With a controller, Reverse flip swings that shot around to the front, and gas brings it home. A mouse keeps its own angle. A bounce, a spin or a downhill roll leaves the chase shot where it is.
- Look-behind follows the game's own control, so a keyboard key works as well as R3. Moving the mouse or the stick during the press no longer spoils the rear view. Let go and the angle you had before comes back.
- Mouse look works even when Input mode still says Controller. A pad resting off centre no longer swallows slow mouse movement, and the shot only recenters when the game's camera does.
- Hold RS and the rear view stays up while the car drives forward or backs up. After RS, chase stays forward even if the hidden camera remains on the rear heading.
- A wall pulls the chase camera in over a few frames, and the lens stays in front of the wall.
- Story missions keep CineCam while you drive. Passenger seats, truck beds, gunner seats, chopper, plane and boat passenger seats, and mission vehicle fights stay vanilla. Free-roam drive-bys still glide to the game camera and back.
- The scripts install as `cinecam.luau` and `lib\cinecam_*.luau`. The installer removes the old `vicecam` files and carries saved settings over.

### Preset fixes

- **Cinematic chase, Coil V15, Street chase, Low and tight, Rider close, Rider far, Scooter, and saved user presets** keep your CineCam shot in reverse. With a controller, Reverse flip swings that shot around to the front, and gas brings it home. A mouse keeps its own angle. A bounce, a spin or a downhill roll leaves the chase shot where it is. Look-behind works from R3 or your own key, and letting go gives back the angle you had.
- **Preset positions** are back where 2.0.0 had them. The rise made for Street chase had reached every chase preset, so an ordinary hill pushed the camera up and the car down the screen. A car that stopped right after a drop could also leave the camera hanging too high.
- **Cinematic chase** now moves like a camera car. A launch drops the lens back and braking brings it in. In a corner the lens turns toward the exit and the horizon banks with it, so you can see where the road goes. Crashes and hard landings shake the shot once. When you look around, the lens turn, the bank and the shake step aside. Park and the shot is the plain preset again. The Effects slider sets how strong it all is, and zero turns it off.
- **Street chase** rises before a short bridge or ramp so the road ahead stays in view. After a slight drop it eases back to the preset height.
- **Rider close, Rider far and Scooter** keep the rider framed through reverse, RS look-behind, hills and two-wheel follow.
- **Flying drone** keeps CineCam's own shot. Reverse, a 360, burnout and look-around leave that shot alone. Streaming stays with the game. The drone still ducks under decks, ignores signs and lamps, and slides out of a tree canopy.
- **Look-behind on Flying drone and Dynamic drone** holds the car steady. The drone used to read its distance from the car's speed on every frame, so the car shook while you held RS.
- **Dynamic drone** keeps that same flight shot, with the live distance, height, lens and wander. Reverse, burnout and a 360 leave that shot alone. The old Flying drone (dynamic) name is now Dynamic drone.
- **Chopper chase** keeps CineCam's own shot. It sits on the right of the car at 85 to 115 ft. A building on that side cuts to the mirrored left side, then back when the right is clear. If both sides are blocked it zooms toward the car, then eases back. In a crash the heli stays where it is and zooms in with a slight tilt while the game runs in slow motion. Hard hits, rolls and an engine that drops into yellow or red all set it off. It lasts up to four seconds, and Effects strength at zero turns the slow motion off. Under a bridge or through a tunnel the heli holds elevation and stand-off.
- **Saved user presets** follow the same reverse rule as the chase looks. A saved Reverse flip Off still leaves reverse to the game camera.

### Focus and highlights

- Focus and highlights keep your camera view. The shot stays at the same angle, distance and lens when they start and when they end. The right stick or the mouse still looks around.
- Clicking RS slightly before LS no longer flashes the rear view.
- Drive-bys still go to the game camera, and Focus stays there with them.

### Menu languages

- The F2 menu comes in English, Spanish, Russian, Ukrainian, French, German and Portuguese. Pick yours under More, in the Language row.
- Every translated page uses one typeface, Manrope, and accented letters sit level with the rest of the line.
- The translations were rewritten to read naturally. Preset and theme names are translated too, and names you typed yourself stay as you saved them.
- Descriptions and the About page show in full in every language, English included. The game limits how many letters a script can draw each frame, so CineCam now draws whole words.

## [2.0.0] - 2026-12-21

### Release notes

CineCam 2.0 is the holiday update. It rebuilds the menu for mid-drive changes and ships three overlay themes: Christmas, New Year 2027 and CineCam. Christmas is the default for this update. Four presets are new, the drone views no longer cost frame rate, and the double-click installer is now `Install CineCam.cmd`. The named preset stays the same on cars. Motorcycles come up on Rider far, electric scooters come up on Scooter, and motorboats, speedboats and jet skis come up on Rider close. Each measured car frames that same look. F2 opens the menu and F3 toggles the camera. Focus, markers, the loadout, shops, look, reverse, steering and mouse capture stay vanilla. Auto-center still matches Console, Off, or 1.5 s.

### Added
- Camera, Navigation, Presets and More tabs, with the Christmas header art, logo and a large **V2.x.x** version over the trees.
- **More > About** credits HungryBamba (@etaif725) and VISE, and says ViceCam was created by PEVsufferer.
- Mouse control in the F2 menu when Input mode is MKB. A pointer appears with the menu and can travel the full screen. Move the mouse to hover a row, click tabs and toggles, drag a slider, and right-click to go back. Controller mode keeps the pointer hidden. Keyboard and controller still work.
- While the F2 menu is open, in-game controls stay frozen. Gas, brake, look, weapons and the rest wait until the menu closes.
- Typed names when you save or rename a custom preset, and typed hex colors on Custom colors. Enter keeps the suggested Custom name.
- A CineCam theme on More. Christmas stays the default until you switch.
- A New Year 2027 overlay theme on More. It uses the gold night colors, the fireworks banner and the 2027 logo.
- Body labels for Super, Sports, Sports Classic, Muscle, Coupe, Compact, Sedan, SUV, Pickup, Van, Off-road, Buggy, Cart, Quad, Motorcycle, Off-road motorcycle, Electric scooter, Bicycle, Large, Boat and Aircraft.
- Scooter, the default look for the Shift-E FAN-E and Maibatsu Boomazoom. 7 ft back, 5 ft up, 62 degree lens, eye-level at the helmet with most of the deck still in frame.
- Flying drone, a global flight view. Speed and lift ease in with a short delay, even on a straight. The lens looks down the road ahead through hard turns, drifts and close traffic. Heading and lens yaw ease through a corner. Elevation wanders 1 to 4 degrees. Every preset passes under a bridge. Free look stays off.
- Side slider on Camera. It shifts the shot left or right of the ride for a handlebar or cockpit angle.
- Flying drone (dynamic), a live blend of distance, height, FOV, pitch and swivel. Slow cars mix toward Street chase. Cruise sits on Flying drone. Motorcycles mix Rider close, Rider far and a lower top view.
- Chopper chase, a global news-heli view. The camera sits at 100 ft, lags to one side, and zooms through turns. Height stays between 85 ft and 115 ft. Elevation and pitch stay put unless that band is crossed. Heading and lens yaw ease through a corner so the shot stays steady. Overpasses stay below the shot. Free look stays off.
- Body framing for every named preset. Cinematic chase, Street chase, Low and tight and the other looks stay selected, then fit the measured car. Rider close stays the extra-close motorcycle view. Rider far is the motorcycle default.
- Reserved scenario slots for later on-foot and first-person cameras. 2.0 stores them and does not drive those cameras.
- Close, Mid and Far burnout zooms per family. Auto still puts each vehicle on the right family. The 360 shot uses the same family choice.
- Pin this vehicle, for a dirt bike or any ride the body check cannot name.
- **More > Input > Input mode**: Controller or MKB. Controller looks with the right stick. MKB holds right click and moves the mouse. Left click is the controller right trigger. MKB sets Auto-center to Off.

### Changed
- High drone and Arcade racer are gone. Flying drone sits closer and lower on cars and motorcycles. Chopper chase stays high.
- Flying drone and Flying drone (dynamic) default to 21 ft back and 8 ft up, about a metre over the roof. Speed lift, bob and wander are much smaller, and the drone never climbs past about 10 ft over the car, so signs, signal arms and most bridges stay above the lens.
- Flying drone no longer moves streaming focus onto the lens, raises the LOD scale, forces far vehicle draw, or sends collision requests every frame. That fixes the frame drop, the smearing and the LOD pops on the drone. Chopper chase keeps the lens streaming at a lower LOD scale, with collision requests twice a second.
- Close shots leave world streaming to the game. Cinematic chase, Street chase, Low and tight, the Rider looks, Scooter and Coil V15 sit where the game's own camera would, so CineCam no longer sets streaming focus, an HD area or a streaming view for them. It only keeps the car on its detailed model. Far shots still stream for their own lens: Flying drone, Flying drone (dynamic), Chopper chase, and any look over about 20 ft up. A look near that height switches over at 20 ft and back below 16 ft, so streaming does not flicker. **More > Debug** shows `stream held` or `stream game` on the Camera row.
- Motorcycle and scooter shots no longer jump up to look down on the rider. A wall, a close side wall or a pull-in now draws the camera straight in at its own height, and it stops at the edge of the bike instead of rising over the helmet or snapping back out.
- Flying drone and Flying drone (dynamic) stay under a bridge. The drone's ground check looked down from 12 m over the lens, landed on top of the deck, and threw the drone up through the bridge, so it lost the car and sat inside the deck. It now looks down from just above the lens.
- Leaving a bridge no longer snaps the camera. The bridge hold eases out over about two seconds, and a shot already closer than a car space is never pushed back under the deck.
- A closing wall moves the camera every frame. A confirmed wall skips the pole and sign checks, which used to hold the old distance for several frames and step the camera in.
- Rider close is now 9 ft back, 4 ft up and 0.2 ft to the left, with pitch -10, a 45 degree lens and follow speed 8.0. Built-in presets can now carry a Side offset.
- Rider far, the default look on two wheels, is now 18 ft back and 4.5 ft up, with no side offset, a level 0 degree pitch, a 55 degree lens and follow speed 8.0.
- Bicycles come up on Rider far like motorcycles and petrol scooters, and keep the rider preset distance, height, pitch and lens instead of being rescaled by the bicycle profile.
- Garages, car shops and mod shops shut CineCam off completely. The camera, the arrows and the speed effects all stand down, and come back when you drive out. A tunnel entered at road speed doesn't count as a garage. **More > Camera extras > Off in garages and shops** is on by default. The old shop preview on Home is gone.
- Override preset. **Home** or the controller **Share** button forces one preset on every vehicle class, bikes, scooters and boats included. Pick it under **Presets > Forced preset**. Both keys are rebindable under Hotkeys.
- Under a bridge or in a tunnel, Flying drone and Flying drone (dynamic) keep their own distance, lens and motion. They only drop as far as the deck forces, and they no longer pull in to one car length.
- CineCam only runs in the driver seat. Passenger seats and truck beds keep the game camera, so scripted mission rides stay vanilla.
- In a story mission, shooting, aiming or a drive-by stands CineCam down completely. It comes back only after five quiet seconds, so a scripted firefight plays like a cutscene. Driving the rest of the mission keeps CineCam.
- Every vehicle you get into loads its class default, even right after a ride where you picked another preset. A pick on a bike, scooter or boat no longer replaces your car preset.
- Height and Side step 0.5 ft (0.15 m) per press. Smaller steps don't show in the game.
- Hills and highway ramps no longer throw the drones under the car or high over it. The drone rides the car's climb and descent, and follows the slope behind the car on the way down. A low chase shot on a steep descent keeps its lens off the road behind the vehicle.
- Every preset keeps its own Height on hills, drone floors and the road clearance. A drone or chase shot set low stays low instead of being lifted to a fixed floor.
- Flying drone (dynamic) drifts left and right and up and down all the time. It pulls back as it climbs, comes in as it drops, and the lens opens as speed goes up. Under a bridge or in a tunnel only the height changes.
- Flying drone (dynamic) animates with time at speed. About 2.5 s over 54 mph starts a pursuit shot that climbs, pulls back and opens the lens. A long cruise pushes slowly in and out. A few seconds stopped or crawling comes in closer with a wider lens. Each one eases in and out.
- Bridge and tunnel look-ahead grows with speed, from about 22 m at a crawl to about 78 m at highway speed. The open-sky gap that still counts as the same span grows with speed too, and a near probe keeps a short deck in view until the car reaches it.
- Drunk cam sways pitch and yaw on Flying drone and Flying drone (dynamic) again. The drone aim rebuild after collision was dropping it, leaving only the roll.
- Motorcycle, bicycle and scooter chase shots follow the path the ride is travelling. A left-right steer or a turn swings the lens after the rider, then it comes round. The old follow locked the shot behind the bars, so steering felt stuck and then stepped.
- Flying drone and Flying drone (dynamic) ignore street signs, lamps, poles and traffic lights. Under a bridge every preset drops under the deck. Drones hold their height through a short gap between spans.
- Rider close scales with the measured bike. Height can sit down at the bars, pitch can look up, and Distance can sit closer than 10 ft.
- The mod is now CineCam. Earlier releases used the name ViceCam.
- The overlay menu uses the CineCam logos. A live install writes those files under new names, so VISE cannot keep showing the old ViceCam art from cache.
- Default keys are F2 for the menu and F3 for the camera. An old save that still has Page Up and Page Down moves to F2 and F3. A key you rebound yourself stays.
- The Camera tab opens on the vehicle you are in. Left and Right, or the mouse, change the preset or a slider live. Esc closes the menu.
- Opening the menu freezes in-game input, including gas and brake.
- Motorcycle looks can sit lower than 5 ft. Off-road motorcycles keep a smaller climb lift.
- The named preset stays global. Entering another vehicle never swaps Cinematic chase, Street chase, Low and tight, or any other chosen look. Distance, height, pitch and FOV sliders keep the preset values.
- Motorcycles and off-road motorcycles come up on Rider far. Leaving them restores the global look. A preset picked on the bike lasts for that ride. Bicycles keep the global preset.
- Electric scooters come up on Scooter. The FAN-E and Boomazoom stay on the Electric scooter body even when the game lists them with the bikes. Leaving restores the global look. A preset picked on the scooter lasts for that ride.
- Motorboats, speedboats and jet skis come up on Rider close. Leaving them restores the global look. A preset picked on the boat lasts for that ride. Yachts and work boats keep the global preset.
- Vehicle bodies come from the VISE catalog, then model-type natives, then `GET_VEHICLE_CLASS`, then size. Each measured car frames the chosen preset. Distance and height follow that car's box. Pitch stays on the Pitch slider.
- Camera Preset cycles the global library. Pin this vehicle can correct a wrong body for framing and burnout family. It does not change the preset.
- Close burnout and 360 shots scale in for motorcycles, bicycles, quads and carts. Cars, sports, muscle and supers stay on Close. The tire shot moves out with a longer or wider hull.
- Save settings stores the one live look, the active preset, the per-family burnout zooms, Input mode, Auto-center and the overlay theme.
- Docs now mention VISE 0.8.1.

### Fixed
- Coming out of Focus brings CineCam back in about a second. After Focus the frame rate climbs, and CineCam read that as a slowed clock, so the game camera could stay up for 5 to 20 seconds. Frame time now only carries Focus for a moment past the chord, the ability flags, the time scale or a draining meter. Focus also skips the full combat return delay, and in a mission it no longer counts as a firefight. `vise.log` names what held Focus last.
- Backing up a hill keeps the rider in frame. The reverse shot read the hill as if the lens were still behind the car, so a nose-down car lifted the lens and tipped it down until the rider left the frame. Hill lift and lens tilt now follow the slope on the lens side, and the crest lift stays off while the lens is in front.
- Low shots like Rider far no longer cut to a new height when the road rises under the lens. The ground floor snapped the lens up in one frame and dropped it back the same way. It now eases up over a few frames and settles back down slowly.
- Right-stick look feels closer to vanilla. Yaw and pitch move together, the stick ramps in past the dead zone with a response curve, and a frame where the game camera holds still no longer swaps in a different speed. While the game camera is frozen, the stick uses the look speed learned from the game camera, so your Look Sensitivity carries over.
- Looking up stops smoothly where the car would leave the frame. It used to stop in 2 degree steps, most visibly on close, narrow-lens presets like Rider close and Cinematic chase.
- The F2 menu background fades smoothly. It used to draw the gradient in four flat bands with dark seams between them.
- The phone camera and streaming apps render cleanly in a vehicle. Taking out the phone stops steering the game's streaming focus, HD area and streaming view at once. After the glide, the driving camera is removed instead of kept active behind the phone. CineCam also stays off while a phone app's own camera is on screen, even when the phone checks drop out, and comes back once the game camera returns.
- Mouse and keyboard stay on the game's native look while CineCam is on. The script camera keeps look enabled, closing F2 gives the mouse back on that same tick, and chase look copies the game mouse instead of a second smoothed stick path.
- On water the road band sits just above the surface. It used to lie on the water, or on the seabed when the ground query found the bottom.
- Rider close on a motorboat, speedboat or jet ski sits just behind the stern. The hull length no longer scales that shot out like a chase cam.
- The boat chase shot stays steady while you drive. Wave pitch no longer lifts and dips the camera like a hill, and Rider close keeps a little room behind the stern so the hull keep-out does not snap.
- Motorcycle hard turns and drifts keep the camera behind the bike. Keep-out follows lean, a wall beside the shot starts the boom pull early, pitch chatter stays on the road, a wheelie lowers the shot, and a front wheelie stop raises it.
- Motorcycles, scooters and bicycles keep a straighter camera yaw. Lean and small left or right corrections stay on the vehicle, and the shot follows the path.
- A continuous climb keeps the usual camera height. Extra lift comes in as the slope eases over a crest, and the rise stays gentle on roads, bridges, dirt and open ground.
- Burnout, left and right 360, reverse and the return to chase ease between shots. Keep-out no longer snaps the lens when a swing passes close to the body.
- Hold RS for an instant look behind on every vehicle and every camera view, including boats, bikes, aircraft and Rider close.
- Drive-by and Dead Eye now glide out of CineCam the same way they glide back in. The handoff starts on the shot already on screen and eases to the game camera.
- Look around follows the mouse on the game's native keyboard and mouse, and on vise-mnk. Mouse deltas, disabled look controls and a still hidden camera no longer leave the chase shot stuck. The right stick path is unchanged.
- MKB no longer uses the Controller chase return. Holding gas or reverse keeps the mouse look, and Auto-center stays Off.
- MKB keeps the same chase distance, height, pitch and FOV as Controller. Hold right click and the mouse looks around, including a full 360 and up and down. Right click no longer hands the camera off as aim.
- The F2 menu pointer follows the mouse again on MKB, including vise-mnk mouse look on the virtual right stick. Controller mode no longer draws that pointer.
- Collision passes through every vehicle and ped, including a failed entity-type read and an invalid hit handle on a car-sized body. Walls still stop the camera.
- The lens keep-out gap is larger, so a bump, scrape or near miss cannot put the near plane through the mesh.
- Keep-out always pushes the lens out of the car body, even when that move is longer than 2.5 m.
- LOD hold raises the car to at least 2000, never below the distance the game already had, then restores it only when `GET_ENTITY_LOD_DIST` shows a confirmed drop. A lagging or stuck GET no longer rewrites LOD, and there is no keep-alive rewrite. Rewriting the detail distance rebuilds the drawable and pops the body. On far shots, streaming focus stays on the car and the HD area sits on the road ahead and only grows far enough to cover the lens, the car, and the asphalt 10 ft out. The radius never goes past 80 m, so road and lamp models keep their textures.
- Burnout family follows the catalog body. A sports car is no longer promoted to the Far truck shot because its bounding box is long or wide.
- Chase elevation now follows each measured car. A taller or longer hull scales distance and height from the box, and look up or down stays behind the tail or above the roof so the body does not clip out of frame or pop.
- The Height slider raises and lowers the camera. It no longer rewrites pitch, so Height and Pitch stay separate on every body and preset.
- Rider close keeps 10 ft back, 5 ft up, pitch -5 and FOV 60 on a motorcycle. Rider far keeps 18 ft back, 7 ft up, pitch -8 and FOV 60. Street chase on a motorcycle keeps its 13 ft, 6 ft, -13 and 80 degree look.
- Collision keep-out uses the real box on large hulls, including yachts and aircraft, instead of falling back to a sedan box.
- On far shots, road textures stay loaded beside the car, including the asphalt 10 ft ahead. The HD area sits on that road and stays tight enough for the lens, instead of growing into a wide bubble that starved the nearby surface.
- High drone, Flying drone and Chopper chase keep following the car through a hard turn or drift. The drift lean and the 360 flank stay on the traditional chase shots, so those higher views no longer jitter against them.
- Camera collision ignores trees, bushes and leaves, so a trunk beside the road no longer yanks the shot. High drone and Flying drone wander 1 to 4 degrees in elevation, ease down before a bridge they can fit under, and climb over a gap that is too low.
- High drone and Flying drone keep their own shot while reversing, spinning a 360, or holding a burnout.
- Under a bridge, High drone and Flying drone drop to that deck's clearance, fall behind while the car runs ahead, then catch up and climb back after the span.
- High drone and Flying drone can auto-zoom with the road and the car speed. Drone zoom in and Drone zoom out set the lens limits.
- Flying drone, High drone and Chopper chase stay behind the car on hard turns, drifts and near misses, so the road ahead of the turn stays in view.
- After a left or right turn, the camera eases back behind the car. Look recenter uses the same ease.
- In a tunnel, High drone and Flying drone drop just over the roof, tighten the lens by about 5 to 6 degrees, and keep the road ahead in the shot.
- RS look-behind keeps the same height, distance, pitch and FOV. Only the view angle flips.
- High drone, Flying drone and Chopper chase follow the Height and Pitch sliders.
- Chopper chase holds camera elevation. Height stays on the slider inside 85 to 115 ft, default 100 ft. Speed, hover and hills no longer lift or drop the shot unless that band is crossed. Pitch stays on the Pitch slider. A wall that pulls the heli in keeps that height and looks down far enough to keep the car.
- High drone, Flying drone and Chopper chase stream vehicles, lights and fog from the script camera, so those views no longer drop to low LOD.
- Under a bridge or in a tunnel, Chopper chase eases into a street-chase shot so the car and the road ahead stay in view, then eases back to the heli.
- Burnout and the 360 stay off on High drone, Flying drone and Chopper chase.
- When a high camera sits inside a tree canopy, the shot eases to the clearer side of the road, turns back toward the car, and eases home when the view opens.
- Flying drone stays off the road. The open-road floor is about 16 ft, a bridge or tunnel duck still clears the asphalt, and tree canopy no longer counts as a ceiling. High views prefetch collision along the lens and hold a higher LOD scale.
- Chopper chase no longer has a searchlight beam. The toggle, follow delay and sway are gone from the menus.
- The offline harness now has a pop oracle. It fails a tick when the script camera clips the body or the near plane, when the HD mesh drops, when LOD is rewritten on a mesh that is already held, when a far shot loses focus or the HD area, or when a close shot steers streaming at all. The pop scenes include traffic, a failed entity type, an invalid hit handle, close shots, walls, and every body. Vanilla view with CineCam off stays clear.
- RS look-behind no longer pulls the rear view in toward the car or pops the body. Collision used to carry the wall behind the car onto the new shot in front of it. Now the cut drops the old side's probes, and keep-out no longer eases the lens across the car. Release goes straight back to the distance the rear shot had, as long as the car has not moved.
- A wall in front of the car moves the RS rear view at once, and the lens turns so the car keeps its place in the frame.
- Camera probes skip your own car. A hit on the body that comes back without a usable handle counts as the car out to its measured box. A long hood, an SUV or van nose and a truck cab no longer read as a wall.
- A passing car whose handle does not come back no longer pulls the camera in or lifts it, even for a frame. A roof probe looks for a car-height top first, and the camera holds its distance until it answers. Low barriers, tall walls and buses stay solid.
- On far shots, while RS or the reverse shot is up, the HD area sits on the road behind the car, where the lens is looking. On Chopper chase the streaming focus glides across the car on RS. It used to jump about 30 m in one frame.
- A high camera buried in a tree canopy tilts just enough to keep the car in frame.
- Flying drone elevation drift starts from the same point each time a flight view comes up, so earlier drives no longer change it.
- The harness covers RS with a wall behind and in front of the car, an invalid hit on your own car, invalid traffic in the first frames, the HD area and chopper focus on RS, and RS in the pop oracle, parked and at speed.
- Rider close now sits 4 ft up, and Rider far sits 4.5 ft up.

### Upgrading from 1.3

Run the installer again. Earlier releases installed as `vicecam.luau` and `lib\vicecam_*.luau`. The installer now writes `cinecam.luau` and `lib\cinecam_*.luau`, removes those old ViceCam scripts, and carries `scripts\.data\vicecam.json` over to `scripts\.data\cinecam.json`. It also removes CoilCam scripts, retired modules, and the old `ViceCam_*.png` menu art. A 1.3 save keeps its camera look. Old 2.0 category saves stay unused for the live camera. The saved global preset and look win. Custom presets stay. Auto-center stays as saved. Old Page Up and Page Down binds move to F2 and F3.

## [1.3.0] - 2026-12-19

### Release notes

ViceCam now changes the driving camera shot and leaves the rest of driving to the game. Focus, markers, the loadout, reverse, look and steering stay vanilla. Car shops and mod shops give the camera back, and Home previews the car while you customize.

Look around follows the game's mouse and stick, including up and down. After you let go while driving, the chase shot centers again. **Camera > Auto-center** matches the game's Vehicle camera auto-center: Console, Off, or 1.5 s. Reverse, drift and 360 shots ease in more slowly. Collision keeps the lens outside walls and the car, and the car's detailed model stays loaded at speed in town.

Defaults start on Cinematic chase, Auto mode, turn arrows off and drunk cam on. Burnout zoom pulls back for larger vehicles.

### Added
- Hold LB / Tab and the game camera comes back for the loadout wheel. A tap still holsters. The script camera used to swallow that hold.
- Car shops and mod shops give the camera back to the game, so the shop menus and angles work. **Camera > ViceCam in mod shops** is off by default. Turn it on if you want ViceCam to stay while you customize.
- **Home** previews the car with ViceCam while a shop has the game camera. Press it again to give the shop camera back. The key is rebindable under Hotkeys, and a small hint shows the current key while the shop is up.
- **Burnout zoom** in the Camera menu: Auto, Close, Mid or Far. Auto keeps Close on cars and motorcycles, the original tire shot. Mid is for SUVs, vans and pickups. Far is for trucks and buses. The 360 diagonal uses the same family, so a large vehicle stays in that shot too.
- Look around now includes up and down, at the game's own mouse and stick sensitivity. Looking up or down tilts the boom around the car, and the lens stays with it.
- **Camera > Auto-center**: Console, Off, or 1.5 s. Match the game's Vehicle camera auto-center. Console keeps the vanilla delay. Off leaves the look where you put it. 1.5 s waits 1.5 seconds after you let go.
- The Quick Navigation control hands the view back even when D-pad Down is not the mapped button. R3 on that overlay sets a destination. It does not become a rear-view shot.
- The Debug camera row names the burnout zoom in use. `vise.log` now prints the ViceCam version on load.

### Changed
- LS + RS hands the view back to the game, so Focus look and highlights stay vanilla. In 1.2, Dead Eye kept the ViceCam template and the right stick turned that lens.
- Focus, markers, the loadout and shops hide the arrows and the road band while the game camera is up, the same way the phone already did.
- Look around copies the hidden gameplay camera, including up and down. ViceCam never resets that hidden camera. Drive-by and Focus keep the game camera as you left it.
- While driving, the chase camera centers again after you let go, even when the hidden camera stays still under the script cam. If the game camera does swing home, ViceCam follows that auto-center. Console waits 1 second, 1.5 s waits 1.5 seconds, and Off leaves the look where you put it.
- Reverse flip waits a full second of backing up, and the swing itself is slower. Coming home on gas is slower too, so a tap of reverse or a stab of throttle does not whip the view.
- Drift cam swings less far and eases in more slowly. The 360 flank shot eases in and out on its own slower timing.
- Defaults now match the current saved setup: Cinematic chase (25 ft back, 6 ft up, pitch -6, FOV 50, smoothing 2.5, effects 1.5x, drift freedom 85%), Auto mode, turn arrows off, and drunk cam on. Coil V15 stays in the preset list, with drift freedom at 35%.
- A saved value that still equals an old default moves to the new one. That covers Hotkey mode, Coil V15 camera values, arrows on, drunk cam off, effects 0.7x and drift freedom 50% or 35%. Values you chose yourself stay.
- **Reset camera** and **Reset all** now load Cinematic chase.
- Turn arrows appear in full, with the animated glow already running. They stay full longer on approach, then fade out closer to the turn. Fade length now describes that fade-out.
- Leaving a vanilla camera glides back into ViceCam from the shot already on screen. Drive-bys, the phone, markers, the loadout, shops, cutscenes and the camera toggle all use that same return.

### Fixed
- Unarmed Focus hands the screen to the game camera at once. ViceCam no longer stays up and fights Focus look or highlights.
- Focus stays with the game after LS + RS come up. A slowed clock or a draining Focus meter holds that handoff, so ViceCam does not glide back in while Focus is still running. A slowed clock on its own does not invent Focus.
- ViceCam no longer treats a Focus camera flicker as a foreign script camera. Cutscenes and fades still take the screen.
- Releasing LS first, or pressing R3 during Focus, markers or the loadout, no longer becomes a rear-view shot. A separate R3 still looks behind.
- Holding gas or reverse no longer keeps the camera from centering after you look around. Throttle twitch on the hidden camera is ignored unless you are actually looking.
- After reverse, look still comes home even if the hidden camera stays swung out. A late hidden-camera return no longer pulls a centered shot off the car.
- Reverse flip waits while you look around, and it ignores the game's own reverse camera swing. Press gas and the chase shot comes back, even if the car is still rolling backward. Look still works in reverse when the hidden camera is frozen.
- Mid-drive, the chase camera returns behind the car after you look around, even when the hidden gameplay camera stays still.
- Look around now honors Console, Off, and 1.5 s. Set **Camera > Auto-center** to the same choice as the game's Vehicle camera auto-center.
- The camera no longer drifts ahead of the car when you stop. Sparse position updates are bridged for a short lead, then the pivot comes back onto the car. This was easiest to see from the side.
- Walls shorten the boom without pushing the car out of frame. The camera moves back out once the wall clears.
- Collision keeps the camera outside your car. A wall close behind used to shove the lens into the body, and the car vanished in chunks. This holds on every preset, including burnout, reverse and look-behind.
- A late probe no longer lets the lens jump through a wall. If a ray runs out of restarts in traffic, the last wall hit is kept.
- Collision camera moves ease in more slowly at high speed, so a wall does not snap the shot. The boom looks a little farther ahead so the ease can start before the wall arrives.
- A small rise no longer lifts the roof into the camera. The view follows the bump faster than a drop, and the lens stays outside the car.
- The car's detailed model is held again if the game drops it, without rewriting the detail distance every tick. That stops the body popping at speed, especially in the city.
- While ViceCam renders, streaming focus and the HD area stay on the car. The body no longer drops out at speed in town, or when a turn or drift swings the camera. Both are released when the view closes.
- The shop check now matches a real visit. A stopped car counts when it is frozen, or when it is inside an interior with the engine off or the doors locked. Engine off alone is not a shop.
- Turn arrows wait until every chevron has an object, then appear as a full row. A partial row used to show while the rest spawned. The object pool stays filled before the row is on screen, so the first frame is complete.
- Driving with the menu closed never disables a game control. Look, Focus, markers and the loadout leave the game's own inputs alone.

### Upgrading from 1.2

Run the installer again. Your custom presets carry over. ViceCam updates old default values for camera mode, camera placement, arrows, drunk cam, effects strength and drift freedom. Turn arrows start off until you switch them on under **Arrows > Turn arrows**. Focus now uses the game camera.

[1.3.0]: https://github.com/etaif725/CineCam/releases/tag/v1.3.0

## [1.2.0] - 2026-12-18

### Release notes

Follow your GPS right on the asphalt. At the next junction, a pulse sweeps across the chevrons above traffic and points you into the turn. The route turns red over the last 80 metres and clears when you arrive.

The chase camera now ducks under low ceilings and rises over walls to keep your car in frame. Hold the right stick click for a quick look behind you. Release it to snap back to chase. In Dead Eye, the right stick stays in charge even when you reverse.

### Added
- The road band and turn arrows fade to red over the last 80 m of a GPS route.
- Neon turn arrows. A level row of glowing arrows stands side by side across the far side of your next turn, above the car roofs, every tip pointing into the turn. Each arrow is two nested chevrons, and Arrows > Arrows sets how many, 1 to 4. A right turn reads left to right and a left turn mirrors it. On a U-turn the arrows arc over the top like the U-turn sign. The row flickers on, then a single pulse lights each chevron in turn. Glow at zero turns off the pulse and keeps the route colour.
- Road band. Your GPS route is laid on the road in the route color, starting a few car lengths ahead and reaching out to 315 ft. It's solid, since the game dithers anything see-through. It's its own switch (Arrows > Road band), so it works with the arrows or without them. Road opacity sets how solid it is.
- Your own waypoint now always wins over a mission route, the way the minimap shows it. Before, a mission slot holding a route the minimap didn't draw could take over, so the arrows showed in pink at the wrong turn.
- Two rows on the Debug page: Road band, and Objects (the game objects the arrows and the band use).
- A Collision row on the Debug page shows what stopped the camera and whether the car is in view. Probes see foliage is off by default, so trees and leaves stay out of the shot.

### Removed
- **Motion blur** and **Scenery warp** are gone from both menus. GTA VI 1.0.2.1 doesn't draw blur on a script camera, and it has no warp effect a script can play, so neither switch did anything. ViceCam still clears any blur an older version left on the camera.
- **Size** and **Hide behind objects** are gone from the Arrows menus. Game objects come in one size, and the game covers them by itself. Saved files that still have them load fine.

### Fixed
- Arrival clears the road band and turn arrows. ViceCam ignores old mission routes left in GPS slots when you reach a waypoint or mission destination.
- Road and turn chevrons can reappear after the game unloads their objects. Short approaches keep a final road chevron closer to the destination.
- Cutscenes and the game's in-engine scenes no longer play through the ViceCam view. When one starts, the camera, the arrows, the road band and the speed effects all switch off at once, like they do for the phone. A mission's own camera shots are left alone, and fades to black count too. Before, ViceCam could make its camera again in the middle of a scene and cover it, and the arrows and effects kept drawing. About a second after the scene ends, ViceCam eases back in. It only watches for scenes while you're in a vehicle, since on foot it has nothing on screen. The Debug page has a Scene row that says what paused it.
- Camera collision keeps your car in the shot on every preset. When a wall pulls the camera in, the lens turns to keep the car where it was in the frame. Before, the car slid off the bottom of the screen.
- With a wall right behind the car, the camera comes in front of it and rises over the car. It used to stop inside the wall.
- In garages and tunnels the camera stays under the ceiling, behind the car. It used to end up above the slab.
- A low wall or a hill crest that hides the car lifts the camera until the car shows again. Then it settles back down.
- Poles, signs, bins, people and passing cars no longer pull the camera in. A wall behind a bus still does.
- The low shots, like the burnout and Low and tight, stay above the road on hills.
- The rear view on RS no longer bobs up and down. Up and down now come straight from the right stick, and the press itself does not tilt the shot.
- The car flickers or drops to a blocky model on every view except Cinematic chase. The scripted camera now keeps a tight near plane, and the car you are in stays on its detailed model from a high or wide shot too.
- Long drives with the GPS on no longer stop ViceCam at random. Drawing the arrows on the overlay could run the script out of its tick budget, mostly on long sessions with lots of routing. The arrows don't use the overlay at all anymore.
- The arrows no longer slide, flicker or jump when you look around or the camera moves.
- The arrows no longer show on top of people and cars that are in front of them.
- The arrows and the road band no longer show up with no waypoint and no mission. The game can leave an old route sitting in a mission GPS slot, and ViceCam used to follow it to nowhere. A mission route now has to pass within 40 m of your car to count. The Debug page's route row says when a slot was ignored.

### Changed
- The drunk cam now defaults to 0.5x intensity and 0.5x sway speed.
- The nitro FOV punch now defaults to +3 deg, and that is the most nitro ever adds on any preset. Effects strength can make it gentler, never wider. If your settings or saved settings still hold an old default (+14 deg, or 1.0x for the drunk cam), they move to the new one. Values you chose yourself stay.
- A 360 is a high diagonal on the car, still aimed at its middle. A right drift keeps the camera on the right flank, and a left drift mirrors it. The shot eases in and out the same way the burnout does.
- In Dead Eye the template stays where it is, and nothing else moves the lens. The reverse camera, the drift cam and the burnout cam stay off, and the game's own aim does not turn the view. The right stick is the only control, parked or driving. The view holds until Dead Eye ends, then goes back to the template.
- Letting go of RS restores the chase view immediately, parked or driving forward. ViceCam ignores the game's own rear-view animation until its camera settles behind the car.
- The road band fades out as you reach it, the same way new pieces fade in. It used to vanish at full brightness, and at speed that was a single frame.
- Raised arrows and road chevrons now refresh their own HDR glow every frame. The brightest colour channel gets the most boost to keep waypoint blue and mission pink distinct in daylight. The moving light still pulses only on the raised arrows.
- Holding the right stick click while stopped or driving forward cuts straight to the rear view. You can still look around. Backing up still uses the reverse flip.
- Presets only set camera values now: distance, height, pitch, lens, smoothing and effect levels. Every behavior works on all of them, including the burnout cam, the 360, the rear view and Dead Eye. The burnout cam used to work only on Street chase, Low and tight and Cinematic chase.
- The arrows and the road band are real objects in the game now. The game draws them, so buildings, people and passing cars cover them, and the camera can't move them.
- The arrow row is planted just past the corner, where the approach meets the exit, snapped to the road. It's placed once per turn and then stays put. It used to run along the lane, so from behind the car the chevrons piled up into one smeared stack.
- Road opacity defaults to 100% again, and the band no longer fades up from faint near the car. Both left it see-through, and the game drew it as a checkerboard dither. A saved 60% that you never changed moves to 100%.
- Under a bridge the arrows drop to fit below the deck. If there's no room above the cars, that turn skips them.
- Opacity is now Brightness, and Glow sets the neon light that runs along the chevrons.
- Chevrons (2 to 6) is now Arrows (1 to 4), two chevrons per arrow. A saved chevron count carries over as half as many arrows, rounded up.

### Upgrading from 1.1

Run the installer again. Your saved presets carry over. ViceCam updates the old default values for nitro FOV, drunk cam and road opacity.

[1.2.0]: https://github.com/etaif725/CineCam/releases/tag/v1.2.0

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

[1.1.0]: https://github.com/etaif725/CineCam/releases/tag/v1.1.0

## [1.0.0] - 2026-12-17

The first public release.

### Release notes

ViceCam gives you full control of the car camera in GTA VI. Put it anywhere from bumper-close to a high drone, swing it around with your mouse, and follow your route with glowing 3D turn arrows that sit right in the street. It starts on the Coil V15 drone view, and from there the shot is yours.

- Eight built-in camera presets, including two close-up Rider views for motorcycles, plus ten slots for your own
- 3D turn arrows in mission pink or waypoint blue, covered by the buildings and cars in front of them
- Smooth handoffs to the game's own drive-by and phone views
- A GTA IV-style drunk cam for cars and bikes
- An in-game menu on Page Up, with the same settings in VISE Menu

Needs VISE 0.7.0 or newer with vise-luau.asi enabled, on GTA VI 1.0.2.1.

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
- Focus mode (Dead Eye) hands the screen to the game camera, and it won't cut into a drive-by.

**Drunk cam**
- A woozy GTA IV-style sway with intensity and sway speed settings. Cars, motorbikes, quads and bicycles only.

**Menus and setup**
- In-game menu on Page Up, styled after VISE Menu, with a tip for every row.
- ViceCam pages in VISE Menu under Extensions & Custom Menus.
- Feet or meters, rebindable keys for keyboard, mouse and controller, and automatic saving.
- Debug page for bug reports.
- Double-click installer (`Install ViceCam.cmd`), with a portable install through `install.ps1 -Target`.

### Upgrading from a pre-release

Early test builds were called CoilCam. The installer removes the old CoilCam scripts and carries your settings over the first time you run it.

### Known issues

- Tested with VISE on GTA VI 1.0.2.1. Other builds may behave differently.

[1.0.0]: https://github.com/etaif725/CineCam/releases/tag/v1.0.0
