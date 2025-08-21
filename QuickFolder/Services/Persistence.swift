import Foundation

final class Persistence: ObservableObject {
    static let shared = Persistence()

    private let configURL: URL

    // Phase 1: performance – background I/O + throttled saves
    private let ioQueue = DispatchQueue(label: "com.grm.quickfolder.persistence", qos: .utility)
    private var pendingSaveWorkItem: DispatchWorkItem?
    private let saveThrottleInterval: TimeInterval = 0.4

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let quickFolderDir = appSupport.appendingPathComponent("Folio")

        // Create directory if it doesn't exist
        try? FileManager.default.createDirectory(at: quickFolderDir, withIntermediateDirectories: true)

        configURL = quickFolderDir.appendingPathComponent("config.json")
    }

    func loadConfig() {
        guard FileManager.default.fileExists(atPath: configURL.path) else {
            AppLog.debug("Config file doesn't exist, using defaults")
            return
        }

        do {
            let data = try Data(contentsOf: configURL)
            let decoder = JSONDecoder()
            let config = try decoder.decode(AppConfig.self, from: data)

            // Update the shared instance
            DispatchQueue.main.async {
                AppConfig.shared.theme = config.theme
                AppConfig.shared.sizePreset = config.sizePreset
                AppConfig.shared.pinned = config.pinned
                AppConfig.shared.items = config.items
                AppConfig.shared.isFirstLaunch = config.isFirstLaunch
                AppConfig.shared.perDisplayFrames = config.perDisplayFrames
                AppConfig.shared.lastDisplayID = config.lastDisplayID
                AppConfig.shared.customWindowSize = config.customWindowSize

                // Clear NEW badges on app launch
                for i in 0..<AppConfig.shared.items.count {
                    AppConfig.shared.items[i].clearNewBadge()
                }
            }
        } catch {
            AppLog.error("Failed to load config: \(error.localizedDescription)")
        }
    }

    // MARK: - Saves

    /// Throttled coalescing save to reduce disk churn during rapid updates
    func saveConfigThrottled() {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingSaveWorkItem?.cancel()

            let work = DispatchWorkItem { [weak self] in
                self?.saveConfigImmediate()
            }
            self.pendingSaveWorkItem = work
            self.ioQueue.asyncAfter(deadline: .now() + self.saveThrottleInterval, execute: work)
        }
    }

    /// Immediate save: snapshot JSON on main thread, then atomically write on background I/O queue
    func saveConfigImmediate() {
        // Snapshot on main to avoid racing with UI updates
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted

        var data: Data?
        let capture = {
            do {
                data = try encoder.encode(AppConfig.shared)
            } catch {
                AppLog.error("Failed to encode config: \(error.localizedDescription)")
            }
        }

        if Thread.isMainThread {
            capture()
        } else {
            DispatchQueue.main.sync(execute: capture)
        }

        guard let json = data else { return }

        ioQueue.async { [json, configURL] in
            do {
                try json.write(to: configURL, options: .atomic)
            } catch {
                AppLog.error("Failed to save config: \(error.localizedDescription)")
            }
        }
    }

    /// Legacy API, used by older call sites. Performs immediate save.
    func saveConfig() {
        saveConfigImmediate()
    }

    func getConfigPath() -> String {
        return configURL.path
    }
}