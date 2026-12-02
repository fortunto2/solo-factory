#!/usr/bin/env bash
# Re-runnable check set for the refactor run: `bash _work/checks.sh <label>`
# writes each tool's output to _work/<label>/ and prints one line per check.
# BATS is separate (slow): `python3 scripts/run-tests`.
set -u
cd "$(dirname "$0")/.." || exit 1
B="_work/${1:-baseline}"
mkdir -p "$B"

mapfile -t py < <({ grep -rlE '^#!.*python' scripts hooks; ls scripts/*.py hooks/*.py; } | sort -u)
mapfile -t sh < <({ ls scripts/*.sh hooks/*.sh; grep -lE '^#!.*(bash|sh)$' scripts/* hooks/*; } | sort -u)

run() { # name, command...
  local name=$1; shift
  "$@" > "$B/$name.txt" 2>&1
  printf '%-24s exit=%s  %s\n' "$name" "$?" "$(tail -n 1 "$B/$name.txt" | cut -c1-90)"
}

run ruff uvx ruff check "${py[@]}"
run ty uvx ty check "${py[@]}"
run shellcheck shellcheck -S warning "${sh[@]}"
for c in validate_triggers.py check_skills.py check-sensor-contract check-shippable \
         check-agents check-promises check-rules-budget check-vacuous-tests \
         check-version check-fixtures; do
  run "$c" python3 "scripts/$c"
done
