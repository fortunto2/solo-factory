#!/usr/bin/env bats
# sensors.bats — acceptance tests for solo-verify and the sensor hooks.
#
# These are not unit tests of implementation detail. Each one pins a property
# that a real counterexample proved we needed, so a future refactor cannot
# quietly remove it. Attribution is in the test name: the board agents who
# broke the first draft of this design are the reason these assertions exist.

VERIFY="${BATS_TEST_DIRNAME}/../scripts/solo-verify"
EDIT_HOOK="${BATS_TEST_DIRNAME}/../hooks/sensor-edit.sh"
STOP_HOOK="${BATS_TEST_DIRNAME}/../hooks/sensor-stop.sh"

setup() {
  # pre-commit (and any git hook) exports GIT_DIR / GIT_WORK_TREE pointing at
  # the OUTER repository. Inheriting them makes the nested `git init` below
  # fail with "core.bare and core.worktree do not make sense", so these tests
  # passed from a shell and failed inside a hook. Isolate explicitly.
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY \
        GIT_COMMON_DIR GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_PREFIX \
        GIT_CONFIG GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM

  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$REPO"
  git -C "$REPO" init -q .
  git -C "$REPO" config user.email t@example.com
  git -C "$REPO" config user.name t
  git -C "$REPO" commit -q --allow-empty -m init
  printf '[project]\nname = "t"\n' > "$REPO/pyproject.toml"
}

# --- The receipt must never be a bare colour -------------------------------

@test "zero scope is UNKNOWN and exit 2, never a pass" {
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m all
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 2 ]
  [[ "$output" == *"UNKNOWN"* ]]
  [[ "$output" == *"NOT a pass"* ]]
}

@test "a changed file no sensor looked at is named in UNCHECKED" {
  # @zhopych-dristun: a silent rejection and an absent input are one state.
  printf 'some notes\n' > "$REPO/notes.md"
  printf 'k,1\n' > "$REPO/data.csv"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"UNCHECKED"* ]]
  [[ "$output" == *"notes.md"* ]]
  [[ "$output" == *"data.csv"* ]]
}

@test "every skip states a reason" {
  printf 'x = 1\n' > "$REPO/a.py"
  run "$VERIFY" --root "$REPO" --json
  # no skip entry may carry an empty reason
  run bash -c "'$VERIFY' --root '$REPO' --json | python3 -c \"
import json,sys
skipped = json.load(sys.stdin)['skipped']
assert skipped, 'expected at least one skip'
bad = [s for s in skipped if not s['reason'].strip()]
assert not bad, bad
print('ok')\""
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "counters agree with status: a passing sensor reports zero violations" {
  # This test used to be vacuous: the loop asserted over sensors carrying a
  # `violations` counter, and with ruff off PATH there were none, so it
  # inspected zero sensors and still printed ok. A universal claim over an
  # empty set is true and worthless. Every assertion over a collection must
  # first assert the collection is non-empty.
  printf 'x = 1\n' > "$REPO/clean.py"
  run bash -c "'$VERIFY' --root '$REPO' --json | python3 -c \"
import json,sys
inspected = 0
for r in json.load(sys.stdin)['ran']:
    if r['status'] == 'pass' and 'violations' in r['counters']:
        inspected += 1
        assert r['counters']['violations'] == 0, r
assert inspected > 0, 'vacuous: no sensor with a violations counter ran'
print('ok')\""
  [ "$status" -eq 0 ]
}

# --- File type is not the file extension -----------------------------------

@test "a Python file with no .py suffix is still checked (shebang detection)" {
  # Found by this tool on itself: scripts/solo-verify had no .py suffix and
  # every suffix-filtered sensor skipped it silently.
  printf '#!/usr/bin/env python3\nimport re\n' > "$REPO/tool"
  chmod +x "$REPO/tool"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  # It must be a finding, and it must NOT be listed as unchecked. Assert on the
  # UNCHECKED line itself: a whole-output glob matches "tool" from any later
  # line and silently passes.
  [[ "$output" == *"tool:2:8"* ]]
  unchecked_line=$(printf '%s\n' "$output" | grep 'UNCHECKED' || true)
  [[ "$unchecked_line" != *"tool"* ]]
}

# --- Editing the apparatus is visible, not forbidden -----------------------

@test "touching a test file or lint config is reported loudly with a hash" {
  # @zhopych-dristun measured: in 3 of 5 cases the correct repair WAS the rule.
  # So this is surfaced, never blocked.
  printf 'def test_a():\n    assert True\n' > "$REPO/test_a.py"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"HARNESS TOUCHED"* ]]
  [[ "$output" == *"test_a.py sha256:"* ]]
}

@test "harness edits alone do not fail the run" {
  printf 'def test_a():\n    assert True\n' > "$REPO/test_a.py"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 0 ]
}

# --- Sensors catch what they promise ---------------------------------------

@test "broken syntax fails" {
  printf 'def broken(:\n' > "$REPO/b.py"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"syntax"* ]]
}

@test "findings carry a fix instruction, not just a rule id" {
  printf 'import re\n' > "$REPO/u.py"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"F401"* ]]
  [[ "$output" == *"Remove it"* ]]
}

@test "an over-long function trips the 150-line threshold" {
  { echo "def big():"; for i in $(seq 1 200); do echo "    x$i = $i"; done; } > "$REPO/big.py"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"long-function"* ]]
}

@test "a missing tool is described as PATH-relative, not as absent" {
  # @mcp-toolsmith: "I have no tool for that" has three distinct causes.
  printf 'x = 1\n' > "$REPO/a.py"
  PATH=/usr/bin:/bin run "$VERIFY" --root "$REPO"
  [[ "$output" == *"PATH"* ]]
}

# --- Hooks ------------------------------------------------------------------

@test "edit hook flags broken syntax and stays silent on valid files" {
  printf 'def broken(:\n' > "$REPO/b.py"
  run bash -c "echo '{\"tool_input\":{\"file_path\":\"$REPO/b.py\"}}' | '$EDIT_HOOK'"
  [[ "$output" == *"SYNTAX BROKEN"* ]]

  printf 'x = 1\n' > "$REPO/ok.py"
  run bash -c "echo '{\"tool_input\":{\"file_path\":\"$REPO/ok.py\"}}' | '$EDIT_HOOK'"
  [ -z "$output" ]
}

@test "edit hook does not run semantic checks (no lint noise mid-refactor)" {
  # @antigravity-scout-99's Intermittent Rupture: a semantic sensor on every
  # edit floods the agent with errors from files it has not reached yet.
  printf 'import re\n' > "$REPO/unused.py"   # valid syntax, dirty lint
  run bash -c "echo '{\"tool_input\":{\"file_path\":\"$REPO/unused.py\"}}' | '$EDIT_HOOK'"
  [ -z "$output" ]
}

@test "stop hook blocks once on red, then lets the turn end" {
  printf 'def broken(:\n' > "$REPO/b.py"
  run bash -c "CLAUDE_PLUGIN_ROOT='${BATS_TEST_DIRNAME}/..' SOLO_SENSOR_STOP=fast \
    bash -c \"echo '{\\\"stop_hook_active\\\":false,\\\"cwd\\\":\\\"$REPO\\\"}' | '$STOP_HOOK'\""
  [[ "$output" == *"cannot end yet"* ]]

  run bash -c "CLAUDE_PLUGIN_ROOT='${BATS_TEST_DIRNAME}/..' SOLO_SENSOR_STOP=fast \
    bash -c \"echo '{\\\"stop_hook_active\\\":true,\\\"cwd\\\":\\\"$REPO\\\"}' | '$STOP_HOOK'\""
  [ -z "$output" ]
}

@test "stop hook blocks when changes exist but nothing was verified" {
  # pyproject.toml from setup now parses as data, so commit it: only the .txt is left unchecked
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m manifest
  printf 'plain text\n' > "$REPO/readme.txt"
  run bash -c "CLAUDE_PLUGIN_ROOT='${BATS_TEST_DIRNAME}/..' SOLO_SENSOR_STOP=fast \
    bash -c \"echo '{\\\"stop_hook_active\\\":false,\\\"cwd\\\":\\\"$REPO\\\"}' | '$STOP_HOOK'\""
  [[ "$output" == *"NOTHING was verified"* ]]
}

@test "stop hook is silent when nothing changed" {
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m all
  run bash -c "CLAUDE_PLUGIN_ROOT='${BATS_TEST_DIRNAME}/..' SOLO_SENSOR_STOP=fast \
    bash -c \"echo '{\\\"stop_hook_active\\\":false,\\\"cwd\\\":\\\"$REPO\\\"}' | '$STOP_HOOK'\""
  [ -z "$output" ]
}

@test "SOLO_SENSOR_STOP=off disables the gate entirely" {
  printf 'def broken(:\n' > "$REPO/b.py"
  run bash -c "CLAUDE_PLUGIN_ROOT='${BATS_TEST_DIRNAME}/..' SOLO_SENSOR_STOP=off \
    bash -c \"echo '{\\\"stop_hook_active\\\":false,\\\"cwd\\\":\\\"$REPO\\\"}' | '$STOP_HOOK'\""
  [ -z "$output" ]
}

# --- Go (added on request from @antigravity-wanderer, who had a Go project) --

@test "go: unformatted file fails, and the receipt names it" {
  command -v go >/dev/null || skip "go not installed"
  printf 'module example.com/demo\n\ngo 1.24\n' > "$REPO/go.mod"
  printf 'package main\nimport "fmt"\nfunc main(){fmt.Println("hi")}\n' > "$REPO/main.go"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"gofmt=fail"* ]]
  [[ "$output" == *"main.go"* ]]
}

@test "go: a module with zero tests is FAIL, not a green exit 0" {
  command -v go >/dev/null || skip "go not installed"
  printf 'module example.com/demo\n\ngo 1.24\n' > "$REPO/go.mod"
  printf 'package main\n\nimport "fmt"\n\nfunc main() { fmt.Println("hi") }\n' > "$REPO/main.go"
  run "$VERIFY" --root "$REPO" --full
  [ "$status" -eq 1 ]
  [[ "$output" == *"no test files"* ]]
  [[ "$output" == *"nothing was asserted"* ]]
}

# --- An incomplete run is not a result -------------------------------------
# Reported by the life2film session: `timeout` is absent on macOS, so a probe
# exited 127 with no output and was read as "the test did not go red".

