"""Suite-group helper for docs/workflow/export-check.sh (exports-e1 E-9, the split of the long test groups).

The group list lives in ONE place: the GROUPS_LIST=( ... ) block of docs/workflow/export-check.sh. Each entry there is one
Godot process: a space-separated list of filters for `tests/run_tests.gd -- <filters>`. run_tests.gd keeps a test file when its
`res://` path CONTAINS a filter (substring, not prefix), so this helper applies the same rule and refuses anything ambiguous.

  python3 -I docs/workflow/suite_groups.py check  <repo root> [--script <export-check.sh>]
  python3 -I docs/workflow/suite_groups.py verify <repo root> <group index, 1-based> <run log> [--script <export-check.sh>]

check   discovers every tests/**/test_*.gd (what run_tests.gd runs: hidden directories skipped, the base class tests/test_case.gd
        excluded), counts its `func test_` methods, and FAILS (exit 1, one line per problem) when
          * a filter is not a directory ending in '/' or a file ending in '.gd' under tests/ (a bare prefix would match by substring);
          * a filter names a file or directory that does not exist, or matches no discovered test file;
          * a discovered test file is matched by no group (unassigned), or by two groups, or twice inside one group;
          * a discovered test file has no `func test_` method.
        On success it prints each group's file and method counts and the discovered totals, and exits 0.
verify  checks one group's run log against the same discovery: the last line is 'N passed, 0 failed' with N > 0; there is a PASS line
        for exactly every `func test_` method of the group's files (per file, no file missing, none from another group); N equals both.
        It prints 'verified group <i>: N methods in F files' on success, exits 1 with the reasons otherwise.
The total over the groups equals the discovered `func test_` count whenever `check` passed (each file is in exactly one group), and
export-check.sh also compares the summed PASS counts against that discovered total.

Exit codes: 0 ok, 1 a check failed, 2 usage error. Reads files only; writes nothing.
"""
import os
import re
import sys

BASE = "tests/test_case.gd"
GROUPS_RE = re.compile(r"^GROUPS_LIST=\(\n(.*?)^\)", re.S | re.M)
PASS_RE = re.compile(r"^PASS res://(\S+?)::(\S+)\s*$")
SUMMARY_RE = re.compile(r"^(\d+) passed, (\d+) failed\s*$")


def usage(msg=""):
    if msg:
        print(msg, file=sys.stderr)
    print("usage: suite_groups.py check <repo root> [--script <export-check.sh>]\n"
          "       suite_groups.py verify <repo root> <group index> <run log> [--script <export-check.sh>]", file=sys.stderr)
    sys.exit(2)


def parse_groups(script_path):
    """The GROUPS_LIST entries of export-check.sh, each a list of filters (split on spaces, like the shell does)."""
    try:
        text = open(script_path, encoding="utf-8").read()
    except OSError as e:
        usage("cannot read %s: %s" % (script_path, e))
    m = GROUPS_RE.search(text)
    if not m:
        usage("no GROUPS_LIST=( ... ) block found in %s" % script_path)
    groups = []
    for line in m.group(1).splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if not (line.startswith('"') and line.endswith('"')):
            usage("GROUPS_LIST line is not one double-quoted string: %r" % line)
        groups.append(line[1:-1].split())
    if not groups:
        usage("GROUPS_LIST is empty")
    return groups


def discover(root):
    """{repo-relative path: number of `func test_` methods} for every file run_tests.gd would run."""
    found = {}
    tests = os.path.join(root, "tests")
    for dirpath, dirnames, filenames in os.walk(tests):
        dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
        for name in sorted(filenames):
            if name.startswith("test_") and name.endswith(".gd"):
                rel = os.path.relpath(os.path.join(dirpath, name), root).replace(os.sep, "/")
                if rel == BASE:
                    continue
                with open(os.path.join(root, rel), encoding="utf-8") as fh:
                    found[rel] = len(re.findall(r"^func test_", fh.read(), flags=re.M))
    return found


def matches(rel, filt):
    """run_tests.gd: `path.contains(filter)` on the res:// path."""
    return filt in "res://" + rel


