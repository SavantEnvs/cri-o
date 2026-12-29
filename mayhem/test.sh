#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Run every pre-built `go test -c` binary (mayhem/build.sh builds one per package that has
# _test.go files, 43 of them), each from its package dir (testdata is relative). Verdicts are
# counted from Go (`--- PASS/FAIL/SKIP`) and, for the Ginkgo suites that sit behind a single
# Test func, from Ginkgo's own "N Passed | M Failed" summary (the wrapper Test func is not counted).
#
# Packages left out: none. Every package with unit tests runs offline, as the unprivileged
# `mayhem` user, with no container runtime. Individual specs that need host state the image
# does not have are skipped by name, in SKIP_SPECS below, with the reason.
SRC="${SRC:-/mayhem}"
# server: the three "SecurityProfile pull" specs below call the signature-policy loader, which
# needs a host /etc/containers/policy.json (or ~/.config/containers/policy.json); the image has none.
SKIP_SPECS='should pull with the namespaced auth file and discard it when cached|should apply the signature policy of the namespace to a present profile|should list and remove a pulled profile'
passed=0; failed=0; skipped=0; npkg=0
for dirfile in "$SRC"/build/tests/*.dir; do
  [ -f "$dirfile" ] || { echo "test.sh: no test binaries under $SRC/build/tests (build.sh must produce them)" >&2; exit 1; }
  pkg=$(cat "$dirfile"); bin="${dirfile%.dir}.test"; npkg=$((npkg+1))
  [ -x "$bin" ] || { echo "test.sh: $bin missing (build.sh must produce it)" >&2; failed=$((failed+1)); continue; }
  gflags=()   # only the Ginkgo-based binaries know these flags
  if "$bin" -h 2>&1 | grep -q 'ginkgo.no-color'; then gflags=(-ginkgo.no-color "-ginkgo.skip=$SKIP_SPECS"); fi
  out=$(cd "$SRC/$pkg" && "$bin" -test.v "${gflags[@]}" 2>&1); rc=$?
  p=$(printf '%s\n' "$out" | grep -cE '^\s*--- PASS') || true
  f=$(printf '%s\n' "$out" | grep -cE '^\s*--- FAIL') || true
  s=$(printf '%s\n' "$out" | grep -cE '^\s*--- SKIP') || true
  # Ginkgo suites: replace the wrapper Test func's verdict by the specs' own counts.
  while read -r gp gf gs; do
    [ -n "$gp" ] || continue
    if [ "$gf" -gt 0 ]; then f=$((f-1)); else p=$((p-1)); fi
    p=$((p+gp)); f=$((f+gf)); s=$((s+gs))
  done < <(printf '%s\n' "$out" | sed -nE 's/^(SUCCESS|FAIL)!.* ([0-9]+) Passed \| ([0-9]+) Failed \| [0-9]+ Pending \| ([0-9]+) Skipped.*/\2 \3 \4/p')
  echo "== $pkg: rc=$rc pass=$p fail=$f skip=$s"
  # internal/config/apparmor skips all its specs when the host kernel has no AppArmor (the image's
  # does not): an all-skipped package is accepted only when every spec reported a skip.
  if [ "$rc" -ne 0 ] || { [ "$p" -le 0 ] && [ "$s" -le 0 ]; }; then
    printf '%s\n' "$out" | tail -30
    [ "$f" -gt 0 ] || f=1
  fi
  passed=$((passed+p)); failed=$((failed+f)); skipped=$((skipped+s))
done
echo "test.sh: ran $npkg packages"
emit_ctrf "go-test" "$passed" "$failed" "$skipped"
