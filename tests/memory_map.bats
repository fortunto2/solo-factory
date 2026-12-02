#!/usr/bin/env bats
# memory_map.py — the loader and the audit, on a tree built here.
#
# The script had no test at all. These pin what a refactor of it can break without
# anyone noticing: which files land in which group, and that every audit hint still
# fires on the input that earns it. HOME is the test's own, so nothing here reads
# the machine's real ~/.claude.

M="${BATS_TEST_DIRNAME}/../scripts/memory_map.py"

setup() {
  R="$(cd "$BATS_TEST_TMPDIR" && pwd -P)"
  export HOME="$R/home"
  P="$R/ws/proj"
  mkdir -p "$HOME/.claude/rules" "$P/.claude/rules" "$P/sub" "$R/ws/other" \
    "$P/.claude/skills/good/references" "$P/.claude/skills/legacy" \
    "$P/.claude/skills/nofm" "$P/.claude/skills/noname"

  printf '# User\n\n## Stack\nx\n@extra.md\n' > "$HOME/.claude/CLAUDE.md"
  printf 'imported\n' > "$HOME/.claude/extra.md"
  printf '# r\n\n## Stack\ny\n' > "$HOME/.claude/rules/misc.md"

  printf '# Proj\n\n## Stack\nz\n' > "$P/CLAUDE.md"
  printf 'local\n' > "$P/CLAUDE.local.md"
  printf '%s\n' '---' 'paths:' '  - "src/**/*.zz"' '  - "lib/*.q"' '  - "a/*.b"' '---' 'cond' \
    > "$P/.claude/rules/dead.md"
  { echo '# big'; for i in $(seq 1 40); do echo "line $i"; done; } > "$P/.claude/rules/uncond.md"
  { echo '# huge'; for i in $(seq 1 320); do echo "line $i"; done; } > "$P/.claude/rules/rules.md"
  printf '# child\n' > "$P/sub/CLAUDE.md"
  printf '# Other\n\n## Structure\n\n## Commands\n' > "$R/ws/other/CLAUDE.md"

  printf '%s\n' '---' 'name: good' 'description: d' '---' body > "$P/.claude/skills/good/SKILL.md"
  printf 'ref\n' > "$P/.claude/skills/good/extra.md"
  printf 'not a skill\n' > "$P/.claude/skills/good/references/r.md"
  printf 'old\n' > "$P/.claude/skills/legacy/old.md"
  printf 'no frontmatter\n' > "$P/.claude/skills/nofm/SKILL.md"
  { printf '%s\n' '---' 'title: x' '---'; for i in $(seq 1 210); do echo l; done; } \
    > "$P/.claude/skills/noname/SKILL.md"

  MEM="$HOME/.claude/projects/$(echo "$P" | sed 's#/#-#g')/memory"
  mkdir -p "$MEM"
  for i in $(seq 1 205); do echo "- m $i"; done > "$MEM/MEMORY.md"
  printf 'topic\n' > "$MEM/topic.md"
}

kinds() {  # "kind path-tail" per file, from --json
  python3 "$M" "$1" --json | python3 -c '
import json, sys
for m in json.load(sys.stdin):
    print(m["kind"], "/".join(m["path"].split("/")[-2:]), m.get("loaded_lines", ""))'
}

@test "the loader sorts each file into the kind Claude Code would give it" {
  run kinds "$P"
  [ "$status" -eq 0 ]
  [[ "$output" == *"user .claude/CLAUDE.md"* ]]
  [[ "$output" == *"import .claude/extra.md"* ]]
  [[ "$output" == *"user_rule rules/misc.md"* ]]
  [[ "$output" == *"auto_memory memory/MEMORY.md 200"* ]]
  [[ "$output" == *"auto_memory_topic memory/topic.md"* ]]
  [[ "$output" == *"project proj/CLAUDE.md"* ]]
  [[ "$output" == *"local proj/CLAUDE.local.md"* ]]
  [[ "$output" == *"project_rule rules/dead.md"* ]]
  [[ "$output" == *"child sub/CLAUDE.md"* ]]
  [[ "$output" == *"skill good/SKILL.md"* ]]
  [[ "$output" == *"skill legacy/old.md"* ]]
}

@test "files under a skill's references/ are not listed as skills" {
  run kinds "$P"
  [[ "$output" != *"references/r.md"* ]]
  # Positive control: the sibling next to SKILL.md is listed, so the filter is the
  # subdirectory and not ".md files other than SKILL.md".
  [[ "$output" == *"skill good/extra.md"* ]]
}

