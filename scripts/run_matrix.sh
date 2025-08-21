#!/usr/bin/env bash
set -euo pipefail

# Create output directories
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="$ROOT_DIR/dist/logs"
mkdir -p "$LOG_DIR"

SCHEME_APP="QuickFolder"
SCHEME_TESTS="QuickFolder Tests"

# Build Debug
echo "[run_matrix] Building Debug..."
xcodebuild -scheme "$SCHEME_APP" -configuration Debug build \
  | tee "$LOG_DIR/build_debug.log"

# Build Release
echo "[run_matrix] Building Release..."
xcodebuild -scheme "$SCHEME_APP" -configuration Release build \
  | tee "$LOG_DIR/build_release.log"

# Run Tests (Debug)
echo "[run_matrix] Running Tests (Debug)..."
xcodebuild -scheme "$SCHEME_TESTS" -configuration Debug test \
  | tee "$LOG_DIR/tests_debug.log"

# Summaries
build_debug_tail=$(tail -n 100 "$LOG_DIR/build_debug.log" || true)
build_release_tail=$(tail -n 100 "$LOG_DIR/build_release.log" || true)
tests_debug_tail=$(tail -n 100 "$LOG_DIR/tests_debug.log" || true)

# Simple PASS/FAIL detection
build_debug_status="UNKNOWN"
if grep -q "BUILD SUCCEEDED" "$LOG_DIR/build_debug.log"; then build_debug_status=PASS; else build_debug_status=FAIL; fi
build_release_status="UNKNOWN"
if grep -q "BUILD SUCCEEDED" "$LOG_DIR/build_release.log"; then build_release_status=PASS; else build_release_status=FAIL; fi
tests_status="UNKNOWN"
if grep -q "TEST SUCCEEDED\|Tests succeeded" "$LOG_DIR/tests_debug.log"; then tests_status=PASS; else tests_status=FAIL; fi

cat <<EOF

===== MATRIX SUMMARY =====
Build (Debug):   $build_debug_status
Build (Release): $build_release_status
Tests (Debug):   $tests_status
Logs in: $LOG_DIR
==========================

--- tail build_debug.log (last 100 lines) ---
$build_debug_tail

--- tail build_release.log (last 100 lines) ---
$build_release_tail

--- tail tests_debug.log (last 100 lines) ---
$tests_debug_tail
EOF