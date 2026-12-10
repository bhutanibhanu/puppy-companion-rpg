#!/bin/bash
# export-check.sh: the scripted part of the export chain (exports-e1, design §5), from a fresh clone.
#
#   docs/workflow/export-check.sh <repo path or URL> <scratch dir> [branch]
#   docs/workflow/export-check.sh --skip-suite <repo path or URL> <scratch dir> [branch]    (development shortcut, loudly reported)
#   docs/workflow/export-check.sh --check-groups-only    (seconds, no clone, no Godot: runs the helper's selftest, then validates GROUPS_LIST against this checkout's tests/)
#
# Steps, each timed: clone, import, suite (bounded groups, see GROUPS_LIST), boot smoke, export (debug and release, macOS and Web),
# the PCK probe on both release packs, the exported macOS app's headless boot (debug and release), and a scripted play check
# in an exported macOS build (real key events: movement and one interaction, via a scratch harness build).
# The Web build is fetched over HTTP from a local server and its files are checked (status, size, wasm type), but it is NOT run in a browser here.
# NOT scripted: the Web build's key check in a browser, and OS-level keystrokes into a macOS GUI window (see docs/workflow/exports.md).
#
# Rules this script keeps:
#   * Repo-side, it writes only inside <scratch dir>/ (a fresh clone, logs, unpacked builds) and never stages, commits or pushes. Godot itself
#     also writes its usual per-user files (editor settings, user:// logs) outside the scratch directory.
#   * Every Godot run is wrapped in `perl -e 'alarm 120; exec @ARGV'`. Exit 142 is a failure (reported as a timeout), never a pass. The
#     alarm can only be lowered (ALARM_SECONDS, for demonstrations), never raised above 120. A group that gets slow is split, not given more time.
#   * The suite groups are checked by docs/workflow/suite_groups.py (its header is the contract): every tests/**/test_*.gd file runs in
#     exactly one group (an unassigned file, a file matched by two groups or a listed file that no longer exists fails the run), every group
#     prints `N passed, 0 failed` with N > 0 and a PASS line for exactly each `func test_` method of its files, and the groups' total
#     equals the discovered `func test_` count.
#   * It stops at the first failure and prints one summary line: `PASS` or `FAIL <step>`.
#   * It never reads, writes or prints a credentials file. The clone has none, and no step needs one.
#   * Every Godot run is synchronous and alarm-bounded; the only background process is the local web server of the Web fetch check,
#     which a trap stops on exit, Ctrl-C or TERM.
#
# These are DEVELOPMENT builds (unsigned macOS, single-threaded Web). Passing here is not release approval.

set -u

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
HERE="$(dirname "$SCRIPT_PATH")"
GROUPS_HELPER="$HERE/suite_groups.py"
if [ "${1:-}" = "--check-groups-only" ]; then
  [ -f "$GROUPS_HELPER" ] || { echo "missing $GROUPS_HELPER" >&2; exit 2; }
  python3 -I "$GROUPS_HELPER" selftest > /dev/null || { python3 -I "$GROUPS_HELPER" selftest; echo "suite_groups.py selftest FAILED" >&2; exit 1; }
  exec python3 -I "$GROUPS_HELPER" check "$(cd "$HERE/../.." && pwd)" --script "$SCRIPT_PATH"
fi

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
ALARM="${ALARM_SECONDS:-120}"
SKIP_SUITE=0
if [ "${1:-}" = "--skip-suite" ]; then SKIP_SUITE=1; shift; fi
REPO="${1:-}"; SCRATCH="${2:-}"; BRANCH="${3:-}"

usage() { echo "usage: $0 [--skip-suite] <repo path or URL> <scratch dir> [branch]" >&2; exit 2; }
[ -n "$REPO" ] && [ -n "$SCRATCH" ] || usage
case "$ALARM" in ''|*[!0-9]*) echo "ALARM_SECONDS must be a whole number" >&2; exit 2;; esac
if [ "$ALARM" -gt 120 ]; then echo "ALARM_SECONDS may not exceed 120 (owner rule: no alarm increase)" >&2; exit 2; fi
if [ "$ALARM" -lt 1 ]; then echo "ALARM_SECONDS must be at least 1 (perl alarm 0 would mean no alarm at all)" >&2; exit 2; fi
[ -x "$GODOT" ] || { echo "Godot not found at $GODOT (set GODOT=...)" >&2; exit 2; }

