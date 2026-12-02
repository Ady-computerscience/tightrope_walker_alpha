# Tightrope Walker

A single-player balance game that trains attention, built in Godot 4.7 (GDScript). You are a stuntman crossing a tightrope between rooftop towers while short attention tasks interrupt the walk. Reach the last tower without falling.

The project was prototyped in Roblox Studio and ported to Godot so the team could use git, branches and pull requests. The balance and stage rules live in one pure-logic script (`scripts/tightrope_rules.gd`) with headless tests; `scripts/game.gd` builds the world, camera and input at runtime, and `scripts/game_hud.gd` draws the HUD. The walker is Grab3D's stylized elderly man; rooftop props are from the Kenney Holiday Kit. The original Roblox world export (OBJ and PNG) is kept in `assets/world` as source material and is not loaded by the game.

## Play

Open `project.godot` in Godot 4.7 and run the project (Play button, F5 on Windows/Linux, Cmd+B on macOS).

The game opens with a camera pan over the city and a title card with the controls. Press **Space** (or any step key after two seconds) to continue. Then:

1. **Story.** One screen says who the stuntman is and why he is crossing. **Space** continues.
2. **Practice level.** Five short lessons on the first rope, one task at a time (see below). **Enter** skips it, from the story screen or at any point during the practice.
3. **The run.** Three crossings, timed, with falls counted.

**Play again** and **R** start the run directly. The pause menu has a **Practice** button to go back to the practice level.

### Controls

| Action | Keyboard | Gamepad |
|---|---|---|
| Step with the left / right foot | **W** / **O** | **A** (alternates feet automatically) |
| Lean left / right | **Q** / **P** | Left stick |
| Release wire tension | **Space** or **E** | **X** |
| Respawn immediately during a fall | **Space** | |
| Skip the practice level | **Enter** | **Y** |
| Pause / resume | **Esc** | **Start** |
| Restart the whole run | **R** | |

Feet do not have to alternate on the keyboard. Balance and interruptions only begin once you take your first step onto the rope, so you are safe while standing on a roof.

### The practice level

The practice uses the same rope and the same rules as the run, but teaches one thing at a time and nothing in it counts. A prompt at the bottom of the screen says what to do, which key to use and how fast, and small dots show how far through the lesson you are.

| Lesson | What you do | Done when |
|---|---|---|
| 1. Stepping | Walk onto the rope with **W** and **O**. The pole is held steady. | 3 steps |
| 2. Balance | Keep the pole level with **Q** and **P**. | 5 seconds without falling |
| 3. Gust Warning | Lean away from the flag when the bar appears. | 2 correct answers |
| 4. Flanker Birds | Lean the way the centre bird points. Every second flock has outer birds pointing the other way. | 2 correct answers |
| 5. Wire Tension | Press **Space** when the warning shows. | 2 releases |

A fall in practice puts you back on the same step after a moment and you carry on with the same lesson. Correct answers so far are kept; only the balance timer starts again. When the last lesson is done the run starts on its own.

### The course

Four towers, three crossings of thirteen steps each. Reaching a tower sets a checkpoint and shows a `TOWER <n>: <STAGE>` title. The top banner shows the tower, step count, stage name, run timer and a cue line that tells you what to watch for. A Space prompt appears only when Space does something (release tension, or respawn after a fall). Each interruption ends with a `PASS` or `MISS` toast (`FAIL` when the wire snaps).

Balance is an inverted pendulum: the further you tilt, the faster you tip. Small, early corrections with **Q/P** keep the pole level. If the tilt reaches the limit you fall to the street; press **Space** (or wait) to respawn at the last tower you reached. Falls are counted.

A fall also shows how far you got: a card reads `YOU REACHED STEP <n> OF 13` with a bar of your progress, and a green **BEST** marker stays on the rope at your furthest step on that crossing until you walk past it.

Each crossing adds an interruption and keeps the earlier ones:

