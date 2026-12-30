import Foundation

/// Windows ISOs via Microsoft's software-download connector, the API behind
/// microsoft.com/software-download (the flow Fido/Rufus drive; verified 2026-12-03).
///
/// - Check: one plain GET of the public download page → current version ("Version 26H2")
///   and product edition id. Never touches the guarded API, so checks can't get blocked.
/// - Download: `link(for:)` runs the anti-bot handshake (vlscppe tags + ov-df mdt.js
///   reply), looks up the language SKU and returns a signed link valid ~24 h.
public struct MicrosoftISORequest: Hashable {
    let editionId: String
    let language: String   // file-name token: English, EnglishInternational, German, …
    let archType: Int      // connector DownloadType: 0 x86, 1 x64, 2 arm64
}

enum MicrosoftISO {
    static let orgId = "y6jn8c31"
    static let profileId = "606624d44113"
    static let instanceId = "560dc9f3-1aa5-4a2f-b63c-9e18f8d0e175"
    // Microsoft serves the ISO page only to non-Windows browsers; a real Safari UA it is.
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    static let referer = "https://www.microsoft.com/software-download/windows11"
    static let connector = "https://www.microsoft.com/software-download-connector/api/"

    static func check(_ parsed: ParsedISO, _ check: CheckRule) async throws -> UpdateCandidate? {
        let page = check.archUrls?[parsed.arch] ?? check.url
        let html = try await get(page)
        let versions = Regex.allGroups(html, #"Version ([0-9]{2}H[0-9])"#)
        guard let version = versions.max(by: { VersionCompare.compare($0, $1) == .orderedAscending }),
              let edition = Regex.firstGroup(html, #"<option value="([0-9]+)""#) else {
            Log.info("Microsoft page \(page): no version or edition id found")
            return nil
        }
        // Old Microsoft names: Win11_25H2_English_x64_v2.iso, Win10_22H2_EnglishInternational_x64v1.iso
        let language = Regex.firstGroup(parsed.fileName, #"[0-9]{2}H[0-9]_([A-Za-z]+)_"#) ?? "English"
        let (archName, archType) = switch parsed.arch {
        case "aarch64": ("Arm64", 2)
        case "i386": ("x32", 0)
        default: ("x64", 1)
        }
        let prefix = Regex.firstGroup(parsed.fileName, #"^(Win1[01])"#) ?? "Windows"
        // Saved under Microsoft's own historical naming, so the next scan parses it again.
        let fileName = "\(prefix)_\(version)_\(language)_\(archName).iso"
        Log.info("Microsoft \(prefix): page version \(version), edition \(edition)")
        return UpdateCandidate(version: version, url: URL(string: page)!, fileName: fileName,
                               sizeBytes: nil, sha256: nil,
                               microsoft: MicrosoftISORequest(editionId: edition, language: language,
                                                              archType: archType))
    }

    /// The guarded part: a fresh session, the handshake, the SKU, then the signed link.
    static func link(for request: MicrosoftISORequest) async throws -> URL {
        let session = UUID().uuidString.lowercased()
        _ = try await get("https://vlscppe.microsoft.com/tags?org_id=\(orgId)&session_id=\(session)")
        let mdt = try await get("https://ov-df.microsoft.com/mdt.js?instanceId=\(instanceId)&PageId=si&session_id=\(session)")
        guard let w = Regex.firstGroup(mdt, #"[?&]w=([A-F0-9]+)"#),
              let rticks = Regex.firstGroup(mdt, #"rticks="\+?([0-9]+)"#) else {
            throw MicrosoftError.handshake
        }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        _ = try await get("https://ov-df.microsoft.com/?session_id=\(session)&CustomerId=\(instanceId)&PageId=si&w=\(w)&mdt=\(now)&rticks=\(rticks)")

        let skus = try await json(connector + "getskuinformationbyproductedition?profile=\(profileId)&productEditionId=\(request.editionId)&SKU=undefined&friendlyFileName=undefined&Locale=en-US&sessionID=\(session)")
        let wanted = normalized(request.language == "EnglishInternational" ? "English (United Kingdom)" : request.language)
        guard let list = skus["Skus"] as? [[String: Any]],
              let sku = list.first(where: { normalized(($0["Language"] as? String) ?? "") == wanted }),
              let skuId = sku["Id"] else {
            throw MicrosoftError.noLanguage(request.language)
        }

        let links = try await json(connector + "GetProductDownloadLinksBySku?profile=\(profileId)&productEditionId=undefined&SKU=\(skuId)&friendlyFileName=undefined&Locale=en-US&sessionID=\(session)",
                                   referer: referer)
        if let errors = links["Errors"] as? [[String: Any]], let first = errors.first {
            Log.error("Microsoft rejected the link request (session \(session)): \(first)")
            throw MicrosoftError.rejected((first["Value"] as? String) ?? "unknown error", session: session)
        }
        let options = links["ProductDownloadOptions"] as? [[String: Any]] ?? []
        guard let option = options.first(where: { ($0["DownloadType"] as? Int) == request.archType }),
              let uri = option["Uri"] as? String, let url = URL(string: uri) else {
            throw MicrosoftError.noLink
        }
        Log.info("Microsoft link for SKU \(skuId): \(url.lastPathComponent) (expires \(links["DownloadExpirationDatetime"] ?? "?"))")
        return url
    }

    static func normalized(_ s: String) -> String { s.lowercased().filter(\.isLetter) }

    static func get(_ url: String, referer: String? = nil) async throws -> String {
        var request = URLRequest(url: URL(string: url)!)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        let (data, response) = try await UpdateChecker.session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CheckError.httpStatus((response as? HTTPURLResponse)?.statusCode ?? -1)
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func json(_ url: String, referer: String? = nil) async throws -> [String: Any] {
        let text = try await get(url, referer: referer)
        guard let dict = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
            throw CheckError.badJSON(url)
        }
        return dict
    }
}

public enum MicrosoftError: LocalizedError {
    case handshake
    case noLanguage(String)
    case rejected(String, session: String)
    case noLink

    public var errorDescription: String? {
        switch self {
        case .handshake: return "Microsoft's download handshake changed (no w/rticks in mdt.js)"
        case .noLanguage(let l): return "Microsoft offers no \(l) ISO for this edition"
        case .rejected(let message, let session):
            return "Microsoft refused the download link (\(message)). This is usually a temporary block on your network (VPN, or too many requests); try again later. Session \(session)"
        case .noLink: return "Microsoft returned no ISO link for this architecture"
        }
    }
}
