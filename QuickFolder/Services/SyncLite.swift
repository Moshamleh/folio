import Foundation
import CloudKit
import Combine
import OSLog
import AppKit
import CryptoKit

// ZSRP components used by migration helpers
// MiniCBOR and ZSRPCodec live in Services/ZSRP and are in the same target

// MARK: - Portable models (metadata only)
struct QFPinPortable: Codable, Hashable {
    var id: UUID
    var name: String
    var pathString: String // POSIX path only
    var colorTag: String?  // tint option rawValue
    var order: Int
    var updatedAt: Date
    // ZSRP v0.1 optional fields embedded as base64 strings to avoid schema changes elsewhere
    var dirsig_v: Int? = nil
    var dirsig_blob_b64: String? = nil
    var dirsig_nonce_b64: String? = nil
}

struct QFHotkeyPortable: Codable, Hashable {
    var id: UUID
    var folderID: UUID // refers to QFPinPortable.id in the same state
    var keyCombo: String
    var updatedAt: Date
}

struct QFPortableState: Codable {
    var pins: [QFPinPortable]
    var hotkeys: [QFHotkeyPortable]
    var updatedAt: Date
    var deviceID: String     // random per-device GUID
    var schema: Int = 1
}

// MARK: - SyncLite
final class SyncLite: ObservableObject {
    static let shared = SyncLite()

    // Public state
    @Published private(set) var isOn: Bool = UserDefaults.standard.bool(forKey: "SyncLiteEnabled")
    @Published private(set) var lastSyncAt: Date?
    @Published private(set) var lastPullAt: Date?
    @Published private(set) var lastPushAt: Date?
    @Published private(set) var statusLine: String = ""

    // CloudKit
    private var containerID: String = "iCloud.com.grm.quickfolder"
    private var container: CKContainer?
    private var privateDB: CKDatabase?
    let zoneID = CKRecordZone.ID(zoneName: "QFZone", ownerName: CKCurrentUserDefaultName)
    let recordType = "QFPortableState"

