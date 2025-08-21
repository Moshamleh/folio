# Diagnostics

QuickFolder uses a lightweight logging utility `AppLog` (os.Logger) to capture diagnostics.

## Enable diagnostics

- Release builds: disabled by default. Enable temporarily via:

```bash
defaults write com.grm.quickfolder enableDiagnostics -bool YES
```

- Debug builds: logging is enabled by default.

## Disable diagnostics

```bash
defaults delete com.grm.quickfolder enableDiagnostics
```

## Where logs come from

- Logs are written via `os.Logger` with subsystem `com.grm.quickfolder`.
- Capture in Terminal:

```bash
log stream --level debug --predicate 'subsystem == "com.grm.quickfolder"'
```

## One‑click capture

Use the helper script:

```bash
scripts/collect_diagnostics.sh
```

This:
1. Enables diagnostics.
2. Optionally runs a 60s file burst if `scripts/qf_burst.sh` is available.
3. Captures logs for ~60 seconds.
4. Writes to `dist/logs/diagnostics_YYYYMMDD-HHMM.log`.
5. Disables diagnostics.