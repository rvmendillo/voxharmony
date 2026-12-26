#!/usr/bin/env bash
# The test gate (constitution IV). Runs every check that needs no Mac, side by side, and prints what failed.
set -uo pipefail
cd "$(dirname "$0")/.."
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

# With optimisation, because listening and singing take many times longer without it.
core() {
  local options="-c release -Xswiftc -enable-testing --package-path VoxCore ${SWIFT_SCRATCH:+--scratch-path $SWIFT_SCRATCH}"
  # The score tests leave their files here, and other programs read them afterwards.
  export SCORE_OUT="$logs/score"; mkdir -p "$SCORE_OUT"
  swift build $options --build-tests || return 1
  # With Swift 6.1 on Linux the tests are a program of their own, so the classes can run side by side. Elsewhere they run one
  # after the other.
  local program classes
  program="$(swift build $options --show-bin-path)/VoxCorePackageTests.xctest"
  if [ ! -f "$program" ] || ! "$program" VoxCoreTests.TimeWindowTests 2>&1 | grep -qE "Executed [1-9][0-9]* test"; then
    swift test $options && files; return
  fi
  classes=$(cd VoxCore/Tests/VoxCoreTests && ls ./*Tests.swift | sed 's|./||; s|.swift||')
  mkdir -p "$logs/classes"
  echo "$classes" | xargs -P "$(nproc)" -I{} sh -c "'$program' VoxCoreTests.{} > '$logs/classes/{}' 2>&1 || touch '$logs/classes/{}.failed'"
  cat "$logs"/classes/*Tests
  # Every class must have run at least one test.
  for class in $classes; do
    grep -qE "Executed [1-9][0-9]* test" "$logs/classes/$class" || { echo "error: $class ran no tests"; touch "$logs/classes/$class.failed"; }
  done
  ! ls "$logs"/classes/*.failed 2> /dev/null && files
}
files() { uv run --no-cache --no-project --with music21==10.5.3 --with mido==1.3.3 --with lxml python scripts/check_files.py "$logs/score"; }
# The compiler of the newest Xcode gives up on expressions that this one only finds slow, so slow ones count as errors.
types() {
  swiftc -typecheck -swift-version 6 -module-name VoxCore -Xfrontend -warn-long-expression-type-checking=300 \
    $(find VoxCore/Sources/VoxCore -name '*.swift') > "$logs/slow" 2>&1 || { cat "$logs/slow"; return 1; }
  ! grep -E "^[^ ]+ warning: .* to type-check" "$logs/slow"
}
rules()   { python3 scripts/check_repo.py; }
scripts() { python3 -B -m unittest discover -s scripts/tests; }
tickets() {
  local tool="uv run --no-cache _bmad/method/scripts/tickets.py --project-root ."
  $tool status > "$logs/status.json" && $tool trace > "$logs/trace.json" || return 1
  python3 - "$logs/trace.json" "$logs/status.json" <<'PY'
import json, sys
trace, status = (json.load(open(p)) for p in sys.argv[1:])
broken = {k: status.get(k) for k in ("unpinned_after", "undeclared_after", "order_conflict", "problems") if status.get(k)}
print("Tickets are complete." if trace["clean"] and not broken else json.dumps({"trace": trace, **broken}, indent=1))
sys.exit(0 if trace["clean"] and not broken else 1)
PY
}
specs()   { npx --yes @fission-ai/openspec@2.4.1 validate --all --strict; }

# Written for bash 3.2, which is what macOS has.
names="core types rules scripts tickets specs"
jobs=""
for name in $names; do "$name" > "$logs/$name" 2>&1 & jobs="$jobs $!"; done
failed=0
set -- $jobs
for name in $names; do
  if wait "$1"; then
    echo "ok      $name"; grep -E "^OKR-" "$logs/$name" || true
  else
    echo "FAILED  $name"; grep -E "error|failed" "$logs/$name" | head -n 40; tail -n 30 "$logs/$name"; failed=1
  fi
  shift
done
exit $failed
