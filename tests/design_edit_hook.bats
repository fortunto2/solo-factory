#!/usr/bin/env bats
# design_edit.py — the design harness speaks only on a UI edit, once per session per repository.

H="${BATS_TEST_DIRNAME}/../hooks/design_edit.py"

setup() {
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
  R="$BATS_TEST_TMPDIR/repo"; mkdir -p "$R/src/pages/tools" "$R/src/lib" "$R/src/components"
  ( cd "$R" && git init -q . && git config user.email t@e && git config user.name t
    printf '{"dependencies": {"astro": "6"}}\n' > package.json
    printf '# D\n' > DESIGN.md; printf 'node scripts/design-gate.mjs\n' > .solo-verify
    printf 'design-canvas: https://claude.ai/artifact/abc\n' > CLAUDE.md
    printf 'x\n' > src/pages/index.astro; printf 'x\n' > src/components/A.astro
    git add -A && git commit -q -m base )
  SID="t$RANDOM$RANDOM"
}

say() { printf '{"session_id":"%s","tool_input":{"file_path":"%s"}}' "$SID" "$1" | python3 "$H"; }

@test "a non-UI edit costs nothing, even in a UI repo without a design system" {
  git -C "$R" rm -q DESIGN.md; printf 'x\n' > "$R/src/lib/a.ts"
  run say "$R/src/lib/a.ts"
  [ -z "$output" ]
}

@test "no design system: said on the first UI edit, then never again this session" {
  git -C "$R" rm -q DESIGN.md
  run say "$R/src/components/A.astro"; [[ "$output" == *"NO DESIGN SYSTEM"* ]]
  run say "$R/src/components/A.astro"; [ -z "$output" ]
  run say "$R/src/pages/index.astro"; [ -z "$output" ]
}

@test "a new page gets the canvas link, once per session; an existing page and a component get nothing" {
  run say "$R/src/components/A.astro"; [ -z "$output" ]
  run say "$R/src/pages/index.astro"; [ -z "$output" ]
  printf 'x\n' > "$R/src/pages/tools/new.astro"; printf 'x\n' > "$R/src/pages/tools/two.astro"
  run say "$R/src/pages/tools/new.astro"
  [[ "$output" == *"NEW PAGE new.astro"* ]]; [[ "$output" == *"https://claude.ai/artifact/abc"* ]]
  run say "$R/src/pages/tools/two.astro"; [ -z "$output" ]
}

@test "the line is short: under 300 characters of context" {
  printf 'x\n' > "$R/src/pages/tools/new.astro"
  run say "$R/src/pages/tools/new.astro"
  [ "${#output}" -lt 300 ]
}

@test "no canvas registered: told to make one" {
  printf '# C\n' > "$R/CLAUDE.md"; printf 'x\n' > "$R/src/pages/b.astro"
  run say "$R/src/pages/b.astro"
  [[ "$output" == *"none yet"* ]]
}

@test "garbage input never breaks the write" {
  run bash -c "echo 'not json' | python3 '$H'"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}
