"""Runs the suite one directory group at a time and refuses an empty or short run.
A group is valid only if: exit code 0, 'N passed, 0 failed' with N > 0, and N equals the number of
`func test_` methods found in that group's test files on disk (a test with a loop still counts once).
Usage: python3 -I verify_groups.py [group ...]   (default: every group)"""
import re, subprocess, sys, glob, os

GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"
ALL = ["art", "core", "dialogue", "encounter", "integration", "npc", "opening", "puppy", "world"]
groups = sys.argv[1:] or ALL
bad = 0
for g in groups:
    files = sorted(glob.glob(f"tests/{g}/**/test_*.gd", recursive=True))
    expected = 0
    for f in files:
        expected += len(re.findall(r"^func test_", open(f).read(), flags=re.M))
    cmd = ["perl", "-e", "alarm 120; exec @ARGV", GODOT, "--headless", "--path", ".", "-s", "tests/run_tests.gd", "--", f"tests/{g}/"]
    p = subprocess.run(cmd, capture_output=True, text=True)
    out = p.stdout + p.stderr
    m = re.findall(r"(\d+) passed, (\d+) failed", out)
    passed, failed = (int(m[-1][0]), int(m[-1][1])) if m else (-1, -1)
    fails = [l for l in out.splitlines() if l.startswith("FAIL ")]
    ok = p.returncode == 0 and failed == 0 and passed > 0 and passed == expected
    print(f"{'OK  ' if ok else 'BAD '}{g:12s} files={len(files):3d} discovered={expected:4d} passed={passed:4d} failed={failed:2d} exit={p.returncode}")
    for l in fails[:5]:
        print("     ", l)
    if not ok:
        bad += 1
sys.exit(1 if bad else 0)