# Suite groups, one Godot process each (E-9), measured on feat/day-flow on an idle machine (wall seconds, each well under the 120 s alarm).
# A group is a space-separated list of filters for `tests/run_tests.gd -- <filters>`, which keeps a file whose path CONTAINS a filter:
# so an entry is a whole directory ending in '/' or a full file path ending in '.gd', never a bare prefix. Every tests/**/test_*.gd file
# must be matched by exactly one entry (docs/workflow/suite_groups.py fails on an unassigned file, a double match, a missing listed file).
# Keep each group on ONE double-quoted line (the helper and tests/core/test_export_presets.gd parse this block), and keep the list in
# CLAUDE.md (Commands) equal to it. tests/encounter/ is mostly wall-clock waits, so its files are split by name into two groups.
GROUPS_LIST=(
  "tests/puppy/ tests/npc/ tests/art/ tests/audio/ tests/dialogue/ tests/world/ tests/integration/ tests/core/"
  "tests/encounter/test_branches.gd tests/encounter/test_controller_actions.gd tests/encounter/test_controller_greeting.gd"
  "tests/encounter/test_cleanup.gd tests/encounter/test_completion.gd tests/encounter/test_controller_core.gd tests/encounter/test_controller_staging.gd tests/encounter/test_director.gd tests/encounter/test_encounter_camera.gd tests/encounter/test_encounter_db.gd tests/encounter/test_encounter_talk.gd tests/encounter/test_encounter_test_scene.gd tests/encounter/test_fixture_helpers.gd tests/encounter/test_npc_control.gd tests/encounter/test_npc_talk_override.gd tests/encounter/test_observation.gd tests/encounter/test_post_encounter_notice.gd tests/encounter/test_rollback.gd tests/encounter/test_rules_outcomes.gd tests/encounter/test_rules_zones_tiers.gd tests/encounter/test_session.gd tests/encounter/test_stage.gd tests/encounter/test_staging_other_npc.gd tests/encounter/test_talk_after_encounter.gd"
  "tests/opening/test_begin_game.gd tests/opening/test_character_screen.gd tests/opening/test_creation_state.gd tests/opening/test_credits_entries.gd tests/opening/test_cue_integration.gd tests/opening/test_first_meeting.gd tests/opening/test_first_spawn.gd tests/opening/test_leash_attach.gd tests/opening/test_leash_reachability.gd tests/opening/test_menu_list.gd tests/opening/test_new_game.gd tests/opening/test_opening_dialogue.gd tests/opening/test_opening_flow.gd tests/opening/test_pause_menu.gd tests/opening/test_preview.gd tests/opening/test_puppy_screen.gd tests/opening/test_start_modes.gd tests/opening/test_title_screen.gd"
  "tests/opening/test_home_actions_lifecycle.gd tests/opening/test_home_actions_wiring.gd tests/opening/test_home_feeding.gd tests/opening/test_home_first_meeting.gd tests/opening/test_home_gates.gd tests/opening/test_home_guidance.gd tests/opening/test_home_leash.gd tests/opening/test_home_outdoor_readability.gd tests/opening/test_home_progress.gd tests/opening/test_home_prep_flow.gd tests/opening/test_home_props.gd tests/opening/test_home_rest.gd tests/opening/test_home_sequence.gd tests/opening/test_home_sequences_data.gd tests/opening/test_home_toy.gd"
  "tests/day/test_complete_outing.gd tests/day/test_day_content.gd tests/day/test_day_data.gd tests/day/test_day_flow_core.gd tests/day/test_day_flow_finish.gd tests/day/test_day_flow_prompt.gd tests/day/test_gate_session_reset.gd tests/day/test_main_install.gd tests/day/test_outing_homecoming.gd tests/day/test_outing_reentry.gd tests/day/test_reflection_home_real.gd"
  "tests/day/test_claim_lint.gd tests/day/test_complete_outing_pages.gd tests/day/test_end_card.gd tests/day/test_end_card_layout.gd tests/day/test_end_card_pages.gd tests/day/test_home_facts.gd tests/day/test_opening_reset.gd tests/day/test_outing.gd tests/day/test_playtime_clock.gd tests/day/test_reflection_emma.gd tests/day/test_reflection_home_actions.gd tests/day/test_reflection_home_and_changes.gd tests/day/test_reflection_matrix.gd tests/day/test_reflection_mrs_wilson.gd tests/day/test_reflection_rules.gd tests/day/test_reflection_sources.gd tests/day/test_reflection_truth.gd tests/day/test_reflection_walk.gd tests/day/test_reflection_wilson_path.gd tests/day/test_return_cycle.gd"
)

