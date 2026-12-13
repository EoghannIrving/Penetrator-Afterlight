# Original tape findings

## Confirmed from PENETRAT.TAP

- File size: 40,010 bytes. SHA-256:
  `debc9a5084558ae014dc830ab3b14d5b0d39a94fe9cb47255c79cfc600ee7b23`.
- Six TAP blocks, all passing XOR checksums: three headers and three data blocks.
- BASIC program `penetrator`: 255-byte saved payload, auto-start line 5.
- Code block `s`: 6,912 bytes, header address 40,000. The loader **overrides**
  that address with `LOAD "s" CODE 16384`, placing it in screen RAM.
- Code block `p`: 32,768 bytes at 32,768 (`$8000`–`$FFFF`).
- Loader ends with `PRINT USR 32768`.
- SkoolKit 10.2 successfully simulated loading and stopped at PC 32768.

Decoded loader:

```basic
5 CLEAR 24575
10 BORDER 1: PAPER 1: INK 1: CLS
20 POKE 23659,0: PRINT AT 22,0;;
25 FOR x=23232 TO 23263: POKE x,9: NEXT x
30 LOAD "s" CODE 16384
40 POKE 23659,0: PRINT AT 22,0;;
50 LOAD "p" CODE
60 PRINT USR 32768
```

## Initial code observations

The entry at `$8000` disables interrupts, selects border colour 1, and polls
port `$FE` until a key is pressed. It calls `$8824`, clears bytes at `$B77D`
and `$B7A6`, sets SP to `$FFFF`, and continues through setup and a keyboard-
polling menu loop. These are instruction-level observations, not yet semantic
names for the game's routines. `$8000` begins executable code; the entire
32 KB payload must not be assumed to be code.

The selector at `$80FE`–`$812B` references `$D006`, `$D630`, `$DC30`, `$E230`,
and `$E830` while selecting the ASCII digits 1–5. New-game setup stores `$D003`
at `$B782`, and the runtime copies that player-state field to `$B76E`, then
to `$B76A`. The record format and bounds are now decoded below.

## Decoded terrain and ground defenses

The drawing loops at `$9E57`, `$9E68` and `$9854` advance IY in three-byte
steps, alternating `$F0`/`$0F` masks for four-pixel columns. Each record is
`[flags, floor_scanline, ceiling_scanline]`. The scanline-to-screen-address
conversion at `$9E75` confirms that these bytes are direct vertical coordinates.

The draw/spawn branches at `$98FC` and `$9924` mask the low two flag bits.
Type 1 selects the radar sprite state at `$C78E` and increases radar strength
at `$B7D2`. Type 2 selects missile state at `$C4D2`. Bit 2 tracks mutable drawn
state; `$89C2` checks bit 6 for stage transitions; `$89FC` checks bit 7 for the
turn marker. The first stage also has a bit-7 marker in its opening stretch.

| Stage | Start | Records | Radar flags | Missile flags |
| --- | --- | ---: | ---: | ---: |
| 1 | `$D000` | 528 | 19 | 30 |
| 2 | `$D630` | 512 | 26 | 41 |
| 3 | `$DC30` | 512 | 6 | 24 |
| 4 | `$E230` | 512 | 19 | 31 |
| 5 | `$E830` | 240 | 5 | 8 |

Stages 1–4 end at bit-6 markers. Stage 5 ends at its bit-7 marker, before the
unrelated bytes later in that memory region. All decoded scanlines satisfy
`8 <= ceiling < floor <= 179`.

`tools/import_original_levels.py` reproducibly imports these records into
`data/stages.json`, scaling four original horizontal pixels to ten logical
pixels, and scanlines 8–179 to 52–326. The depot's final adjacent type-1 pair
is represented by a single bombable core; this is an adaptation informed by
the special stage-5 sprite selection at `$9936`/`$99DC`, rather than an exact
reimplementation of that state machine. Other radar/missile flags are retained.
Added drone waves and projected rotating dishes are newly authored.

`python tools/analyze_tape.py` produces these local artifacts under
`analysis/generated/`:

- `tape.json`: offsets, headers, checksum results, source hash.
- `s.bin`, `p.bin`: lossless data-block extraction.
- `loading-screen.png`: decoded Spectrum bitmap and colour attributes, first
  flash phase only.
- `loader.txt`, `raw-disassembly.skool`, `loaded.z80` when local SkoolKit is present.

