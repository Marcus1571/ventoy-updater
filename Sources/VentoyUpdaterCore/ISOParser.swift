import Foundation

/// Parses ISO file names into OS name / version / arch / variant using the catalog.
public enum ISOParser {
    /// Generic fallbacks when a rule (or its named pattern) does not produce a value.
    static let genericVersion = #"(\d+(?:\.\d+)+(?:\.\d+)*)"#
    // Token boundaries are any non-alphanumeric char: `\b` treats `_` as a word char,
    // which missed names like `Win11_25H2_English_x64` and `MX-25.2_Xfce_ahs_x64`.
    static let genericArch = #"(?<![A-Za-z0-9])(amd64|x86_64|x64v\d|x64|x86-64|64bit|aarch64|arm64|i386|i686|x86|x32v\d|x32|32bit)(?![A-Za-z0-9])"#
    static let genericVariant = #"(?<![A-Za-z0-9])(desktop|server|netinst|dvd|netinstall|live|installer|minimal|standard|extended|workstation|everything|virt|cinnamon|mate|xfce|kde|plasma|budgie|cosmic)(?![A-Za-z0-9])"#

    /// Known arch tokens -> normalized arch.
    static let archMap: [String: String] = [
        "amd64": "x86_64", "x86_64": "x86_64", "x64": "x86_64", "x64v1": "x86_64", "x64v2": "x86_64", "x64v3": "x86_64", "64bit": "x86_64",
        "x86-64": "x86_64", "x86": "i386", "i386": "i386", "i686": "i386", "32bit": "i386", "x32": "i386", "x32v1": "i386",
        "aarch64": "aarch64", "arm64": "aarch64",
    ]

    public static func parse(fileName: String, sizeBytes: Int64, fileURL: URL, catalog: DistroCatalog) -> ParsedISO {
        let stem = (fileName as NSString).deletingPathExtension
        let rule = catalog.rule(for: fileName)

        let version = extractVersion(stem: stem, rule: rule)
        let arch = extractArch(stem: stem)
        let variant = extractVariant(stem: stem, rule: rule)

        if let rule {
            return ParsedISO(
                id: fileURL.path,
                fileName: fileName,
                fileURL: fileURL,
                sizeBytes: sizeBytes,
                osName: rule.name,
                distroID: rule.id,
                version: version,
                arch: arch,
                variant: variant,
                rawName: stem
            )
        }
        return ParsedISO(
            id: fileURL.path,
            fileName: fileName,
            fileURL: fileURL,
            sizeBytes: sizeBytes,
            osName: "",
            distroID: "",
            version: version,
            arch: arch,
            variant: variant,
            rawName: stem
        )
    }

    static func extractVersion(stem: String, rule: DistroRule?) -> String {
        if let pattern = rule?.versionPattern, let v = Regex.firstGroup(stem, pattern) {
            return v
        }
        if let v = Regex.firstGroup(stem, genericVersion) {
            return v
        }
        return ""
    }

    static func extractArch(stem: String) -> String {
        if let token = Regex.firstGroup(stem, genericArch), let norm = archMap[token.lowercased()] {
            return norm
        }
        return ""
    }

    static func extractVariant(stem: String, rule: DistroRule?) -> String {
        if let pattern = rule?.variantPattern, let v = Regex.firstGroup(stem, pattern) {
            return v.lowercased()
        }
        return Regex.firstGroup(stem, genericVariant)?.lowercased() ?? ""
    }
}