@test "priority rises in listing order, with on-demand files after startup ones" {
  # Imports carry their own fixed priority, so they are left out of the ordering.
  run python3 -c '
import json, subprocess, sys
ms = json.loads(subprocess.check_output([sys.executable, sys.argv[1], sys.argv[2], "--json"]))
own = [m for m in ms if m["kind"] != "import"]
prios = [m["priority"] for m in own]
assert prios == sorted(prios) and len(set(prios)) == len(prios), prios
kinds = [m["kind"] for m in own]
first_skill = kinds.index("skill")
assert kinds.index("child") < first_skill, kinds
assert all(k == "skill" for k in kinds[first_skill:]), kinds
assert kinds.index("auto_memory") < kinds.index("project"), kinds
print("ordered", len(own))' "$M" "$P"
  [ "$status" -eq 0 ]
  [[ "$output" == "ordered 15" ]]
}

@test "plain view groups always-loaded, conditional, on-demand and skills" {
  run python3 "$M" "$P" --plain
  [ "$status" -eq 0 ]
  [[ "$output" == *"Always loaded (8 files"* ]]
  [[ "$output" == *"Conditional rules (1 files"* ]]
  [[ "$output" == *"→ src/**/*.zz, lib/*.q +1"* ]]
  [[ "$output" == *"On-demand (2 files)"* ]]
  [[ "$output" == *"Skills (3, 1 legacy)"* ]]
  [[ "$output" == *"[sk] good/ (5L +1 refs)"* ]]
  [[ "$output" == *"Import (@) | 1 lines (from ~/.claude/CLAUDE.md)"* ]]
  # --audit was not asked for
  [[ "$output" != *"Audit:"* ]]
}

@test "audit: every hint fires on the input that earns it" {
  run python3 "$M" "$P" --plain --audit
  [ "$status" -eq 0 ]
  [[ "$output" == *"BUDGET: base "*" / max "*" of 40k"* ]]
  [[ "$output" == *"LARGE: "*"/rules/rules.md (321L"* ]]
  [[ "$output" == *"UNCONDITIONAL: "*"/rules/uncond.md (41 lines)"* ]]
  [[ "$output" == *"DEAD RULE: "*"/rules/dead.md"* ]]
  [[ "$output" == *"INCOMPLETE: "*"/proj/CLAUDE.md missing sections: project structure, commands/usage"* ]]
  [[ "$output" == *"DUPLICATE: section 'stack' appears in ~/.claude/CLAUDE.md, ~/.claude/rules/misc.md, "*"/proj/CLAUDE.md"* ]]
  [[ "$output" == *"LOCAL NOT IGNORED: "*"/CLAUDE.local.md"* ]]
  [[ "$output" == *"AUTO-MEMORY LONG: "*"MEMORY.md (205L)"* ]]
  [[ "$output" == *"GENERIC RULE NAME: ~/.claude/rules/misc.md"* ]]
  [[ "$output" == *"LEGACY SKILL: "*"/legacy/old.md — migrate to legacy/SKILL.md"* ]]
  [[ "$output" == *"SKILL NO FRONTMATTER: "*"/nofm/SKILL.md"* ]]
  [[ "$output" == *"SKILL NO NAME: "*"/noname/SKILL.md"* ]]
  [[ "$output" == *"SKILL NO DESC: "*"/noname/SKILL.md"* ]]
  [[ "$output" == *"SKILL LARGE: "*"/noname/SKILL.md (213L)"* ]]
}

@test "audit: hints do not fire on a tree that has not earned them" {
  # The other half of the test above: a hint that fires on everything would pass it.
  echo 'CLAUDE.local.md' > "$R/ws/other/.gitignore"
  printf 'local\n' > "$R/ws/other/CLAUDE.local.md"
  run python3 "$M" "$R/ws/other" --plain --audit
  [ "$status" -eq 0 ]
  [[ "$output" == *"NO AUTO-MEMORY"* ]]
  [[ "$output" != *"INCOMPLETE"* ]]
  [[ "$output" != *"LOCAL NOT IGNORED"* ]]
  [[ "$output" != *"DEAD RULE"* ]]
  [[ "$output" != *"SKILL"* ]]
  [[ "$output" != *"AUTO-MEMORY LONG"* ]]
  # A good skill next door earns no skill hint either.
  run python3 "$M" "$P" --plain --audit
  [[ "$output" != *"/good/SKILL.md"* ]]
}

@test "--all-projects maps each child project, and a missing directory exits 1" {
  cd "$R/ws"
  run python3 "$M" --all-projects --plain
  [ "$status" -eq 0 ]
  [[ "$output" == *"CWD: $R/ws/other"* ]]
  [[ "$output" == *"CWD: $R/ws/proj"* ]]
  run python3 "$M" "$R/nowhere"
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not exist"* ]]
}
