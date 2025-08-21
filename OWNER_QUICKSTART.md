# Owner Quickstart

This repo includes helper scripts to build, test, and capture diagnostics in one click.

## Prerequisites
- Xcode 15 or 16 installed
- Command Line Tools installed (`xcodebuild` present)

## One‑click build + tests

```bash
scripts/run_matrix.sh
```
Outputs:
- dist/logs/build_debug.log
- dist/logs/build_release.log
- dist/logs/tests_debug.log
- Prints a compact summary and the tail of each log.

## Diagnostics capture (60s)

```bash
scripts/collect_diagnostics.sh
```
Behavior:
1. Enables diagnostics (`defaults write com.grm.quickfolder enableDiagnostics -bool YES`).
2. If `scripts/qf_burst.sh` exists and is executable, runs a 60s file burst.
3. Captures AppLog via `log stream` filtered on subsystem `com.grm.quickfolder` for ~60s.
4. Saves to `dist/logs/diagnostics_YYYYMMDD-HHMM.log`.
5. Disables diagnostics (`defaults delete com.grm.quickfolder enableDiagnostics`).

## Versioning
- Marketing Version (CFBundleShortVersionString) is set via `MARKETING_VERSION`.
- Build Number (CFBundleVersion) is set via `CURRENT_PROJECT_VERSION`.

Current bump:
- Version: 0.1.1
- Build number: 2

## Notes
- Sparkle notarization/signing is not performed by these scripts.
- See `Docs/Diagnostics.md` for details on diagnostics.