    // Identifiers
    private let deviceIDKey = "SyncLiteDeviceID"
    private lazy var deviceID: String = {
        if let existing = UserDefaults.standard.string(forKey: deviceIDKey) {
            return existing
        }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: deviceIDKey)
        return id
    }()

    // Debounce
    private var pushWork: DispatchWorkItem?
    private let pushDebounceMs: Double = 0.5

    // Polling
    private var pollTimer: Timer?
    private let pollInterval: TimeInterval = 60

    // Combine
    private var cancellables: Set<AnyCancellable> = []

    private init() {}

    // MARK: - Public API
    func enable(containerID: String = "iCloud.com.grm.quickfolder") {
        self.containerID = containerID
        setEnabled(UserDefaults.standard.bool(forKey: "SyncLiteEnabled"))
        // Auto-start if previously enabled
        if isOn { start() }
        // Observe local changes
        observeLocalChanges()
    }

    func setEnabled(_ on: Bool) {
        let pro = LicenseManager.shared.isProEffective
        guard pro else {
            self.isOn = false
            self.statusLine = "Pro required"
            stop()
            return
        }
        UserDefaults.standard.set(on, forKey: "SyncLiteEnabled")
        self.isOn = on
        on ? start() : stop()
    }

    func pushLocalIfNeeded() {
        guard isOn else { return }
        pushWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.pushNow() }
        pushWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + pushDebounceMs, execute: work)
    }

    // MARK: - Lifecycle
    private func start() {
        // Check iCloud availability
        guard FileManager.default.ubiquityIdentityToken != nil else {
            self.statusLine = "iCloud not signed in"
            self.isOn = false
            // one-time toast on initial failure (rate limited)
            SyncLiteToaster.shared.toastOnce(key: "iCloudUnavailable", kind: .info, text: "iCloud not available on this Mac")
            return
        }
        container = CKContainer(identifier: containerID)
        privateDB = container?.privateCloudDatabase
        setupZoneIfNeeded { [weak self] ok in
            guard let self else { return }
            if !ok { self.statusLine = "CloudKit zone error"; return }
            self.createSubscriptionIfNeeded()
            self.pullNow()
            self.startPolling()
            self.statusLine = "Active"
        }
    }

    // MARK: Public helper used by RebindCoordinator
    func fetchLatestPortableState(completion: @escaping (QFPortableState?) -> Void) {
        guard let db = privateDB else { completion(nil); return }
        let pred = NSPredicate(value: true)
        let q = CKQuery(recordType: recordType, predicate: pred)
        let op = CKQueryOperation(query: q)
        op.zoneID = zoneID
        var records: [CKRecord] = []
        op.recordMatchedBlock = { _, result in if case .success(let record) = result { records.append(record) } }
        op.queryResultBlock = { _ in
            let latest = records.sorted(by: { ($0["updatedAt"] as? Date ?? .distantPast) > ($1["updatedAt"] as? Date ?? .distantPast) }).first
            if let blob = latest?["blob"] as? Data, let state = try? JSONDecoder().decode(QFPortableState.self, from: blob) {
                completion(state)
            } else {
                completion(nil)
            }
        }
        db.add(op)
    }
    
    // MARK: - ZSRP sidecar embedding/hydration
    private func embedZSRPIfAvailable(_ state: QFPortableState) -> QFPortableState {
        var out = state
        var newPins: [QFPinPortable] = []
        newPins.reserveCapacity(out.pins.count)
        for p in out.pins {
            var np = p
            if let payload = zsrpSidecarForPath(p.pathString) {
                np.dirsig_blob_b64 = payload
                np.dirsig_v = 1
                np.dirsig_nonce_b64 = zsrpNonceSidecarForPath(p.pathString)
            }
            newPins.append(np)
        }
        out.pins = newPins
        return out
    }
    
    private func hydrateZSRPFromState(_ state: QFPortableState) {
        for p in state.pins { hydrateZSRPFromPin(p) }
    }
    
    private func hydrateZSRPFromPin(_ p: QFPinPortable) {
        guard let blobB64 = p.dirsig_blob_b64, let nonceB64 = p.dirsig_nonce_b64 else { return }
        let key = "zsrp_" + p.pathString
        if UserDefaults.standard.data(forKey: key) != nil { return }
        // Deserialize and store sidecar
        if let blob = Data(base64Encoded: blobB64), let nonce = Data(base64Encoded: nonceB64) {
            // passthrough for v0.1: store raw blob+nonce in our plist payload for reuse
            if let obj = try? PropertyListSerialization.propertyList(from: blob, options: [], format: nil),
               let dict = obj as? [String: Any] {
                var tmp = dict
                tmp["nonce"] = nonce
                if let data = try? PropertyListSerialization.data(fromPropertyList: tmp, format: .binary, options: 0) {
                    UserDefaults.standard.set(data, forKey: key)
                }
            }
        }
    }
    
    private func zsrpSidecarForPath(_ path: String) -> String? {
        let key = "zsrp_" + path
        guard let pack = UserDefaults.standard.data(forKey: key) else { return nil }
        // If sidecar is legacy Plist, convert to CBOR and rewrite, else pass-through
        if (try? PropertyListSerialization.propertyList(from: pack, options: [], format: nil)) != nil {
            if let obj = try? PropertyListSerialization.propertyList(from: pack, options: [], format: nil), let dict = obj as? [String: Any] {
                let nonce = dict["nonce"] as? Data ?? Data(count: 16)
                // Extract legacy DirSignature fields and rewrap via MiniCBOR
                let v = dict["v"] as? Int ?? 1
                let seg = dict["seg"] as? [Data] ?? []
                let ext = dict["ext"] as? [UInt8] ?? Array(repeating: 0, count: 10)
                let sz = dict["szq"] as? [UInt32] ?? [0,0,0]
                let mt = dict["mtb"] as? [UInt8] ?? Array(repeating: 0, count: 24)
                let top = dict["top"] as? [Data] ?? []
                let vol = dict["vol"] as? UInt8 ?? 0
                // Build legacy payload map and wrap using MiniCBOR helpers
                var legacyPayload: [String: Any] = [:]
                legacyPayload["v"] = UInt64(v)
                legacyPayload["seg"] = seg
                legacyPayload["ext"] = ext.map { UInt64($0) }
                legacyPayload["szq"] = [UInt64(sz.indices.contains(0) ? sz[0] : 0), UInt64(sz.indices.contains(1) ? sz[1] : 0), UInt64(sz.indices.contains(2) ? sz[2] : 0)]
                legacyPayload["mtb"] = mt.map { UInt64($0) }
                legacyPayload["top"] = top
                legacyPayload["vol"] = UInt64(vol)
                if let wrapped = try? MiniCBOR.encodeMap(["nonce": nonce, "payload": legacyPayload]) {
                    UserDefaults.standard.set(wrapped, forKey: key)
                    return wrapped.base64EncodedString()
                }
            }
        }
        return pack.base64EncodedString()
    }
    
    private func zsrpNonceSidecarForPath(_ path: String) -> String? {
        let key = "zsrp_" + path
        guard let pack = UserDefaults.standard.data(forKey: key) else { return nil }
        // Fast path: legacy plist had nonce inline
        if let obj = try? PropertyListSerialization.propertyList(from: pack, options: [], format: nil), let dict = obj as? [String: Any], let nonce = dict["nonce"] as? Data {
            return nonce.base64EncodedString()
        }
        // CBOR: decode wrapper map and read nonce
        if let map = try? MiniCBOR.decodeMap(pack), let nonce = map["nonce"] as? Data {
            return nonce.base64EncodedString()
        }
        // Legacy: try Plist sidecar
        if let obj = try? PropertyListSerialization.propertyList(from: pack, options: [], format: nil),
           let dict = obj as? [String: Any], let nonce = dict["nonce"] as? Data {
            return nonce.base64EncodedString()
        }
        return nil
    }

    private func stop() {
        pollTimer?.invalidate(); pollTimer = nil
        pushWork?.cancel(); pushWork = nil
        statusLine = isOn ? statusLine : "Off"
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.pullNow()
        }
        if let pollTimer { RunLoop.main.add(pollTimer, forMode: .common) }
    }

    // MARK: - CloudKit zone/subscription
    private func setupZoneIfNeeded(completion: @escaping (Bool) -> Void) {
        guard let db = privateDB else { completion(false); return }
        let fetchOp = CKFetchRecordZonesOperation(recordZoneIDs: [zoneID])
        fetchOp.fetchRecordZonesResultBlock = { result in
            switch result {
            case .success: completion(true)
            case .failure:
                let zone = CKRecordZone(zoneID: self.zoneID)
                db.save(zone) { _, error in
                    DispatchQueue.main.async { completion(error == nil) }
                }
            }
        }
        db.add(fetchOp)
    }

    private func createSubscriptionIfNeeded() {
        guard let db = privateDB else { return }
        guard FeatureFlags.syncPushEnabled else { return }
        let subID = "QFPortableSub"
        let _ = NSPredicate(value: true) // retained for API compatibility; unused var renamed to _
        let sub = CKDatabaseSubscription(subscriptionID: subID)
        let info = CKSubscription.NotificationInfo()
        // Silent push; app will poll as fallback
        sub.notificationInfo = info
        let op = CKModifySubscriptionsOperation(subscriptionsToSave: [sub], subscriptionIDsToDelete: [])
        op.modifySubscriptionsResultBlock = { _ in }
        db.add(op)
    }

    // MARK: - Push/Pull core
    private func pushNow() {
        guard let db = privateDB else { return }
        let spid = PerfMarks.begin("SyncPush")
        let t0 = DispatchTime.now()
        var state = buildPortableState()
        
        // v0.1 ZSRP: embed dirsig payloads per pin (base64 strings) using sidecar if present
        if AppConfig.shared.experimentalZSRP {
            state = embedZSRPIfAvailable(state)
        }
        guard let data = try? JSONEncoder().encode(state) else { return }

        let rid = CKRecord.ID(recordName: "state-\(deviceID)", zoneID: zoneID)
        let record = CKRecord(recordType: recordType, recordID: rid)
        record["blob"] = data as CKRecordValue
        record["deviceID"] = deviceID as CKRecordValue
        record["updatedAt"] = state.updatedAt as CKRecordValue

        db.save(record) { [weak self] _, error in
            let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
            PerfMarks.end(spid, "SyncPush")
            if let error = error {
                AppLog.error("Sync push failed: \(error.localizedDescription)")
                return
            }
            PerfMarks.info("PERF SyncPushMs: \(Int(ms))")
            DispatchQueue.main.async {
                let now = Date()
                self?.lastSyncAt = now
                self?.lastPushAt = now
                SyncLiteToaster.shared.toastMergeApplied(changes: 1) // push completed; conservative toast
            }
        }
    }

    private func pullNow() {
        guard let db = privateDB else { return }
        let spid = PerfMarks.begin("SyncPull")
        let t0 = DispatchTime.now()
        let pred = NSPredicate(value: true)
        let q = CKQuery(recordType: recordType, predicate: pred)
        let op = CKQueryOperation(query: q)
        op.zoneID = zoneID
        var records: [CKRecord] = []
        op.recordMatchedBlock = { _, result in
            if case .success(let record) = result { records.append(record) }
        }
        op.queryResultBlock = { [weak self] _ in
            let (_, _, applied) = self?.handlePullResults(records: records) ?? (0, 0, 0)
            let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
            PerfMarks.end(spid, "SyncPull")
            PerfMarks.info("PERF SyncPullMs: \(Int(ms))")
            DispatchQueue.main.async {
                let now = Date()
                self?.lastSyncAt = now
                self?.lastPullAt = now
                if applied > 0 { SyncLiteToaster.shared.toastMergeApplied(changes: applied) }
            }
        }
        db.add(op)
    }

    @discardableResult
    private func handlePullResults(records: [CKRecord]) -> (pins: Int, hotkeys: Int, applied: Int) {
        // Decode all states
        var states: [QFPortableState] = []
        let decoder = JSONDecoder()
        for r in records {
            if let blob = r["blob"] as? Data, let s = try? decoder.decode(QFPortableState.self, from: blob) {
                states.append(s)
                // v0.1 ZSRP: hydrate sidecar from embedded payloads when present
                if AppConfig.shared.experimentalZSRP { hydrateZSRPFromState(s) }
            }
        }
        guard !states.isEmpty else { return (0, 0, 0) }
        // Merge pins by pathString; last-write-wins per field
        var mergedPinsByPath: [String: QFPinPortable] = [:]
        for s in states {
            for p in s.pins {
                if let existing = mergedPinsByPath[p.pathString] {
                    #if DEBUG
                    if p.updatedAt != existing.updatedAt {
                        AppLog.debug("Sync conflict on pin at path=\(p.pathString) LWW applied")
                    }
                    #endif
                    if p.updatedAt > existing.updatedAt { mergedPinsByPath[p.pathString] = p }
                } else {
                    mergedPinsByPath[p.pathString] = p
                }
            }
        }
        // Merge hotkeys keyed by (folder path)
        // Build map portableID -> path
        let idToPath = Dictionary(uniqueKeysWithValues: states.flatMap { st in st.pins.map { ($0.id, $0.pathString) } })
        _ = idToPath // suppress unused in some build configs
        var mergedHotkeyByPath: [String: QFHotkeyPortable] = [:]
        for s in states {
            for hk in s.hotkeys {
                guard let path = idToPath[hk.folderID] else { continue }
                if let existing = mergedHotkeyByPath[path] {
                    #if DEBUG
                    if hk.updatedAt != existing.updatedAt {
                        AppLog.debug("Sync conflict on hotkey for path=\(path) LWW applied")
                    }
                    #endif
                    if hk.updatedAt > existing.updatedAt { mergedHotkeyByPath[path] = hk }
                } else {
                    mergedHotkeyByPath[path] = hk
                }
            }
        }
        // Apply to local AppConfig
        let applied = applyMerged(pinsByPath: mergedPinsByPath, hotkeyByPath: mergedHotkeyByPath)
        return (mergedPinsByPath.count, mergedHotkeyByPath.count, applied)
    }

    @discardableResult
    private func applyMerged(pinsByPath: [String: QFPinPortable], hotkeyByPath: [String: QFHotkeyPortable]) -> Int {
        let fm = FileManager.default
        let app = AppConfig.shared
        var changed = false
        var appliedChanges = 0
        
        // v0.1 ZSRP: hydrate sidecar before applying to ensure local rebind can use it
        if AppConfig.shared.experimentalZSRP {
            let mergedPins = Array(pinsByPath.values)
            for p in mergedPins { hydrateZSRPFromPin(p) }
        }

        // Current pins by path
        var localByPath: [String: QuickItem] = [:]
        for item in app.pinnedShortcuts {
            let path: String
            if let url = item.lastResolvedURL { path = url.path }
            else if let url = BookmarkStore.shared.resolveBookmark(item.bookmarkData) { path = url.path }
            else { continue }
            localByPath[path] = item
        }

        // Add or update pins
        for (path, pin) in pinsByPath {
            // Cap: prevent runaway
            if app.pinnedShortcuts.count > 500 { break }

            if let local = localByPath[path] {
                // Update label/tint/order if newer
                if pin.updatedAt > (local.lastAccessedAt) {
                    if local.displayName != pin.name {
                        if let idx = app.pinnedShortcuts.firstIndex(where: { $0.id == local.id }) {
                            app.pinnedShortcuts[idx].displayName = pin.name
                            changed = true
                            appliedChanges += 1
                        }
                    }
                    if let color = pin.colorTag, let tint = TintOption(rawValue: color) {
                        if let idx = app.pinnedShortcuts.firstIndex(where: { $0.id == local.id }) {
                            var appearance = app.pinnedShortcuts[idx].tileAppearance ?? TileAppearance()
                            appearance.tint = tint
                            app.pinnedShortcuts[idx].tileAppearance = appearance
                            changed = true
                            appliedChanges += 1
                        }
                    }
                }
            } else {
                // Create a new QuickItem using the path; if bookmark cannot be created, mark needs rebind
                let url = URL(fileURLWithPath: path)
                var needsRebind = false
                guard let bm = BookmarkStore.shared.createBookmark(for: url) else {
                    needsRebind = true
                    // Create a dummy bookmark from path data to keep entry (will be unusable until rebind)
                    let dummy = Data(path.utf8)
                    var item = QuickItem(displayName: pin.name, bookmarkData: dummy, resolvedURL: nil)
                    if let color = pin.colorTag, let tint = TintOption(rawValue: color) {
                        var appearance = item.tileAppearance ?? TileAppearance()
                        appearance.tint = tint
                        item.tileAppearance = appearance
                    }
                    app.pinnedShortcuts.append(item)
                    changed = true
                    appliedChanges += 1
                    if needsRebind { notifyRebindNeeded(forPath: path) }
                    continue
                }
                var item = QuickItem(displayName: pin.name, bookmarkData: bm, resolvedURL: url)
                if let color = pin.colorTag, let tint = TintOption(rawValue: color) {
                    var appearance = item.tileAppearance ?? TileAppearance()
                    appearance.tint = tint
                    item.tileAppearance = appearance
                }
                app.pinnedShortcuts.append(item)
                changed = true
                appliedChanges += 1
                if !fm.fileExists(atPath: path) { notifyRebindNeeded(forPath: path) }
            }
        }

        // Apply hotkeys by path → local item id
        if !hotkeyByPath.isEmpty {
            var newHotkeys: [HotkeyBinding] = app.hotkeys
            for (path, hk) in hotkeyByPath {
                guard let local = localByPath[path] ?? app.pinnedShortcuts.first(where: { item in
                    (item.lastResolvedURL?.path ?? "") == path
                }) else { continue }
                if let idx = newHotkeys.firstIndex(where: { $0.folderID == local.id }) {
                    if hk.updatedAt > Date(timeIntervalSince1970: 0) { // always newer replacement
                        newHotkeys[idx].keyCombo = hk.keyCombo
                        changed = true
                        appliedChanges += 1
                    }
                } else {
                    newHotkeys.append(HotkeyBinding(id: hk.id, folderID: local.id, keyCombo: hk.keyCombo))
                    changed = true
                    appliedChanges += 1
                }
            }
            if newHotkeys.count > 500 { newHotkeys = Array(newHotkeys.prefix(500)) }
            if newHotkeys != app.hotkeys { app.hotkeys = newHotkeys }
        }

        if changed { app.saveConfiguration() }
        return appliedChanges
    }

    private func notifyRebindNeeded(forPath path: String) {
        DispatchQueue.main.async {
            InfoHUDCenter.info("Some synced items need relocation: \(path)")
        }
    }

    // MARK: - Mapping
    private func buildPortableState() -> QFPortableState {
        let app = AppConfig.shared
        // Pins
        var pins: [QFPinPortable] = []
        pins.reserveCapacity(app.pinnedShortcuts.count)
        for (idx, item) in app.pinnedShortcuts.enumerated() {
            guard let path = item.lastResolvedURL?.path ?? BookmarkStore.shared.resolveBookmark(item.bookmarkData)?.path else { continue }
            if path.isEmpty { continue }
            let color = item.tileAppearance?.tint?.rawValue
            var p = QFPinPortable(id: UUID(), // generate portable ID; used to link hotkeys in this state
                                  name: item.effectiveDisplayName,
                                  pathString: path,
                                  colorTag: color,
                                  order: idx,
                                  updatedAt: Date())
            // v0.1: attach local dirsig if available via sidecar (we store b64 strings via Codable additions)
            if AppConfig.shared.experimentalZSRP, let payload = zsrpSidecarForPath(path) {
                p.dirsig_blob_b64 = payload
                p.dirsig_v = 1
                p.dirsig_nonce_b64 = zsrpNonceSidecarForPath(path)
            }
            pins.append(p)
        }
        if pins.count > 500 { pins = Array(pins.prefix(500)) }
        // Hotkeys (link to portable pin IDs by path)
        var hotkeys: [QFHotkeyPortable] = []
        // Map path -> portable pin id
        let pathToPortableID = Dictionary(uniqueKeysWithValues: pins.map { ($0.pathString, $0.id) })
        for hk in app.hotkeys.prefix(500) {
            // find item path
            guard let item = app.pinnedShortcuts.first(where: { $0.id == hk.folderID }),
                  let path = item.lastResolvedURL?.path ?? BookmarkStore.shared.resolveBookmark(item.bookmarkData)?.path,
                  let portableID = pathToPortableID[path] else { continue }
            hotkeys.append(QFHotkeyPortable(id: hk.id, folderID: portableID, keyCombo: hk.keyCombo, updatedAt: Date()))
        }
        let state = QFPortableState(pins: pins, hotkeys: hotkeys, updatedAt: Date(), deviceID: deviceID, schema: 1)
        return state
    }

    // MARK: - Observers
    private func observeLocalChanges() {
        let app = AppConfig.shared
        app.$pinnedShortcuts
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.pushLocalIfNeeded() }
            .store(in: &cancellables)
        app.$hotkeys
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.pushLocalIfNeeded() }
            .store(in: &cancellables)
        if #available(macOS 12.0, *) {
            app.$experimentalZSRP
                .removeDuplicates()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.pushLocalIfNeeded() }
                .store(in: &cancellables)
        }
        // Push once shortly after launch to register state
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in self?.pushLocalIfNeeded() }
    }
}