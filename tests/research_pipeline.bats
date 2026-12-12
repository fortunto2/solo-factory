#!/usr/bin/env bats
# solo-research.sh end to end with mock binaries, and the stage helpers it shares
# with solo-dev.sh through solo-lib.sh.
#
# The research launcher had no test. It runs the same loop as solo-dev.sh, so the
# loop's pieces live in solo-lib.sh; these pin that the launcher still walks
# research -> validate on them, and what each helper answers on its own.

load test_helper

setup() {
  RESEARCH="$REAL_SCRIPT_DIR/solo-research.sh"
  export HOME="$BATS_TEST_TMPDIR/home"
  KB="$BATS_TEST_TMPDIR/kb"
  mkdir -p "$HOME" "$KB/4-opportunities"

  MOCK_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$MOCK_BIN"
  export PATH="$MOCK_BIN:$PATH"
  printf '#!/bin/bash\ntrue\n' > "$MOCK_BIN/sleep"
  printf '#!/bin/bash\necho abc1234\n' > "$MOCK_BIN/git"
  cat > "$MOCK_BIN/python3" << 'EOF'
#!/bin/bash
if [[ "$*" == *"solo-stream-fmt"* ]]; then cat; else /usr/bin/python3 "$@"; fi
EOF
  # A claude that does the stage's job: writes the file the stage is checked by.
  # MOCK_CLAUDE_IDLE=1 makes it produce output and no file.
  cat > "$MOCK_BIN/claude" << EOF
#!/bin/bash
echo "working on a long enough line of output to not look like an empty CLI crash, twice over to be safe about the hundred byte floor"
[[ -n "\${MOCK_CLAUDE_IDLE:-}" ]] && exit 0
mkdir -p "$KB/4-opportunities/my-idea"
if [[ "\$*" == *"/solo:research"* ]]; then
  echo r > "$KB/4-opportunities/my-idea/research.md"
else
  echo p > "$KB/4-opportunities/my-idea/prd.md"
fi
EOF
  chmod +x "$MOCK_BIN"/*
  LOG="$KB/.solo/pipelines/pipeline.log"
}

# Run by path, so the script's own #!/bin/bash decides the shell (3.2 on macOS),
# not whichever bash is first on PATH.
research() { (cd "$KB" && "$RESEARCH" "$@"); }

@test "research: walks research then validate, and stops when both files exist" {
  run research "My Idea" --no-dashboard
  [ "$status" -eq 0 ]
  [[ "$output" == *"stage 1/2: research"* ]]
  [[ "$output" == *"stage 2/2: validate"* ]]
  [[ "$output" == *"Pipeline complete! All stages done."* ]]
  [ -f "$KB/4-opportunities/my-idea/prd.md" ]
  grep -q "START | my-idea | stages: /research -> /validate | max: 5" "$LOG"
  grep -q "CHECK | research | .*research.md -> FOUND" "$LOG"
  grep -q "DONE | All stages complete!" "$LOG"
  grep -Eq "FINISH \| Duration: [0-9]+m" "$LOG"
  # Two stages, two invocations: it did not keep going after the last file landed.
  [ "$(grep -c 'INVOKE' "$LOG")" -eq 2 ]
  # The state file is the "pipeline is running" marker and must not outlive it.
  [ ! -f "$HOME/.solo/pipelines/solo-pipeline-my-idea.local.md" ]
}

@test "research: --from validate skips the research stage" {
  run research "My Idea" --no-dashboard --from validate
  [ "$status" -eq 0 ]
  [[ "$output" == *"stage 1/1: validate"* ]]
  [[ "$output" != *"/solo:research"* ]]
  [ ! -f "$KB/4-opportunities/my-idea/research.md" ]
  [[ "$output" == *"Pipeline complete!"* ]]
}

@test "research: a stage that never produces its file runs out of iterations" {
  export MOCK_CLAUDE_IDLE=1
  run research "My Idea" --no-dashboard --max 3
  [ "$status" -eq 0 ]
  [[ "$output" == *"reached max iterations (3) without completing all stages"* ]]
  [[ "$output" != *"Pipeline complete!"* ]]
  [ "$(grep -c 'INVOKE' "$LOG")" -eq 3 ]
  grep -q "CHECK | research | .* -> NOT FOUND" "$LOG"
  grep -q "MAXITER" "$LOG"
}

@test "research: no idea is a usage error, an unknown stage is refused" {
  run research --no-dashboard
  [ "$status" -eq 1 ]
  [[ "$output" == *"Usage: solo-research.sh"* ]]
  run research "My Idea" --no-dashboard --from deploy
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown stage 'deploy'"* ]]
}

# --- solo-lib.sh: the helpers both launchers call ---

@test "stage_check_done: a file check needs the file, a glob check needs one match" {
  D="$BATS_TEST_TMPDIR/s"; mkdir -p "$D/plan/01"
  run stage_check_done "$D/marker"
  [ "$status" -ne 0 ]
  touch "$D/marker"
  run stage_check_done "$D/marker"
  [ "$status" -eq 0 ]

  run stage_check_done "$D/plan/*/spec.md"
  [ "$status" -ne 0 ]
  touch "$D/plan/01/spec.md"
  run stage_check_done "$D/plan/*/spec.md"
  [ "$status" -eq 0 ]
  # A directory is not a file check satisfied.
  run stage_check_done "$D/plan"
  [ "$status" -ne 0 ]
}

