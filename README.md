# Penetrator: Afterlight

A playable native Windows enhanced-retro reinterpretation of the Spectrum game.
Built in Godot 4.5.1 with original procedural graphics and synthesized audio.

## Play

Run `build/PenetratorAfterlight.exe`. The executable contains the game data;
no Godot installation or original tape is needed. Alternatively open
`project.godot` in Godot 4.5.1 and press F6 with `main.tscn` open, or F5.
Requires 64-bit Windows and an OpenGL 3.3-capable graphics driver.

Fly through four cavern sectors, bomb the neutron depot's exposed core, then
escape through the four sectors in reverse order. Guns cannot destroy the core.

Surviving radar stations build missile accuracy: each encountered station adds
8 percentage points to the network, capped at 100%. Stations keep contributing
after they scroll away, and strength carries between sectors. Destroying a
linked station removes 8 points immediately, including at maximum strength.
Without radar missiles rise vertically; stronger radar adds tighter horizontal
steering and better prediction of your moving position. Missiles tilt into
their flight direction. The HUD shows current radar strength and turns its
label red above 60%. Bomb towers early to keep the network weak.

Radar strength resets to the sector-entry value after a death, is preserved in
Assisted checkpoints, and clears for a new mission. Old checkpoints without a
radar field continue with zero entry strength. This is a continuous-steering
adaptation of the original's probability-based accuracy logic.
Missing the bombing run loops the approach so the objective remains reachable.

| Action | Keyboard | Controller |
| --- | --- | --- |
| Fly | WASD or arrows | Left stick or D-pad |
| Fire | Space | A / bottom face button |
| Bomb | X | X / left face button |
| Pause / resume | Escape | Start |
| Fullscreen | F11 or settings | Settings menu |

Keyboard bindings are editable in Settings; assigning an occupied key swaps
the two bindings. Escape cancels binding capture. Arrow keys remain available.
Music and effects have independent volume controls.

## Audio

The new score and effects take their lead from the original 48K beeper:

- Firing uses a short stepped rising pulse chirp; bombs use a stepped falling cue.
- Explosions combine crunchy held noise with a low pulse; damage has a distinct
  alternating falling tone rather than sharing the explosion sound.
- Checkpoints borrow the original rising phrase's pitch contour.
- A new 16-second chiptune arrangement uses estimated notes from the original
  stage cue, with pulse lead, bass, light arpeggios, and restrained percussion.
- Title fireworks have quieter rising launch whistles and noise crackles.

Pulse edges are band-limited and envelopes fade to avoid clicks. Explosions and
damage briefly duck the music. Audio is newly synthesized, not sampled from a
Spectrum recording. Original beeper note tables are decoded into
`data/audio_reference.json`; pitch estimates and new timing are adaptations.

Audition files are in `build/audio/`: `music.wav` and `effects-showcase.wav`.
The showcase plays shot, bomb, explosion, damage, checkpoint, firework launch,
and firework burst in that order. To regenerate them:

```powershell
python tools/import_audio_reference.py
& .tools/godot/Godot_v4.5.1-stable_win64_console.exe --headless --path . --script tools/audio_preview.gd
python tools/check_audio.py
```

The title screen redraws the original hand-drawn Penetrator logo using smoothed,
antialiased curves fitted to the recovered pen paths, with a quicker reveal and
colourful animated pixel fireworks. The 380 original ink stamps are retained
in the source data. The menu is immediately usable while the logo draws.

The open-sky top edge limits movement without damaging or repositioning the
ship. Cavern wall contact still causes damage, but resolves at the touched wall
rather than moving the ship to the middle of the corridor.

Assisted gives three shield hits per ship, five ships, slower flight, and a
persistent checkpoint at each sector's start. Classic gives one hit, three
ships, and session-only sector restarts. Death resets the current sector and
rolls its score back to the checkpoint. Lost lives remain lost. Starting a new
mission replaces the previous continuation. Settings and high scores are saved
in `%APPDATA%/Godot/app_userdata/Penetrator Afterlight/afterlight.json`.

## Build and verify

The development tools downloaded for this workspace are under `.tools/`.
To set up elsewhere, download Godot 4.5.1 Windows and its export templates
from the official Godot archive. Place the Windows export template executables
at `.tools/templates/windows_release_x86_64.exe` and
`.tools/templates/windows_debug_x86_64.exe`; the preset uses these local files.

```powershell
# Build the EXE and portable ZIP:
./tools/build.ps1

# Automated gameplay checks (uses a separate test save):
& .tools/godot/Godot_v4.5.1-stable_win64_console.exe --headless --path . --script tests/smoke.gd -- --test

# Original tape inspection (Python 3; SkoolKit is optional):
python tools/analyze_tape.py

# Rebuild terrain and ground-defense positions from the original TAP:
python tools/import_original_levels.py

# Recover the in-game title logo's ordered ink strokes:
python tools/import_title_logo.py
```

The mission data is in `data/stages.json`. Terrain is linearly interpolated
between the original four-pixel columns, enlarged to ten logical pixels each.
The five stages contain 528, 512, 512, 512, and 240 column records respectively.
Radar and missile positions come from the original object flags; drone waves
are additional remake content. Radar dishes continuously revolve about their
vertical axis, with staggered phases per tower, and freeze during pause.
The fixed 60 Hz simulation owns movement, collisions,
enemy behaviour, and stage transitions; rendering is independent. All visual
and audio asset sources are the drawing/synthesis code in `src/`, plus the
decoded original title strokes in `data/title_logo.json`.

## Fidelity and current limits

This is a native remake, **not a completed decompilation or an exact port**.
Terrain and ground-defense placements are now decoded from the supplied tape.
The depot core replaces the last adjacent radar pair, and flight turns around
before the depot's blocking scenery. Rendering scale, flight speeds, drone
waves, collision rules, and checkpoint/transition handling are remake adaptations
and have not been matched against an emulator recording. Original sprite and
animation tables still need annotation. See
`analysis/REVERSE_ENGINEERING.md` for confirmed findings and remaining work.

Automated traversal uses an invulnerable deterministic pilot; it establishes
progression and corridor clearance, not human difficulty balance. Physical
controller feel, listening tests, and a clean-machine Windows playthrough
require manual validation. The release is unsigned.
