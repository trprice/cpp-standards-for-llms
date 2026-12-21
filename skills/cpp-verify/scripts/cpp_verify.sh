#!/usr/bin/env bash
# Checks a C++ change the way it must pass before it is done: builds and
# tests every build tree, then runs clang-tidy and clang-format on the lines
# changed since a base revision. Works on the git repository it is run in.
#
#   cpp_verify.sh [options]
#     -b, --base REV   base for clang-tidy and clang-format (default: HEAD,
#                      i.e. uncommitted changes)
#     -t, --tree DIR   check only this tree (repeatable; not a full check)
#     -j, --jobs N     total jobs, shared by the trees (default: nproc,
#                      capped at one per 1.5 GB of available memory)
#     --no-tidy        skip clang-tidy and clang-format (not a full check)
#     --no-build       test the trees as they are (not a full check)
#     -h, --help       print this help
#
# Settings come from .cpp-standards.conf in the repository root; see the
# template in the cpp-init skill. Exits 0 when every check that ran passed, 1 when
# one failed or was skipped for want of its setup, 2 when it could not start.
set -euo pipefail

die() { echo "cpp_verify: $*" >&2; exit 2; }

base=HEAD jobs="" tidy=1 build=1 partial=0
only=()
while [[ $# -gt 0 ]]; do
    case $1 in
        -b|--base|-t|--tree|-j|--jobs) [[ $# -ge 2 ]] || die "$1 needs a value" ;;&
        -b|--base) base=$2; shift 2 ;;
        -t|--tree) only+=("${2%/}"); partial=1; shift 2 ;;
        -j|--jobs) jobs=$2; shift 2 ;;
        --no-tidy) tidy=0; partial=1; shift ;;
        --no-build) build=0; partial=1; shift ;;
        -h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
        *) die "unknown option: $1" ;;
    esac
done
[[ -z $jobs || $jobs =~ ^[1-9][0-9]*$ ]] || die "--jobs needs a positive number"

root=$(git rev-parse --show-toplevel 2>/dev/null) || die "not in a git repository"
cd "$root"

# --- settings: key = value lines, read as text and never executed
trees_setting="build build-asan:address build-tsan:thread"
serial_tests="" serial_env=""
if [[ -f .cpp-standards.conf ]]; then
    while IFS= read -r row || [[ -n $row ]]; do
        row=${row%$'\r'}
        [[ $row =~ ^[[:space:]]*(#|$) ]] && continue
        [[ $row =~ ^[[:space:]]*([a-z_]+)[[:space:]]*=[[:space:]]*(.*[^[:space:]])?[[:space:]]*$ ]] ||
            die ".cpp-standards.conf: cannot read '$row'"
        case ${BASH_REMATCH[1]} in
            trees) trees_setting=${BASH_REMATCH[2]} ;;
            serial_tests) serial_tests=${BASH_REMATCH[2]} ;;
            serial_tests_env) serial_env=${BASH_REMATCH[2]} ;;
            *) die ".cpp-standards.conf: unknown setting '${BASH_REMATCH[1]}'" ;;
        esac
    done < .cpp-standards.conf
