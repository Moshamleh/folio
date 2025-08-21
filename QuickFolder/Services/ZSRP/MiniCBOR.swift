import Foundation

// Minimal CBOR encoder/decoder supporting:
// - Map<String, Any>
// - Arrays
// - Unsigned ints (u8/u32)
// - Byte strings (Data)
// - No floats, no negatives, no text strings except keys
// Keys are limited to short ASCII strings we define ("v","seg","ext","szq","mtb","top","vol").
// This is compact and dependency-free; not a general CBOR implementation.

enum MiniCBORError: Error { case malformed, unsupported, overflow }

enum MiniCBOR {
    // MARK: - Public DirSignature helpers
    static func encode(_ sig: DirSignature) throws -> Data {
        var map: [String: Any] = [:]
        map["v"] = UInt64(sig.v)
        map["seg"] = sig.segHashes
        map["ext"] = sig.extHist.map { UInt64($0) }
        map["szq"] = [UInt64(sig.sizeQuantiles.0), UInt64(sig.sizeQuantiles.1), UInt64(sig.sizeQuantiles.2)]
        map["mtb"] = sig.mtimeBuckets.map { UInt64($0) }
        map["top"] = sig.topKHashes
        map["vol"] = UInt64(sig.volHint)
        return try encodeMap(map)
    }

    static func decode(_ data: Data) throws -> DirSignature {
        let any = try decodeItem(data)
        guard let map = any as? [String: Any] else { throw MiniCBORError.malformed }
        let v = Int(asUInt(map["v"]))
        let seg = (map["seg"] as? [Data]) ?? []
        let ext = (map["ext"] as? [UInt64])?.map { UInt8(clamping: Int($0)) } ?? Array(repeating: 0, count: 10)
        let sz = (map["szq"] as? [UInt64]) ?? [0,0,0]
        let mt = (map["mtb"] as? [UInt64])?.map { UInt8(clamping: Int($0)) } ?? Array(repeating: 0, count: 24)
        let top = (map["top"] as? [Data]) ?? []
        let vol = UInt8(clamping: Int(asUInt(map["vol"])) )
        let sig = DirSignature(v: v, segHashes: seg, extHist: ext, sizeQuantiles: (UInt32(sz[safe:0] ?? 0), UInt32(sz[safe:1] ?? 0), UInt32(sz[safe:2] ?? 0)), mtimeBuckets: mt, topKHashes: top, volHint: vol)
        return sig
    }

       // Decode a generic map from CBOR into [String: Any]
       static func decodeMap(_ data: Data) throws -> [String: Any] {
           let any = try decodeItem(data)
           guard let map = any as? [String: Any] else { throw MiniCBORError.malformed }
           return map
       }

    // MARK: - Encoding primitives
    static func encodeMap(_ map: [String: Any]) throws -> Data {
        var out = Data()
        try writeMajor(&out, major: 5, length: UInt64(map.count)) // map
        for (k, v) in map {
            // keys are short ASCII
            try writeText(&out, k)
            switch v {
            case let u as UInt64: try writeUInt(&out, u)
            case let arr as [Any]: try writeArray(&out, arr)
            case let d as Data: try writeBytes(&out, d)
            case let ds as [Data]:
                try writeMajor(&out, major: 4, length: UInt64(ds.count))
                for b in ds { try writeBytes(&out, b) }
            case let us as [UInt64]:
                try writeMajor(&out, major: 4, length: UInt64(us.count))
                for u in us { try writeUInt(&out, u) }
            case let inner as [String: Any]:
                // nested map support
                try writeMajor(&out, major: 5, length: UInt64(inner.count))
                for (ik, iv) in inner {
                    try writeText(&out, ik)
                    // recursively support simple nested values
                    switch iv {
                    case let u as UInt64: try writeUInt(&out, u)
                    case let d as Data: try writeBytes(&out, d)
                    case let ds as [Data]:
                        try writeMajor(&out, major: 4, length: UInt64(ds.count)); for b in ds { try writeBytes(&out, b) }
                    case let us as [UInt64]:
                        try writeMajor(&out, major: 4, length: UInt64(us.count)); for u in us { try writeUInt(&out, u) }
                    default:
                        throw MiniCBORError.unsupported
                    }
                }
            default: throw MiniCBORError.unsupported
            }
        }
        return out
    }

    private static func writeArray(_ out: inout Data, _ arr: [Any]) throws {
        try writeMajor(&out, major: 4, length: UInt64(arr.count))
        for v in arr {
            switch v {
            case let u as UInt64: try writeUInt(&out, u)
            case let d as Data: try writeBytes(&out, d)
            case let us as [UInt64]:
                try writeMajor(&out, major: 4, length: UInt64(us.count))
                for u in us { try writeUInt(&out, u) }
            case let ds as [Data]:
                try writeMajor(&out, major: 4, length: UInt64(ds.count))
                for b in ds { try writeBytes(&out, b) }
            default: throw MiniCBORError.unsupported
            }
        }
    }

