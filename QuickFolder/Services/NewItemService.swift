import Foundation
import AppKit

final class NewItemService {
    static let shared = NewItemService()
    private init() {}

    func promptNewFile() {
        let panel = NSSavePanel()
        panel.title = "New File"
        panel.nameFieldStringValue = "Untitled.txt"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try "".write(to: url, atomically: true, encoding: .utf8)
                RecentsService.shared.open(url: url)
            } catch {
                AppLog.error("Failed to create file: \(error.localizedDescription)")
            }
        }
    }

    func promptNewFolder() {
        let panel = NSSavePanel()
        panel.title = "New Folder"
        panel.nameFieldStringValue = "New Folder"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                RecentsService.shared.open(url: url)
            } catch {
                AppLog.error("Failed to create folder: \(error.localizedDescription)")
            }
        }
    }
}