fi
[[ -z $serial_env || $serial_env =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "bad serial_tests_env: $serial_env"

declare -A sanitizer=()
configured=()
read -ra specs <<<"$trees_setting"
for spec in "${specs[@]}"; do
    dir=${spec%%:*}
    configured+=("$dir")
    [[ $spec == *:* ]] && sanitizer[$dir]=${spec#*:}
done
dirs=("${configured[@]}")
(( ${#only[@]} )) && dirs=("${only[@]}")
(( ${#dirs[@]} )) || die "no build trees set"

missing=()
for d in "${dirs[@]}"; do [[ -f $d/CMakeCache.txt ]] || missing+=("$d"); done
(( ${#missing[@]} == 0 )) ||
    die "not configured: ${missing[*]} (configure them, or use -t for one tree)"
for d in "${dirs[@]}"; do
    want=${sanitizer[$d]:-}
    [[ -n $want ]] || continue
    [[ -f $d/compile_commands.json ]] ||
        die "$d has no compile_commands.json (set CMAKE_EXPORT_COMPILE_COMMANDS)"
    grep -qE -- "-fsanitize=[a-z,]*$want" "$d/compile_commands.json" ||
        die "$d is not built with -fsanitize=$want"
done

# --- what changed
empty_tree=$(git hash-object -t tree /dev/null)
if git rev-parse -q --verify "$base^{commit}" >/dev/null; then
    from=$(git merge-base "$base" HEAD) || die "no common commit with $base"
elif [[ $base == HEAD ]]; then
    from=$empty_tree  # no commit yet: every line is new
else
    die "unknown revision: $base"
fi
cpp_globs=('*.cpp' '*.cc' '*.cxx' '*.hpp' '*.hh' '*.hxx' '*.h')
if (( tidy )); then
    untracked=$(git ls-files -o --exclude-standard -- "${cpp_globs[@]}")
    if [[ -n $untracked ]]; then
        sed 's/^/  /' <<<"$untracked" >&2
        die "git doesn't know the files above, so clang-tidy and clang-format would miss them: run 'git add -N' on them"
    fi
    for tool in clang-tidy clang-format git-clang-format python3; do
        command -v "$tool" >/dev/null || die "$tool is not installed (or pass --no-tidy)"
    done
    tidy_dir=${dirs[0]}
    [[ -f $tidy_dir/compile_commands.json ]] ||
        die "$tidy_dir has no compile_commands.json (set CMAKE_EXPORT_COMPILE_COMMANDS)"
fi

if [[ -z $jobs ]]; then
    jobs=$(nproc 2>/dev/null || echo 4)
    if [[ -r /proc/meminfo ]]; then
        fit=$(( $(awk '/^MemAvailable:/ {print $2}' /proc/meminfo) / 1500000 ))
        (( fit < 1 )) && fit=1
        (( jobs > fit )) && jobs=$fit
    fi
fi
per_tree=$(( jobs / ${#dirs[@]} ))
(( per_tree < 1 )) && per_tree=1

logs=$(mktemp -d "${TMPDIR:-/tmp}/cpp-verify.XXXXXX")
failed=()
ok() { echo "  ok    $*"; }
bad() { echo "  FAIL  $1 ($2)"; failed+=("$1"); }

# Runs "$2..." with each tree appended, all at once.
in_parallel() {
    local step=$1 d i; shift
    local pids=()
    for d in "${dirs[@]}"; do
        mkdir -p "$logs/tmp-${d//\//_}"
        TMPDIR="$logs/tmp-${d//\//_}" "$@" "$d" >"$logs/$step-${d//\//_}.log" 2>&1 &
        pids+=($!)
    done
    for i in "${!pids[@]}"; do
        d=${dirs[$i]}
        if wait "${pids[$i]}"; then ok "$step $d"; else bad "$step $d" "$logs/$step-${d//\//_}.log"; fi
    done
}
build_tree() { cmake --build "$1" -j "$per_tree"; }
# A tree with no tests is a failure, not a pass.
run_tests() {
    local skip=()
    [[ -n $serial_tests ]] && skip=(-E "$serial_tests")
    ctest --test-dir "$1" -j "$per_tree" --no-tests=error --output-on-failure "${skip[@]}"
}

if (( build )); then
    echo "Building ${dirs[*]} ($per_tree jobs each)"
    in_parallel build build_tree
    if (( ${#failed[@]} )); then echo "Build failed; not testing. Logs: $logs"; exit 1; fi
fi
echo "Tests"
in_parallel tests run_tests

if [[ -n $serial_tests ]]; then
    echo "Tests that run one tree at a time"
    if [[ -n $serial_env && -z ${!serial_env:-} ]]; then
        echo "  SKIP  $serial_env is not set"
        failed+=("one-at-a-time tests skipped")
    else
        for d in "${dirs[@]}"; do
            log="$logs/serial-${d//\//_}.log"
            if ctest --test-dir "$d" -R "$serial_tests" --no-tests=error --output-on-failure >"$log" 2>&1; then
                ok "serial $d"
            else
                bad "serial $d" "$log"
            fi
        done
    fi
fi

# --- clang-tidy on changed lines
run_tidy() {
    git diff -U0 --no-color --no-ext-diff --no-prefix --diff-filter=ACMR "$from" -- "${cpp_globs[@]}" |
        awk '/^\+\+\+ / { path = substr($0, 5); sub(/\t$/, "", path); next }
             /^@@ / { split($3, r, ","); start = substr(r[1], 2) + 0
                      n = (r[2] == "") ? 1 : r[2] + 0
                      for (i = 0; i < n; i++) print path "\t" start + i }' >"$logs/lines"
    git diff --name-only -z --diff-filter=ACMR "$from" -- "${cpp_globs[@]}" >"$logs/changed"
    python3 -I - "$root" "$tidy_dir" "$logs" "$jobs" <<'PY'
import json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
root, tree, logs, jobs = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
PER_HEADER = 4  # sources checked for each changed header
real = os.path.realpath
rel = lambda p: os.path.relpath(real(p), real(root))

units = set()
for c in json.load(open(os.path.join(tree, "compile_commands.json"))):
    units.add(rel(os.path.join(c["directory"], c["file"])))
changed = [os.fsdecode(p) for p in open(f"{logs}/changed", "rb").read().split(b"\0") if p]
if not changed:
    print("no C++ changed"); sys.exit(0)
lines = set()
for row in open(f"{logs}/lines", errors="surrogateescape"):
    path, _, n = row.rstrip("\n").rpartition("\t")
    lines.add((path, int(n)))

sources = (".cpp", ".cc", ".cxx")
todo, problems = set(), []
for f in changed:
    if f.endswith(sources):
        if f in units: todo.add(f)
        else: problems.append(f"{f} is not built by {tree}, so it was not checked")
own = [u for u in sorted(units) if not u.startswith("..") and os.path.isfile(u)]
for f in changed:
    if f.endswith(sources): continue
    pat = re.compile(r'^\s*#\s*include\s*["<](?:[^">]*/)?' + re.escape(os.path.basename(f)) + '[">]', re.M)
    users = [u for u in own if pat.search(open(u, errors="replace").read())]
    if not users:
        problems.append(f"no source includes {f} directly, so it was not checked")
    if len(users) > PER_HEADER:
        print(f"note: {f} is included by {len(users)} sources; checked {PER_HEADER}")
    todo.update(users[:PER_HEADER])

def tidy(f):
    p = subprocess.run(["clang-tidy", "-p", tree, "-quiet", f"--header-filter=^{re.escape(real(root))}/", f],
                       capture_output=True, text=True, errors="replace")
    return f, p.returncode, p.stdout + p.stderr
diag = re.compile(r"^(.*?):(\d+):\d+: (warning|error): ")
failing, ignored, outside, seen = [], 0, 0, set()
with ThreadPoolExecutor(jobs) as pool:
    for f, code, out in pool.map(tidy, sorted(todo)):
        print(out, end="")
        found = 0
        for text in out.splitlines():
            m = diag.match(text)
            if not m: continue
            found += 1
            if text in seen: continue
            seen.add(text)
            if (rel(m[1]), int(m[2])) in lines: failing.append(text)
            else:
                ignored += 1
                outside += m[3] == "error"
        if code and not found:
            problems.append(f"clang-tidy failed on {f} (exit {code})")
print(f"SUMMARY {len(todo)} source(s): {len(failing)} diagnostic(s) on changed lines, {ignored} elsewhere ignored"
      + (f"; {outside} of those are errors, so it may have missed some" if outside else ""))
for x in failing + problems: print("  " + x)
sys.exit(1 if failing or problems else 0)
PY
}

run_format() {
    if [[ $from == "$empty_tree" ]]; then  # git clang-format needs a commit
        git ls-files -z -- "${cpp_globs[@]}" | xargs -0 -r clang-format --dry-run -Werror
        return
    fi
    local out
    # It exits 1 when there is something to change.
    out=$(git clang-format --diff --extensions cpp,cc,cxx,hpp,hh,hxx,h "$from" 2>&1) || true
    echo "$out"
    [[ -z $out || $out == "no modified files to format" || $out == "clang-format did not modify any files" ]]
}

if (( tidy )); then
    echo "clang-tidy and clang-format on lines changed since $base"
    if run_tidy >"$logs/tidy.log" 2>&1; then
        ok "clang-tidy: $(sed -n 's/^SUMMARY //p' "$logs/tidy.log" | grep . || echo 'no C++ changed')"
    else
        bad clang-tidy "$logs/tidy.log"
        sed -n '/^SUMMARY /,$p' "$logs/tidy.log" | sed 's/^SUMMARY /        /'
    fi
    if run_format >"$logs/format.log" 2>&1; then ok clang-format; else bad clang-format "$logs/format.log"; fi
fi

for d in "${dirs[@]}"; do
    grep -hE 'tests passed|tests failed' "$logs/tests-${d//\//_}.log" "$logs/serial-${d//\//_}.log" 2>/dev/null |
        sed "s|^|  $d: |" || true
done
echo "Logs: $logs"
if (( ${#failed[@]} )); then printf 'Not done: %s\n' "${failed[@]}"; exit 1; fi
if (( partial )); then echo "Passed, but not a full check (trees: ${dirs[*]})."; exit 0; fi
echo "All checks passed."