    private static func writeUInt(_ out: inout Data, _ value: UInt64) throws {
        try writeMajor(&out, major: 0, value: value)
    }

    private static func writeBytes(_ out: inout Data, _ data: Data) throws {
        try writeMajor(&out, major: 2, length: UInt64(data.count))
        out.append(data)
    }

    private static func writeText(_ out: inout Data, _ text: String) throws {
        guard let d = text.data(using: .utf8) else { throw MiniCBORError.malformed }
        try writeMajor(&out, major: 3, length: UInt64(d.count))
        out.append(d)
    }

    // major type header
    private static func writeMajor(_ out: inout Data, major: UInt8, value: UInt64) throws {
        if value <= 23 {
            out.append(major << 5 | UInt8(value))
        } else if value <= 0xFF {
            out.append(major << 5 | 24); out.append(UInt8(truncatingIfNeeded: value))
        } else if value <= 0xFFFF {
            out.append(major << 5 | 25)
            var be = UInt16(truncatingIfNeeded: value).bigEndian
            out.append(Data(bytes: &be, count: 2))
        } else if value <= 0xFFFF_FFFF {
            out.append(major << 5 | 26)
            var be = UInt32(truncatingIfNeeded: value).bigEndian
            out.append(Data(bytes: &be, count: 4))
        } else {
            out.append(major << 5 | 27)
            var be = value.bigEndian
            out.append(Data(bytes: &be, count: 8))
        }
    }

    private static func writeMajor(_ out: inout Data, major: UInt8, length: UInt64) throws { try writeMajor(&out, major: major, value: length) }

    // MARK: - Decoding (very small subset)
    private struct Cursor {
        var data: Data
        var index: Data.Index
        mutating func readByte() throws -> UInt8 {
            guard index < data.endIndex else { throw MiniCBORError.malformed }
            let b = data[index]; index = data.index(after: index); return b
        }
        mutating func read(_ count: Int) throws -> Data {
            guard data.distance(from: index, to: data.endIndex) >= count else { throw MiniCBORError.malformed }
            let d = data[index..<data.index(index, offsetBy: count)]; index = data.index(index, offsetBy: count); return Data(d)
        }
    }

    private static func decodeItem(_ data: Data) throws -> Any {
        var cur = Cursor(data: data, index: data.startIndex)
        return try decodeAny(&cur)
    }

    private static func decodeAny(_ cur: inout Cursor) throws -> Any {
        let ib = try cur.readByte()
        let major = ib >> 5
        let ai = ib & 0x1F
        func readLen() throws -> UInt64 {
            switch ai {
            case 0...23: return UInt64(ai)
            case 24: return UInt64(try cur.readByte())
            case 25:
                let d = try cur.read(2); return UInt64(UInt16(bigEndian: d.withUnsafeBytes { $0.load(as: UInt16.self) }))
            case 26:
                let d = try cur.read(4); return UInt64(UInt32(bigEndian: d.withUnsafeBytes { $0.load(as: UInt32.self) }))
            case 27:
                let d = try cur.read(8); return UInt64(bigEndian: d.withUnsafeBytes { $0.load(as: UInt64.self) })
            default: throw MiniCBORError.unsupported
            }
        }
        switch major {
        case 0: // uint
            let v = try readLen(); return v
        case 2: // bytes
            let n = try readLen(); return try cur.read(Int(n))
        case 3: // text
            let n = try readLen(); let d = try cur.read(Int(n)); return String(data: d, encoding: .utf8) ?? ""
        case 4: // array
            let n = try readLen(); var arr: [Any] = []; arr.reserveCapacity(Int(n))
            for _ in 0..<n { arr.append(try decodeAny(&cur)) }
            // Normalize homogeneous arrays if possible
            if arr.allSatisfy({ $0 is UInt64 }) { return arr as! [UInt64] }
            if arr.allSatisfy({ $0 is Data }) { return arr as! [Data] }
            return arr
        case 5: // map
            let n = try readLen(); var map: [String: Any] = [:]
            for _ in 0..<n {
                guard let key = try decodeAny(&cur) as? String else { throw MiniCBORError.malformed }
                let val = try decodeAny(&cur)
                map[key] = val
            }
            return map
        default:
            throw MiniCBORError.unsupported
        }
    }

    // MARK: - Helpers
    private static func asUInt(_ any: Any?) -> UInt64 { (any as? UInt64) ?? 0 }
}

private extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }