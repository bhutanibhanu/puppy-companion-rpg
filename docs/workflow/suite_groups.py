"""Suite-group helper for docs/workflow/export-check.sh (exports-e1 E-9, the split of the long test groups).

The group list lives in ONE place: the GROUPS_LIST=( ... ) block of docs/workflow/export-check.sh. Each entry there is one
Godot process: a space-separated list of filters for `tests/run_tests.gd -- <filters>`. run_tests.gd keeps a test file when its
`res://` path CONTAINS a filter (substring, not prefix), so this helper applies the same rule and refuses anything ambiguous.

  python3 -I docs/workflow/suite_groups.py check  <repo root> [--script <export-check.sh>]
  python3 -I docs/workflow/suite_groups.py verify <repo root> <group index, 1-based> <run log> [--script <export-check.sh>]
  python3 -I docs/workflow/suite_groups.py selftest

check   discovers every tests/**/test_*.gd (what run_tests.gd runs: hidden directories skipped, the base class tests/test_case.gd
        excluded), counts its `func test_` methods, and FAILS (exit 1, one line per problem) when
          * a filter is not a directory ending in '/' or a file ending in '.gd' under tests/ (a bare prefix would match by substring);
          * a filter names a file or directory that does not exist, or matches no discovered test file;
          * a discovered test file is matched by no group (unassigned), or by two groups, or twice inside one group;
          * a discovered test file has no `func test_` method.
        On success it prints each group's file and method counts and the discovered totals, and exits 0.
verify  checks one group's run log against the same discovery: the last non-empty line is the only 'N passed, 0 failed' line, with
        N > 0; the log has no FAIL line and no 'Failures:' block; for every file of the group the PASS lines name exactly the file's
        `func test_` methods (same names, each once: a missing or an invented method name fails); no PASS line is from a file of
        another group; N equals the PASS-line total.
selftest  runs the helper's own checks on synthetic fixtures in a temporary directory (export-check.sh runs it before the groups) and
        exits 0 only if every bad case is rejected and the good case accepted.
        It prints 'verified group <i>: N methods in F files' on success, exits 1 with the reasons otherwise.
The total over the groups equals the discovered `func test_` count whenever `check` passed (each file is in exactly one group), and
export-check.sh also compares the summed PASS counts against that discovered total.

Exit codes: 0 ok, 1 a check failed, 2 usage error. check and verify read files only and write nothing; selftest writes only inside a
temporary directory that it removes.
"""
import os
import re
import sys

BASE = "tests/test_case.gd"
GROUPS_RE = re.compile(r"^GROUPS_LIST=\(\n(.*?)^\)", re.S | re.M)
PASS_RE = re.compile(r"^PASS res://(\S+?)::(\S+)\s*$")
FAIL_RE = re.compile(r"^FAIL res://|^Failures:\s*$")
METHOD_RE = re.compile(r"^func (test_[A-Za-z0-9_]*)", re.M)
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
    return {f: len(names) for f, names in discover_names(root).items()}


def discover_names(root):
    """{repo-relative path: sorted list of `func test_` method names} for every file run_tests.gd would run."""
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
                    found[rel] = sorted(METHOD_RE.findall(fh.read()))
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
        if not group:
            problems.append("group %d is empty (it would run Godot with no filter, that is the whole suite)" % gi)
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


def verify_lines(root, groups, gi, lines):
    """The problems of one group's run log (a list of lines); empty when the log proves the group ran exactly its methods."""
    names = discover_names(root)
    files = {f: len(v) for f, v in names.items()}
    problems = []
    mine = group_files(groups, gi, files)
    per_file = {}
    summaries = []
    for n, line in enumerate(lines):
        m = PASS_RE.match(line)
        if m:
            per_file.setdefault(m.group(1), []).append(m.group(2))
        if FAIL_RE.match(line):
            problems.append("line %d reports a failure: %s" % (n + 1, line.strip()[:160]))
        m = SUMMARY_RE.match(line)
        if m:
            summaries.append((n, int(m.group(1)), int(m.group(2))))
    last = max((n for n, line in enumerate(lines) if line.strip()), default=-1)
    summary = None
    if not summaries:
        problems.append("no 'N passed, M failed' summary line in the log (killed or crashed?)")
    elif len(summaries) > 1:
        problems.append("%d summary lines in one log (two runs in one log?)" % len(summaries))
    else:
        n, passed, failed = summaries[0]
        summary = (passed, failed)
        if n != last:
            problems.append("the summary is not the last line of the log (line %d of %d)" % (n + 1, last + 1))
        if failed != 0:
            problems.append("%d failed tests" % failed)
        if passed <= 0:
            problems.append("ran zero tests (a group that matches nothing is a failure, not a pass)")
    total = sum(len(v) for v in per_file.values())
    if summary is not None and summary[0] != total:
        problems.append("summary says %d passed but the log has %d PASS lines" % (summary[0], total))
    for f in mine:
        got = per_file.get(f, [])
        if len(set(got)) != len(got):
            problems.append("%s: a test method has more than one PASS line" % f)
        missing = sorted(set(names[f]) - set(got))
        extra = sorted(set(got) - set(names[f]))
        if missing:
            problems.append("%s: no PASS line for %d method(s): %s" % (f, len(missing), ", ".join(missing[:5])))
        if extra:
            problems.append("%s: PASS line(s) for method(s) not on disk: %s" % (f, ", ".join(extra[:5])))
    for f in per_file:
        if f not in mine:
            problems.append("%s ran in this group but belongs to another" % f)
    return problems, total, len(mine)


