import Foundation

enum Regex {
    static func matches(_ text: String, _ pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = text as NSString
        let out = re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        return out.map { ns.substring(with: $0.range) }
    }

    /// First match, with capture group 1 (or nil if the pattern has no group).
    static func firstGroup(_ text: String, _ pattern: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        if m.numberOfRanges > 1, m.range(at: 1).location != NSNotFound {
            return ns.substring(with: m.range(at: 1))
        }
        return ns.substring(with: m.range)
    }

    /// All capture-group-1 values for every match.
    static func allGroups(_ text: String, _ pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = text as NSString
        let out = re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        var groups: [String] = []
        for m in out where m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound {
            groups.append(ns.substring(with: m.range(at: 1)))
        }
        return groups
    }

    static func isMatch(_ text: String, _ pattern: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
        return re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: (text as NSString).length)) != nil
    }
}
