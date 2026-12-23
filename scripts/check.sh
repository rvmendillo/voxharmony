#!/usr/bin/env bash
# The test gate (constitution IV). Runs every check that needs no Mac, side by side, and prints what failed.
set -uo pipefail
cd "$(dirname "$0")/.."
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

core()    { swift test --package-path VoxCore ${SWIFT_SCRATCH:+--scratch-path "$SWIFT_SCRATCH"} --parallel; }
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

names=(core rules scripts tickets specs)
declare -A jobs
for name in "${names[@]}"; do "$name" > "$logs/$name" 2>&1 & jobs[$name]=$!; done
failed=0
for name in "${names[@]}"; do
  if wait "${jobs[$name]}"; then
    echo "ok      $name"
  else
    echo "FAILED  $name"; tail -n 60 "$logs/$name"; failed=1
  fi
done
exit $failed
