import Foundation

public enum RebindScorer {
    public struct Weights {
        public var segment: Double = 0.35
        public var extHistKL: Double = 0.25
        public var sizeQuantiles: Double = 0.20
        public var mtimeCorr: Double = 0.10
        public var nameHint: Double = 0.10
        public init() {}
    }

    public struct Breakdown: Equatable {
        public let segmentsMatched: String
        public let extSimilarity: Double
        public let sizeQuantiles: Double
        public let hourCorrelation: Double
        public let nameHint: Bool
        public let total: Double
    }

    public static func score(remote: DirSignature, local: DirSignature, pinNameHint: String?, weights: Weights = Weights()) -> Double {
        _ = compute(remote: remote, local: local, pinNameHint: pinNameHint, weights: weights)
        // Maintain existing API for callers not needing breakdown
        return compute(remote: remote, local: local, pinNameHint: pinNameHint, weights: weights).total
    }

    public static func compute(remote: DirSignature, local: DirSignature, pinNameHint: String?, weights: Weights = Weights()) -> Breakdown {
        let (s1, segTxt) = segmentMatch(remote.segHashes, local.segHashes)
        let s2 = 1.0 - klDivergence(p: remote.extHist, q: local.extHist)
        let s3 = quantileMatch(remote.sizeQuantiles, local.sizeQuantiles)
        let s4 = correlation(remote.mtimeBuckets, local.mtimeBuckets)
        let nameApplied = nameHintApplied(pinNameHint, localSegments: local.segHashes)
        let s5 = nameApplied ? 0.5 : 0.0

        let total = max(0.0,
                        min(1.0,
                            weights.segment * s1 +
                            weights.extHistKL * s2 +
                            weights.sizeQuantiles * s3 +
                            weights.mtimeCorr * s4 +
                            weights.nameHint * s5))
        return Breakdown(segmentsMatched: segTxt,
                         extSimilarity: s2,
                         sizeQuantiles: s3,
                         hourCorrelation: s4,
                         nameHint: nameApplied,
                         total: total)
    }

    private static func segmentMatch(_ a: [Data], _ b: [Data]) -> (Double, String) {
        guard !a.isEmpty && !b.isEmpty else { return (0, "0/0") }
        let setA = Set(a)
        let setB = Set(b)
        let interCount = setA.intersection(setB).count
        let denom = max(setA.count, setB.count)
        let score = Double(interCount) / Double(denom)
        return (score, "\(interCount)/\(denom)")
    }

    private static func klDivergence(p: [UInt8], q: [UInt8]) -> Double {
        // Smooth both distributions and compute KL(p||q), normalized
        func toProb(_ bins: [UInt8]) -> [Double] {
            let eps = 1e-6
            let sum = max(Double(bins.reduce(0, { $0 + Int($1) })), eps)
            return bins.map { (Double($0) + eps) / (sum + eps * Double(bins.count)) }
        }
        let P = toProb(p)
        let Q = toProb(q)
        var kl = 0.0
        for i in 0..<min(P.count, Q.count) { kl += P[i] * log(P[i] / Q[i]) }
        // Normalize to 0..1 via heuristic cap
        return min(1.0, kl)
    }

    private static func quantileMatch(_ a: (UInt32,UInt32,UInt32), _ b: (UInt32,UInt32,UInt32)) -> Double {
        func rel(_ x: UInt32, _ y: UInt32) -> Double {
            let maxv = max(Double(max(x,y)), 1)
            return 1.0 - (abs(Double(x) - Double(y)) / maxv)
        }
        return (rel(a.0, b.0) + rel(a.1, b.1) + rel(a.2, b.2)) / 3.0
    }

    private static func correlation(_ a: [UInt8], _ b: [UInt8]) -> Double {
        let n = min(a.count, b.count)
        guard n > 1 else { return 0 }
        let A = a.prefix(n).map { Double($0) }
        let B = b.prefix(n).map { Double($0) }
        let meanA = A.reduce(0,+)/Double(n)
        let meanB = B.reduce(0,+)/Double(n)
        let num = zip(A,B).reduce(0) { $0 + (($1.0 - meanA) * ($1.1 - meanB)) }
        let denA = sqrt(A.reduce(0) { $0 + pow($1 - meanA, 2) })
        let denB = sqrt(B.reduce(0) { $0 + pow($1 - meanB, 2) })
        let den = denA * denB
        guard den > 0 else { return 0 }
        return max(0.0, min(1.0, (num/den + 1)/2)) // map [-1,1] to [0,1]
    }

    private static func nameHintApplied(_ hint: String?, localSegments: [Data]) -> Bool {
        guard let hint = hint?.lowercased(), !hint.isEmpty else { return false }
        // v0.1 heuristic: treat any non-empty hint as applied; caller controls enabling via weights
        return true
    }
}