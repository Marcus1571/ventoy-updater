import Foundation

/// Checks a parsed ISO against its catalog rule for a newer release.
///
/// Source kinds (all verified live, 2026-12-03):
/// - `listing`: HTML directory listing; optional two-stage walk through version dirs.
/// - `fedoraReleases`: Fedora's releases.json (arch/variant/sha256/size per entry).
/// - `tailsLatest`: Tails' latest.json (version, iso url, size, sha256).
public enum UpdateChecker {
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        return URLSession(configuration: config)
    }()

    /// Arch token used for "{arch}" substitution, per normalized arch.
    /// A rule's archDirTokens overrides this (site-specific spelling).
    static let defaultArchDirTokens: [String: String] = [
        "x86_64": "amd64", "aarch64": "arm64", "i386": "i386",
    ]

    /// Filename tokens that indicate an arch, used when archFilter is on.
    static let archFilterTokens: [String: [String]] = [
        "x86_64": ["amd64", "x86_64", "x64"],
        "aarch64": ["arm64", "aarch64"],
        "i386": ["i386", "i686"],
    ]

    /// Returns the newest matching release (any track), or nil when nothing matches.
    /// The caller compares candidate vs parsed version.
    public static func latest(for parsed: ParsedISO, rule: DistroRule) async throws -> UpdateCandidate? {
        guard let check = rule.check else { return nil }
        Log.info("Checking \(parsed.fileName) via rule \(rule.id) kind \(check.kind.rawValue)")
        switch check.kind {
        case .listing:
            return try await checkListing(parsed, rule, check, ltsOnly: false)
        case .fedoraReleases:
            return try await checkFedora(parsed, check)
        case .tailsLatest:
            return try await checkTails(parsed, check)
        }
    }

    /// The full check for one ISO, shared by the app and the CLI. `rule.check` must be set.
    public static func state(for parsed: ParsedISO, rule: DistroRule) async throws -> UpdateState {
        guard let newest = try await latest(for: parsed, rule: rule) else { return .noMatchingRelease }
        guard VersionCompare.isNewer(newest.version, parsed.version) else { return .upToDate }
        // An LTS-track failure must not hide the main offer.
        var lts: UpdateCandidate?
        do { lts = try await latestLTS(for: parsed, rule: rule) } catch { Log.error("LTS check failed for \(parsed.fileName): \(error)") }
        if let l = lts, l.version == newest.version || !VersionCompare.isNewer(l.version, parsed.version) { lts = nil }
        return .updateAvailable(newest, lts: lts)
    }

    /// Newest release on the rule's LTS track (`versionDirFilter: "lts"`), same arch and
    /// variant; nil when the rule has no LTS track. Offered next to a newer non-LTS
    /// `latest` so the user can stay on LTS.
    public static func latestLTS(for parsed: ParsedISO, rule: DistroRule) async throws -> UpdateCandidate? {
        guard let check = rule.check, check.kind == .listing, check.versionDirFilter == "lts" else { return nil }
        return try await checkListing(parsed, rule, check, ltsOnly: true)
    }

    // MARK: - listing

    static func checkListing(_ parsed: ParsedISO, _ rule: DistroRule, _ check: CheckRule,
                             ltsOnly: Bool) async throws -> UpdateCandidate? {
        var base = check.archUrls?[parsed.arch] ?? check.variantUrls?[parsed.variant] ?? check.url
        if base.contains("{arch}") {
            let token = archDirToken(for: parsed.arch, rule: rule)
            guard !token.isEmpty else {
                Log.info("No arch token for parsed arch '\(parsed.arch)'; skipping")
                return nil
            }
            base = base.replacingOccurrences(of: "{arch}", with: token)
        }

        // Stage 1 (Ubuntu, Linux Mint): walk version directories newest first; the first
        // holding a matching ISO wins (cdimage keeps empty placeholders like 27.04/).
        if let dirPattern = check.versionDirPattern {
            let listing = base.components(separatedBy: "{dir}")[0]
            let text = try await fetchText(URL(string: listing)!)
            let dirs = hrefs(in: text).compactMap { href -> (String, String)? in
                // Match the raw href so patterns may anchor on the trailing "/".
                guard let v = Regex.firstGroup(href, dirPattern) else { return nil }
                if ltsOnly, let filter = check.versionDirFilter, !passesDirFilter(v, filter) { return nil }
                if isPrerelease(v) { return nil }
                return (v, href)
            }
            let sorted = dirs.sorted { VersionCompare.compare($0.0, $1.0) == .orderedDescending }
            // ponytail: tries the 3 newest dirs only; widen if a distro leaves more empty placeholders.
            for dir in sorted.prefix(3) {
                let stage2 = base.contains("{dir}") ? base.replacingOccurrences(of: "{dir}", with: dir.1) : join(base, dir.1)
                Log.info("Stage 1 → \(stage2)")
                if let found = try await listingCandidate(parsed, rule, check, base: stage2, stageVersion: dir.0) {
                    return found
                }
            }
            Log.info("No version directory at \(listing) holds a matching ISO")
            return nil
        }
        return try await listingCandidate(parsed, rule, check, base: base, stageVersion: "")
    }

    /// Stage 2: list ISO candidates at `base` and pick the highest version.
    static func listingCandidate(_ parsed: ParsedISO, _ rule: DistroRule, _ check: CheckRule,
                                 base: String, stageVersion: String) async throws -> UpdateCandidate? {
        let text: String
        do {
            text = try await fetchText(URL(string: base)!)
        } catch CheckError.httpStatus(404) where !stageVersion.isEmpty {
            return nil   // version dir without this sub-path; try the next one
        }
        let hrefs = hrefs(in: text).filter { !$0.hasPrefix("?") && !$0.hasPrefix("/") && !$0.hasSuffix("/") }
        var candidates = hrefs.filter { Regex.isMatch($0, check.isoPattern) }
        if check.archFilter {
            candidates = candidates.filter { hrefMatchesArch($0, parsed.arch) }
        }
        // Same variant only: never offer a desktop ISO as the update for a
        // live-server one, or netinst for DVD-1 (Replace would swap the image type).
        if !parsed.variant.isEmpty {
            candidates = candidates.filter { hrefMatchesVariant($0, parsed.variant) }
        }
        candidates = candidates.filter { !isPrerelease(version(of: $0, rule: rule)) }
        guard let bestHref = candidates.max(by: {
            VersionCompare.compare(version(of: $0, rule: rule), version(of: $1, rule: rule)) == .orderedAscending
        }) else {
            Log.info("No ISO candidate at \(base) (candidates before filters: \(hrefs.count))")
            return nil
        }
        let version = version(of: bestHref, rule: rule, fallback: stageVersion)
        guard !version.isEmpty else { return nil }
        let url = URL(string: bestHref.hasPrefix("http") ? bestHref : join(base, bestHref))!
        let fileName = bestHref.split(separator: "/").last.map(String.init) ?? bestHref
        let size = try? await contentLength(of: url)
        Log.info("Latest for \(rule.id): \(fileName) v\(version)")
        return UpdateCandidate(version: version, url: url, fileName: fileName,
                               sizeBytes: size, sha256: nil)
    }

    // MARK: - fedoraReleases

    static func checkFedora(_ parsed: ParsedISO, _ check: CheckRule) async throws -> UpdateCandidate? {
        let data = try await fetchData(URL(string: check.url)!)
        guard let entries = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            throw CheckError.badJSON(check.url)
        }
        let arch = parsed.arch.isEmpty ? "x86_64" : parsed.arch
        var pool = entries.filter { entry in
            guard let link = entry["link"] as? String, link.lowercased().hasSuffix(".iso") else { return false }
            guard (entry["arch"] as? String)?.lowercased() == arch.lowercased() else { return false }
            if let v = entry["version"] as? String, isPrerelease(v) { return false }
            return true
        }
        let variant = parsed.variant
        if !variant.isEmpty {
            let matching = pool.filter { (($0["variant"] as? String) ?? "").lowercased() == variant }
            if !matching.isEmpty { pool = matching }
        } else {
            for preferred in check.variantPreference ?? ["Workstation"] {
                let matching = pool.filter { (($0["variant"] as? String) ?? "").lowercased() == preferred.lowercased() }
                if !matching.isEmpty { pool = matching; break }
            }
        }
        guard let best = pool.max(by: {
            VersionCompare.compare(($0["version"] as? String) ?? "", ($1["version"] as? String) ?? "") == .orderedAscending
        }), let link = best["link"] as? String, let version = best["version"] as? String else {
            Log.info("No Fedora release matching arch \(arch) variant '\(parsed.variant)'")
            return nil
        }
        let size = (best["size"] as? String).flatMap { Int64($0) } ?? (best["size"] as? Int64)
        return UpdateCandidate(version: version, url: URL(string: link)!,
                               fileName: link.split(separator: "/").last.map(String.init) ?? link,
                               sizeBytes: size, sha256: best["sha256"] as? String)
    }

    // MARK: - tailsLatest

    static func checkTails(_ parsed: ParsedISO, _ check: CheckRule) async throws -> UpdateCandidate? {
        let data = try await fetchData(URL(string: check.url)!)
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let installations = root["installations"] as? [[String: Any]],
              let first = installations.first,
              let version = first["version"] as? String,
              let paths = first["installation-paths"] as? [[String: Any]] else {
            throw CheckError.badJSON(check.url)
        }
        for path in paths where (path["type"] as? String)?.lowercased() == "iso" {
            guard let files = path["target-files"] as? [[String: Any]], let file = files.first,
                  let urlString = file["url"] as? String else { continue }
            let size = (file["size"] as? Int).map(Int64.init)
            return UpdateCandidate(version: version, url: URL(string: urlString)!,
                                   fileName: urlString.split(separator: "/").last.map(String.init) ?? urlString,
                                   sizeBytes: size, sha256: file["sha256"] as? String)
        }
        Log.info("Tails latest.json has no iso target file")
        return nil
    }

    // MARK: - helpers

    static func fetchText(_ url: URL) async throws -> String {
        let data = try await fetchData(url)
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    static func fetchData(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            Log.error("HTTP \(code) at \(url)")
            throw CheckError.httpStatus(code)
        }
        return data
    }

    static func contentLength(of url: URL) async throws -> Int64? {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              let length = http.value(forHTTPHeaderField: "Content-Length") else { return nil }
        return Int64(length)
    }

    static func hrefs(in text: String) -> [String] {
        Regex.allGroups(text, "href=\"([^\"]+)\"")
    }

    static func archDirToken(for arch: String, rule: DistroRule) -> String {
        if let custom = rule.check?.archDirTokens?[arch] { return custom }
        return defaultArchDirTokens[arch] ?? ""
    }

    static func hrefMatchesArch(_ href: String, _ arch: String) -> Bool {
        guard let tokens = archFilterTokens[arch] else { return true }
        return tokens.contains { token in
            Regex.isMatch(href, "-\(token)-|-\(token)\\.iso$")
        }
    }

    static func hrefMatchesVariant(_ href: String, _ variant: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: variant)
        return Regex.isMatch(href, "(?<![A-Za-z0-9])\(escaped)(?![A-Za-z0-9])")
    }

    /// Ubuntu LTS filter: keep only "Y.04" releases with an even year (20.04, 22.04,
    /// 24.04, 26.04 — never 23.04/25.04 interims or the .10 Octobers).
    static func passesDirFilter(_ version: String, _ filter: String) -> Bool {
        guard filter == "lts" else { return true }
        let parts = version.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2 else { return false }
        return parts[0] % 2 == 0 && parts[1] == 4
    }

    static func isPrerelease(_ version: String) -> Bool {
        let v = version.lowercased()
        return v.contains("rc") || v.contains("beta") || v.contains("alpha") || v.contains("test")
    }

    static func version(of href: String, rule: DistroRule, fallback: String = "") -> String {
        if let pattern = rule.versionPattern, let v = Regex.firstGroup(href, pattern) { return v }
        if let v = Regex.firstGroup(href, ISOParser.genericVersion) { return v }
        return fallback
    }

    static func join(_ base: String, _ href: String) -> String {
        if href.hasPrefix("http") { return href }
        return base.hasSuffix("/") ? base + href : base + "/" + href
    }
}

public enum CheckError: LocalizedError {
    case httpStatus(Int)
    case badJSON(String)

    public var errorDescription: String? {
        switch self {
        case .httpStatus(let code): return "HTTP \(code) from the update source"
        case .badJSON(let url): return "Unexpected JSON at \(url)"
        }
    }
}
