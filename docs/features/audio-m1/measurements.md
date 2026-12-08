# audio-m1 measurements

Plan alignment: mvp-plan @ 275bf29 · serves AC-12, AC-13 · beats 1–5 · pending: none

**What this file is.** Numbers measured by tools, on the files and builds in this branch. **Nothing here comes from
listening.** Whether the music is pleasant, the loop seam audible, the footsteps too loud or too quiet, or the mix
balanced is **unverified** (owner decision 2026-12-08: do not block on listening). Each section says how it was measured.

## Method

- Files: `ffprobe` for the stream facts, `ffmpeg` to decode each file to 32-bit float PCM at its own rate and
  channel count, then sample peak and RMS in Python (`scratchpad/measure_audio.py`, no numpy, not shipped).
- Gains: the `volume_db` of each entry in `data/audio/audio.json` is added to the file's level.
- Slider 10 is 0 dB on both buses (`AudioLevels.db_for(10)`), the loudest the player can set, so it is the clipping worst case.
  The default slider 7 is `linear_to_db(0.49)` = -6.2 dB.
- "Peak" is the highest sample of the decoded stream. It is not the level at the speakers (that depends on the
  machine's volume and hardware).

## File levels (measured with ffmpeg, sample peak and RMS of the decoded stream)

| File | Codec | Rate | Ch | kbps | Length s | Peak dBFS | RMS dBFS | Gain dB | Peak after gain dBFS |
|---|---|---|---|---|---|---|---|---|---|
| `music/home_loop.ogg` | vorbis | 44100 | 2 | 256 | 124.44 | -1.26 | -13.43 | -6.0 | -7.26 |
| `music/outside_loop.ogg` | vorbis | 44100 | 2 | 256 | 130.17 | -1.14 | -14.22 | -6.0 | -7.14 |
| `sfx/menu_move.ogg` | vorbis | 44100 | 2 | 160 | 0.04 | -1.13 | -17.33 | -8.0 | -9.13 |
| `sfx/menu_confirm.ogg` | vorbis | 44100 | 1 | 239 | 0.29 | -0.93 | -11.31 | -8.0 | -8.93 |
| `sfx/menu_back.ogg` | vorbis | 44100 | 1 | 239 | 0.06 | -0.96 | -21.25 | -8.0 | -8.96 |
| `sfx/interact.ogg` | vorbis | 44100 | 1 | 96 | 0.10 | -1.35 | -26.40 | -8.0 | -9.35 |
| `sfx/good.ogg` | vorbis | 44100 | 2 | 160 | 0.10 | 0.43 | -20.43 | -8.0 | -7.57 |
| `sfx/encounter_done.ogg` | vorbis | 44100 | 1 | 96 | 0.12 | -0.89 | -16.20 | -8.0 | -8.89 |
| `sfx/door.ogg` | vorbis | 44100 | 2 | 160 | 0.33 | -1.08 | -22.58 | -8.0 | -9.08 |
| `sfx/step_wood_0.ogg` | vorbis | 44100 | 2 | 160 | 0.27 | -0.92 | -21.16 | -14.0 | -14.92 |
| `sfx/step_wood_1.ogg` | vorbis | 44100 | 2 | 160 | 0.25 | -1.00 | -20.03 | -14.0 | -15.00 |
| `sfx/step_wood_2.ogg` | vorbis | 44100 | 2 | 160 | 0.25 | -0.90 | -19.42 | -14.0 | -14.90 |
| `sfx/step_grass_0.ogg` | vorbis | 44100 | 2 | 160 | 0.77 | -1.06 | -29.87 | -14.0 | -15.06 |
| `sfx/step_grass_1.ogg` | vorbis | 44100 | 2 | 160 | 0.67 | -1.19 | -28.81 | -14.0 | -15.19 |
| `sfx/step_grass_2.ogg` | vorbis | 44100 | 2 | 160 | 0.69 | -1.05 | -29.48 | -14.0 | -15.05 |

## Loop seams (music; Godot loops the whole stream, end back to start)

The jump is the sample difference across the loop point (last frame to first frame). The reference is the 99.9th percentile of the ordinary sample-to-sample difference within the file. Ratio = jump / reference (under 1 means the seam is no bigger than ordinary movement in the waveform).

| Track | Length s | Last-to-first jump (worst channel) | Reference p99.9 | Ratio | RMS last 50 ms dBFS | RMS first 50 ms dBFS |
|---|---|---|---|---|---|---|
| `music/home` | 124.44 | 0.00677 | 0.11634 | 0.06 | -19.4 | -10.7 |
| `music/outside` | 130.17 | 0.00904 | 0.14805 | 0.06 | -19.6 | -11.3 |

## Worst-case mix

Voices counted: 4 cue voices (sfx/good, sfx/encounter_done, sfx/menu_confirm, sfx/menu_back) and 2 step voices (sfx/step_wood, sfx/step_grass), every one at its own peak, buses at 0 dB (slider 10), pitch jitter ignored (a resample changes a peak by well under 1 dB).

| Music track | Music peak after gain (linear) | SFX peaks summed (linear) | Upper bound dBFS (all peaks coincide) | Aligned-peak mix dBFS |
|---|---|---|---|---|
| `music/home` | 0.434 | 1.848 | 7.17 | -0.22 |
| `music/outside` | 0.440 | 1.848 | 7.19 | -1.19 |

Below 0 dBFS means no clipping at the master output for that mix at slider 10. The sample peaks above are of the decoded streams, not of what the speakers play (that depends on the machine's volume).

Reading the numbers:

- Every file's peak after its catalog gain is at least 7 dB below full scale. `good.ogg` decodes to +0.43 dBFS
  (a lossy decode overshoots the original), which is why it carries the same -8 dB as the others; after the gain it is -7.57 dBFS.
- Worst-case mix: with all four cue voices and both step voices sounding at their own peaks, every peak lined up on
  the music's loudest sample, buses at 0 dB, the sum stays below 0 dBFS (-0.22 dBFS home, -1.19 dBFS outside, left channel).
  The "upper bound" column adds every peak linearly as if they all fell on one sample; it is not reachable
  (the guards in `SfxRules.may_play` keep gameplay cues apart, steps are one per tile, menu sounds and gameplay steps
  do not overlap because pause suspends the steps) and is shown only so the bound is on record.
  No clipping is measured at the master output for these mixes.
- Loop seams: the sample jump across each music loop point is 6% of the file's ordinary sample-to-sample movement,
  so there is no click from a waveform discontinuity. The 50 ms RMS at the end of each track is about 9 dB below the
  50 ms at the start (the tracks end on a quieter tail and begin loud). Whether that step is audible as a "seam" is **not verified by listening**.
  The streams are looped by Godot as a whole (`loop=true`, no offset), checked in `tests/audio/test_audio_catalog.gd`
  and the export probe (`AUDIO ... looping=2`).

## Pack contents and sizes (from `docs/workflow/export-check.sh`, run 2, clone at `26fd227`)

| Item | Measured |
|---|---|
| `assets/audio/` in the tree | 8.2 MB (15 `.ogg`; the two music loops are 4.37 MB and 4.04 MB at 256 kbps) |
| Web release `index.pck` | 10,394,100 bytes (the Web debug pack is the same size) |
| Web release `index.wasm` | 39,514,754 bytes (not changed by this lane) |
| Web release build folder | 48 MB; Web debug 46 MB |
| macOS release / debug | 81 MB / 162 MB |
| Probe, macOS pack and Web pack | `PROBE OK`, 185 files, `AUDIO files=15/15 looping=2 layout=true server_buses=true`, identical to the source run |
| `export_presets.cfg` | No change needed: `.ogg` is an imported resource and ships without an `include_filter` entry; `data/audio/audio.json` is covered by `*.json`. The probe loads every stream from the packs. |
| Boot smoke | exit 0, 0 `ERROR` lines (source tree, exported macOS release and debug apps) |

The audio is about 79% of the pack. A lower bitrate for the music (follow-up in `docs/lanes/audio.md`) would cut the first
Web download by several MB if that matters; it was not done here because it changes the files and cannot be judged without listening.

### A defect the boot smoke found

The first export check failed its boot smoke: "2 resources still in use at exit" (the title music's stream still
referenced when the engine quits). Cause, measured with a probe script: by the time `Node._exit_tree` runs, the child
`AudioStreamPlayer`s have already left the tree and no longer stop their playback. Fix: the director releases its players on
`tree_exiting` (before its children leave) and waits 100 ms for the mixer thread (6 of 6 boot smokes clean at 80 ms; a wait of 0 failed 6 of 6).
`tests/audio/test_audio_director.gd` has a test that leaving the tree stops every player and drops every stream.

## Loop playback state (runtime, headless, `docs/features/audio-m1/loop_wrap_probe.gd`)

Each loop was started 1.0 s before its end on the `Music` bus and watched for 2.5 s:

| Track | Length s | Highest position seen | Position wrapped after | Position at the end | `playing` throughout |
|---|---|---|---|---|---|
| `home_loop.ogg` | 124.44 | 124.38 | 1.06 s | 1.32 s | yes |
| `outside_loop.ogg` | 130.17 | 130.10 | 0.98 s | 1.42 s | yes |

The loop wraps back to the start about one second after it reaches its end and keeps playing. This is a position and state
measurement on the dummy audio driver: it says the engine loops the stream, not what the seam sounds like.

Reproduce: `python3 -I docs/features/audio-m1/measure_audio.py <repo>` (levels, seams, mix) and
`Godot --headless --path . -s docs/features/audio-m1/loop_wrap_probe.gd`.
