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

# A project that says it has no UI of its own is believed, when it gives the reason on the line:
# `design-check: skip — <reason>` in its CLAUDE.md (a library, a backend with an admin page, a fork,
# a finished hackathon). No reason, no skip: the same contract as `design-gate: allow`.
grep -qE 'design-check: skip[[:space:]]*(—|-|:)[[:space:]]*[^[:space:]]' "$TOP/CLAUDE.md" 2>/dev/null && exit 0

# Someone else's code is not ours to give a design system: a fork (an `upstream` remote), or an
# origin owned by another account than `github_org` in ~/.solo-factory/defaults.yaml (when set).
git -C "$TOP" remote 2>/dev/null | grep -qx upstream && exit 0
ORG=$(sed -nE 's/^github_org:[[:space:]]*"?([^"#[:space:]]+)"?.*/\1/p' "${SOLO_DEFAULTS:-$HOME/.solo-factory/defaults.yaml}" 2>/dev/null | head -1)
if [[ -n "$ORG" ]]; then
  OWNER=$(git -C "$TOP" remote get-url origin 2>/dev/null | sed -nE 's#.*github\.com[:/]([^/]+)/.*#\1#p')
  [[ -n "$OWNER" && "$OWNER" != "$ORG" ]] && exit 0
fi

# Examples, demos, docs sites, fixtures and tests are not the product's UI.
NOT_PRODUCT='(^|/)(examples?|demos?|docs?|website|fixtures?|tests?|Tests|playground|samples?|storybook)/'
PRODUCT_FILES=$(printf '%s\n' "$FILES" | grep -vE "$NOT_PRODUCT")

# A package whose framework is a peerDependency is a library that ships components, not a UI.
UI=$(printf '%s\n' "$PRODUCT_FILES" | grep -E '(^|/)package\.json$' | head -20 | python3 -c '
import json, sys
FW = {"astro","next","react","react-dom","vue","svelte","@sveltejs/kit","nuxt","solid-js","preact","expo","react-native","@remix-run/react","@tanstack/react-start","@tanstack/react-router"}
top = sys.argv[1]
for rel in sys.stdin.read().split():
    try: d = json.load(open(top + "/" + rel))
    except Exception: continue
    if FW & set(d.get("peerDependencies") or {}): continue
    if FW & (set(d.get("dependencies") or {}) | set(d.get("devDependencies") or {})):
        print("web (" + rel + ")"); break
' "$TOP" 2>/dev/null)
if [[ -z "$UI" ]] && printf '%s\n' "$PRODUCT_FILES" | grep -E '\.swift$' | grep -vE '(^|/)Package\.swift$' | tr "\n" "\0" | (cd "$TOP" && xargs -0 grep -lI '^import SwiftUI' 2>/dev/null) | grep -q .; then UI="SwiftUI"; fi
if [[ -z "$UI" ]] && printf '%s\n' "$PRODUCT_FILES" | grep -E '\.kts?$' | tr "\n" "\0" | (cd "$TOP" && xargs -0 grep -lI 'androidx.compose' 2>/dev/null) | grep -q .; then UI="Jetpack Compose"; fi
if [[ -z "$UI" ]] && printf '%s\n' "$PRODUCT_FILES" | grep -qE '(^|/)pubspec\.yaml$'; then UI="Flutter"; fi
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
  WARN="\"NO DESIGN SYSTEM: this repository has a UI (${UI}) and no DESIGN.md. rules/design.md makes one mandatory: before the next UI change, create DESIGN.md (tokens + rationale; for a site on a shared kit, point at the kit and its brand file), the tokens in code, and a design gate run by the build or tests and by .solo-verify. Tell the user you are doing it. If this repository has no UI of its own (a library, a backend with an admin page, a fork), add to CLAUDE.md: design-check: skip — <the reason>.\""
elif [[ -z "$GATE" ]]; then
  WARN="\"NO DESIGN GATE: ${DESIGN} exists but nothing runs a design gate (no .solo-verify naming one, no design-gate script or test). Add one that fails on literal colours, off-scale sizes and arbitrary values, and declare it in .solo-verify so the Stop gate runs it every turn.\""
fi
[[ -z "$WARN" ]] && exit 0

echo "{\"design_system\": {\"warnings\": [${WARN}], \"ui\": \"${UI}\"}}"