The raw listing mechanically disassembles data as instructions too. It is a
starting point, not a verified or reassemblable annotated source reconstruction.
Generated original assets and the tape are excluded from Windows exports.

## Title drawing recovered

The in-game title is distinct from the loading-screen illustration. Routine
`$8251` interprets a drawing stream whose table begins at `$EBBF`. Each path
starts with a Spectrum screen address and half-byte selector, followed by
direction/ink commands with run-length encoding. `$82A3` plots ink pairs over
four scanlines, then moves the drawing pen in one of eight directions.

`tools/import_title_logo.py` decodes this into 380 ordered rectangles spanning
256 × 116 original pixels. Its 4,336 ink pixels were compared with the actual
Z80-rendered screen after running from `$800E` to `$8042` in SkoolKit: **zero
pixel differences**. The remake now fits smooth antialiased curves to the
decoded pen paths, adapting the display scale and reveal duration. The raw
stamps remain available for comparison; the enhanced rendering deliberately
removes the original pixel stair-steps.
The fireworks are newly authored particles inspired by the original effect.

The reference rendering can be regenerated after `tools/analyze_tape.py`:

```powershell
$env:PYTHONPATH = (Resolve-Path .tools/python).Path
python .tools/python/bin/trace.py -s 32782 -S 32834 -m 15000000 analysis/generated/loaded.z80 analysis/generated/title-drawn.png analysis/generated/title-drawn.z80
```

## Radar accuracy

At `$9928` and `$9BF3`, the original adds the increment stored at `$B77C` to
radar strength `$B7D2`, saturating at `$64` (100). At `$956E`, it calls the
random-number routine `$96AF`, then compares that result against `$B7D2`.
This supports graduated steering accuracy rather than a binary proximity test.
Stage handling copies strength to `$B770` at `$89F6`; stage initialization
restores it through `$8B4B`, supporting persistence between stages/restarts.

The remake now maintains a 0–100 strength value. Each encountered surviving
station links once (+8), destroying a linked station subtracts 8, and off-screen
stations remain linked. Strength carries into the next sector and its saved
checkpoint; restarting restores the sector-entry value. Missile horizontal
steering rate and intercept prediction scale with strength. This deterministic
continuous steering and fixed increment are remake tuning, not an exact port
of the original probabilistic routine or later-loop difficulty scaling.

## Beeper audio references

The original switches the beeper through port `$FE`. The event dispatch at
`$A499` selects timed pulse cues using `$B977`–`$B979` and noise-like output
from memory-dependent delays at `$A41F`. The `$B977` path subtracts `$10`
from a delay before subsequent pulses, supporting a stepped rising chirp.
The remake replaces its earlier sine sweeps with pulse chirps and held noise
inspired by these behaviours; its durations and envelopes are newly authored.

Phrase interpreter `$A385` consumes four-byte records `[D, E, delta, repeats]`.
Bit 7 of D selects silence; the remaining D and E values control the two delay
halves, with an optional sweep delta applied between groups. Entry points
`$A378`, `$A37D`, and `$A382` select tables `$ECD0`, `$ED1D`, and `$EDCE`.
The decoded record counts are 19, 42, and 103. The delay routine at `$A40C`
provides an approximate pitch estimate, quantized to MIDI notes for the new
score. These estimates are not a cycle-exact transcription.

`tools/import_audio_reference.py` reproduces `data/audio_reference.json`.
The remake uses the stage-cue contour in an eight-bar 120 BPM arrangement and
the ascending phrase contour for checkpoints. Harmony, rhythm, percussion,
instrument synthesis, fireworks sounds, and mix ducking are new. No original
audio recordings or beeper machine code are shipped.

## Remaining fidelity work

1. Run `loaded.z80` in a debugger, record a complete reference flight, and log
   stage transitions, controls, frame cadence, movement bounds and scoring.
2. Annotate sprite tables and mutable state, including the original radar
   animation sequence. Create a SkoolKit control file for code/data boundaries.
3. Trace shot, bomb, radar and missile updates; document collisions and timing
   using repeatable input sequences rather than visual estimates.
4. Compare recorded original/remake play with equivalent input, checking stage
   overlap, depot behaviour, and return-flight timing against the imported data.

The current remake uses decoded original terrain and ground-defense positions,
with adapted mechanics and additional drones. It does not execute the original
Z80 code or include a Spectrum ROM.

Tools: https://github.com/skoolkid/skoolkit