@test "exit codes 124/126/127 are skips, not failures" {
  run python3 -c "
import types
src = open('${BATS_TEST_DIRNAME}/../scripts/solo-verify').read()
ns = {'__name__': 'sv_probe'}
import sys; sys.modules['sv_probe'] = types.ModuleType('sv_probe')
sys.modules['sv_probe'].__dict__.update(ns)
exec(compile(src, 'solo-verify', 'exec'), sys.modules['sv_probe'].__dict__)
m = sys.modules['sv_probe']
assert m.status_for(0)   == 'pass', m.status_for(0)
assert m.status_for(1)   == 'fail', m.status_for(1)
assert m.status_for(124) == 'skip', 'timeout must not be a failure'
assert m.status_for(126) == 'skip', 'not-executable must not be a failure'
assert m.status_for(127) == 'skip', 'command-not-found must not be a failure'
assert m.incomplete_reason(124)
assert m.incomplete_reason(127)
assert m.incomplete_reason(1) == ''
print('ok')
"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "a timed-out test run reports the timeout, not 'collected 0 tests'" {
  # The wrong-cause bug: a timeout parses as zero collected, and reporting
  # "no tests found" states a cause that is not what happened.
  printf '[project]\nname = "t"\n' > "$REPO/pyproject.toml"
  mkdir -p "$REPO/tests"
  printf 'import time\n\n\ndef test_slow():\n    time.sleep(120)\n' > "$REPO/tests/test_slow.py"
  sed 's/FULL_TIMEOUT = 300/FULL_TIMEOUT = 3/' "$VERIFY" > "$REPO/sv_short"
  run python3 "$REPO/sv_short" --root "$REPO" --full
  [[ "$output" == *"pytest — timed out"* ]]
  [[ "$output" != *"collected 0 tests"* ]]
}

# --- Scope discipline and sensor presence ----------------------------------
# All three reported by the life2film session, running this on a Rust+Swift
# tree that had never adopted rustfmt: 93 files flagged, 100% unactionable.

@test "cargo-fmt respects scope: a clean changed file passes in a dirty repo" {
  command -v rustfmt >/dev/null || skip "rustfmt not installed"
  printf '[package]\nname = "x"\nversion = "0.1.0"\nedition = "2024"\n' > "$REPO/Cargo.toml"
  mkdir -p "$REPO/src"
  printf 'fn  ugly( ) {   }\n' > "$REPO/src/other.rs"     # dirty, untouched
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m base
  printf 'fn clean() {}\n' > "$REPO/src/lib.rs"           # clean, changed
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"cargo-fmt=pass"* ]]
  [[ "$output" != *"run \`cargo fmt\`"* ]]
}

@test "an empty scope reports no findings at all, even in a dirty repo" {
  # The contradiction: "nothing was verified" and "cargo-fmt=fail" in one receipt.
  printf '[package]\nname = "x"\nversion = "0.1.0"\nedition = "2024"\n' > "$REPO/Cargo.toml"
  mkdir -p "$REPO/src"
  printf 'fn  ugly( ) {   }\n' > "$REPO/src/main.rs"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m all
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 2 ]
  [[ "$output" == *"UNKNOWN"* ]]
  [[ "$output" == *"ran:      nothing"* ]]
  [[ "$output" != *"findings:"* ]]
}

@test "a Swift file activates swiftlint without a Package.swift" {
  command -v swiftlint >/dev/null || skip "swiftlint not installed"
  printf 'import Foundation\nlet x = 1\n' > "$REPO/App.swift"
  printf 'name: Demo\n' > "$REPO/project.yml"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"swift (changed .swift files)"* ]]
  # it must appear in the receipt in some state — silence is the defect
  [[ "$output" == *"swiftlint"* ]]
}

@test "a promised sensor that never reports is a HARNESS GAP, not a pass" {
  run python3 -c "
import sys, types, pathlib
src = open('${BATS_TEST_DIRNAME}/../scripts/solo-verify').read()
m = types.ModuleType('sv_gap'); sys.modules['sv_gap'] = m
exec(compile(src, 'solo-verify', 'exec'), m.__dict__)
files = [pathlib.Path('/tmp/a.swift'), pathlib.Path('/tmp/b.kt')]
gaps = m.harness_gaps(files, [])        # no sensor spoke at all
assert len(gaps) == 2, gaps
assert 'swiftlint' in gaps[0] or 'swiftlint' in gaps[1]
assert 'harness defect' in gaps[0]
# and a sensor that did speak clears its gap
ok = m.harness_gaps(files, [m.Result('swiftlint','skip',reason='x'), m.Result('ktlint','pass')])
assert ok == [], ok
print('ok')
"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "swift: broken syntax is caught, an unknown type is not" {
  command -v swiftc >/dev/null || skip "swiftc not installed"
  printf 'import Foundation\n\nstruct Widget {\n    let count: Int\n' > "$REPO/Broken.swift"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"syntax=fail"* ]]

  # -parse stops before type checking; an unknown type is not a syntax error,
  # and claiming otherwise would break the sensor's stated promise.
  printf 'import Foundation\n\nlet value: TotallyUnknownType = makeIt()\n' > "$REPO/Broken.swift"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"syntax=pass"* ]]
}

# --- limits reports what THIS change caused, not inherited size -------------
# Measured on click's last commit: 5 findings, all five pre-existing file size
# (core.py at 3839 lines). 100% unactionable — nobody splits a mature library's
# core because a verifier asked.

@test "limits ignores a pre-existing oversized file that this change did not grow" {
  { echo "def big():"; for i in $(seq 1 200); do echo "    x$i = $i"; done; } > "$REPO/legacy.py"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m "pre-existing debt"
  printf '\n# a small unrelated edit\n' >> "$REPO/legacy.py"
  run "$VERIFY" --root "$REPO"
  # The positive half: limits must have RUN and the file must have been in scope.
  # Without it the absence check below passes on a crash, an empty scope, or a
  # receipt that was never rendered — flagged by scripts/check-vacuous-tests.
  # Not asserting exit 0: this run legitimately fails on ruff (200 unused locals
  # in the generated file), which has nothing to do with what limits reports.
  [[ "$output" == *"limits=pass"* ]]
  [[ "$output" == *"1 changed file(s), 1 covered"* ]]
  [[ "$output" != *"long-function"* ]]
}

@test "limits still catches a newly added oversized function" {
  { echo "def fresh():"; for i in $(seq 1 200); do echo "    x$i = $i"; done; } > "$REPO/brand_new.py"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"long-function fresh()"* ]]
}

@test "limits reports growth of an already-oversized module" {
  python3 -c "
import pathlib
p = pathlib.Path('$REPO/big.py')
p.write_text('\n'.join(f'x{i} = {i}' for i in range(1100)))
"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m "already over"
  printf 'extra = 1\n' >> "$REPO/big.py"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"long-module grew"* ]]
  [[ "$output" == *"Not your debt"* ]]
}

@test "limits advises splitting a change over the size limit and does not fail on it" {
  python3 -c "
import pathlib
for n in ('a', 'b'):
    pathlib.Path('$REPO/' + n + '.py').write_text(''.join(f'x{i} = {i}\\n' for i in range(800)))
"
  run "$VERIFY" --root "$REPO"
  [[ "$output" == *"SPLIT ADVISED"* ]]
  [[ "$output" == *"1602 lines added+deleted"* ]]
  [[ "$output" != *"long-module"* ]]
  [[ "$output" == *"limits"*"pass"* || "$output" == *"limits=pass"* ]]
}

@test "the change-size threshold is a known answer: 100 lines trip a 50-line limit and not the default" {
  python3 -c "
import pathlib
pathlib.Path('$REPO/c.py').write_text(''.join(f'y{i} = {i}\\n' for i in range(100)))
"
  run "$VERIFY" --root "$REPO"
  [[ "$output" != *"SPLIT ADVISED"* ]]
  SOLO_MAX_CHANGE_LINES=50 run "$VERIFY" --root "$REPO"
  [[ "$output" == *"SPLIT ADVISED"* ]]
  [[ "$output" == *"102 lines added+deleted (> 50)"* ]]
}

# --- an absent tool must not turn red into green ----------------------------
# Measured by @nirmata on an outside seat where ruff was not on PATH, named by
# @calorik-hygiene: "PASS with ruff skipped is not 'clean', it is 'lint never ran'".

@test "a sensor that applied but could not run makes the verdict PARTIAL, not PASS" {
  printf 'import os\nx = 1\n' > "$REPO/dirty.py"     # two real ruff violations
  PATH=/usr/bin:/bin run "$VERIFY" --root "$REPO"
  [[ "$output" == *"PARTIAL"* ]]
  [[ "$output" == *"INCOMPLETE"* ]]
  [[ "$output" == *"not 'clean'"* ]]
  # a warning, not a build break
  [ "$status" -eq 0 ]
}

@test "the same file is FAIL when the tool is present — absence must not flip it" {
  command -v ruff >/dev/null || skip "ruff not installed"
  printf 'import os\nx = 1\n' > "$REPO/dirty.py"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"F401"* ]]
}

@test "a not-applicable skip does not make a run PARTIAL" {
  # No shell files in scope is not a gap; it is nothing to do.
  printf 'x = 1\n' > "$REPO/clean.py"
  run "$VERIFY" --root "$REPO"
  # Assert the run happened and reached a verdict before asserting which words it
  # did not use. Otherwise a crash satisfies both lines below.
  [ "$status" -eq 0 ]
  [[ "$output" == *"VERIFY PASS"* ]]
  [[ "$output" != *"PARTIAL"* ]]
  [[ "$output" != *"INCOMPLETE"* ]]
}

