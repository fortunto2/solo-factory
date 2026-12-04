#!/bin/bash
# Run a headless Blender render without taking the machine down. Measured on an Apple-silicon laptop with 32 GB
# unified memory: two EEVEE renders at once with 4K image sequences as textures, a browser alongside, and the
# machine froze.
# macOS has no hard memory cap for a process, so this script:
#   - runs one render at a time (a lock; a second call waits),
#   - lowers its priority (taskpolicy QoS + nice) and caps Blender's CPU threads,
#   - watches memory: kills Blender when its RSS passes BLENDER_MAX_GB or free memory drops under BLENDER_MIN_FREE_PCT.
#
#   blender-safe.sh -P <script.py> -- <script args>
# Env: BLENDER_MAX_GB (10), BLENDER_MIN_FREE_PCT (15), BLENDER_THREADS (4), BLENDER_QOS (utility | background),
#      BLENDER_LOCK (/tmp/blender-safe.lock), BLENDER_BIN (/Applications/Blender.app/Contents/MacOS/Blender)
set -uo pipefail
MAX_GB="${BLENDER_MAX_GB:-10}"; MIN_FREE="${BLENDER_MIN_FREE_PCT:-15}"; THREADS="${BLENDER_THREADS:-4}"
QOS="${BLENDER_QOS:-utility}"; LOCK="${BLENDER_LOCK:-/tmp/blender-safe.lock}"
BIN="${BLENDER_BIN:-/Applications/Blender.app/Contents/MacOS/Blender}"

# one render at a time: shlock writes our pid into the lock and refuses while that pid is alive
waited=0
until shlock -p $$ -f "$LOCK"; do
  [ $waited -eq 0 ] && echo "blender-safe: another render holds $LOCK (pid $(cat "$LOCK" 2>/dev/null)), waiting" >&2
  waited=1; sleep 5
done
trap 'rm -f "$LOCK"' EXIT

taskpolicy -c "$QOS" nice -n 10 "$BIN" -b -t "$THREADS" "$@" &
child=$!
reason=""
while kill -0 "$child" 2>/dev/null; do
  sleep 2
  # Blender's resident memory (KB -> GB), the child itself or the real binary under taskpolicy/nice
  rss_kb=$(ps -o rss= -p "$child" 2>/dev/null | tr -d ' '); bpid=$(pgrep -P "$child" | head -1)
  [ -n "$bpid" ] && rss_kb=$(( ${rss_kb:-0} + $(ps -o rss= -p "$bpid" 2>/dev/null | tr -d ' ' || echo 0) ))
  free_pct=$(memory_pressure -Q 2>/dev/null | awk -F': ' '/free percentage/ {gsub("%","",$2); print $2}')
  if [ -n "${rss_kb:-}" ] && [ "$rss_kb" -gt $(( MAX_GB * 1048576 )) ]; then reason="Blender at $(( rss_kb / 1048576 )) GB > ${MAX_GB} GB"; fi
  if [ -n "${free_pct:-}" ] && [ "$free_pct" -lt "$MIN_FREE" ]; then reason="system free memory ${free_pct}% < ${MIN_FREE}%"; fi
  if [ -n "$reason" ]; then
    echo "blender-safe: stopping the render: $reason" >&2
    kill -TERM "$child" 2>/dev/null; [ -n "$bpid" ] && kill -TERM "$bpid" 2>/dev/null
    sleep 5; kill -KILL "$child" 2>/dev/null; [ -n "$bpid" ] && kill -KILL "$bpid" 2>/dev/null
    break
  fi
done
wait "$child"; code=$?
[ -n "$reason" ] && exit 75
exit $code
