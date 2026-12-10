# Seeing the game (movie-mode captures) without a black screen

Every lane and subagent that needs to *look* at the running game reads this first. The owner has had to point out a
black or empty Godot window several times; each cause below was reproduced on 2026-12-08 (Godot 4.7.2, macOS, `main`
at `88919da`), except where marked.

## The recipe that works

1. **Import once** in the clone or worktree (CLAUDE.md Commands, D-060).
2. **Copy the template probe** `docs/workflow/capture_probe.gd` to your scratchpad and edit only its input timeline.
3. **Run it with a real window, never `--headless`**, into a **new** folder each attempt (`cap1`, `cap2`, ...):

   ```
   perl -e 'alarm 60; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . \
     -s <scratch>/capture_probe.gd --write-movie <scratch>/capN/f.png --fixed-fps 30 --max-fps 30 --quit-after 150
   ```

   `--max-fps 30` keeps real time (without it the game runs about 14 times too fast). The window opens on the owner's
   screen for a few seconds and closes itself at `--quit-after`.
4. **Check the frames before you use or report them:**

   ```
   perl -e 'alarm 60; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . \
     -s docs/workflow/frame_check.gd -- <scratch>/capN
   ```

   It must end with `frame_check: OK` (exit 0). Then open the frames you rely on with the Read tool and look at them.
   If it says `EMPTY`, fix the cause from the table and capture again into a new folder. After two failed attempts,
   stop and report what you saw. Don't make the owner find it.

5. Don't leave Godot running (`pgrep -fl Godot`).

## Causes of a black or empty window

| Symptom | Cause | Fix | Reproduced |
|---|---|---|---|
| Flat grey window for the whole run, log has `Compile Error: Identifier not found: GameState` and `Failed to load script "res://scripts/core/main.gd"` | The `-s` probe `preload()`s a game scene or script at the top of the file. It compiles before the autoloads are registered, so nothing loads. | `load()` the scene at runtime in `_initialize()` and add it with `root.add_child.call_deferred(...)` (the template does). | yes |
| The first frames are black, then the game appears | By design: `SceneRouter` snaps its fade overlay to black and fades in (frames 0 to about 8 at 30 fps). | Never judge or report frames 0 to 20. `frame_check.gd` judges the last frame. | yes |
| No frames, exit 134 (a crash backtrace) | `--headless` together with `--write-movie`. Headless has no renderer. | Movie mode always runs with a real window. `--headless` is only for tests, the import and the boot smoke. | yes |
| The game shows but looks wrong: no people or dogs, flat placeholder tiles, the default font, `ERROR: art tiles not imported yet` and `Unable to open file: res://.godot/imported/...` | The import step was skipped in this clone or worktree, or `.godot/` was deleted. | Run the import step again. Never delete `.godot/`. This case is **not** black. | yes |
| The capture shows the house straight away, but you wanted the title or a menu | A probe that adds `main.tscn` itself is not the tree's `current_scene`, so `Main` starts in QUICK mode (D-083). | To see the title and menus, run the game normally (no `-s`). `-- --quick-start` gives QUICK in a normal run. | yes |
| Black window after an `rm -rf ... && Godot ...` command | Owner-reported on 2026-12-03, not reproduced: the deletion went wrong and the run that followed showed black. | Don't delete capture folders. Use a new folder name per attempt. Never `rm -rf` `.godot/` or a worktree path. | no |

## Driving the game from a probe

- Autoloads are not identifiers in a `-s` script. Use `root.get_node("SceneRouter")`, `root.get_node("GameState")`.
- Movement is polled each frame, so `Input.action_press("move_down")` and `action_release` work.
- `interact`, `observe`, `actions`, `cancel` and `confirm` are event based. Send an `InputEventAction` through
  `Input.parse_input_event` (pressed, then released). The template has a `_tap()` helper.
- The log line `ERROR: 2 resources still in use at exit` is movie mode's own WAV writer (D-105), not the game. The
  boot smoke (`--headless --quit-after 300`) is still the zero-ERROR check.
- A frame sequence is `capN/fNNNNNNNN.png` at 480x270 (the base viewport). Scale it up with nearest neighbour to
  look at detail.

The exported-build checks have their own probe (`docs/workflow/export_play_probe.gd`, `exports.md`).

## Measuring camera jumps (shake)

`docs/workflow/shake_measure.py` (camera-fix; Python 3 standard library plus `ffmpeg`/`ffprobe`) measures how far a stable
background region moves in every decoded frame, on both axes, and reports one-frame "pops" (a jump that comes back), pans and
their durations from each frame's own timestamp. It reads a screen recording (`video <file> --scale 6` for the owner's 6×
fullscreen recordings) or a movie-mode folder (`frames <dir> --fps <the --fixed-fps used>`, scale 1: movie frames are logical
480-wide game pixels, never scale them by 6). Pick `--rect X,Y,W,H` on textured background inside the game picture, away from
actors, speech bubbles, the pointer and the macOS capture bar. It refuses (exit 2) when the decoded frame count and the
timestamp count differ, and (exit 3) when the region is too flat or a match is ambiguous, instead of reporting "no shake".
Run `python3 -I docs/workflow/shake_measure.py --self-test` after editing it. Never resample a recording (`-r`, `fps=`) before
measuring: resampling invents duplicate frames and breaks the timing.

To link frames to the engine state that drew them, run `docs/workflow/camera_probe.gd` (a `-s` probe, not headless) with the
movie writer: `-- --window fullscreen|WxH|fit --timeline <name> --log <scratch>/x.csv`. It logs one CSV row per drawn frame
(window mode and size, visible rect, stretch transform, camera limits and center, the raw canvas origin and the origin after the
viewport's pixel snap), and the movie frame for a row is `f<process_frame>.png`. Wrap it in `caffeinate -d -u`: when the display
idles, macOS stops drawing the window and the movie repeats old frames (the log's end line counts these "undrawn iterations";
discard any run where the measured phase has some). `fullscreen` is the real macOS fullscreen (the probe fails with exit 3 if
macOS does not apply it); `fit` only emulates WindowFit's size, because WindowFit skips movie runs, so label such results as
emulated. Movie frames stay 480×270 (the first frame's size): a taller view is center-cropped without resampling, any other
size is resampled, so measure only same-size runs.
