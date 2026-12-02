#!/usr/bin/env bash
# _work/commit.sh <message-file> — commit what is staged, with the trailer this run
# uses. The pre-commit bats hook is skipped (it starts one bats per core; the
# machine was at load 250+); the affected bats files were run by hand before each
# commit and the whole suite once at the end. Every other hook runs.
set -eu
msg=$(cat "$1")
SKIP=bats-tests git commit -q -m "$msg

Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01MqPCK9RUZycmCoKeg5rKjK" 2>&1 | grep -E 'Failed|error|^- |hook id' || true
git log --oneline -1
