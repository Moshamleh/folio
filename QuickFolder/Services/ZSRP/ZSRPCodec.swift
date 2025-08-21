import Foundation

// Shared CBOR wrapper codec for ZSRP payloads
// Encodes: {"nonce": <bytes>, "payload": <DirSignature map>}
public enum ZSRPCodec {
    public static func encodePayload(nonce: Data, sig: DirSignature) throws -> Data {
        // CBOR: encode sig with MiniCBOR, then wrap alongside nonce
        let mapData = try MiniCBOR.encode(sig)
        var wrapper: [String: Any] = [:]
        wrapper["nonce"] = nonce
        // Decode to generic map so we can nest in another CBOR map
        wrapper["payload"] = try MiniCBOR.decode(mapData)
        return try encodeWrapper(wrapper)
    }

    public static func decodePayload(_ data: Data) throws -> (nonce: Data, sig: DirSignature) {
        // Accept legacy PropertyList as well
        if let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil), let dict = obj as? [String: Any] {
            let nonce = dict["nonce"] as? Data ?? Data(count: 16)
            let v = dict["v"] as? Int ?? 1
            let seg = dict["seg"] as? [Data] ?? []
            let ext = dict["ext"] as? [UInt8] ?? Array(repeating: 0, count: 10)
            let sz = dict["szq"] as? [UInt32] ?? [0,0,0]
            let mt = dict["mtb"] as? [UInt8] ?? Array(repeating: 0, count: 24)
            let top = dict["top"] as? [Data] ?? []
            let vol = dict["vol"] as? UInt8 ?? 0
            let sig = DirSignature(v: v, segHashes: seg, extHist: ext, sizeQuantiles: (sz[safe:0] ?? 0, sz[safe:1] ?? 0, sz[safe:2] ?? 0), mtimeBuckets: mt, topKHashes: top, volHint: vol)
            return (nonce, sig)
        }
        let any = try MiniCBOR.decode(data)
        if let m = any as? [String: Any], let nonce = m["nonce"] as? Data, let payload = m["payload"] {
            let payloadData = try encodeAnyMap(payload)
            let sig = try MiniCBOR.decode(payloadData)
            return (nonce, sig)
        }
        // fallback: assume data itself is DirSignature CBOR and set zero nonce
        let sig = try MiniCBOR.decode(data)
        return (Data(count: 16), sig)
    }

    private static func encodeWrapper(_ map: [String: Any]) throws -> Data {
        var out = Data()
        try writeMap(&out, map)
        return out
    }

    private static func encodeAnyMap(_ any: Any) throws -> Data {
        if let d = any as? Data { return d }
        guard let map = any as? [String: Any] else { return Data() }
        var out = Data(); try writeMap(&out, map); return out
    }

    private static func writeMap(_ out: inout Data, _ map: [String: Any]) throws {
        var pairs: [(String, Any)] = []
        for (k, v) in map { pairs.append((k, v)) }
        // map header
        if pairs.count <= 23 { out.append(0xA0 | UInt8(pairs.count)) } else { out.append(0xB8); out.append(UInt8(pairs.count)) }
        for (k, v) in pairs {
            let kd = k.data(using: .utf8) ?? Data()
            if kd.count <= 23 { out.append(0x60 | UInt8(kd.count)) } else { out.append(0x78); out.append(UInt8(kd.count)) }
            out.append(kd)
            if let d = v as? Data {
                if d.count <= 23 { out.append(0x40 | UInt8(d.count)) } else if d.count <= 0xFF { out.append(0x58); out.append(UInt8(d.count)) } else if d.count <= 0xFFFF { out.append(0x59); var be = UInt16(d.count).bigEndian; out.append(Data(bytes: &be, count: 2)) } else { out.append(0x5A); var be = UInt32(d.count).bigEndian; out.append(Data(bytes: &be, count: 4)) }
                out.append(d)
            } else if let inner = v as? [String: Any] {
                try writeMap(&out, inner)
            } else if let ds = v as? [Data] {
                if ds.count <= 23 { out.append(0x80 | UInt8(ds.count)) } else { out.append(0x98); out.append(UInt8(ds.count)) }
                for b in ds {
                    if b.count <= 23 { out.append(0x40 | UInt8(b.count)) } else if b.count <= 0xFF { out.append(0x58); out.append(UInt8(b.count)) } else if b.count <= 0xFFFF { out.append(0x59); var be = UInt16(b.count).bigEndian; out.append(Data(bytes: &be, count: 2)) } else { out.append(0x5A); var be = UInt32(b.count).bigEndian; out.append(Data(bytes: &be, count: 4)) }
                    out.append(b)
                }
            } else if let u = v as? UInt64 {
                if u <= 23 { out.append(0x00 | UInt8(u)) }
                else if u <= 0xFF { out.append(0x18); out.append(UInt8(truncatingIfNeeded: u)) }
                else if u <= 0xFFFF { out.append(0x19); var be = UInt16(truncatingIfNeeded: u).bigEndian; out.append(Data(bytes: &be, count: 2)) }
                else { out.append(0x1A); var be = UInt32(truncatingIfNeeded: u).bigEndian; out.append(Data(bytes: &be, count: 4)) }
            } else if let us = v as? [UInt64] {
                if us.count <= 23 { out.append(0x80 | UInt8(us.count)) } else { out.append(0x98); out.append(UInt8(us.count)) }
                for u in us {
                    if u <= 23 { out.append(0x00 | UInt8(u)) }
                    else if u <= 0xFF { out.append(0x18); out.append(UInt8(truncatingIfNeeded: u)) }
                    else if u <= 0xFFFF { out.append(0x19); var be = UInt16(truncatingIfNeeded: u).bigEndian; out.append(Data(bytes: &be, count: 2)) }
                    else { out.append(0x1A); var be = UInt32(truncatingIfNeeded: u).bigEndian; out.append(Data(bytes: &be, count: 4)) }
                }
            } else {
                out.append(0xF6) // null
            }
        }
    }
}

private extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }