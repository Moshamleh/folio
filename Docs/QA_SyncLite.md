# QA: Sync Lite

This document outlines test scenarios to validate Sync Lite reliability, data-respectfulness, and UX quality.

## Environment setup
- Two Macs: Device A, Device B
- Same Apple ID signed in to iCloud
- QuickFolder v1 with Sync Lite feature
- Capabilities: iCloud (CloudKit); Push optional
- FeatureFlags.syncPushEnabled: false (optional) so polling (60s) is reliable during QA

## Matrix: Pins and Hotkeys
Execute each scenario with both devices online unless otherwise specified. Wait up to 60s for polling (or observe push if enabled).

Legend: LWW = last-write-wins

### Pins
1. Add pin on A → appears on B
   - Step: Pin folder "/tmp/p1" with name "P1" on A
   - Expect: Within 60s, B shows pin named "P1". No bookmark uploaded, only pathString.
2. Remove pin on A → removed on B
   - Step: Remove pin "P1" on A
   - Expect: B pin disappears in ≤60s.
3. Edit pin name on A → updates on B
   - Step: Rename "P1" → "P1 Renamed" on A
   - Expect: B reflects new name in ≤60s.
4. Reorder pins on A → order updates on B
   - Step: Drag "P1" to a new position on A
   - Expect: B shows new order.
5. Color/tint change on A → updates on B
   - Step: Set pin tint to a different color on A
   - Expect: B updates tileAppearance.tint accordingly.

### Hotkeys
6. Add hotkey to a pin on A → appears on B
   - Step: Assign Opt+1 to pin "P1" on A
   - Expect: B shows the same hotkey for the corresponding pin.
7. Remove hotkey on A → removed on B
   - Step: Clear the hotkey on A
   - Expect: B removes the binding.
8. Edit hotkey on A → updated on B (LWW)
   - Step: Change Opt+1 → Opt+2 on A
   - Expect: B updates binding.

## Conflicts and offline
9. Offline edit on A while B changes the same pin
   - Step: Disable network on A. On B, rename pin "P1" → "P1B". On A, rename the same to "P1A". Reconnect A.
   - Expect: LWW based on updatedAt per field. No crash. Only metadata syncs; bookmarks not uploaded.
10. Simultaneous hotkey edits
   - Step: Change the same pin’s hotkey on A and B near-simultaneously
   - Expect: LWW for keyCombo; no duplicate bindings for the same pin.

## Rebind flow (path missing)
11. Missing path on B
   - Step: On A, pin a path that doesn’t exist on B (e.g., external drive). Wait for sync on B.
   - Expect on B: Pin appears with a toast “Some synced items need relocation: <path>”. No bookmark data uploaded; B uses dummy bookmark until user rebinds.
   - Verify: BookmarkStore.rebind flow can repair the entry; syncing does not upload bookmark data.

## UX toasts and logging
12. iCloud unavailable (one-time toast)
   - Step: Launch on a Mac without iCloud signed in
   - Expect: One toast “iCloud not available on this Mac”. No repeated toasts.
13. Merge applied toast
   - Step: Perform any change that results in >0 applied changes
   - Expect: Small toast “Synced N changes”, rate-limited (≥5s between toasts).
14. Conflict resolved logging
   - Step: Trigger a conflict (see #9)
   - Expect: Only Debug logs mention conflict resolution; no user-facing blocking alert.

## Status view
15. Preferences > Sync shows status pill
   - States:
     - Connected (green) — iCloud signed in; push enabled (if FeatureFlags true)
     - Limited (yellow) — iCloud signed in; polling only (FeatureFlags false)
     - Offline (orange) — iCloud not signed in
     - Off (gray) — toggle off
   - Timestamps: Last pull/push show relative times or “never”.

## Acceptance
- All scenarios succeed without crashes.
- Only metadata is synced (names, paths, tint, order, hotkeys) — no bookmarks or file content.
- Toasts are tasteful, brief, and rate-limited; no blocking alerts.
- Debug logs include conflict resolution details; Release does not surface conflicts.

## Notes
- Polling interval: 60s. Push is optional during QA.
- Max caps: 500 pins/hotkeys to avoid runaway state.