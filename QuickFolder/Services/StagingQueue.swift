import Foundation

// Temporary stub until staging workflow is wired
final class StagingQueue {
    static let shared = StagingQueue()
    var files: [URL] { [] }
    var hasFiles: Bool { false }
}