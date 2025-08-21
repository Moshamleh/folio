import AppKit

final class MoveService {
    static let shared = MoveService()

    func move(_ files: [URL], to destination: URL, undo: UndoManager?) {
        DispatchQueue.global(qos: .userInitiated).async {
            var successes: [URL] = []
            for file in files {
                let dest = destination.appendingPathComponent(file.lastPathComponent)
                do {
                    try FileManager.default.moveItem(at: file, to: dest)
                    successes.append(file)
                } catch {
                    let ns = error as NSError
                    if ns.code == NSFileWriteFileExistsError {
                        // Skip duplicates for now (minimal diffs)
                        continue
                    }
                    // Try copy+remove as cross-volume fallback
                    if (try? FileManager.default.copyItem(at: file, to: dest)) != nil {
                        try? FileManager.default.removeItem(at: file)
                        successes.append(file)
                    } else {
                        AppLog.error("Move failed for \(file.lastPathComponent)")
                    }
                }
            }
            DispatchQueue.main.async {
                guard successes.isEmpty == false else { return }
                undo?.registerUndo(withTarget: self) { svc in
                    let moved = successes.map { destination.appendingPathComponent($0.lastPathComponent) }
                    svc.move(moved, to: successes.first!.deletingLastPathComponent(), undo: undo)
                }
                undo?.setActionName("Move to Pin")
                NSWorkspace.shared.activateFileViewerSelecting([destination])
            }
        }
    }

    func pickFiles() -> [URL]? {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = true
        p.canChooseFiles = true
        p.canChooseDirectories = false
        return p.runModal() == .OK ? p.urls : nil
    }
}