1. **Gust Warning** (every crossing). A flag appears for a moment on the side the gust will come from, then a one-second response window opens. Your first lean decides: lean **away from the flag** to pass. Leaning toward it, or not leaning in time, triggers a strong gust that knocks you off. Gusts come every few seconds and take turns with the birds so cues never overlap. The flag stands the same distance to the left or right of the stuntman with its cloth pointing away from him, and at night it glows with a bright outline.
2. **Flanker Birds** (crossings 2 and 3). Three birds fly in from one side, with a short warning beep just before they arrive. When they arrive you have one second to lean **the way the centre bird points**. The two outer birds sometimes point the other way; ignore them. Only a lean that starts after the birds arrive counts, so a lean you were already holding for balance is not taken as your answer. A gust accompanies every bird pass; the correct lean rides it out, a wrong or missing lean drops you.
3. **Wire Tension** (crossing 3). The corner gauge rises steadily and jumps with each step, and the wire jitters more as it climbs. Press **Space** to release the tension (half-second cooldown). From 55% a warning beeps once and a label beside the stuntman says `SPACE: release tension`. When the needle reaches the red range at 80% the label changes to `PRESS SPACE NOW!` and a countdown bar appears under the gauge; if it runs out the wire snaps and you fall. On this crossing the gusts, the birds and the gauge all run together.

**Lean arrows.** While a gust or bird answer is open, three arrows beside the stuntman point the way to lean. They show at full strength in the practice level and on the first crossing, fainter and a moment later on the second crossing, and not at all on the third, so by the end the player reads the flag and the birds without help.

The sky runs from blue daylight through sunset to night across the three crossings: the sun sets during the second crossing and the moon rises during the third.

Stepping off the last rope opens the finish card with your time, falls and best time this session. **Play again** restarts; **Stargaze** plays the ending camera move.

## Tests

Run the import once on a fresh checkout, then run the tests (replace `godot` with the path to your Godot 4.7 binary, for example `/Applications/Godot.app/Contents/MacOS/Godot` on macOS):

```sh
godot --headless --path . --editor --quit
godot --headless --path . --script res://tests/test_rules.gd
godot --headless --path . --script res://tests/test_scene.gd
godot --headless --fixed-fps 60 --path . --script res://tests/test_playthrough.gd
```

`test_rules.gd` covers path layout, cooldowns, tower transitions, checkpoints, gust warnings, birds, tension, the stacked final stage, deterministic seeds, two full successful runs and the practice lessons. `test_scene.gd` checks skyscraper construction, the three sky stages and celestial motion, HUD creation, the title and story screens, the practice level, gust flag placement, the lean arrows, the tension warning and step wiring. `test_playthrough.gd` lets a simple keyboard bot play the whole game through the real input actions (title, story, practice, three crossings, finish card), with one deliberate fall to check the fall card and the best marker. Add `-- --seed=5` to try another run.

## Sound

The sound effects in `assets/audio` are placeholders generated by `tools/make_sfx.py` (standard-library Python, no downloads, so they are our own files). Regenerate them with `python3 tools/make_sfx.py` from the repo root. The wind loop swells during gusts, footsteps alternate per foot, the flag and bird cues are positional so they pan toward the side they come from, a two-note warning beep plays just before the birds arrive and when the wire tension reaches its warning range, and the tension countdown ticks. `MASTER_VOLUME_DB` at the top of `scripts/game.gd` sets the overall level; pausing mutes everything.

## Changes after the alpha playtest

These follow the list of changes in our alpha playtest report.

| Change | What the build does now |
|---|---|
| 1. Practice level before level 1 | Five lessons, one task at a time, with a prompt for what to do, which key and how fast. A fall keeps your place. |
| 2. Show which way to lean | Three arrows beside the stuntman during a gust or bird answer, fading out over the crossings. The gust flag is redrawn so it can only be read one way. |
| 3. Cues easier to notice in time | Flag glows with an outline at night, a tension warning sits beside the stuntman and says when to press Space, and a warning beep comes before the birds and the tension countdown. |
| 4. Show progress after a fall | Fall card with the step reached, and a BEST marker on the rope. |
| 5. Short story intro | One story screen before the practice (text is `STORY_TEXT` in `scripts/game_hud.gd`). |
| 6. Early wind | Fixed. A lean held for balance when the birds arrived was taken as the answer on the next frame, so the gust blew at once. Now only a lean that starts after the birds arrive counts. |

The length (three crossings of thirteen steps) and the limit of three tasks are unchanged. The bench and presents, which were left floating past the last tower, now stand on the finish roof.

## Current limits

No difficulty settings yet, and the finish card does not yet break results down per interruption. Single player only.