mkdir -p "$SCRATCH" || usage
SCRATCH="$(cd "$SCRATCH" && pwd)"
if [ -e "$SCRATCH/clone" ]; then echo "$SCRATCH/clone already exists: pass a fresh scratch directory" >&2; exit 2; fi
LOGS="$SCRATCH/logs"; mkdir -p "$LOGS"
CLONE="$SCRATCH/clone"
WORK="$SCRATCH/work"; mkdir -p "$WORK"

SERVER_PID=""
cleanup() { if [ -n "$SERVER_PID" ]; then kill "$SERVER_PID" 2>/dev/null; SERVER_PID=""; fi; }
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

SUMMARY=""
T0=$(date +%s)
FAILED_STEP=""

now() { date +%s; }
note() { echo "[$(( $(now) - T0 ))s] $*"; }
record() { SUMMARY="$SUMMARY$1"$'\n'; }

fail() {
  FAILED_STEP="$1"
  echo
  echo "$SUMMARY"
  echo "FAIL $1"
  exit 1
}

# godot_run <log file> <args...> : the alarm wrapper; sets RC and SECS. Exit 142 is reported as the alarm.
godot_run() {
  local log="$1"; shift
  local s; s=$(now)
  perl -e 'alarm shift; exec @ARGV' "$ALARM" "$GODOT" "$@" > "$log" 2>&1
  RC=$?
  SECS=$(( $(now) - s ))
  if [ "$RC" -eq 142 ]; then echo "  (killed by the ${ALARM}s alarm: that is a FAILURE, not a pass)"; fi
}

step_ok() { record "ok   $1 (${2}s) $3"; note "ok   $1 (${2}s) $3"; }

# --- 1. clone ---
S=$(now)
if [ -n "$BRANCH" ]; then git clone --quiet --branch "$BRANCH" "$REPO" "$CLONE" > "$LOGS/clone.log" 2>&1; else git clone --quiet "$REPO" "$CLONE" > "$LOGS/clone.log" 2>&1; fi
RC=$?
[ "$RC" -eq 0 ] || fail "clone (see $LOGS/clone.log; not printed, a URL may carry credentials)"
if [ -d "$CLONE/.godot" ]; then fail "clone (a fresh clone must not contain .godot/)"; fi
step_ok "clone" $(( $(now) - S )) "$(git -C "$CLONE" rev-parse --short HEAD) $(git -C "$CLONE" rev-parse --abbrev-ref HEAD)"

cd "$CLONE" || fail "clone (cd)"

# --- the group check: every tests/**/test_*.gd file is in exactly one group, no listed file is missing (docs/workflow/suite_groups.py) ---
[ -f "$CLONE/docs/workflow/suite_groups.py" ] || fail "suite groups (docs/workflow/suite_groups.py is missing from the clone)"
GROUPS_OUT="$LOGS/suite-groups-check.txt"
if ! python3 -I "$CLONE/docs/workflow/suite_groups.py" selftest > "$LOGS/suite-groups-selftest.txt" 2>&1; then
  cat "$LOGS/suite-groups-selftest.txt"
  fail "suite groups (the helper's own selftest failed: its checks cannot be trusted)"
fi
if ! python3 -I "$CLONE/docs/workflow/suite_groups.py" check "$CLONE" --script "$SCRIPT_PATH" > "$GROUPS_OUT" 2>&1; then
  cat "$GROUPS_OUT"
  fail "suite groups (see above: an unassigned, double-assigned or missing test file)"