def cmd_verify(root, gi, log_path, script):
    groups = parse_groups(script)
    if not 1 <= gi <= len(groups):
        usage("group index %d out of range 1..%d" % (gi, len(groups)))
    try:
        lines = open(log_path, encoding="utf-8", errors="replace").read().splitlines()
    except OSError as e:
        usage("cannot read %s: %s" % (log_path, e))
    problems, total, nfiles = verify_lines(root, groups, gi, lines)
    if problems:
        for p in problems[:12]:
            print("SUITE VERIFY ERROR (group %d): %s" % (gi, p))
        if len(problems) > 12:
            print("SUITE VERIFY ERROR (group %d): ... and %d more" % (gi, len(problems) - 12))
        return 1
    print("verified group %d: %d methods in %d files" % (gi, total, nfiles))
    return 0


def cmd_selftest():
    """Synthetic fixtures: one good case and every bad case the contract names. Prints one line per case."""
    import tempfile
    failures = []
    with tempfile.TemporaryDirectory() as tmp:
        def write(rel, text):
            path = os.path.join(tmp, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(text)
        write("tests/test_case.gd", "func test_base_is_not_a_test() -> void:\n\tpass\n")
        write("tests/a/test_one.gd", "func test_x() -> void:\n\tpass\nfunc test_y() -> void:\n\tpass\nfunc helper() -> void:\n\tpass\n")
        write("tests/b/test_two.gd", "func test_z() -> void:\n\tpass\n")
        write("tests/.hidden/test_hidden.gd", "func test_h() -> void:\n\tpass\n")
        good_groups = [["tests/a/"], ["tests/b/test_two.gd"]]

        def expect(name, ok, got_problems):
            passed = (not got_problems) if ok else bool(got_problems)
            print("selftest %-44s %s" % (name, "ok" if passed else "WRONG (%s)" % (got_problems or "accepted")))
            if not passed:
                failures.append(name)

        expect("check: good groups accepted", True, check(tmp, good_groups)[0])
        expect("check: unassigned file", False, check(tmp, [["tests/a/"]])[0])
        expect("check: file in two groups", False, check(tmp, good_groups + [["tests/b/"]])[0])
        expect("check: file twice in one group", False, check(tmp, [["tests/a/", "tests/a/test_one.gd"], ["tests/b/"]])[0])
        expect("check: bare prefix", False, check(tmp, [["tests/a"], ["tests/b/"]])[0])
        expect("check: missing listed file", False, check(tmp, good_groups + [["tests/b/test_gone.gd"]])[0])
        expect("check: empty group", False, check(tmp, good_groups + [[]])[0])
        write("tests/c/test_empty.gd", "func helper() -> void:\n\tpass\n")
        expect("check: test file with no test_ method", False, check(tmp, good_groups + [["tests/c/"]])[0])
        os.remove(os.path.join(tmp, "tests/c/test_empty.gd"))
        os.rmdir(os.path.join(tmp, "tests/c"))
        a = ["PASS res://tests/a/test_one.gd::test_x", "PASS res://tests/a/test_one.gd::test_y"]
        ok_log = a + ["", "2 passed, 0 failed"]
        expect("verify: good log accepted", True, verify_lines(tmp, good_groups, 1, ok_log)[0])
        expect("verify: missing method", False, verify_lines(tmp, good_groups, 1, a[:1] + ["", "1 passed, 0 failed"])[0])
        expect("verify: invented method name", False, verify_lines(tmp, good_groups, 1,
            [a[0], "PASS res://tests/a/test_one.gd::test_invented", "", "2 passed, 0 failed"])[0])
        expect("verify: duplicate PASS line", False, verify_lines(tmp, good_groups, 1, a + [a[0], "", "3 passed, 0 failed"])[0])
        expect("verify: a FAIL line", False, verify_lines(tmp, good_groups, 1,
            a + ["FAIL res://tests/a/test_one.gd::test_y", "", "2 passed, 0 failed"])[0])
        expect("verify: a Failures block", False, verify_lines(tmp, good_groups, 1, a + ["", "Failures:", "  x", "2 passed, 0 failed"])[0])
        expect("verify: failed count", False, verify_lines(tmp, good_groups, 1, a + ["", "2 passed, 1 failed"])[0])
        expect("verify: zero tests", False, verify_lines(tmp, good_groups, 1, ["No tests ran.", "0 passed, 0 failed"])[0])
        expect("verify: killed (no summary)", False, verify_lines(tmp, good_groups, 1, a)[0])
        expect("verify: summary not last", False, verify_lines(tmp, good_groups, 1, ok_log + ["PASS res://tests/a/test_one.gd::test_x"])[0])
        expect("verify: two summaries", False, verify_lines(tmp, good_groups, 1, ok_log + ok_log)[0])
        expect("verify: another group's file", False, verify_lines(tmp, good_groups, 1,
            a + ["PASS res://tests/b/test_two.gd::test_z", "", "3 passed, 0 failed"])[0])
        expect("verify: count mismatch", False, verify_lines(tmp, good_groups, 1, a + ["", "3 passed, 0 failed"])[0])
    if failures:
        print("SUITE SELFTEST FAILED: %d case(s): %s" % (len(failures), ", ".join(failures)))
        return 1
    print("suite_groups selftest OK")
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
    if args[0] == "selftest" and len(args) == 1:
        return cmd_selftest()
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