@test "find_next_stage: first stage whose check is missing, -1 when none is" {
  D="$BATS_TEST_TMPDIR/s"; mkdir -p "$D"
  STAGE_IDS=(a b c)
  STAGE_CHECKS=("$D/a" "$D/b" "$D/c")
  find_next_stage
  [ "$CURRENT_STAGE" -eq 0 ]
  touch "$D/a" "$D/c"
  find_next_stage
  [ "$CURRENT_STAGE" -eq 1 ]
  run all_stages_done
  [ "$status" -ne 0 ]
  touch "$D/b"
  find_next_stage
  [ "$CURRENT_STAGE" -eq -1 ]
  run all_stages_done
  [ "$status" -eq 0 ]
}

@test "log_duration: minutes since STARTED_AT, and 'unknown' when it does not parse" {
  LOG_FILE="$BATS_TEST_TMPDIR/log"
  STARTED_AT=$(date -u -v-5M +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u -d '5 minutes ago' +"%Y-%m-%dT%H:%M:%SZ")
  run log_duration
  [[ "$output" == *"FINISH | Duration: 5m"* ]]
  STARTED_AT="not a date"
  run log_duration
  [[ "$output" == *"FINISH | Duration: unknown"* ]]
}

@test "launch_in_tmux: re-runs the caller with its own arguments plus --no-dashboard" {
  # The tmux path is what every suite skips (--no-dashboard). A re-exec without
  # that flag would open a dashboard inside the dashboard, forever.
  FAKE="$BATS_TEST_TMPDIR/fake"; mkdir -p "$FAKE"
  printf '#!/bin/bash\necho "dashboard $*" >> "%s/calls"\n' "$FAKE" > "$FAKE/solo-dashboard.sh"
  cat > "$MOCK_BIN/tmux" << EOF2
#!/bin/bash
if [[ "\$1" == "list-panes" ]]; then printf '%%1\n%%2\n%%3\n'; exit 0; fi
printf '%s\n' "\$*" >> "$FAKE/calls"
EOF2
  chmod +x "$FAKE/solo-dashboard.sh" "$MOCK_BIN/tmux"

  SCRIPT_DIR="$FAKE"
  LAUNCH_DIR="/some/launch dir"
  SAVED_ARGS=("My Idea" --max 3)
  LOG_FILE="$BATS_TEST_TMPDIR/pipeline.log"
  STATE_FILE="$BATS_TEST_TMPDIR/state.md"
  run launch_in_tmux proj "/elsewhere/solo-research.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Pipeline running in tmux session: solo-proj"* ]]
  [[ "$output" == *"Cancel: rm $STATE_FILE"* ]]

  # Created first, attached last.
  [ "$(head -1 "$FAKE/calls")" = "dashboard create proj" ]
  [ "$(tail -1 "$FAKE/calls")" = "dashboard attach proj" ]
  # The work pane (the first one) gets: cd to where we were launched, the caller's
  # script out of SCRIPT_DIR, every original argument quoted, then the flag.
  REEXEC=$(grep '^send-keys -t %1 cd ' "$FAKE/calls")
  [[ "$REEXEC" == *"cd /some/launch\\ dir && $FAKE/solo-research.sh My"* ]]
  [[ "$REEXEC" == *" My\\ Idea --max 3 --no-dashboard C-m" ]]
  # The log pane tails this run's log, the status pane watches this project.
  grep -q "^send-keys -t %2 tail -f '$LOG_FILE' C-m" "$FAKE/calls"
  grep -q "^send-keys -t %3 .*$FAKE/solo-pipeline-status.sh proj" "$FAKE/calls"
}

