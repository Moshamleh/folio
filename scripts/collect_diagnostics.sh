#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="$ROOT_DIR/dist/logs"
mkdir -p "$LOG_DIR"

BUNDLE_ID="com.grm.quickfolder"
STAMP=$(date +%Y%m%d-%H%M)
OUTFILE="$LOG_DIR/diagnostics_${STAMP}.log"

# Enable diagnostics
/usr/bin/defaults write "$BUNDLE_ID" enableDiagnostics -bool YES || true

echo "[collect_diagnostics] Diagnostics enabled for $BUNDLE_ID"

# Optional file burst if script exists
BURST_SCRIPT="$ROOT_DIR/scripts/qf_burst.sh"
if [[ -x "$BURST_SCRIPT" ]]; then
  echo "[collect_diagnostics] Running file burst for ~60s..."
  "$BURST_SCRIPT" -p "$HOME/Desktop/Watched" -m types -n 60 || true
else
  echo "[collect_diagnostics] Note: $BURST_SCRIPT not found. Skipping burst."
fi

echo "[collect_diagnostics] Capturing logs for ~60s to $OUTFILE"
# Start log stream and kill after ~60s
{ /usr/bin/log stream --level debug --predicate 'subsystem == "com.grm.quickfolder"' & echo $! > "$LOG_DIR/.log_pid"; } | tee "$OUTFILE" &
STREAM_PID=$!
# Allow the stream to run ~60s
sleep 60
# Stop background stream process
kill "$STREAM_PID" 2>/dev/null || true
if [[ -f "$LOG_DIR/.log_pid" ]]; then
  kill "$(cat "$LOG_DIR/.log_pid")" 2>/dev/null || true
  rm -f "$LOG_DIR/.log_pid"
fi

echo "[collect_diagnostics] Logs saved to $OUTFILE"

# Disable diagnostics
/usr/bin/defaults delete "$BUNDLE_ID" enableDiagnostics >/dev/null 2>&1 || true

echo "[collect_diagnostics] Diagnostics disabled for $BUNDLE_ID"