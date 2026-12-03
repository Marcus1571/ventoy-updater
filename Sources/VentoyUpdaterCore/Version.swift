import Foundation

/// Numeric-aware version comparison: "2026.12" > "2026.3", "1.10" > "1.9",
/// "24.04.3" > "24.04". Non-numeric segments fall back to string comparison.
public enum VersionCompare {
    public static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let asg = a.split(separator: ".").map(String.init)
        let bsg = b.split(separator: ".").map(String.init)
        let n = max(asg.count, bsg.count)
        for i in 0..<n {
            let av = i < asg.count ? asg[i] : "0"
            let bv = i < bsg.count ? bsg[i] : "0"
            switch segmentCompare(av, bv) {
            case .orderedSame: continue
            case let other: return other
            }
        }
        return .orderedSame
    }

    public static func isNewer(_ candidate: String, _ current: String) -> Bool {
        guard !candidate.isEmpty, !current.isEmpty else { return false }
        return compare(candidate, current) == .orderedDescending
    }

    private static func segmentCompare(_ a: String, _ b: String) -> ComparisonResult {
        let an = Int(a), bn = Int(b)
        if let an, let bn {
            if an < bn { return .orderedAscending }
            if an > bn { return .orderedDescending }
            return .orderedSame
        }
        return a.compare(b, options: .numeric)
    }

    /// Pick the highest version from a list (used by the catalog walkers).
    public static func highest(_ versions: [String]) -> String? {
        versions.max { a, b in
            switch compare(a, b) {
            case .orderedAscending: return true
            default: return false
            }
        }
    }
}