fi
DISCOVERED=$(sed -n 's/^suite groups OK: .*, \([0-9][0-9]*\) `func test_` methods.*/\1/p' "$GROUPS_OUT")
[ -n "$DISCOVERED" ] && [ "$DISCOVERED" -gt 0 ] || fail "suite groups (could not read the discovered test count)"
note "ok   $(tail -1 "$GROUPS_OUT")"

# --- 2. import ---
godot_run "$LOGS/import.log" --headless --path . --import
[ "$RC" -eq 0 ] || { tail -5 "$LOGS/import.log"; fail "import (exit $RC)"; }
step_ok "import" "$SECS" "exit 0"

# --- 3. suite, bounded groups ---
TOTAL=0
if [ "$SKIP_SUITE" -eq 1 ]; then
  record "SKIPPED suite (--skip-suite): this run is NOT a full AC-13 check"
  note "SKIPPED suite (--skip-suite): this run is NOT a full AC-13 check"
else
  i=0
  for g in "${GROUPS_LIST[@]}"; do
    i=$(( i + 1 ))
    # shellcheck disable=SC2086
    godot_run "$LOGS/suite-$i.log" --headless --path . -s tests/run_tests.gd -- $g
    LINE=$(grep -E "^[0-9]+ passed, [0-9]+ failed" "$LOGS/suite-$i.log" | tail -1)
    [ "$RC" -ne 142 ] || fail "suite group $i [$g] (TIMEOUT: killed by the ${ALARM}s alarm; split the group in GROUPS_LIST, never raise the alarm)"
    [ "$RC" -eq 0 ] || { tail -5 "$LOGS/suite-$i.log"; fail "suite group $i [$g] (exit $RC)"; }
    P=$(echo "$LINE" | awk '{print $1}'); F=$(echo "$LINE" | awk '{print $3}')
    [ -n "$LINE" ] && [ "$F" = "0" ] || fail "suite group $i [$g] (no 'N passed, 0 failed' line: '$LINE')"
    [ "$P" -gt 0 ] || fail "suite group $i [$g] (ran zero tests: a group that matches nothing is a failure, not a pass)"
    # every method of the group's files has exactly one PASS line, and none from another group's files
    python3 -I "$CLONE/docs/workflow/suite_groups.py" verify "$CLONE" "$i" "$LOGS/suite-$i.log" --script "$SCRIPT_PATH" || fail "suite group $i [$g] (PASS lines differ from the discovered test methods)"
    TOTAL=$(( TOTAL + P ))
    step_ok "suite group $i" "$SECS" "[$g] $LINE"
  done
  [ "$TOTAL" -eq "$DISCOVERED" ] || fail "suite total ($TOTAL passed in ${#GROUPS_LIST[@]} groups, $DISCOVERED discovered \`func test_\` methods)"
  record "     suite total: $TOTAL passed = $DISCOVERED discovered test methods, ${#GROUPS_LIST[@]} groups"
fi

# --- 4. boot smoke ---
godot_run "$LOGS/boot.log" --headless --path . --quit-after 300
ERRS=$(grep -c "ERROR" "$LOGS/boot.log")
[ "$RC" -eq 0 ] && [ "$ERRS" -eq 0 ] || { grep ERROR "$LOGS/boot.log" | head -5; fail "boot smoke (exit $RC, $ERRS ERROR lines)"; }
step_ok "boot smoke" "$SECS" "exit 0, 0 ERROR lines"

# --- 5. exports ---
export_one() { # <mode debug|release> <preset> <out>
  mkdir -p "$(dirname "$3")"
  godot_run "$LOGS/export-$2-$1.log" --headless --path . --export-"$1" "$2" "$3"
  [ "$RC" -eq 0 ] && [ -e "$3" ] || { grep -E "ERROR|error" "$LOGS/export-$2-$1.log" | head -5; fail "export $2 $1 (exit $RC)"; }
  if grep -q "ERROR" "$LOGS/export-$2-$1.log"; then grep "ERROR" "$LOGS/export-$2-$1.log" | head -5; fail "export $2 $1 (ERROR lines in the export log)"; fi
  step_ok "export $2 $1" "$SECS" "$(du -sh "$(dirname "$3")" | awk '{print $1}') in $(dirname "$3")"
}
export_one release macOS "builds/macos/PuppyCompanionRPG-dev.zip"
export_one debug   macOS "builds/macos/PuppyCompanionRPG-dev-debug.zip"
export_one release Web   "builds/web/index.html"
export_one debug   Web   "builds/web-debug/index.html"