def check(root, groups, files=None):
    """Returns (problems, assignment {file: [group index...]})."""
    files = discover(root) if files is None else files
    problems = []
    assignment = {f: [] for f in files}
    for gi, group in enumerate(groups, 1):
        seen_filters = set()
        for filt in group:
            where = "group %d entry '%s'" % (gi, filt)
            if filt in seen_filters:
                problems.append("%s is listed twice in the group" % where)
            seen_filters.add(filt)
            is_dir = filt.startswith("tests/") and filt.endswith("/")
            is_file = filt.startswith("tests/") and filt.endswith(".gd")
            if not (is_dir or is_file):
                problems.append("%s must be a directory under tests/ ending in '/' or a file ending in '.gd' (a bare prefix matches by substring)" % where)
                continue
            if is_dir and not os.path.isdir(os.path.join(root, filt)):
                problems.append("%s: the directory does not exist" % where)
            if is_file and not os.path.isfile(os.path.join(root, filt)):
                problems.append("%s: the listed file does not exist (renamed or deleted?)" % where)
            hit = [f for f in files if matches(f, filt)]
            if not hit:
                problems.append("%s matches no test file" % where)
            for f in hit:
                assignment[f].append(gi)
    for f, gis in assignment.items():
        if not gis:
            problems.append("test file in no group (unassigned): %s" % f)
        elif len(gis) > 1:
            problems.append("test file matched by more than one group/entry %s: %s" % (gis, f))
        if files[f] == 0:
            problems.append("test file has no `func test_` method: %s" % f)
    return problems, assignment


def group_files(groups, gi, files):
    return sorted(f for f in files if any(matches(f, filt) for filt in groups[gi - 1]))


def cmd_check(root, script):
    groups = parse_groups(script)
    files = discover(root)
    problems, _ = check(root, groups, files)
    if problems:
        for p in problems[:25]:
            print("SUITE GROUP ERROR: %s" % p)
        if len(problems) > 25:
            print("SUITE GROUP ERROR: ... and %d more" % (len(problems) - 25))
        print("fix GROUPS_LIST in docs/workflow/export-check.sh (every test file in exactly one group, each group well under the 120 s alarm)")
        return 1
    for gi, group in enumerate(groups, 1):
        gf = group_files(groups, gi, files)
        print("group %d: %3d files %4d methods  [%s]" % (gi, len(gf), sum(files[f] for f in gf), " ".join(group)))
    print("suite groups OK: %d groups, %d test files, %d `func test_` methods, each file in exactly one group" % (len(groups), len(files), sum(files.values())))
    return 0


def cmd_verify(root, gi, log_path, script):
    groups = parse_groups(script)
    if not 1 <= gi <= len(groups):
        usage("group index %d out of range 1..%d" % (gi, len(groups)))
    files = discover(root)
    problems = []
    mine = group_files(groups, gi, files)
    per_file = {}
    summary = None
    try:
        lines = open(log_path, encoding="utf-8", errors="replace").read().splitlines()
    except OSError as e:
        usage("cannot read %s: %s" % (log_path, e))
    for line in lines:
        m = PASS_RE.match(line)
        if m:
            per_file.setdefault(m.group(1), []).append(m.group(2))
        m = SUMMARY_RE.match(line)
        if m:
            summary = (int(m.group(1)), int(m.group(2)))
    if summary is None:
        problems.append("no 'N passed, M failed' summary line in the log")
    else:
        if summary[1] != 0:
            problems.append("%d failed tests" % summary[1])
        if summary[0] <= 0:
            problems.append("ran zero tests (a group that matches nothing is a failure, not a pass)")
    total = sum(len(v) for v in per_file.values())
    if summary is not None and summary[0] != total:
        problems.append("summary says %d passed but the log has %d PASS lines" % (summary[0], total))
    for f in mine:
        got = per_file.get(f, [])
        if len(got) != files[f]:
            problems.append("%s: %d PASS lines, %d `func test_` methods on disk" % (f, len(got), files[f]))
        if len(set(got)) != len(got):
            problems.append("%s: a test method has more than one PASS line" % f)
    for f in per_file:
        if f not in mine:
            problems.append("%s ran in this group but belongs to another" % f)
    if problems:
        for p in problems[:12]:
            print("SUITE VERIFY ERROR (group %d): %s" % (gi, p))
        if len(problems) > 12:
            print("SUITE VERIFY ERROR (group %d): ... and %d more" % (gi, len(problems) - 12))
        return 1
    print("verified group %d: %d methods in %d files" % (gi, total, len(mine)))
    return 0


def main(argv):
    script = None
    args = []
    i = 0
    while i < len(argv):
        if argv[i] == "--script":
            if i + 1 >= len(argv):
                usage("--script needs a path")
            script = argv[i + 1]
            i += 2
        else:
            args.append(argv[i])
            i += 1
    if not args:
        usage()
    if args[0] == "check" and len(args) == 2:
        root = args[1]
        return cmd_check(root, script or os.path.join(root, "docs/workflow/export-check.sh"))
    if args[0] == "verify" and len(args) == 4:
        root = args[1]
        try:
            gi = int(args[2])
        except ValueError:
            usage("group index must be a whole number")
        return cmd_verify(root, gi, args[3], script or os.path.join(root, "docs/workflow/export-check.sh"))
    usage("bad arguments")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
