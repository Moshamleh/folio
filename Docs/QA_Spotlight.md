# Spotlight QA — Pins & Recents

1) One-time reindex
- Launch QuickFolder.
- Within ~1s, Spotlight indexing runs once (perf mode emits signpost SpotlightReindex and PERF SpotlightIndexMs).

2) Discoverability
- Press Cmd+Space, type a pinned folder name or a recent file/folder name.
- Expected: Results show entries titled "QuickFolder — <name>".

3) Live updates
- Pin a new folder; unpin one.
- Open a file/folder to update Recents.
- Expected: Within ~1s Spotlight reflects add/remove/update.

4) Deep links
- Test quickfolder://open?id=<uuid> (use a pinned or recent item UUID).
- Expected: App opens the target (Finder opens the folder or shows Rebind prompt if missing).

5) Logs
- Run: log stream --style compact --predicate 'subsystem=="com.grm.quickfolder" && category=="perf"'
- Expected: SpotlightReindex begin/end and "PERF SpotlightIndexMs: N" once per launch.