# --- 6. PCK probe on both release packs, from an empty directory, no source fallback ---
PROBE="$CLONE/docs/workflow/export_probe.gd"
# Every runtime file of the source tree must be in each pack (owner ruling: the packed files, not a fixed list): all of data/, assets/,
# scenes/ and scripts/ plus icon.svg, except Godot's own .import and .uid files, hidden files and .md files (the exclude filter drops those).
# Resources are checked with ResourceLoader.exists, plain data files with the file itself; json and txt must also match the source SHA-256.
REQUIRED_FILES=$(find data assets scenes scripts -type f ! -name '*.import' ! -name '*.uid' ! -name '.*' ! -name '*.md' | sort)
REQUIRED="res://icon.svg,res://data/dialogue,res://data/npcs"
for f in $REQUIRED_FILES; do REQUIRED="$REQUIRED,res://$f"; done
N_REQUIRED=$(echo "$REQUIRED_FILES" | wc -l | tr -d ' ')
[ "$N_REQUIRED" -gt 50 ] || fail "probe (the source file list is implausibly short: $N_REQUIRED files; wrong working directory?)"

probe_pack() { # <label> <pck>
  local label="$1" pck="$2" empty out
  empty=$(mktemp -d "$WORK/probe-$label.XXXXXX")
  out="$LOGS/probe-$label.txt"
  local s; s=$(now)
  ( cd "$empty" && perl -e 'alarm shift; exec @ARGV' "$ALARM" "$GODOT" --headless --main-pack "$pck" -s "$PROBE" -- --expect-pack="$pck" --require-present="$REQUIRED" ) > "$out" 2>&1
  RC=$?
  SECS=$(( $(now) - s ))
  if [ "$RC" -ne 0 ] || grep -q "SCRIPT ERROR" "$out" || ! grep -q "^PROBE OK" "$out" || ! grep -q "^MODE pack" "$out"; then
    grep -E "^(FAIL|PROBE|MODE)|SCRIPT ERROR" "$out" | head -8
    fail "probe $label (exit $RC)"
  fi
  local missing=0 f size
  local want
  for f in $REQUIRED_FILES; do
    case "$f" in
      data/*.json|data/*.txt|assets/*.json|assets/*.txt)
        want=$(shasum -a 256 "$f" | awk '{print $1}')
        if ! grep -qx "SHA256 res://$f $want" "$out"; then echo "  pack $label: res://$f is missing or its SHA-256 differs from the source ($want)"; missing=1; fi ;;
    esac
  done
  [ "$missing" -eq 0 ] || fail "probe $label (a plain data file is missing from the pack or differs from the source)"
  step_ok "probe $label" "$SECS" "MODE pack, $(grep '^COUNT files' "$out"), PROBE OK, $N_REQUIRED source files present, json/txt SHA-256-identical"
}

# the same probe on the source tree, to diff the loader results against
godot_run "$LOGS/probe-source.txt" --headless --path . -s docs/workflow/export_probe.gd
if [ "$RC" -ne 0 ] || grep -q "SCRIPT ERROR" "$LOGS/probe-source.txt" || ! grep -q "^PROBE OK" "$LOGS/probe-source.txt"; then fail "probe source (exit $RC)"; fi

unzip -q -o "builds/macos/PuppyCompanionRPG-dev.zip" -d "$WORK/macos-release" || fail "unzip macOS release"
unzip -q -o "builds/macos/PuppyCompanionRPG-dev-debug.zip" -d "$WORK/macos-debug" || fail "unzip macOS debug"
MAC_PCK=$(find "$WORK/macos-release" -name '*.pck' | head -1)
[ -n "$MAC_PCK" ] || fail "probe macOS (no .pck inside the macOS zip)"
probe_pack "macos" "$MAC_PCK"
probe_pack "web" "$CLONE/builds/web/index.pck"
for label in macos web; do
  if ! diff <(grep -E '^(LOADER|SCENE|ART|AUDIO)' "$LOGS/probe-source.txt") <(grep -E '^(LOADER|SCENE|ART|AUDIO)' "$LOGS/probe-$label.txt") > "$LOGS/probe-diff-$label.txt"; then
    cat "$LOGS/probe-diff-$label.txt" | head; fail "probe $label differs from the source tree (LOADER/SCENE/ART/AUDIO lines)"
  fi
done
record "ok   probe loader/scene/art/audio lines identical to the source tree (macOS and Web packs)"
note "ok   probe loader/scene/art/audio lines identical to the source tree (macOS and Web packs)"

# --- 6b. the Web build is served locally and every file is fetched (status, size, wasm type). It is NOT run in a browser here. ---
WEB_PORT=$(( 18000 + RANDOM % 2000 ))
python3 -I -m http.server "$WEB_PORT" --bind 127.0.0.1 --directory "$CLONE/builds/web" > "$LOGS/web-server.log" 2>&1 &
SERVER_PID=$!
up=0
for i in 1 2 3 4 5 6 7 8 9 10; do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then break; fi   # our own server exited (for example, the port was taken)
  if curl -s --max-time 5 -o /dev/null "http://127.0.0.1:$WEB_PORT/index.html"; then up=1; break; fi
  sleep 0.5
done
[ "$up" -eq 1 ] || fail "web fetch (the local server did not start on port $WEB_PORT)"
s=$(now); n=0
for f in "$CLONE"/builds/web/*; do
  name=$(basename "$f"); expect=$(stat -f %z "$f")
  got=$(curl -s --max-time 30 -o /dev/null -w '%{http_code} %{size_download} %{content_type}' "http://127.0.0.1:$WEB_PORT/$name")
  code=${got%% *}; rest=${got#* }; size=${rest%% *}; ctype=${rest#* }
  [ "$code" = "200" ] && [ "$size" = "$expect" ] || fail "web fetch ($name: status $code, $size of $expect bytes)"
  if [ "$name" = "index.wasm" ] && [ "$ctype" != "application/wasm" ]; then fail "web fetch (index.wasm served as '$ctype', not application/wasm)"; fi
  n=$(( n + 1 ))
done
kill "$SERVER_PID" 2>/dev/null; wait "$SERVER_PID" 2>/dev/null; SERVER_PID=""
step_ok "web fetch (local server, not a browser run)" $(( $(now) - s )) "$n files: HTTP 200, sizes equal, index.wasm is application/wasm"

# --- 7. the exported macOS app boots headless (debug and release); skipped with a clear note off Apple hardware ---
if [ "$(uname -s)" != "Darwin" ]; then
  record "SKIPPED exported macOS app boot (not macOS)"
else
  for mode in release debug; do
    APP_DIR="$WORK/macos-$mode"
    APP_BIN=$(find "$APP_DIR" -path '*.app/Contents/MacOS/*' -type f | head -1)
    [ -n "$APP_BIN" ] || fail "run macOS $mode (no app binary found)"
    s=$(now)
    ( cd "$WORK" && perl -e 'alarm shift; exec @ARGV' "$ALARM" "$APP_BIN" --headless --quit-after 300 ) > "$LOGS/run-macos-$mode.log" 2>&1
    RC=$?
    SECS=$(( $(now) - s ))
    ERRS=$(grep -c -E "ERROR" "$LOGS/run-macos-$mode.log")
    [ "$RC" -eq 0 ] && [ "$ERRS" -eq 0 ] || { grep -E "ERROR" "$LOGS/run-macos-$mode.log" | head -5; fail "run macOS $mode (exit $RC, $ERRS ERROR lines)"; }
    step_ok "run macOS $mode (exported app, headless)" "$SECS" "exit 0, 0 ERROR lines"
  done
fi

# --- 8. play check in an exported macOS build: real key events, movement and one interaction (E-8 layer 3, scripted part) ---
# An exported binary ignores `-s`, so a scratch COPY of the clone gets a main scene that plays the route of
# docs/workflow/export_play_probe.gd, and that copy is exported with the real macOS template (docs/workflow/export_play_build.py).
# The repo and the clone's own builds are not changed. This does not prove that the OS delivers hardware keystrokes to a GUI window.
if [ "$(uname -s)" = "Darwin" ]; then
  PLAY="$WORK/play-build"
  mkdir -p "$PLAY"
  EXCLUDES="$WORK/play-excludes.txt"
  printf '.git\nbuilds\n.godot\n' > "$EXCLUDES"
  rsync -a --exclude-from="$EXCLUDES" "$CLONE"/ "$PLAY"/ || fail "play check (copy)"
  python3 -I "$CLONE/docs/workflow/export_play_build.py" "$PLAY" > "$LOGS/play-build.log" 2>&1 || { cat "$LOGS/play-build.log"; fail "play check (prepare harness)"; }
  cd "$PLAY" || fail "play check (cd)"
  godot_run "$LOGS/play-import.log" --headless --path . --import
  [ "$RC" -eq 0 ] || fail "play check (import, exit $RC)"
  mkdir -p builds/macos
  godot_run "$LOGS/play-export.log" --headless --path . --export-release macOS builds/macos/Play.zip
  [ "$RC" -eq 0 ] || { grep -E "ERROR" "$LOGS/play-export.log" | head -5; fail "play check (export, exit $RC)"; }
  cd "$CLONE" || fail "play check (cd back)"
  mkdir -p "$WORK/play-run" && unzip -q -o "$PLAY/builds/macos/Play.zip" -d "$WORK/play-run" || fail "play check (unzip)"
  PLAY_BIN=$(find "$WORK/play-run" -path '*.app/Contents/MacOS/*' -type f | head -1)
  [ -n "$PLAY_BIN" ] || fail "play check (no app binary)"
  s=$(now)
  ( cd "$WORK" && perl -e 'alarm shift; exec @ARGV' "$ALARM" "$PLAY_BIN" --headless ) > "$LOGS/play-run.log" 2>&1
  PLAY_RC=$?
  PLAY_SECS=$(( $(now) - s ))
  [ "$PLAY_RC" -eq 0 ] || { grep -E "^(STEP|CHECK|PLAY)|ERROR" "$LOGS/play-run.log" | head -20; fail "play check (the exported process exited $PLAY_RC)"; }
  # the exported route must equal the source-tree route, line for line
  godot_run "$LOGS/play-source.log" --headless --path . -s docs/workflow/export_play_probe.gd
  [ "$RC" -eq 0 ] || fail "play check (source route, exit $RC)"
  ERRS=$(grep -c "ERROR" "$LOGS/play-run.log")
  if ! grep -q "^PLAY OK" "$LOGS/play-run.log" || [ "$ERRS" -ne 0 ]; then grep -E "^(STEP|CHECK|PLAY)|ERROR" "$LOGS/play-run.log" | head -20; fail "play check (exported build, $ERRS ERROR lines)"; fi
  if ! diff <(grep -E '^(STEP|PLAY)' "$LOGS/play-source.log") <(grep -E '^(STEP|PLAY)' "$LOGS/play-run.log") > "$LOGS/play-diff.txt"; then head "$LOGS/play-diff.txt"; fail "play check (exported route differs from source)"; fi
  step_ok "play check, exported macOS build (release)" "$PLAY_SECS" "S x3, D x2, E opens the ask 'house.leash', Enter closes it, the sequence runs, 'house.leash_clipped' opens, Enter closes it, day1.has_leash and leash.attached true: PLAY OK, same STEP lines as the source tree"
else
  record "SKIPPED play check (not macOS)"
fi

# --- done ---
echo
echo "$SUMMARY"
note "total $(( $(now) - T0 ))s; logs in $LOGS; builds in $CLONE/builds"
echo "NOT COVERED HERE: the Web build running in a browser (keys, rendering), OS-level keystrokes into a macOS GUI window, and a look at the exported builds' pictures (docs/workflow/exports.md). The probe's art stage does check that the real art loads from the packs."
if [ "$SKIP_SUITE" -eq 1 ]; then echo "PASS (suite skipped: NOT a full check, do not quote this as a pass)"; else echo "PASS"; fi
exit 0
