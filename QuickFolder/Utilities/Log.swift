import Foundation
import os

/// Lightweight logging utility.
/// - In DEBUG builds: enabled by default
/// - In RELEASE builds: disabled by default (privacy-first). Can be temporarily enabled by setting
///   the `enableDiagnostics` UserDefaults boolean to true.
enum AppLog {
    #if DEBUG
    static let enabled = true
    #else
    static let enabled = UserDefaults.standard.bool(forKey: "enableDiagnostics")
    #endif

    private static let logger = Logger(subsystem: "com.grm.quickfolder", category: "app")

    static func info(_ message: String) {
        guard enabled else { return }
        logger.info("\(message, privacy: .private(mask: .hash))")
    }

    static func error(_ message: String) {
        guard enabled else { return }
        logger.error("\(message, privacy: .private(mask: .hash))")
    }

    static func debug(_ message: String) {
        #if DEBUG
        logger.debug("\(message)")
        #else
        if enabled { logger.debug("\(message, privacy: .private(mask: .hash))") }
        #endif
    }
}