# Validation record

Validated on Windows with Godot 4.5.1 stable (f62fdbde1).

- Editor import: successful, no script parse errors.
- Automated fixed-step checks: **55 passed, 0 failed**, no engine errors or
  shutdown warnings in the final run.
- All nine mission sectors traversed by a deterministic invulnerable pilot.
  Terrain clearance checks use the ship's three horizontal collision samples
  along the playable route, excluding the depot's scenery after turnaround.
  This verifies transitions, corridor clearance, and victory, not human balance.
- Combat checks cover gun-resistant core, bomb destruction, missed-drop retry,
  Assisted shields, invulnerability, and Classic death with score rollback.
- Checkpoint save/reload, pause, settings navigation, and transient-object bounds
  verified programmatically using a separate test save.
- Title, gameplay, and settings rendered and inspected at 1280 × 720 using
  OpenGL compatibility mode on an NVIDIA RTX 5060 Ti. Captures are in `build/`.
- Windows x64 release exported with embedded game data. Export log lists only
  the main scene, game/audio scripts, stage JSON, and engine resource metadata.
- Release EXE copied into an isolated folder containing no source project,
  started directly in gameplay using `-- --test --smoke`, rendered for 180
  frames, and exited with code 0. Log contained no game or engine errors.
- Radar rotation advances during flight and freezes on pause. Its projected
  rim differs between face-on and edge-on orientations.
- Radar network checks cover one-time station contribution, persistence after
  scrolling off-screen, destruction, saturation recovery, weak/strong steering,
  checkpoint continuation, restart rollback, and new-mission reset. In the
  moving-target test, maximum guidance reduces intercept miss distance to less
  than 30% of the unguided result.
- Holding up at the open-sky boundary for 180 fixed steps in Classic mode
  leaves the ship at the top without damage or teleportation. Ceiling/floor
  contacts in a cavern resolve locally, including during invulnerability.
- Title strokes are rendered as simplified, interpolated antialiased pen paths;
  radar percentages use unpadded decimal formatting.
- New beeper-inspired audio: seven effects plus a 16-second looping score
  generated and checked as mono 22,050 Hz, 16-bit PCM. Every stream is distinct
  and non-silent, with low endpoint discontinuity and no individual clipping.
  Music peak is 11,813 / 32,767; effects peak below 7,769 / 32,767.
  Loop duration and boundary checked. Listening judgement remains manual.
- Title logo starts undrawn, reveals all 380 stamps, and runs bounded fireworks
  for a simulated minute. The recovered ink mask matches the actual original
  Z80-rendered title: 4,336 pixels, zero differences.
- Packaged title screen tested for 300 rendered frames from an isolated folder:
  exit code 0, no engine errors or warnings. Final title capture inspected after
  allowing initial shader compilation and menu layout to settle.
- Each main sector has a screen window with at least ten placed enemies.
- Original terrain imported: 528/512/512/512/240 three-byte records, with
  radar/missile flag positions and stage/turn terminators retained.
- Portable ZIP includes the EXE, instructions, third-party notices, and Godot
  dependency licenses. It contains decoded level coordinates, but no original
  tape, machine code, bitmap assets, or Spectrum ROM.
- Original tape: all six checksums valid; loader decoded; SkoolKit load reached
  PC 32768; snapshot, loading screen, and raw code listing generated.

Not yet validated: physical controller feel, subjective audio quality, gameplay
balance by a human pilot, a clean-machine Windows install, and exact original-
game timing and sprite fidelity. The raw disassembly is not fully annotated.