@test "all_stages_done: a stage checked by a glob counts once something matches it" {
  # solo-research's final status used a plain -f here and so could never see a
  # glob stage as done, while the loop above it could. One answer for both now.
  D="$BATS_TEST_TMPDIR/g"; mkdir -p "$D/plan/01"
  touch "$D/a"
  STAGE_IDS=(a plan)
  STAGE_CHECKS=("$D/a" "$D/plan/*/spec.md")
  run all_stages_done
  [ "$status" -ne 0 ]
  find_next_stage
  [ "$CURRENT_STAGE" -eq 1 ]
  touch "$D/plan/01/spec.md"
  run all_stages_done
  [ "$status" -eq 0 ]
  find_next_stage
  [ "$CURRENT_STAGE" -eq -1 ]
}

@test "a Skipped marker lets the loop move on but does not count as a finished pipeline" {
  D="$BATS_TEST_TMPDIR/s"; mkdir -p "$D"
  STAGE_IDS=(build deploy review)
  STAGE_CHECKS=("$D/build" "$D/deploy" "$D/review")
  echo "Skipped: 2026-12-12T05:00:00Z" > "$D/build"
  echo "Completed: 2026-12-12T05:10:00Z" > "$D/deploy"
  echo "Completed: 2026-12-12T05:20:00Z" > "$D/review"
  find_next_stage
  [ "$CURRENT_STAGE" -eq -1 ]
  run skipped_stages
  [ "$output" == "build" ]
  run all_stages_done
  [ "$status" -ne 0 ]
  echo "Completed: 2026-12-12T05:30:00Z" > "$D/build"
  run skipped_stages
  [ -z "$output" ]
  run all_stages_done
  [ "$status" -eq 0 ]
}

@test "plan_tasks_all_done: every task [x] infers a finished build; an open or in-progress task does not" {
  P="$BATS_TEST_TMPDIR/plan.md"
  printf '# Plan\n- [x] Task 1.1: a\n  - [x] sub\n- [x] Task 1.2: b\n' > "$P"
  run plan_tasks_all_done "$P"
  [ "$status" -eq 0 ]
  printf '# Plan\n- [x] Task 1.1: a\n- [~] Task 1.2: b\n' > "$P"
  run plan_tasks_all_done "$P"
  [ "$status" -ne 0 ]
  printf '# Plan\n- [x] Task 1.1: a\n  - [ ] sub\n' > "$P"
  run plan_tasks_all_done "$P"
  [ "$status" -ne 0 ]
  printf '# Plan\nno tasks yet\n' > "$P"
  run plan_tasks_all_done "$P"
  [ "$status" -ne 0 ]
  run plan_tasks_all_done "$BATS_TEST_TMPDIR/missing.md"
  [ "$status" -ne 0 ]
}
