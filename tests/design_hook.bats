#!/usr/bin/env bats
# design-check.sh — a UI project without a design system, or without a gate, is told so at
# SessionStart. Known answers both ways: it must speak for a UI repo and stay silent otherwise.

H="${BATS_TEST_DIRNAME}/../hooks/design-check.sh"

setup() {
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
  R="$BATS_TEST_TMPDIR/repo"; mkdir -p "$R/sub"
  ( cd "$R" && git init -q . && git config user.email t@e && git config user.name t )
}

say() { ( cd "${1:-$R}" && bash "$H" 2>/dev/null ); }

@test "no UI: silent" {
  printf 'x = 1\n' > "$R/a.py"
  run say
  [ -z "$output" ]
}

@test "a web UI without DESIGN.md is told to create one, from a subdirectory too" {
  printf '{"dependencies": {"astro": "^6.0.0"}}\n' > "$R/package.json"
  run say
  [[ "$output" == *"NO DESIGN SYSTEM"* ]]
  [[ "$output" == *"web (package.json)"* ]]
  run say "$R/sub"
  [[ "$output" == *"NO DESIGN SYSTEM"* ]]
}

@test "SwiftUI counts as a UI" {
  printf 'import SwiftUI\nstruct A: View {}\n' > "$R/A.swift"
  run say
  [[ "$output" == *"SwiftUI"* ]]
}

@test "DESIGN.md without a gate: told to add the gate" {
  printf '{"dependencies": {"next": "16"}}\n' > "$R/package.json"
  printf '# Design\n' > "$R/DESIGN.md"
  run say
  [[ "$output" == *"NO DESIGN GATE"* ]]
}

@test "DESIGN.md and a gate in .solo-verify: silent" {
  printf '{"dependencies": {"react": "19"}}\n' > "$R/package.json"
  printf '# Design\n' > "$R/DESIGN.md"
  printf 'node scripts/design-gate.mjs\n' > "$R/.solo-verify"
  run say
  [ -z "$output" ]
}

@test "a gate as a package.json script counts" {
  printf '{"scripts": {"build": "node scripts/design-gate.mjs && astro build"}, "dependencies": {"astro": "6"}}\n' > "$R/package.json"
  printf '# Design\n' > "$R/DESIGN.md"
  run say
  [ -z "$output" ]
}

@test "node_modules is never read: a react dep inside it is not a UI" {
  mkdir -p "$R/node_modules/x"; printf 'node_modules/\n' > "$R/.gitignore"
  printf '{"dependencies": {"react": "19"}}\n' > "$R/node_modules/x/package.json"
  run say
  [ -z "$output" ]
}

@test "the output is valid JSON" {
  printf '{"dependencies": {"vue": "3"}}\n' > "$R/package.json"
  run bash -c "cd '$R' && bash '$H' | python3 -c 'import json,sys; print(json.load(sys.stdin)[\"design_system\"][\"ui\"])'"
  [ "$output" = "web (package.json)" ]
}

@test "design-check: skip with a reason silences it; without a reason it does not" {
  printf '{"dependencies": {"react": "19"}}\n' > "$R/package.json"
  printf '# X\ndesign-check: skip — a backend; the admin page is internal\n' > "$R/CLAUDE.md"
  run say
  [ -z "$output" ]
  printf '# X\ndesign-check: skip\n' > "$R/CLAUDE.md"
  run say
  [[ "$output" == *"NO DESIGN SYSTEM"* ]]
}

@test "a library (framework in peerDependencies) is not a UI" {
  printf '{"peerDependencies": {"react": ">=18"}, "devDependencies": {"react": "19"}}\n' > "$R/package.json"
  run say
  [ -z "$output" ]
}

@test "an example app or a test SwiftUI file is not the product UI" {
  mkdir -p "$R/examples/demo" "$R/Tests/A"
  printf '{"dependencies": {"next": "16"}}\n' > "$R/examples/demo/package.json"
  printf 'import SwiftUI\n' > "$R/Tests/A/Snap.swift"
  run say
  [ -z "$output" ]
}

@test "a SwiftUI file with a space in its path is still found" {
  mkdir -p "$R/My App"; printf 'import SwiftUI\n' > "$R/My App/A.swift"
  run say
  [[ "$output" == *"SwiftUI"* ]]
}

@test "a fork or someone else's repository is not told to grow a design system" {
  printf '{"dependencies": {"react": "19"}}\n' > "$R/package.json"
  printf 'github_org: "me"\n' > "$BATS_TEST_TMPDIR/defaults.yaml"
  export SOLO_DEFAULTS="$BATS_TEST_TMPDIR/defaults.yaml"
  git -C "$R" remote add origin git@github.com:someone/x.git
  run say
  [ -z "$output" ]
  git -C "$R" remote set-url origin git@github.com:me/x.git
  run say
  [[ "$output" == *"NO DESIGN SYSTEM"* ]]
  git -C "$R" remote add upstream https://github.com/someone/x.git
  run say
  [ -z "$output" ]
}