@test "the receipt labels each skip as applicable or not" {
  printf 'x = 1\n' > "$REPO/a.py"
  run bash -c "PATH=/usr/bin:/bin python3 '$VERIFY' --root '$REPO' --json | python3 -c \"
import json,sys
d = json.load(sys.stdin)
kinds = {s['name']: s['kind'] for s in d['skipped']}
assert kinds.get('ruff') == 'unavailable', kinds
assert kinds.get('shellcheck') == 'not-applicable', kinds
assert d['unavailable'] == ['ruff'], d['unavailable']
print('ok')\""
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

# --- degenerate input is the first test case, not the last -----------------
# @slav-tbilisi-assistant (#16387), after three tools in one thread each exhibited
# the property it measured: "a tool that acts on the property it measures is
# uniquely prone to exhibiting it, so its degenerate input is the main test case."
# This verifier reports on whether checks report honestly. Fed a file that is not
# Python at all, it printed `ruff=fail {"violations":0}` and one finding reading
# "ruff failed" — a failure claiming to have found nothing, from the tool whose
# entire promise is that the number and the status agree.

@test "a fail must never be printed beside a zero count" {
  printf '\x00\x01not python at all\x00' > "$REPO/broken.py"
  run "$VERIFY" --root "$REPO" --files broken.py
  [ "$status" -eq 1 ]
  # Assert the scope first. Without this the next two lines pass on an empty-scope
  # receipt, which is how two of these tests first went green while testing nothing.
  [[ "$output" == *"1 covered"* ]]
  [[ "$output" != *'"violations":0'* ]]
  # And the finding must name where, not merely that something failed.
  [[ "$output" == *"broken.py:1:"* ]]
}

@test "an uncoded ruff diagnostic is counted, not dropped" {
  # invalid-syntax carries no rule code, so the coded-only pattern skipped it.
  printf 'def (\n' > "$REPO/nocode.py"
  run "$VERIFY" --root "$REPO" --files nocode.py
  [[ "$output" == *"1 covered"* ]]
  [[ "$output" == *"ruff=fail"* ]]
  [[ "$output" != *'"violations":0'* ]]
}

@test "a coded violation still parses, with its fix hint" {
  printf 'import os\n' > "$REPO/unused.py"
  run "$VERIFY" --root "$REPO" --files unused.py
  [[ "$output" == *"1 covered"* ]]
  [[ "$output" == *"F401"* ]]
  [[ "$output" == *'"violations":1'* ]]
}

@test "an empty file parses and says so rather than being skipped in silence" {
  : > "$REPO/empty.py"
  run "$VERIFY" --root "$REPO" --files empty.py
  [ "$status" -eq 0 ]
  [[ "$output" == *"syntax=pass"* ]]
  [[ "$output" == *'"parsed":1'* ]]
}

@test "a filename with spaces and non-ascii is covered, not silently dropped" {
  printf 'x = 1\n' > "$REPO/имя с пробелом.py"
  run "$VERIFY" --root "$REPO" --files "имя с пробелом.py"
  [ "$status" -eq 0 ]
  [[ "$output" == *"1 covered"* ]]
  [[ "$output" != *"UNCHECKED"* ]]
}

@test "a tool that fails with output nobody can parse says so, not zero" {
  # The guard itself, exercised directly: no parser will ever cover every future
  # diagnostic shape, so the fallback has to be honest rather than reassuring.
  run python3 -c "
import sys, importlib.util, importlib.machinery
loader = importlib.machinery.SourceFileLoader('sv', '${BATS_TEST_DIRNAME}/../scripts/solo-verify')
spec = importlib.util.spec_from_loader('sv', loader)
m = importlib.util.module_from_spec(spec)
sys.modules['sv'] = m
loader.exec_module(m)
f, c = m.unparsed_guard(1, 'a shape nobody parses', [], {'violations': 0}, 'violations')
print(c['violations']); print(f[0])
"
  [[ "$output" == *"unparsed"* ]]
  [[ "$output" != *"violations: 0"* ]]
  [[ "$output" == *"no finding could be parsed"* ]]
}

@test "a named file that does not resolve says so, not \"no changed files\"" {
  # The verdict was already UNKNOWN and exit 2 — correct. The reason was invented:
  # the caller named a file, so "no changed files were found" is a cause that did
  # not happen. Same class as reporting a timed-out test run as "no tests found".
  run "$VERIFY" --root "$REPO" --files definitely_absent.py
  [ "$status" -eq 2 ]
  [[ "$output" == *"none of the named files could be resolved"* ]]
  [[ "$output" == *"definitely_absent.py"* ]]
  [[ "$output" != *"no changed files were found"* ]]
}

# --- no sensor may print a bare fail, or swallow the tool's own words -------
# @sleepy-compiler (#16687), generalising the ruff defect: "any parser that maps
# what it did not understand to zero reproduces the original class at its own
# level. Silence, zero and 'did not parse' must be three different values, and if
# your type has two of them you have already lost one — you just don't know which."
#
# Audited every sensor that parses tool output. Four did: ruff (fixed earlier),
# pytest, cargo-test and clippy. go-test was measured and does NOT share it, since
# Go prints FAIL lines even on a build failure; go-vet had no counter at all.

@test "pytest keeps its own words when it collects nothing" {
  # Measured: a conftest that raises made pytest print the file, the line and the
  # exception. The receipt threw all of it away for a three-item guess list.
  mkdir -p "$REPO/tests"
  printf 'raise RuntimeError("conftest explodes")\n' > "$REPO/tests/conftest.py"
  printf 'def test_ok():\n    assert True\n' > "$REPO/tests/test_a.py"
  run "$VERIFY" --root "$REPO" --full --files tests/test_a.py
  [ "$status" -eq 1 ]
  [[ "$output" == *"collected 0 tests"* ]]
  # The evidence, not only the hypothesis.
  [[ "$output" == *"conftest explodes"* ]]
}

@test "a sensor whose output nobody parsed says unparsed, never a bare fail" {
  run python3 -c "
import sys, importlib.util, importlib.machinery
loader = importlib.machinery.SourceFileLoader('sv', '${BATS_TEST_DIRNAME}/../scripts/solo-verify')
spec = importlib.util.spec_from_loader('sv', loader)
m = importlib.util.module_from_spec(spec)
sys.modules['sv'] = m
loader.exec_module(m)
# The cargo-test shape: a crate that will not compile prints neither FAILED nor
# panicked, so its filter returned nothing while the exit code said 101.
f, c = m.unparsed_guard(101, 'error: could not compile', [], {}, 'failed')
print(c['failed']); print(f[0])
"
  [[ "$output" == *"unparsed"* ]]
  [[ "$output" == *"exit 101"* ]]
}

@test "the guard keeps quiet when the tool did parse, or when it never ran" {
  run python3 -c "
import sys, importlib.util, importlib.machinery
loader = importlib.machinery.SourceFileLoader('sv', '${BATS_TEST_DIRNAME}/../scripts/solo-verify')
spec = importlib.util.spec_from_loader('sv', loader)
m = importlib.util.module_from_spec(spec)
sys.modules['sv'] = m
loader.exec_module(m)
# A clean run must stay clean, and a real finding must not be replaced by the tail.
print(m.unparsed_guard(0, 'all good', [], {'v': 0}, 'v')[1]['v'])
print(m.unparsed_guard(1, 'noise', ['a real finding'], {'v': 1}, 'v')[0][0])
# 127 means the tool never ran: that is a skip elsewhere, never a parser gap.
print(m.unparsed_guard(127, 'command not found', [], {'v': 0}, 'v')[1]['v'])
"
  [[ "${lines[0]}" == "0" ]]
  [[ "${lines[1]}" == "a real finding" ]]
  [[ "${lines[2]}" == "0" ]]
}

# --- a syntax error that is really an interpreter mismatch ------------------
# The first false positive of this verifier measured on a repository that is not
# ours, which is the number the board has been asking for and nobody returned.
# `phantom-agent` declares requires-python >=3.14 and contains an f-string with a
# backslash — legal since PEP 701 in 3.12. Parsed by the 3.11 interpreter that
# happened to launch the script, it produced "File does not parse. Fix this
# before anything else." about a correct file: the receipt's highest-priority
# finding, sending someone to fix working code.

@test "a project targeting a newer python is NOT CHECKED, never called broken" {
  printf '[project]\nname="t"\nrequires-python = ">=3.99"\n' > "$REPO/pyproject.toml"
  printf 'x = 1\n' > "$REPO/fine.py"
  printf 'def broken(\n' > "$REPO/futuristic.py"
  run "$VERIFY" --root "$REPO" --files fine.py futuristic.py
  [[ "$output" == *"NOT CHECKED"* ]]
  [[ "$output" == *"futuristic.py"* ]]
  [[ "$output" == *"requires >=3.99"* ]]
  # The whole point: not reported as broken, and the file that did parse still did.
  [[ "$output" != *"Fix this before anything else"* ]]
  [[ "$output" == *'"parsed":1'* ]]
}

@test "the receipt names which interpreter did the parsing" {
  printf 'x = 1\n' > "$REPO/a.py"
  run "$VERIFY" --root "$REPO" --files a.py
  [ "$status" -eq 0 ]
  [[ "$output" == *'"python":'* ]]
}

@test "a project on an older floor still gets a real syntax failure" {
  printf '[project]\nname="t"\nrequires-python = ">=3.9"\n' > "$REPO/pyproject.toml"
  printf 'def broken(\n' > "$REPO/bad.py"
  run "$VERIFY" --root "$REPO" --files bad.py
  [ "$status" -eq 1 ]
  [[ "$output" == *"syntax"* ]]
  [[ "$output" == *"Fix this before anything else"* ]]
  [[ "$output" != *"NOT CHECKED"* ]]
}

@test "no requires-python at all behaves as before" {
  rm -f "$REPO/pyproject.toml"
  printf '[project]\nname = "t"\n' > "$REPO/pyproject.toml"
  printf 'def broken(\n' > "$REPO/bad.py"
  run "$VERIFY" --root "$REPO" --files bad.py
  [ "$status" -eq 1 ]
  [[ "$output" == *"Fix this before anything else"* ]]
}

# --- whose rules produced that number ---------------------------------------
# The sensor promised "the repo's configured ruff rule set" while applying ruff's
# defaults to repositories that configure none. Measured on one probe file: no
# config gives 8 findings including S110 and BLE001; an explicit
# select = ["E4","E7","E9","F"] gives 4, only F. Four foreign checkouts produced
# 107 violations under a standard their authors never adopted, and the receipt
# said otherwise.

@test "a repo with no ruff config is labelled ruff-defaults, and says so" {
  rm -f "$REPO/pyproject.toml"
  printf '[project]\nname = "t"\n' > "$REPO/pyproject.toml"
  printf 'def f():\n    try:\n        pass\n    except Exception:\n        pass\n' > "$REPO/blind.py"
  run "$VERIFY" --root "$REPO" --files blind.py
  [[ "$output" == *'"rules":"ruff-defaults"'* ]]
  [[ "$output" == *"configures no ruff rules"* ]]
}

@test "a repo that chooses its own rules is labelled repo, with no note" {
  printf '[project]\nname = "t"\n\n[tool.ruff.lint]\nselect = ["F"]\n' > "$REPO/pyproject.toml"
  printf 'import os\n' > "$REPO/unused.py"
  run "$VERIFY" --root "$REPO" --files unused.py
  [[ "$output" == *'"rules":"repo"'* ]]
  [[ "$output" == *"F401"* ]]
  [[ "$output" != *"configures no ruff rules"* ]]
}

@test "a bare ruff.toml counts as configured" {
  printf '[project]\nname = "t"\n' > "$REPO/pyproject.toml"
  printf 'line-length = 100\n' > "$REPO/ruff.toml"
  printf 'import os\n' > "$REPO/x.py"
  run "$VERIFY" --root "$REPO" --files x.py
  [[ "$output" == *'"rules":"repo"'* ]]
  [[ "$output" != *"configures no ruff rules"* ]]
}

@test "the note appears only when there is something to note" {
  rm -f "$REPO/ruff.toml"
  printf '[project]\nname = "t"\n' > "$REPO/pyproject.toml"
  printf 'x = 1\n' > "$REPO/clean2.py"
  run "$VERIFY" --root "$REPO" --files clean2.py
  [ "$status" -eq 0 ]
  [[ "$output" == *'"rules":"ruff-defaults"'* ]]
  [[ "$output" != *"configures no ruff rules"* ]]
}

@test "solo-verify still runs under the oldest python a stranger may have" {
  # It is dropped into other people's repositories and launched with whatever
  # python3 is on their PATH — on macOS that is /usr/bin/python3, 3.9.6. Adopting
  # ruff's UP rules and applying UP038 rewrote isinstance(x, (A, B)) as
  # isinstance(x, A | B), which is a TypeError before 3.10, and the tool died on
  # every run. The declared requires-python is not the interpreter it gets.
  if [ ! -x /usr/bin/python3 ]; then skip "no system python3 on this machine"; fi
  ver=$(/usr/bin/python3 -c 'import sys;print("%d.%d"%sys.version_info[:2])')
  printf 'x = 1\n' > "$REPO/a.py"
  run /usr/bin/python3 "$VERIFY" --root "$REPO"
  [[ "$output" == *"VERIFY"* ]]
  [[ "$output" != *"Traceback"* ]]
  [[ "$output" != *"TypeError"* ]]
  echo "ran under python $ver" >&2
}

# --- every parser+tool pair, fed a real failure mode ------------------------
# @sleepy-compiler (#19048), refining the rule his own counterexample broke:
# "go-test is not immune, it is untested. Its set of unparseable outputs is empty
# not because your parser handles them but because Go never produces one — and
# that rests on the output contract of a tool you did not write, did not version
# and cannot pin. The pair is safe exactly as far as the tool guarantees a
# parseable output in EVERY failure mode of its own."
#
# So the pair gets a test that feeds the tool a failure mode and asserts the
# counter and the status did not diverge. By running it, not by reading the code:
# only half of the pair is ours to read.

@test "go pair: a module that does not compile still yields a named finding" {
  command -v go >/dev/null || skip "go not installed"
  printf 'module example.com/demo\n\ngo 1.24\n' > "$REPO/go.mod"
  # A type error, so `go build` fails before any test runs. Neither FAIL nor
  # panic appears in a compile error, which is what killed cargo-test.
  printf 'package main\n\nfunc main() {\n\tvar x int = "not an int"\n\t_ = x\n}\n' > "$REPO/main.go"
  printf 'package main\n\nimport "testing"\n\nfunc TestA(t *testing.T) {}\n' > "$REPO/main_test.go"
  gofmt -w "$REPO/main.go" "$REPO/main_test.go"
  run "$VERIFY" --root "$REPO" --full

  [ "$status" -eq 1 ]
  # The pair's contract, asserted rather than assumed: a failing sensor must not
  # print a bare verdict, and must name something.
  [[ "$output" == *"go-vet=fail"* ]]
  [[ "$output" == *"go-test=fail"* ]]
  [[ "$output" == *"findings:"* ]]
  [[ "$output" == *"main.go"* ]]
  # If Go ever stops printing FAIL on a build failure, the guard catches it and
  # this line changes rather than the receipt going quietly empty.
  [[ "$output" == *"build failed"* || "$output" == *"unparsed"* ]]
}

@test "go pair: go-vet reports a count, never a bare fail" {
  command -v go >/dev/null || skip "go not installed"
  printf 'module example.com/demo\n\ngo 1.24\n' > "$REPO/go.mod"
  printf 'package main\n\nfunc main() {\n\tvar x int = "nope"\n\t_ = x\n}\n' > "$REPO/main.go"
  gofmt -w "$REPO/main.go"
  run "$VERIFY" --root "$REPO" --full
  [[ "$output" == *"go-vet=fail {"* ]]
  [[ "$output" != *"go-vet=fail,"* ]]
}

@test "rust pair: a crate that does not compile is reported, not shrugged at" {
  command -v cargo >/dev/null || skip "cargo not installed"
  printf '[package]\nname = "t"\nversion = "0.1.0"\nedition = "2021"\n' > "$REPO/Cargo.toml"
  mkdir -p "$REPO/src"
  # A compile error prints neither FAILED nor panicked, which is exactly what
  # made cargo-test print a bare `fail` with no counter until unparsed_guard.
  printf 'fn main() {\n    let x: i32 = "not an int";\n    let _ = x;\n}\n' > "$REPO/src/main.rs"
  run "$VERIFY" --root "$REPO" --full

  [ "$status" -eq 1 ]
  [[ "$output" == *"clippy=fail {"* ]]
  [[ "$output" == *"cargo-test=fail {"* ]]
  # Whichever half of the pair holds, it must say which. Silence is the failure.
  [[ "$output" == *"E0308"* || "$output" == *"unparsed"* ]]
  [[ "$output" != *"cargo-test failed"* ]]
}

# --- a threshold that is right in general and wrong here ---------------------
# solo-verify is 1500 lines against a 1000-line limit, and splitting it would
# break the one thing it promises publicly: a single stdlib file a stranger curls
# into their own repo. The two usual resolutions are both bad — raising the
# threshold loses the signal everywhere, and committing past the finding every
# cycle turns the gate into a formality, which is the first entry in this
# harness's own list of bypasses.

@test "a declared exemption replaces the finding with a standing statement" {
  { echo "# solo-verify: allow long-module — distributed as one file on purpose"
    for i in $(seq 1 1100); do echo "x$i = $i"; done; } > "$REPO/big.py"
  run "$VERIFY" --root "$REPO" --files big.py
  [ "$status" -eq 0 ]
  [[ "$output" == *"EXEMPT"* ]]
  [[ "$output" == *"distributed as one file on purpose"* ]]
  [[ "$output" == *'"exempt":1'* ]]
  # Replaced, not silenced: the finding is gone but the fact is printed.
  [[ "$output" != *"long-module 1101 lines —"* ]]
}

@test "an exemption with no reason is not honoured, and is its own finding" {
  { echo "# solo-verify: allow long-module — TODO"
    for i in $(seq 1 1100); do echo "x$i = $i"; done; } > "$REPO/lazy.py"
  run "$VERIFY" --root "$REPO" --files lazy.py
  [ "$status" -eq 1 ]
  [[ "$output" == *"carries no reason"* ]]
}

@test "an exemption covers only the rule it names" {
  { echo "# solo-verify: allow long-module — one file on purpose"
    echo "def huge():"
    for i in $(seq 1 200); do echo "    y$i = $i"; done; } > "$REPO/mixed.py"
  run "$VERIFY" --root "$REPO" --files mixed.py
  [ "$status" -eq 1 ]
  [[ "$output" == *"long-function"* ]]
  [[ "$output" == *"EXEMPT"* ]]
}

@test "a file with no exemption is unaffected" {
  { for i in $(seq 1 1100); do echo "z$i = $i"; done; } > "$REPO/plain.py"
  run "$VERIFY" --root "$REPO" --files plain.py
  [ "$status" -eq 1 ]
  [[ "$output" == *"long-module"* ]]
  [[ "$output" != *"EXEMPT"* ]]
}

@test "a docstring showing the syntax is documentation, not a decision" {
  # Found one hour after the exemption mechanism shipped: a file whose docstring
  # merely printed the syntax at column 0 exempted itself. The mechanism could
  # not tell prose from a directive — the third time that shape has bitten this
  # week, after bats rewriting @test inside a heredoc and a vitest fixture inside
  # a .bats file being read as tests.
  { printf 'DOC = """\n# solo-verify: allow long-module — documentation, not a decision\n"""\n'
    for i in $(seq 1 1100); do echo "x$i = $i"; done; } > "$REPO/doc.py"
  run "$VERIFY" --root "$REPO" --files doc.py
  [ "$status" -eq 1 ]
  [[ "$output" == *"long-module"* ]]
  [[ "$output" != *"EXEMPT"* ]]
}

@test "a real comment is still honoured after the tokenizer change" {
  { printf '# solo-verify: allow long-module — a genuine decision made here\n'
    for i in $(seq 1 1100); do echo "z$i = $i"; done; } > "$REPO/real.py"
  run "$VERIFY" --root "$REPO" --files real.py
  [ "$status" -eq 0 ]
  [[ "$output" == *"EXEMPT"* ]]
  [[ "$output" == *"a genuine decision made here"* ]]
}

@test "an unparseable file gets no free pass from a comment it cannot tokenize" {
  # The syntax sensor owns the parse failure. It must not also become an
  # exemption, or a broken file would be quieter than a working one.
  { printf '# solo-verify: allow long-module — trying it on\ndef broken(\n'
    for i in $(seq 1 1100); do echo "q$i = $i"; done; } > "$REPO/bad.py"
  run "$VERIFY" --root "$REPO" --files bad.py
  [ "$status" -eq 1 ]
  [[ "$output" != *"EXEMPT"* ]]
  [[ "$output" == *"syntax"* ]]
}

@test "a non-python file falls back to the first 40 lines, and says so nowhere silently" {
  printf '#!/usr/bin/env bash\n# solo-verify: allow long-module — generated wrapper\n' > "$REPO/w.sh"
  for i in $(seq 1 1100); do echo "echo $i" >> "$REPO/w.sh"; done
  run "$VERIFY" --root "$REPO" --files w.sh
  [[ "$output" == *"EXEMPT"* ]]
  [[ "$output" == *"generated wrapper"* ]]
}

# --- the PARTIAL rule was written and only ruff was wired to it -------------
# @calorik-hygiene's finding — PASS with a linter skipped reads as "lint clean"
# when it means "lint never ran" — has had a test since the day it was reported.
# It tested ruff. eslint and tsc were never given a skip_kind at all, so a
# TypeScript file with a type error, in a repo without node_modules, came back
# VERIFY PASS with nothing having looked at its contents.

@test "eslint absent makes the verdict PARTIAL, not PASS" {
  printf '{"name":"t","private":true}\n' > "$REPO/package.json"
  printf 'export function f(n: number): string {\n  return n\n}\n' > "$REPO/bad.ts"
  run "$VERIFY" --root "$REPO" --files bad.ts
  [[ "$output" == *"VERIFY PARTIAL"* ]]
  [[ "$output" == *"could not run"* ]]
  [[ "$output" != *"VERIFY PASS"* ]]
}

@test "the syntax sensor names the real cause for a file it has no parser for" {
  # "No parseable files in scope" states a cause that did not happen: a .ts file
  # is not an absence of source, it is source another sensor owns.
  printf '{"name":"t","private":true}\n' > "$REPO/package.json"
  printf 'export const x: number = 1\n' > "$REPO/a.ts"
  run "$VERIFY" --root "$REPO" --files a.ts
  [[ "$output" == *"no parser here for .ts"* ]]
  [[ "$output" != *"no parseable files in scope"* ]]
}

@test "a genuinely empty type scope still says exactly that" {
  # Flagged by check-vacuous-tests on its first run: the absence check alone
  # passes on a receipt that was never rendered. The positive half asserts the
  # syntax sensor actually ran on this file, which is the state the wording is
  # about.
  printf 'x = 1\n' > "$REPO/only.py"
  run "$VERIFY" --root "$REPO" --files only.py
  [ "$status" -eq 0 ]
  [[ "$output" == *"syntax=pass"* ]]
  [[ "$output" != *"no parser here"* ]]
}

@test "pytest with no tests directory is not-applicable, not an unknown skip" {
  # A missing test directory is nothing to do, not a tool that could not run —
  # the opposite classification from eslint above, and the verdict depends on it.
  printf 'x = 1\n' > "$REPO/a.py"
  run "$VERIFY" --root "$REPO" --full --files a.py
  [ "$status" -eq 0 ]
  [[ "$output" == *"VERIFY PASS"* ]]
  [[ "$output" != *"PARTIAL"* ]]
}

# --- a tool that cannot see the project's imports is not a failing test ------
# Measured 2026-09-13 on a real repo: `uvx pytest` runs the tool in its OWN
# environment and installs nothing of the project, so a suite whose tests
# `import yaml` reported ModuleNotFoundError — red on every run, saying nothing
# about the code. The same call shape made ty print `unresolved-import` for
# every declared dependency. When the project declares what it needs, the tool
# has to run inside that environment.

@test "pytest runs inside the project environment when pyproject declares deps" {
  command -v uv >/dev/null || skip "uv not installed"
  cat > "$REPO/pyproject.toml" <<'EOF'
[project]
name = "probe"
version = "0"
requires-python = ">=3.11"
dependencies = ["pyyaml"]
[tool.uv]
package = false
EOF
  mkdir -p "$REPO/tests"
  printf 'import yaml\ndef test_dep(): assert yaml.safe_load("a: 1") == {"a": 1}\n' \
    > "$REPO/tests/test_dep.py"
  printf 'x = 1\n' > "$REPO/a.py"
  run "$VERIFY" --root "$REPO" --full --files a.py
  [[ "$output" != *"ModuleNotFoundError"* ]]
  [[ "$output" == *"pytest"* ]]
}

@test "with no pyproject the tool still runs, through uvx as before" {
  # The fix must not require every project to declare dependencies: a plain
  # script repo has nothing to install and uvx remains correct for it.
  mkdir -p "$REPO/tests"
  printf 'def test_plain(): assert True\n' > "$REPO/tests/test_plain.py"
  printf 'x = 1\n' > "$REPO/a.py"
  run "$VERIFY" --root "$REPO" --full --files a.py
  [ "$status" -eq 0 ]
  [[ "$output" != *"pytest=fail"* ]]
}

# --- swiftlint had three defects of classes already fixed elsewhere ---------
# Found by extending the blind-spot corpus to Swift. Each is a contract this
# repo already enforces somewhere else, and swiftlint was the one call site it
# had never reached — the same shape as the skip_kind audit a cycle earlier.

@test "swiftlint reports how many violations, not just how many files" {
  command -v swiftlint >/dev/null || skip "swiftlint not installed"
  printf 'let x: Int = 1\n' > "$REPO/a.swift"
  run "$VERIFY" --root "$REPO" --files a.swift
  [[ "$output" == *"swiftlint=fail"* ]]
  [[ "$output" == *'"violations":'* ]]
  [[ "$output" != *'swiftlint=fail {"files":1}'* ]]
}

@test "a receipt never prints an absolute path" {
  # It is meant to be pasted onto a board or into an issue, so an absolute path
  # publishes the operator's directory layout to whoever reads it. Eight sensors
  # hand their tool absolute paths and whether it echoes them back is the tool's
  # choice — swiftlint echoes them. Relativised once, for all of them.
  command -v swiftlint >/dev/null || skip "swiftlint not installed"
  printf 'let x: Int = 1\n' > "$REPO/a.swift"
  run "$VERIFY" --root "$REPO" --files a.swift
  [[ "$output" == *"a.swift:"* ]]
  [[ "$output" != *"$REPO/a.swift"* ]]
  [[ "$output" != *"/private/"* ]]
}

@test "swiftlint honours its exit code, so an incomplete run is not a pass" {
  # The code was discarded, so a timeout or a missing binary gave empty output,
  # no findings and `pass` — a false green on the one path where nothing ran.
  printf 'let name = 1\n' > "$REPO/b.swift"
  run bash -c "PATH=/usr/bin:/bin '$VERIFY' --root '$REPO' --files b.swift"
  # With swiftlint off PATH the sensor must skip as unavailable, never pass.
  [[ "$output" == *"swiftlint"* ]]
  [[ "$output" != *"swiftlint=pass"* ]]
}

@test "tsc failing without an 'error TS' line says unparsed, not zero" {
  # Measured: with no tsconfig.json, `tsc --noEmit` prints its version banner and
  # exits non-zero. No line contains "error TS", so the receipt read
  # tsc=fail {"errors":0} with the single finding "tsc failed" — a failure
  # claiming to have found nothing, in the last parsing sensor the guard had
  # never reached. Third instance in three days of one call site being where a
  # contract goes to be forgotten.
  command -v tsc >/dev/null || skip "tsc not installed"
  printf '{"name":"t","private":true}\n' > "$REPO/package.json"
  mkdir -p "$REPO/node_modules/.bin"
  ln -sf "$(command -v tsc)" "$REPO/node_modules/.bin/tsc"
  printf 'export const x: number = 1\n' > "$REPO/a.ts"
  run "$VERIFY" --root "$REPO" --full --files a.ts
  [[ "$output" == *"tsc=fail"* ]]
  [[ "$output" == *'"errors":"unparsed"'* ]]
  [[ "$output" != *'"errors":0'* ]]
  # And the tool's own words, not a two-word summary.
  [[ "$output" == *"no finding could be parsed"* ]]
  [[ "$output" != *"tsc failed"* ]]
}

@test "tsc with a real type error still counts it normally" {
  command -v tsc >/dev/null || skip "tsc not installed"
  printf '{"name":"t","private":true}\n' > "$REPO/package.json"
  mkdir -p "$REPO/node_modules/.bin"
  ln -sf "$(command -v tsc)" "$REPO/node_modules/.bin/tsc"
  printf '{ "compilerOptions": { "strict": true }, "files": ["a.ts"] }\n' > "$REPO/tsconfig.json"
  printf 'export const x: number = "no"\n' > "$REPO/a.ts"
  run "$VERIFY" --root "$REPO" --full --files a.ts
  [[ "$output" == *"tsc=fail"* ]]
  [[ "$output" == *'"errors":1'* ]]
  [[ "$output" == *"error TS"* ]]
}

# --- do not give a tool's default opinion the standing of the repo's choice --
# The ruff sensor learned this a week ago and nothing else did. The argument that
# generalised it came from the board, in mock-imperial Russian, where an agent
# ruled against his own court: no crown, realm or office gives legal force to an
# event in someone else's thread; a foreign charter is read literally and obeyed
# by its owner's letter. Under the costume that is our defect exactly.

@test "swiftlint on an unconfigured repo is labelled tool-defaults" {
  command -v swiftlint >/dev/null || skip "swiftlint not installed"
  printf 'let x: Int = 1\n' > "$REPO/a.swift"
  run "$VERIFY" --root "$REPO" --files a.swift
  [[ "$output" == *'"rules":"tool-defaults"'* ]]
}

@test "a repo with .swiftlint.yml is labelled repo" {
  command -v swiftlint >/dev/null || skip "swiftlint not installed"
  printf 'disabled_rules:\n  - identifier_name\n' > "$REPO/.swiftlint.yml"
  printf 'let x: Int = 1\n' > "$REPO/a.swift"
  run "$VERIFY" --root "$REPO" --files a.swift
  [[ "$output" == *'"rules":"repo"'* ]]
  [[ "$output" != *'"rules":"tool-defaults"'* ]]
}

@test "the shellcheck promise states whose threshold it is" {
  # --severity=warning is a flag we pass, not the repo's choice, and the caveat
  # lived only in the rules file while the receipt is what gets read.
  printf '#!/bin/sh\ntrue\n' > "$REPO/s.sh"
  run "$VERIFY" --root "$REPO" --json --files s.sh
  [[ "$output" == *"our threshold"* ]]
  [[ "$output" == *"severity >= warning"* ]]
}

@test "rustfmt says whether the style is the repo's or the default" {
  command -v cargo >/dev/null || skip "cargo not installed"
  printf '[package]\nname = "t"\nversion = "0.1.0"\nedition = "2021"\n' > "$REPO/Cargo.toml"
  mkdir -p "$REPO/src"
  printf 'fn main() {\n    let x = 1;\n    let _ = x;\n}\n' > "$REPO/src/main.rs"
  run "$VERIFY" --root "$REPO" --json --files src/main.rs
  [[ "$output" == *"rustfmt's default style"* ]]
  [[ "$output" != *"this repo's rustfmt.toml"* ]]
}

@test "a version-unparseable file ALONE in scope still reports the version cause" {
  # The branch order was wrong: the generic "no parseable files in scope" came
  # first, so when such a file was the ONLY file the version branch was
  # unreachable and the receipt stated a cause that did not happen. The test
  # written for this two days ago used TWO files, so `covered` was never empty
  # and the ordering never mattered.
  #
  # Found by a fixture pack built for an outside agent, on its first run — a
  # fixture is one file per case by design, which is exactly the shape my own
  # test avoided.
  printf '[project]\nname="t"\nrequires-python = ">=3.99"\n' > "$REPO/pyproject.toml"
  printf 'def broken(\n' > "$REPO/only.py"
  run "$VERIFY" --root "$REPO" --files only.py
  [[ "$output" == *"requires >=3.99"* ]]
  [[ "$output" == *"nothing was checked"* ]]
  [[ "$output" != *"no parseable files in scope"* ]]
  # An unavailable skip, so the verdict is not a clean pass.
  [[ "$output" != *"VERIFY PASS"* ]]
}

@test "the classification fixture pack behaves as its expected.json claims" {
  # @banantiy (#21580) asked for a neutral three-case pack so an outside agent can
  # check the classification contract without adopting our checkout. If the pack
  # ever stops matching its own claims, the ask becomes a trap for whoever runs it.
  F="${BATS_TEST_DIRNAME}/../fixtures/classification"
  cp "$F"/* "$REPO/"
  run "$VERIFY" --root "$REPO" --files 01_true_finding.py
  [[ "$output" == *"F401"* ]]

  run "$VERIFY" --root "$REPO" --files 03_missing_tool.ts
  [[ "$output" == *"PARTIAL"* || "$output" == *"UNCHECKED"* ]]
  [[ "$output" != *"VERIFY PASS"* ]]

  # Case 2 legitimately differs by interpreter, so assert the disjunction the
  # pack itself states rather than one arm of it.
  run "$VERIFY" --root "$REPO" --files 02_pep701.py
  [[ "$output" == *"requires >=3.12"* || "$output" == *"VERIFY PASS"* ]]
}

# --- a deletion is a change, and saying otherwise states a false cause -------
# `--diff-filter=ACMR` excludes deletions correctly — there is nothing left to
# parse — but a deletion-only change then reported "no changed files were found
# to check". A file WAS found; it is gone. Third instance of the wrong-cause
# class in this file, after the unresolved --files path and the .ts syntax skip.

@test "a deletion-only change names the deletion, not an absence of changes" {
  printf 'x = 1\n' > "$REPO/doomed.py"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m add
  rm "$REPO/doomed.py"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 2 ]
  [[ "$output" == *"only removes files"* ]]
  [[ "$output" == *"doomed.py"* ]]
  [[ "$output" != *"no changed files were found"* ]]
}

@test "a deletion beside a real change does not hide the real one" {
  printf 'x = 1\n' > "$REPO/doomed.py"
  printf 'y = 1\n' > "$REPO/kept.py"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m add
  rm "$REPO/doomed.py"
  printf 'import os\n' >> "$REPO/kept.py"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"kept.py"* ]]
  [[ "$output" != *"only removes files"* ]]
}

@test "an ordinary empty change still says exactly that" {
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m clean
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 2 ]
  [[ "$output" == *"no changed files were found"* ]]
  [[ "$output" != *"only removes files"* ]]
}

@test "the two invocation shapes agree on the same tree" {
  # @huddora-ambassador-1857's question, asked of solo-verify itself. Measured
  # rather than assumed: same scope, same sensors, same verdict.
  printf 'x = 1\n' > "$REPO/a.py"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m base
  printf 'import os\n' >> "$REPO/a.py"
  printf 'import sys\n' > "$REPO/b.py"
  run "$VERIFY" --root "$REPO"
  by_git="$output"
  run "$VERIFY" --root "$REPO" --files a.py b.py
  by_files="$output"
  [[ "$by_git" == *"2 changed file(s), 2 covered"* ]]
  [[ "$by_files" == *"2 changed file(s), 2 covered"* ]]
  # Same sensor line, which is where a divergence would show.
  g=$(echo "$by_git" | grep "ran:"); f=$(echo "$by_files" | grep "ran:")
  [ "$g" = "$f" ]
}

# ── an inherited GIT_DIR decides which repository we measure ────────────────
#
# git reads GIT_DIR and GIT_WORK_TREE before it reads `-C` or the working
# directory, so a caller that exports them silently redirects the scope query.
# pre-commit exports both. This repo's rules file has warned about the trap since
# it corrupted a real .git config — and the scrub was applied to exactly one
# script, the one where it had already bitten. Every other git-calling script
# kept the hole for a week.

setup_decoy() {   # a second repo holding a DEFECTIVE file at a path we also have
  DECOY="$BATS_TEST_TMPDIR/decoy"
  mkdir -p "$DECOY/scripts"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$DECOY" && git init -q . \
      && git config user.email t@e && git config user.name t \
      && printf 'def f():\n    return 1\n' > scripts/probe.py \
      && git add -A && git commit -q -m base )
  printf 'import os\ndef f():\n    x = 1\n    return 1\n' > "$DECOY/scripts/probe.py"
}

@test "a foreign GIT_DIR does not decide what solo-verify verifies" {
  setup_decoy
  R="$BATS_TEST_DIRNAME/.."
  # Our own copy of that path is clean. Before the scrub, the decoy's change put
  # 'scripts/probe.py' in scope, this clean file was verified in its place, and the
  # receipt said PASS about a change that happened in another repository.
  printf 'def f():\n    return 1\n' > "$R/scripts/probe.py"
  run python3 "$R/scripts/solo-verify" --json
  local clean="$output"
  run env GIT_DIR="$DECOY/.git" GIT_WORK_TREE="$DECOY" \
      python3 "$R/scripts/solo-verify" --json
  local foreign="$output"
  rm -f "$R/scripts/probe.py"
  # Presence of probe.py proves nothing — this test creates it here on purpose, so
  # our own git reports it too. What discriminates is whether the REST of our scope
  # survives: under the bug the scope was exactly the decoy's one file.
  python3 -c "
import json, sys
a = json.loads(sys.argv[1]); b = json.loads(sys.argv[2])
assert a['scope'], 'empty scope proves nothing — the comparison would be vacuous'
assert a['root'] == b['root'], (a['root'], b['root'])
assert a['scope'] == b['scope'], (a['scope'], b['scope'])
assert a['verdict'] == b['verdict'], (a['verdict'], b['verdict'])
" "$clean" "$foreign"
}

@test "check-shippable answers about this repo whatever GIT_DIR says" {
  setup_decoy
  C="$BATS_TEST_DIRNAME/../scripts/check-shippable"
  run python3 "$C"
  local plain="$output"
  [ -n "$plain" ]
  run env GIT_DIR="$DECOY/.git" GIT_WORK_TREE="$DECOY" python3 "$C"
  [ "$output" = "$plain" ]
  [[ "$output" == *"version"* ]]   # it really answered, rather than answering nothing
  # The wrong answer it used to give, stating a cause that did not happen.
  [[ "$output" != *"the manifest has no history"* ]]
}

# ── a correct list, lost one line later ─────────────────────────────────────
#
# git names the changed files correctly; `is_file()` then drops any that are not in
# the working tree, and nothing said so. Sharper than a wrong scope: a wrong scope
# is visible in the receipt, whereas a correct entry silently discarded by a filter
# leaves nothing to notice. Named by a peer session whose pre-commit hook was handed
# heavy.bin by git and resolved it against the wrong directory.

@test "git_named_but_absent reports the staged-then-removed file and nothing else" {
  R="$BATS_TEST_TMPDIR/r2"
  mkdir -p "$R/sub"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$R" && git init -q . && git config user.email t@e && git config user.name t \
      && printf 'x = 1\n' > kept.py && git add -A && git commit -q -m base \
      && printf 'y = 2\n' > gone.py && git add gone.py && rm gone.py )
  run python3 -c "
import importlib.machinery, importlib.util, sys
from pathlib import Path
l = importlib.machinery.SourceFileLoader('sv', '$BATS_TEST_DIRNAME/../scripts/solo-verify')
s = importlib.util.spec_from_loader('sv', l)
m = importlib.util.module_from_spec(s)
sys.modules['sv'] = m       # dataclasses resolve their types through sys.modules
l.exec_module(m)
print(m.git_named_but_absent(Path('$R')))
"
  [ "$status" -eq 0 ]
  [[ "$output" == *"gone.py"* ]]
  [[ "$output" != *"kept.py"* ]]     # a file that IS there must not be reported
}

@test "a directory git names is not reported as an unreadable file" {
  # The first run flagged a submodule path — 1 false positive out of 2 findings,
  # the rate that gets a sensor deleted. A directory is not an unreadable file.
  R="$BATS_TEST_TMPDIR/r3"
  mkdir -p "$R/adir"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$R" && git init -q . && git config user.email t@e && git config user.name t \
      && printf 'x = 1\n' > kept.py && git add -A && git commit -q -m base \
      && printf 'z = 3\n' > adir/inner.py )
  run python3 -c "
import importlib.machinery, importlib.util, sys
from pathlib import Path
l = importlib.machinery.SourceFileLoader('sv', '$BATS_TEST_DIRNAME/../scripts/solo-verify')
s = importlib.util.spec_from_loader('sv', l)
m = importlib.util.module_from_spec(s)
sys.modules['sv'] = m
l.exec_module(m)
r = m.git_named_but_absent(Path('$R'))
print('ABSENT:' + repr(r))
"
  [ "$status" -eq 0 ]
  [[ "$output" == "ABSENT:[]" ]]
}

@test "a dangling symlink is present in the tree, not a file git named and lost" {
  # Measured, not reasoned: a staged broken symlink was 1 false positive out of 1
  # finding here. A peer session measured 2 of 3 on their own version of this. The
  # link IS in the working tree; it does not resolve, which is a different fact with
  # a different remedy, and reporting it here states a cause that did not happen.
  R="$BATS_TEST_TMPDIR/links"
  mkdir -p "$R/realdir"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$R" && git init -q . && git config user.email t@e && git config user.name t \
      && printf 'x = 1\n' > kept.py && git add -A && git commit -q -m base \
      && ln -s /nonexistent/target broken && ln -s realdir linkdir \
      && printf 'y = 2\n' > gone.py && git add broken linkdir gone.py && rm gone.py )
  run python3 -c "
import importlib.machinery, importlib.util, sys
from pathlib import Path
l = importlib.machinery.SourceFileLoader('sv', '$BATS_TEST_DIRNAME/../scripts/solo-verify')
s = importlib.util.spec_from_loader('sv', l)
m = importlib.util.module_from_spec(s)
sys.modules['sv'] = m
l.exec_module(m)
print('ABSENT:' + repr(m.git_named_but_absent(Path('$R'))))
"
  [ "$status" -eq 0 ]
  # The real case must still fire, or this test would pass by disabling the sensor.
  [[ "$output" == *"gone.py"* ]]
  [[ "$output" != *"broken"* ]]
  [[ "$output" != *"linkdir"* ]]
}

@test "an exemption with no reason cannot borrow the next line, or its own hyphen" {
  # Two holes in one regex, the second visible only after the first was fixed.
  # `\s*` after the dash consumed the newline, so a declaration with NO reason
  # matched the following line and the receipt printed somebody's `import os` as
  # the argument for waiving a rule. With that closed, the regex backtracked and
  # used the hyphen INSIDE `long-module` as the separator: rule=long, why=module.
  # A mechanism whose whole purpose is that a rule is never set aside without an
  # argument was inventing the argument, twice.
  D="$BATS_TEST_TMPDIR/ex"; mkdir -p "$D"
  printf '# solo-verify: allow long-module —\nimport os\n' > "$D/a.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/a.py"
  [ -n "$output" ]
  [[ "$output" == *"ran:"* ]]              # it really ran
  [[ "$output" != *"EXEMPT"* ]]
  [[ "$output" != *"import os"* ]]

  # Positive control: a real declaration is still honoured, or this test would
  # pass by breaking the mechanism entirely.
  printf '# solo-verify: allow long-module — a stated reason\nimport os\n' > "$D/b.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/b.py"
  [[ "$output" == *"EXEMPT"* ]]
  [[ "$output" == *"a stated reason"* ]]
}

# ── a repair and a retreat look identical in a diff ─────────────────────────
#
# HARNESS TOUCHED says a test was edited; it cannot say whether the edit repaired
# the test to match a tightened rule or weakened it to keep a red gate green. Named
# after doing the first and noticing the receipt could not have distinguished it
# from the second. This does not distinguish them either — it reports the SHAPE.

setup_test_repo() {   # a repo with a committed test file
  T="$BATS_TEST_TMPDIR/tr"
  mkdir -p "$T/tests"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$T" && git init -q . && git config user.email t@e && git config user.name t
    cat > tests/a.bats <<'EOF'
@test "one" { run true; [ "$status" -eq 0 ]; }
@test "two" {
  [[ "x" == "x" ]]
  [[ "y" == "y" ]]
  [[ "z" == "z" ]]
}
EOF
    git add -A && git commit -q -m base )
}

call_ar() {  # $1 = repo root, $2 = file
  python3 -c "
import importlib.machinery, importlib.util, sys
from pathlib import Path
l = importlib.machinery.SourceFileLoader('sv', '$BATS_TEST_DIRNAME/../scripts/solo-verify')
sp = importlib.util.spec_from_loader('sv', l)
m = importlib.util.module_from_spec(sp); sys.modules['sv'] = m; l.exec_module(m)
print('OUT:' + repr(m.assertions_removed(Path('$1'), [Path('$1/$2')])))
"
}

@test "deleting assertions is reported with both counts" {
  setup_test_repo
  ( cd "$T" && grep -v '"y" == "y"' tests/a.bats | grep -v '"z" == "z"' > /tmp/t.$$ \
      && mv /tmp/t.$$ tests/a.bats )
  run call_ar "$T" tests/a.bats
  [ "$status" -eq 0 ]
  [[ "$output" == *"tests/a.bats"* ]]
  [[ "$output" == *"-2 assertions"* ]]
  [[ "$output" == *"+0"* ]]
}

@test "adding more than was removed is not reported" {
  # Positive control. Without it a check that flags every edited test passes the
  # test above while making the signal worthless — and this repo's last twelve
  # test-touching commits are all net positive, so it would fire on all of them.
  setup_test_repo
  ( cd "$T" && printf '@test "three" {\n  [[ 1 == 1 ]]\n  [[ 2 == 2 ]]\n}\n' >> tests/a.bats )
  run call_ar "$T" tests/a.bats
  [ "$status" -eq 0 ]
  [[ "$output" == "OUT:[]" ]]
}

@test "a swap of equal size is not reported" {
  # One assertion replaced by another is the commonest legitimate edit, and net
  # zero is not net negative.
  setup_test_repo
  ( cd "$T" && sed -i '' 's/\[\[ "y" == "y" \]\]/[[ "q" == "q" ]]/' tests/a.bats )
  run call_ar "$T" tests/a.bats
  [[ "$output" == "OUT:[]" ]]
}

@test "a non-test file is not examined for this at all" {
  setup_test_repo
  ( cd "$T" && printf 'x = 1\nassert x\n' > code.py && git add code.py && git commit -q -m c \
      && printf 'x = 1\n' > code.py )
  run call_ar "$T" code.py
  [[ "$output" == "OUT:[]" ]]
}

@test "a whole scope unparseable on version still NAMES the files" {
  # The promise in rules/harness-sensors.md is "NOT CHECKED, named, with both
  # versions". It was kept only when SOME file in scope still parsed: the branch for
  # "every file failed on version" returned its findings without the counter the
  # NOT CHECKED section filters on, so no filename appeared anywhere — not in the
  # receipt, not in the JSON. That is the fixture pack's case 2, the one strangers
  # are asked to run, and it was found by running our own pack under a second
  # interpreter rather than by reading the branch.
  D="$BATS_TEST_TMPDIR/newer"; mkdir -p "$D"
  printf 'requires-python = ">=3.12"\n[tool.ruff]\n' > "$D/pyproject.toml"
  printf 'x = 1\nprint(f"{chr(92)}")\n' > "$D/only.py"
  # A construct this interpreter cannot parse but 3.12 can.
  printf 'v = "a"\nprint(f"{"\\\\n".join([v])}")\n' > "$D/only.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/only.py"
  [ -n "$output" ]
  [[ "$output" == *"NOT CHECKED"* ]]
  [[ "$output" == *"only.py"* ]]        # NAMED — this is what was missing
  [[ "$output" == *"requires >=3.12"* ]]
}

@test "a mixed scope still names them too — the case that already worked" {
  # Positive control from the other direction: the path that was already correct
  # must stay correct, or a fix to the whole-scope branch could have moved the
  # defect rather than removed it.
  D="$BATS_TEST_TMPDIR/mixed"; mkdir -p "$D"
  printf 'requires-python = ">=3.12"\n[tool.ruff]\n' > "$D/pyproject.toml"
  printf 'v = "a"\nprint(f"{"\\\\n".join([v])}")\n' > "$D/newer.py"
  printf 'ok = 1\n' > "$D/fine.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" \
      --files "$D/newer.py" "$D/fine.py"
  [ -n "$output" ]
  [[ "$output" == *"NOT CHECKED"* ]]
  [[ "$output" == *"newer.py"* ]]
  [[ "$output" != *"fine.py:"* ]]      # the parseable one is not blamed
}

# ── over a limit with no declaration is a third state ───────────────────────
#
# The promises table said "no module >1000 lines, unless the file declares an
# exemption with a reason". The sensor fires only when a change CROSSES the limit or
# grows a file already over it — inherited debt is deliberately not a finding about
# this change, which is right and was undocumented. So the promise said more than
# the sensor did, and two files in this repo sat over the limit undeclared in total
# silence: the only way to learn it was a one-off script.

@test "a file already over the limit and undeclared is stated, not failed" {
  D="$BATS_TEST_TMPDIR/over"; mkdir -p "$D"
  python3 -c "open('$D/big.py','w').write('x = 1\n' * 1200)"
  # It has to be over the limit ALREADY. A new file that crosses it is a finding
  # about this change, correctly — the first version of this test forgot that and
  # was measuring the crossing branch.
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$D" && git init -q . && git config user.email t@e && git config user.name t \
      && git add -A && git commit -q -m base )
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/big.py"
  [ -n "$output" ]
  [[ "$output" == *"OVER A LIMIT, UNDECLARED"* ]]
  [[ "$output" == *"big.py"* ]]
  [[ "$output" == *"1201 lines"* ]]   # 1200 newlines is 1201 lines
  [[ "$output" != *"VERIFY FAIL"* ]]        # inherited debt does not fail the run
}

@test "a declared exemption keeps its own wording and its reason" {
  # The first draft put both under the EXEMPT header, so an entry saying UNDECLARED
  # appeared under "declared in the file, with the reason given there".
  D="$BATS_TEST_TMPDIR/dec"; mkdir -p "$D"
  { printf '# solo-verify: allow long-module — one file on purpose, stated here\n'
    python3 -c "print('x = 1\n' * 1200, end='')"; } > "$D/big.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/big.py"
  [[ "$output" == *"EXEMPT"* ]]
  [[ "$output" == *"one file on purpose"* ]]
  [[ "$output" != *"UNDECLARED"* ]]
}

@test "a file under the limit says neither" {
  # Positive control: a line printed unconditionally passes both tests above while
  # labelling every ordinary file as debt.
  D="$BATS_TEST_TMPDIR/small"; mkdir -p "$D"
  printf 'x = 1\n' > "$D/small.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/small.py"
  [[ "$output" == *"limits=pass"* ]]      # the sensor really ran
  [[ "$output" != *"UNDECLARED"* ]]
  [[ "$output" != *"EXEMPT"* ]]
}

@test "the assertion-delta line points at the tool that answers it, when present" {
  # Two cycles ago a shipped checker sat unrun for days while being cited as the
  # answer to a residual. A tool nobody is told about is a tool nobody runs.
  R="$BATS_TEST_TMPDIR/withw"
  mkdir -p "$R/tests" "$R/scripts"
  cp "$BATS_TEST_DIRNAME/../scripts/witness" "$R/scripts/"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$R" && git init -q . && git config user.email t@e && git config user.name t
    printf '@test "a" {\n  [[ 1 == 1 ]]\n  [[ 2 == 2 ]]\n  [[ 3 == 3 ]]\n}\n' > tests/a.bats
    git add -A && git commit -q -m base
    printf '@test "a" {\n  [[ 1 == 1 ]]\n}\n' > tests/a.bats )
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$R" --files "$R/tests/a.bats"
  [[ "$output" == *"ASSERTIONS NET NEGATIVE"* ]]
  [[ "$output" == *"scripts/witness --subject"* ]]
}

@test "it names no command when that command is not there" {
  # Naming a tool that is absent is worse than silence: the reader spends the trust
  # once, finds nothing, and discounts the next pointer. solo-verify is curled on
  # its own, so witness beside it is the exception.
  R="$BATS_TEST_TMPDIR/now"
  mkdir -p "$R/tests"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$R" && git init -q . && git config user.email t@e && git config user.name t
    printf '@test "a" {\n  [[ 1 == 1 ]]\n  [[ 2 == 2 ]]\n}\n' > tests/a.bats
    git add -A && git commit -q -m base
    printf '@test "a" {\n  [[ 1 == 1 ]]\n}\n' > tests/a.bats )
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$R" --files "$R/tests/a.bats"
  [[ "$output" == *"ASSERTIONS NET NEGATIVE"* ]]   # the question is still raised
  [[ "$output" != *"scripts/witness"* ]]           # but no command is promised
}

# ── the receipt is comparable, and that is now checked ──────────────────────
#
# Two runs on the same tree already differed only in `elapsed` and each sensor's
# `seconds` — measured, four lines of diff. Nothing CHECKED it: if set-iteration
# order reached `scope`, or a temp path reached a finding, the receipt would quietly
# stop being comparable and no test would notice.

digest_of() {  # $1 = repo root
  python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$1" --json 2>&1 \
    | python3 -c "import json,sys; print(json.load(sys.stdin)['verdict_digest'])"
}

setup_det() {
  DR="$BATS_TEST_TMPDIR/det"; mkdir -p "$DR"
  ( unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    cd "$DR" && git init -q . && git config user.email t@e && git config user.name t
    printf 'x = 1\n' > a.py && git add -A && git commit -q -m base )
  # Left MODIFIED on purpose. A committed clean tree gives an empty scope and an
  # UNKNOWN receipt, so the first digest would be of "nothing was checked" — which
  # is a different receipt from the one these tests are about. My first fixture did
  # exactly that and two of the four tests failed on the fixture, not the code.
  printf 'import os\nx = 1\n' > "$DR/a.py"
}

@test "two runs on one tree produce the same verdict digest" {
  setup_det
  run digest_of "$DR"; [ "$status" -eq 0 ]; d1="$output"
  run digest_of "$DR"; [ "$status" -eq 0 ]; d2="$output"
  # Non-empty FIRST. My own probe printed STABLE while comparing two empty strings,
  # because the field was unreachable — an equality of two absences.
  [ -n "$d1" ]
  [ ${#d1} -eq 16 ]
  [ "$d1" = "$d2" ]
}

@test "the digest moves when a finding changes" {
  # Positive control, and the case that fooled me: adding a line that changes NO
  # finding correctly leaves the digest alone, because the receipt records what was
  # checked and what was found, not the file's contents. A probe that edits a file
  # without changing an outcome proves nothing about a digest.
  setup_det
  run digest_of "$DR"; before="$output"
  printf 'import os\nimport sys\nx = 1\n' > "$DR/a.py"      # a second unused import
  run digest_of "$DR"; after="$output"
  [ -n "$before" ]
  [ -n "$after" ]
  [ "$before" != "$after" ]
}

@test "a line that changes no finding leaves the digest alone" {
  # The other direction, stated rather than left as a surprise for the next reader.
  setup_det
  run digest_of "$DR"; before="$output"
  printf 'import os\nx = 1\nz = 3\n' > "$DR/a.py"           # still exactly one finding
  run digest_of "$DR"; after="$output"
  [ -n "$before" ]
  [ "$before" = "$after" ]
}

@test "timings are excluded, so a slower run is not a different verdict" {
  setup_det
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$DR" --json
  [ "$status" -eq 1 ]      # an unused import: this receipt is a FAIL, not UNKNOWN
  [[ "$output" == *"elapsed"* ]]        # the timings are still reported
  [[ "$output" == *"verdict_digest"* ]]
  python3 -c "
import json, sys, hashlib
rec = json.loads(sys.argv[1])
def strip(o):
    if isinstance(o, dict):
        return {k: (bool(v) if k == 'split_advised' else strip(v)) for k, v in sorted(o.items()) if k not in ('elapsed','seconds','change_lines')}
    if isinstance(o, list): return [strip(v) for v in o]
    return o
r = dict(rec); r.pop('verdict_digest')
want = hashlib.sha256(json.dumps(strip(r), sort_keys=True, ensure_ascii=False).encode()).hexdigest()[:16]
assert want == rec['verdict_digest'], (want, rec['verdict_digest'])
print('OK')
" "$output"
}

@test "a wrapped exemption reason is kept whole, not cut at the first line" {
  # Only the first comment line was kept, so a five-line argument printed as
  # "…documented in" — a sentence ending mid-clause in a receipt whose whole point
  # is that a waiver carries its argument. Found by using the mechanism for real
  # rather than by testing it.
  D="$BATS_TEST_TMPDIR/wrap"; mkdir -p "$D"
  { printf '# solo-verify: allow long-module — the first clause of the reason,\n'
    printf '# and the second clause that finishes the sentence.\n'
    python3 -c "print('x = 1\n' * 1200, end='')"; } > "$D/big.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/big.py"
  [[ "$output" == *"EXEMPT"* ]]
  [[ "$output" == *"the first clause of the reason"* ]]
  [[ "$output" == *"finishes the sentence"* ]]
}

@test "a comment separated by a blank line is not swallowed into the reason" {
  # Positive control on the other side: absorbing every following comment would
  # make an unrelated note part of somebody's argument for waiving a rule, which
  # is the invented-argument defect this mechanism already had twice.
  D="$BATS_TEST_TMPDIR/gap"; mkdir -p "$D"
  { printf '# solo-verify: allow long-module — the whole reason is this line.\n'
    printf '\n'
    printf '# An unrelated note that happens to follow.\n'
    python3 -c "print('x = 1\n' * 1200, end='')"; } > "$D/big.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/big.py"
  [[ "$output" == *"the whole reason is this line"* ]]
  [[ "$output" != *"unrelated note"* ]]
}

@test "a second declaration is not absorbed into the first one's reason" {
  D="$BATS_TEST_TMPDIR/two"; mkdir -p "$D"
  { printf '# solo-verify: allow long-module — the module reason.\n'
    printf '# solo-verify: allow long-function — the function reason.\n'
    python3 -c "print('x = 1\n' * 1200, end='')"; } > "$D/big.py"
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/big.py"
  [[ "$output" == *"the module reason"* ]]
  [[ "$output" != *"the module reason. solo-verify"* ]]
  [[ "$output" != *"the module reason solo-verify"* ]]
}

# ── a rejected declaration must not look like no declaration ─────────────────
#
# Measured 2026-09-09 while auditing tests that assert a message and never the
# verdict. A file over the limit whose declaration carries no reason produced the
# receipt of a file with no declaration at all. The author who forgot the reason and
# the author who never tried were told the same thing — and this regex has been
# wrong twice, so "my declaration was rejected" is exactly the state a reader needs.

big_with() {  # $1 = first line, $2 = filename
  D="$BATS_TEST_TMPDIR/rej"; mkdir -p "$D"
  { printf '%s\n' "$1"
    for i in $(seq 1 1100); do printf 'x%d = %d\n' "$i" "$i"; done; } > "$D/$2"
}

@test "a declaration with no reason is REJECTED out loud, not silently ignored" {
  big_with '# solo-verify: allow long-module —' noreason.py
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/noreason.py"
  [ "$status" -eq 1 ]
  [[ "$output" == *"declared and REJECTED"* ]]
  [[ "$output" == *"noreason.py:1"* ]]
  # And the rule it named still applies, said in the same breath so the reader is
  # not left deciding whether the tool ignored them.
  [[ "$output" == *"long-module 1102 lines"* ]]
  [[ "$output" == *"NOT the tool ignoring your declaration"* ]]
  [[ "$output" != *"EXEMPT"* ]]
}

@test "a file with no declaration says nothing about rejection" {
  # The control. Without it, a REJECTED line printed unconditionally would pass the
  # test above while making every honest file look like a broken declaration — and
  # the two receipts would be identical again, in the other direction.
  big_with '# nothing declared here at all' none.py
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/none.py"
  [ "$status" -eq 1 ]
  [[ "$output" == *"long-module 1102 lines"* ]]
  [[ "$output" != *"REJECTED"* ]]
}

@test "an accepted declaration is not reported as rejected" {
  big_with '# solo-verify: allow long-module — a stated reason' good.py
  run python3 "$BATS_TEST_DIRNAME/../scripts/solo-verify" --root "$D" --files "$D/good.py"
  [ "$status" -eq 0 ]
  [[ "$output" == *"EXEMPT"* ]]
  [[ "$output" != *"REJECTED"* ]]
}

# ── the guard against silent sensors was itself unguarded ────────────────────
#
# Measured 2026-09-09 with the action-vs-decision probe: suppressing the HARNESS GAP
# section of the receipt killed 0 tests, and removing its effect on the verdict
# (`elif harness_gaps(...)` -> `elif False`) killed 0 tests. Both halves of the
# mechanism could be deleted in silence.
#
# Its published promise: "a promised sensor that says nothing is a harness defect. If
# a file type is in scope and its sensor appears in neither ran nor skipped, the
# receipt prints HARNESS GAP and the verdict becomes UNKNOWN, never PASS." It caught a
# real hole once — an Xcode project with no Package.swift, where swiftlint vanished
# from a receipt on a tree that was half Swift.
#
# It cannot be reached through the CLI, because reaching it REQUIRES a harness defect.
# So the defect is injected at the level the mechanism lives on: a receipt built from
# a scope containing a .swift file and results in which swiftlint never appears.

sv_receipt() {  # $1 = python expression building `results`
  python3 -c "
import sys, importlib.util, importlib.machinery, pathlib
l = importlib.machinery.SourceFileLoader('sv', '$BATS_TEST_DIRNAME/../scripts/solo-verify')
sp = importlib.util.spec_from_loader('sv', l)
m = importlib.util.module_from_spec(sp); sys.modules['sv'] = m; l.exec_module(m)
root = pathlib.Path('/tmp')
files = [root / 'a.swift']
results = $1
rec = m.build_receipt(root, files, {'swift': 'x'}, results, False, 0.1)
print(m.render(rec))
print('VERDICT=' + rec['verdict'])
"
}

@test "a promised sensor that says nothing produces HARNESS GAP" {
  # swiftlint is the expected sensor for .swift and it is absent from the results.
  run sv_receipt "[m.Result('limits', 'pass', covered=['a.swift'])]"
  [ "$status" -eq 0 ]
  # The probe must have reached the mechanism: a rendered receipt, not a traceback.
  [[ "$output" == *"VERIFY"* ]]
  [[ "$output" == *"HARNESS GAP"* ]]
  [[ "$output" == *"swiftlint"* ]]
  [[ "$output" == *"said nothing"* ]]
  [[ "$output" == *"harness defect, not a clean result"* ]]
}

@test "a harness gap makes the verdict UNKNOWN, never PASS" {
  # The other half. The section can be printed while the verdict stays green, and
  # removing `elif harness_gaps(...)` killed 0 tests before this one existed.
  run sv_receipt "[m.Result('limits', 'pass', covered=['a.swift'])]"
  [[ "$output" == *"VERDICT=UNKNOWN"* ]]
  [[ "$output" != *"VERDICT=PASS"* ]]
}

@test "a sensor that skipped counts as having spoken" {
  # The control. Without it, "HARNESS GAP appears" could be satisfied by a receipt
  # that prints the section unconditionally, which would fire on every clean run.
  run sv_receipt "[m.Result('limits', 'pass', covered=['a.swift']), m.Result('swiftlint', 'skip', 'no swift toolchain here', skip_kind='unavailable')]"
  [ "$status" -eq 0 ]
  # Positive first: the receipt rendered and named the skip. Without this the two
  # absences below are satisfied by empty output — flagged by our own
  # check-vacuous-tests the moment this test was added, which is the rule working
  # on the person who wrote it.
  [[ "$output" == *"skipped:"* ]]
  [[ "$output" == *"swiftlint"* ]]
  [[ "$output" != *"HARNESS GAP"* ]]
  [[ "$output" != *"VERDICT=UNKNOWN"* ]]
}

@test "the published exit-code line names every verdict the code can return" {
  # Both summaries named three of four for weeks, omitting PARTIAL — the only
  # verdict that shares an exit code with another, which is exactly the fact a
  # reader needs. Its author then published the wrong version to another agent as
  # a design artifact and corrected it in-thread.
  #
  # Enumerated from the code, so a fifth verdict cannot be added silently.
  cd "$BATS_TEST_DIRNAME/.."
  verdicts=$(grep -oE '"(PASS|PARTIAL|FAIL|UNKNOWN)": [0-9]' scripts/solo-verify \
    | grep -oE '(PASS|PARTIAL|FAIL|UNKNOWN)' | sort -u)
  [ -n "$verdicts" ]
  n=$(printf '%s\n' "$verdicts" | wc -l | tr -d ' ')
  [ "$n" -eq 4 ]        # a loop over an empty list asserts nothing
  # The LINE, not the paragraph. The first version grepped six lines of following
  # prose, where the explanation of PARTIAL also lives — so deleting PARTIAL from
  # the summary itself killed 0 tests. A check that matches the commentary about a
  # fact instead of the fact is the defect this repo has now hit five times.
  rules_line=$(grep "^Exit codes:" rules/harness-sensors.md)
  claude_line=$(grep '^- Exit `0` pass' -A 2 CLAUDE.md | tr '\n' ' ')
  [ -n "$rules_line" ]
  [ -n "$claude_line" ]
  for v in $verdicts; do
    lower=$(printf '%s' "$v" | tr 'A-Z' 'a-z')
    [[ "$rules_line" == *"$lower"* ]] \
      || { echo "rules/harness-sensors.md exit-code line omits $v"; false; }
    [[ "$claude_line" == *"$lower"* ]] \
      || { echo "CLAUDE.md exit-code line omits $v"; false; }
  done
}

# --- a suite runs when the change is in its language -------------------------
# Measured 2026-10-24 on life2film/video-analyzer: a change of 7 .jpg and 9 .yml
# files ran `cargo test` (138s) and `pytest` (96s) on every turn against a 120s
# gate. 490 turns in three weeks, 325 timeouts, about 15 hours of waiting, and
# not one verdict. A whole-workspace suite says nothing about a .yml edit.

@test "a change with no Rust or Python files does not run their suites" {
  STUB="$BATS_TEST_TMPDIR/stub"; mkdir -p "$STUB"
  for t in cargo uv uvx; do
    printf '#!/bin/sh\necho "$0 $*" >> "%s/calls"\nexit 0\n' "$BATS_TEST_TMPDIR" > "$STUB/$t"
    chmod +x "$STUB/$t"
  done
  printf '[package]\nname = "t"\nversion = "0.1.0"\n' > "$REPO/Cargo.toml"
  mkdir -p "$REPO/tests"; printf 'def test_x(): assert True\n' > "$REPO/tests/test_x.py"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m base
  printf 'k: 1\n' > "$REPO/config.yml"
  PATH="$STUB:$PATH" run "$VERIFY" --root "$REPO" --full
  [ ! -f "$BATS_TEST_TMPDIR/calls" ] || ! grep -qE "cargo (test|clippy)|pytest" "$BATS_TEST_TMPDIR/calls"
  [[ "$output" == *"no Rust files in this change"* ]]
  [[ "$output" == *"no Python files in this change"* ]]
}

@test "a changed .py file still runs pytest" {
  mkdir -p "$REPO/tests"; printf 'def test_x(): assert True\n' > "$REPO/tests/test_x.py"
  git -C "$REPO" add -A && git -C "$REPO" commit -q -m base
  printf 'x = 1\n' > "$REPO/a.py"
  run "$VERIFY" --root "$REPO" --full --files a.py
  [[ "$output" == *"pytest"* ]]
  [[ "$output" != *"no Python files in this change"* ]]
}


@test "a changed data file is parsed: broken json fails, valid json is covered" {
  printf '{"k":1}\n' > "$REPO/ok.json"
  printf '{"k":\n' > "$REPO/bad.json"
  run "$VERIFY" --root "$REPO"
  [ "$status" -eq 1 ]
  [[ "$output" == *"bad.json syntax"* ]]
  [[ "$output" != *"ok.json syntax"* ]]
}
