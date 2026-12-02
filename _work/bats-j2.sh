#!/usr/bin/env bash
# _work/bats-j2.sh <label> — the whole bats suite, two files at a time.
# scripts/run-tests starts one bats per core, which this run was told not to do
# on a machine at load 250+. Same pass rule as run-tests: a file that collects
# zero tests is a failure. Per-file output goes to _work/<label>/bats/.
set -u
cd "$(dirname "$0")/.." || exit 1
out="_work/${1:-after}/bats"; mkdir -p "$out"
ls tests/*.bats | xargs -P 2 -I{} bash -c 'f={}; n=$(basename "$f" .bats); bats "$f" > "'"$out"'/$n.txt" 2>&1; echo "$n rc=$?"' > "$out/_rc.txt"
ok=$(cat "$out"/*.txt | grep -c '^ok '); bad=$(cat "$out"/*.txt | grep -c '^not ok ')
for f in "$out"/[!_]*.txt; do grep -q '^\(ok\|not ok\) ' "$f" || echo "EMPTY: $f"; done
grep -h '^not ok' "$out"/*.txt
echo "$ok passed, $bad failed across $(ls tests/*.bats | wc -l | tr -d ' ') file(s)"
