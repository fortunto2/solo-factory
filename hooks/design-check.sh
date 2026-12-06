#!/bin/bash
# design-check.sh — a project with a UI must have a design system (SessionStart hook).
# rules/design.md makes it mandatory; this is the sensor that says so where an agent will read it.
# Warns when the repository has a UI (web framework, SwiftUI, Compose, Flutter) and either no
# DESIGN.md anywhere in it, or a DESIGN.md and no design gate that a build, a test or the Stop gate runs.
# Output: JSON with a warnings array on stdout (SessionStart puts it in the agent's context).
# Silent exit 0 when there is no UI, the system and its gate exist, or this is not a git repo.
# AI-NOTE: advises, never blocks: a missing design system is a task, not a broken turn.

set -uo pipefail

git rev-parse --is-inside-work-tree > /dev/null 2>&1 || exit 0
TOP=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
[[ -d "$TOP" ]] || exit 0

# Tracked files plus untracked ones .gitignore allows: never node_modules, .build or a venv.
# Measured on the context-drift hook: grep -r there took 27-49 s, past the 5 s timeout.
FILES=$(git -C "$TOP" ls-files --cached --others --exclude-standard 2>/dev/null) || exit 0

UI=""
for pj in $(printf '%s\n' "$FILES" | grep -E '(^|/)package\.json$' | head -20); do
  if grep -qE '"(astro|next|react|react-dom|vue|svelte|@sveltejs/kit|nuxt|solid-js|preact|expo|react-native|@remix-run/react)"[[:space:]]*:' "$TOP/$pj" 2>/dev/null; then
    UI="web ($pj)"; break
  fi
done
if [[ -z "$UI" ]] && git -C "$TOP" grep -qI --untracked -e '^import SwiftUI' -- '*.swift' 2>/dev/null; then UI="SwiftUI"; fi
if [[ -z "$UI" ]] && git -C "$TOP" grep -qI --untracked -e 'androidx.compose' -- '*.kt' '*.kts' 2>/dev/null; then UI="Jetpack Compose"; fi
if [[ -z "$UI" ]] && printf '%s\n' "$FILES" | grep -qE '(^|/)pubspec\.yaml$'; then UI="Flutter"; fi
[[ -z "$UI" ]] && exit 0

DESIGN=$(printf '%s\n' "$FILES" | grep -E '(^|/)DESIGN\.md$' | head -1)

# A gate counts when something that runs on its own runs it: .solo-verify (the Stop gate), a
# package.json script, or a test file named for it.
GATE=""
grep -qiE 'design' "$TOP/.solo-verify" 2>/dev/null && GATE=".solo-verify"
if [[ -z "$GATE" ]]; then
  for pj in $(printf '%s\n' "$FILES" | grep -E '(^|/)package\.json$' | head -20); do
    grep -qE 'design[-:]?gate' "$TOP/$pj" 2>/dev/null && { GATE="$pj"; break; }
  done
fi
[[ -z "$GATE" ]] && printf '%s\n' "$FILES" | grep -qiE 'design[-_]?gate[^/]*\.(test|spec)\.|DesignGate.*Tests?\.swift$' && GATE="a test"

WARN=""
if [[ -z "$DESIGN" ]]; then
  WARN="\"NO DESIGN SYSTEM: this repository has a UI (${UI}) and no DESIGN.md. rules/design.md makes one mandatory: before the next UI change, create DESIGN.md (tokens + rationale; for a site on a shared kit, point at the kit and its brand file), the tokens in code, and a design gate run by the build or tests and by .solo-verify. Tell the user you are doing it.\""
elif [[ -z "$GATE" ]]; then
  WARN="\"NO DESIGN GATE: ${DESIGN} exists but nothing runs a design gate (no .solo-verify naming one, no design-gate script or test). Add one that fails on literal colours, off-scale sizes and arbitrary values, and declare it in .solo-verify so the Stop gate runs it every turn.\""
fi
[[ -z "$WARN" ]] && exit 0

echo "{\"design_system\": {\"warnings\": [${WARN}], \"ui\": \"${UI}\"}}"
