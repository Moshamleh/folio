import Foundation
import CryptoKit
import CoreSpotlight

// MARK: - ZSRP v0.1 Types
public struct DirSignature: Equatable {
    public let v: Int
    public let segHashes: [Data]        // 8-byte tokens
    public let extHist: [UInt8]         // 10 bins
    public let sizeQuantiles: (UInt32, UInt32, UInt32)
    public let mtimeBuckets: [UInt8]    // 24 bins (0..23)
    public let topKHashes: [Data]       // 8-byte tokens
    public let volHint: UInt8           // 0=internal,1=icloud,2=external

    public static func == (lhs: DirSignature, rhs: DirSignature) -> Bool {
        return lhs.v == rhs.v &&
               lhs.segHashes == rhs.segHashes &&
               lhs.extHist == rhs.extHist &&
               lhs.sizeQuantiles.0 == rhs.sizeQuantiles.0 &&
               lhs.sizeQuantiles.1 == rhs.sizeQuantiles.1 &&
               lhs.sizeQuantiles.2 == rhs.sizeQuantiles.2 &&
               lhs.mtimeBuckets == rhs.mtimeBuckets &&
               lhs.topKHashes == rhs.topKHashes &&
               lhs.volHint == rhs.volHint
    }
}

public enum VolumeClass: UInt8 { case internalDisk = 0, iCloud = 1, external = 2 }

// MARK: - DirSignatureService
public enum DirSignatureService {
    struct Limits {
        static let maxFilesScanned = 500
        static let maxTopK = 8
        static let maxSegments = 4 // last N segments
        static let maxComputeMs: Double = 250
        static let maxBlobBytes = 2048
    }

    public static func computeSignature(for url: URL, nonce: Data) -> DirSignature {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return emptySignature(nonce: nonce)
        }

        let t0 = DispatchTime.now()
        // Collect stats with caps
        var extBins = Array(repeating: 0, count: 10)
        var sizes: [UInt64] = []
        sizes.reserveCapacity(128)
        var hourBuckets = Array(repeating: 0, count: 24)
        var topNames: [String] = []
        topNames.reserveCapacity(Limits.maxTopK)

        var scanned = 0
        if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey], options: [.skipsHiddenFiles], errorHandler: nil) {
            for case let fileURL as URL in enumerator {
                // Hard timeout guard
                let elapsedMs = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000.0
                if elapsedMs > Limits.maxComputeMs { break }
                if scanned >= Limits.maxFilesScanned { break }
                do {
                    let rv = try fileURL.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey, .fileSizeKey])
                    if rv.isDirectory == true { continue }
                    scanned += 1
                    // ext bin
                    let ext = fileURL.pathExtension.lowercased()
                    if let b = extBinIndex(for: ext) { extBins[b] &+= 1 }
                    // size
                    if let fs = rv.fileSize, fs >= 0 { sizes.append(UInt64(fs)) }
                    // mtime hour-ish
                    if let dt = rv.contentModificationDate {
                        let hour = Calendar.current.component(.hour, from: dt)
                        if hour >= 0 && hour < 24 { hourBuckets[hour] &+= 1 }
                    }
                    // Top names sample: prefer more recently modified by simple reservoir
                    if topNames.count < Limits.maxTopK {
                        topNames.append(fileURL.lastPathComponent.lowercased())
                    }
                } catch { continue }
            }
        }

        // Quantize ext histogram to UInt8 (scale to 0..255)
        let extHistU8 = quantizeHistogram(extBins, maxValue: 255)
        // Size quantiles (Q1,Q2,Q3) in bytes, truncated to 32-bit
        let q = quantiles(sizes)
        let sizeQ: (UInt32, UInt32, UInt32) = (UInt32(min(q.q1, UInt64(UInt32.max))), UInt32(min(q.q2, UInt64(UInt32.max))), UInt32(min(q.q3, UInt64(UInt32.max))))
        // Mtime buckets quantized to UInt8
        let mtimeU8 = quantizeHistogram(hourBuckets, maxValue: 255)

        // Segment tokens (last N segments) hashed as SHA256(nonce||segment) truncated to 8 bytes
        let segs = lastPathSegments(of: url, count: Limits.maxSegments)
        let segHashes = segs.map { h64(nonce: nonce, token: $0.lowercased()) }
        // TopK name tokens similarly hashed
        let topHashes = topNames.map { h64(nonce: nonce, token: $0) }

        let vol = volumeClass(for: url)

        return DirSignature(v: 1, segHashes: segHashes, extHist: extHistU8, sizeQuantiles: sizeQ, mtimeBuckets: mtimeU8, topKHashes: topHashes, volHint: vol.rawValue)
    }

    private static func emptySignature(nonce: Data) -> DirSignature {
        return DirSignature(v: 1, segHashes: [], extHist: Array(repeating: 0, count: 10), sizeQuantiles: (0,0,0), mtimeBuckets: Array(repeating: 0, count: 24), topKHashes: [], volHint: 0)
    }

    private static func extBinIndex(for ext: String) -> Int? {
        // Simple 10-bin mapping by first letter to keep deterministic but coarse
        guard let c = ext.utf8.first else { return nil }
        let idx = Int(c % 10)
        return idx
    }

    private static func quantizeHistogram(_ values: [Int], maxValue: Int) -> [UInt8] {
        let maxv = max(values.max() ?? 1, 1)
        return values.map { v in UInt8((Double(v) / Double(maxv)) * Double(maxValue)) }
    }

    private static func quantiles(_ arr: [UInt64]) -> (q1: UInt64, q2: UInt64, q3: UInt64) {
        guard !arr.isEmpty else { return (0,0,0) }
        let sorted = arr.sorted()
        func at(_ p: Double) -> UInt64 { sorted[min(max(Int(Double(sorted.count - 1) * p), 0), sorted.count - 1)] }
        return (at(0.25), at(0.5), at(0.75))
    }

    private static func lastPathSegments(of url: URL, count: Int) -> [String] {
        let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        return Array(parts.suffix(count))
    }

    private static func h64(nonce: Data, token: String) -> Data {
        var data = Data()
        data.append(nonce)
        data.append(token.data(using: .utf8) ?? Data())
        let digest = SHA256.hash(data: data)
        return Data(digest.prefix(8))
    }

    private static func volumeClass(for url: URL) -> VolumeClass {
        // Heuristic: iCloud Drive path contains "Mobile Documents"; external if not under /System or /Users?
        let path = url.path
        if path.contains("Mobile Documents") { return .iCloud }
        if path.hasPrefix("/Volumes/") { return .external }
        return .internalDisk
    }
}