# Finder Services QA — Send to QuickFolder

Checklist to verify the Finder Services integration:

1) Registration
- Quit QuickFolder (if running). Launch it.
- In Debug builds, use menu: Debug → Register Services Now. Otherwise, restart Finder or log out/in.
- Finder → Services (right-click a file/folder) shows “Send to QuickFolder”.

2) Multi-select
- In Finder, select 2+ folders → Services → Send to QuickFolder.
- Expected: HUD shows “Pinned N folders”; no duplicates are created in Pins if already pinned.

3) Files flow
- In Finder, select 2+ files → Services → Send to QuickFolder.
- Expected: Destination picker appears with top Pins and Recent Destinations.
- Press ESC to cancel: picker closes, no move occurs.
- Choose a destination: files move via FileMoveService; HUD shows “Moved X/Y to “<name>”.

4) Performance log
- Run: log stream --style compact --predicate 'subsystem=="com.grm.quickfolder" && category=="perf"'
- Expected: ServicesReceive begin/end and PERF lines:
  - PERF Services: start
  - PERF ServicesMs: <N>

5) Stale bookmarks
- If a pinned destination cannot be resolved, rebind flow prompts; after success, the move should complete and HUD should reflect success count.

6) Safety
- No crashes on mixed selection (files + folders).
- No Accessibility permission prompts are required.