import Foundation

/// How to find the latest release for one distro.
public struct CheckRule: Decodable, Hashable {
    public enum Kind: String, Decodable {
        case listing          // HTML directory listing, optionally two-stage (version dirs)
        case fedoraReleases   // https://getfedora.org/releases.json
        case tailsLatest      // https://tails.net/install/v2/Tails/amd64/stable/latest.json
        case sourceforgeRss   // https://sourceforge.net/projects/<p>/rss?path=/<dir>
        case microsoftIso     // https://www.microsoft.com/en-us/software-download/windows11
        case githubReleases   // https://api.github.com/repos/<o>/<r>/releases/latest
    }

    public let kind: Kind
    /// Base URL. "{arch}" is substituted with the parsed ISO arch.
    public let url: String
    /// Optional stage 1: regex (group 1 = version) over hrefs in `url`; the
    /// stage-2 URL is `url + <best href>`. Used for Ubuntu and Linux Mint.
    public let versionDirPattern: String?
    /// Restrict stage-1 version dirs, e.g. "LTS" keeps only dirs ending in LTS.
    public let versionDirFilter: String?
    /// Regex the final-stage hrefs must match to count as ISO candidates.
    public let isoPattern: String
    /// If true, only hrefs whose arch matches the parsed ISO arch are candidates.
    public let archFilter: Bool
    /// Optional per-arch directory tokens for "{arch}" URL substitution when a
    /// site spells them differently than the default map (e.g. Alpine uses "x86_64").
    public let archDirTokens: [String: String]?
    /// Preferred variants in order (Fedora JSON checker only).
    public let variantPreference: [String]?
    /// Listing only: parsed variant -> alternate base URL (same "{arch}" rules),
    /// for sites that keep variants in separate directories (Debian iso-dvd/).
    public let variantUrls: [String: String]?
    /// Listing only: parsed arch -> alternate base URL (wins over variantUrls), for
    /// sites that host some arches elsewhere (Ubuntu arm64 on cdimage.ubuntu.com).
    /// A "{dir}" in any base URL marks where the stage-1 version dir goes when it is
    /// not the last path segment (".../releases/{dir}release/").
    public let archUrls: [String: String]?
}

/// One distro rule: how ISO file names for it are parsed, and how to check updates.
public struct DistroRule: Decodable, Hashable {
    public let id: String
    public let name: String
    /// Any of these substrings (case-insensitive) in the file name selects this rule.
    public let match: [String]
    /// None of these substrings may appear (e.g. "edubuntu" must not match the ubuntu rule).
    public let notMatch: [String]?
    /// Named regex for the version, group 1 captured. Falls back to the generic pattern.
    public let versionPattern: String?
    /// Named regex for the variant. Falls back to the generic pattern.
    public let variantPattern: String?
    /// Extensions of NON-ISO files this rule may update-check (e.g. ["img"] for
    /// Tails' .img images). Without it, a non-ISO file matching this rule is only
    /// parsed and displayed, never checked — no Ubuntu ISO offer for a PDF.
    public let plainFileExts: [String]?
    public let check: CheckRule?

    /// Whether a plain (non-ISO) file with this name may be update-checked by
    /// this rule: the rule must explicitly allow the file's extension.
    public func checks(plainFileNamed fileName: String) -> Bool {
        let ext = (fileName as NSString).pathExtension.lowercased()
        guard !ext.isEmpty else { return false }
        return plainFileExts?.contains(ext) ?? false
    }
}

public final class DistroCatalog {
    public let rules: [DistroRule]

    /// Loads the embedded catalog, overlaid by a user file if present
    /// (~/Library/Application Support/ventoy-updater/catalog.json).
    public convenience init() {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ventoy-updater/catalog.json")
        self.init(embedded: Self.embeddedCatalogURL(), userFile: support)
    }

    /// Not `Bundle.module`: its accessor traps when the SwiftPM resource bundle is
    /// missing, and SwiftPM looks for it at the .app root, where codesign forbids it.
    /// The .app ships Catalog.json in Contents/Resources (make-bundle.sh); dev builds
    /// find the SwiftPM bundle next to the executable.
    static func embeddedCatalogURL() -> URL? {
        if let url = Bundle.main.url(forResource: "Catalog", withExtension: "json") { return url }
        let exeDir = Bundle.main.executableURL?.deletingLastPathComponent()
        let spm = exeDir?.appendingPathComponent("ventoy-updater_VentoyUpdaterCore.bundle")
        let url = spm.flatMap(Bundle.init(url:))?.url(forResource: "Catalog", withExtension: "json")
        if url == nil { Log.error("Embedded Catalog.json not found (main bundle: \(Bundle.main.bundlePath))") }
        return url
    }

    /// Testable initializer: embedded resource URL + optional user override.
    public init(embedded: URL?, userFile: URL?) {
        var data = Data()
        if let embedded, let d = try? Data(contentsOf: embedded) {
            data = d
        }
        if let userFile, let d = try? Data(contentsOf: userFile) {
            // User file replaces the catalog wholesale; it is a full copy they can edit.
            data = d
            Log.info("Using user catalog override: \(userFile.path)")
        }
        let rules: [DistroRule]
        if let decoded = try? JSONDecoder().decode([DistroRule].self, from: data) {
            rules = decoded
        } else {
            rules = []
            Log.error("Catalog could not be decoded; ISO parsing falls back to generic")
        }
        self.rules = rules
    }

    /// The first rule whose match token appears in the file name (case-insensitive),
    /// respecting its exclusion list.
    public func rule(for fileName: String) -> DistroRule? {
        let lower = fileName.lowercased()
        return rules.first { rule in
            let excluded = rule.notMatch?.contains { lower.contains($0.lowercased()) } ?? false
            return !excluded && rule.match.contains { lower.contains($0.lowercased()) }
        }
    }
}
