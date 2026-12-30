import Foundation

/// A parsed ISO entry as shown in the GUI.
public struct ParsedISO: Identifiable, Hashable {
    public let id: String          // stable id: volume name + file name
    public let fileName: String    // full file name on disk, e.g. "ubuntu-24.04.3-desktop-amd64.iso"
    public let fileURL: URL
    public let sizeBytes: Int64
    public let osName: String      // pretty OS name, e.g. "Ubuntu"
    public let distroID: String    // catalog rule id, "" when unknown
    public let version: String     // parsed version, "" when unknown
    public let arch: String        // normalized arch: x86_64 / aarch64 / i386 / ""
    public let variant: String     // desktop / server / netinst / live / installer / "" when unknown
    public let rawName: String     // stem of the file, for the "unknown" fallback

    public init(id: String, fileName: String, fileURL: URL, sizeBytes: Int64,
                osName: String, distroID: String, version: String,
                arch: String, variant: String, rawName: String) {
        self.id = id
        self.fileName = fileName
        self.fileURL = fileURL
        self.sizeBytes = sizeBytes
        self.osName = osName
        self.distroID = distroID
        self.version = version
        self.arch = arch
        self.variant = variant
        self.rawName = rawName
    }

    /// A plain (non-ISO) file row: the raw name is the display, nothing parsed.
    public static func plainFile(url: URL, sizeBytes: Int64) -> ParsedISO {
        ParsedISO(id: url.path, fileName: url.lastPathComponent, fileURL: url,
                  sizeBytes: sizeBytes, osName: "", distroID: "", version: "",
                  arch: "", variant: "", rawName: url.lastPathComponent)
    }

    public var displayName: String {
        if osName.isEmpty { return rawName }
        if variant.isEmpty { return osName }
        // "xfce_ahs" → "Xfce AHS", "live-server" → "Live-Server", "dvd" → "DVD"
        let words = variant.split(separator: "_").map { w in
            ["dvd", "ahs", "kde"].contains(w) ? w.uppercased() : w.capitalized
        }
        return "\(osName) \(words.joined(separator: " "))"
    }
}

/// A newer release found by an update check.
public struct UpdateCandidate: Hashable {
    public let version: String
    public let url: URL
    public let fileName: String
    public let sizeBytes: Int64?   // nil when the source does not publish a size
    public let sha256: String?     // nil when the source does not publish a hash
    /// Windows: the signed link is fetched only at download time (see MicrosoftISO);
    /// `url` is then the public download page.
    var microsoft: MicrosoftISORequest? = nil
}

/// State of one row after an update check. `upToDate` carries the release it
/// matched — for version-less files (GitHub "latest") that is the only place
/// the stick file's version is known.
public enum UpdateState: Hashable {
    case unchecked
    case checking
    case upToDate(UpdateCandidate)
    case noMatchingRelease     // source reachable, but nothing with this arch/variant
    /// `lts`: the newest LTS release when `newest` is a newer non-LTS one (Ubuntu 26.10
    /// vs 26.04.1); offered as the secondary choice. Nil when there is no distinct LTS.
    case updateAvailable(UpdateCandidate, lts: UpdateCandidate?)
    case noUpdateSource        // parsed, but the catalog rule has no check
    case unknown               // no catalog rule matched
    case plainFile             // a non-ISO file (.img, .dmg, .torrent, …): listed + deletable, never checked
    case checkFailed(String)

    /// The newest release the check found, whether or not the stick already has it.
    public var newest: UpdateCandidate? {
        switch self {
        case .upToDate(let release), .updateAvailable(let release, _): return release
        default: return nil
        }
    }
}

/// One mounted Ventoy data volume.
public struct VentoyVolume: Hashable {
    public let url: URL
    public let name: String
    public let freeBytes: Int64
}
