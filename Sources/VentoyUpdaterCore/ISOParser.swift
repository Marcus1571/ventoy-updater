import Foundation

/// Parses ISO file names into OS name / version / arch / variant using the catalog.
public enum ISOParser {
    /// Generic fallbacks when a rule (or its named pattern) does not produce a value.
    static let genericVersion = #"(\d+(?:\.\d+)+(?:\.\d+)*)"#
    static let genericArch = #"\b(amd64|x86_64|x64v2|x64|x86-64|aarch64|arm64|i386|i686|x86)\b"#
    static let genericVariant = #"\b(desktop|server|netinst|netinstall|live|installer|minimal|standard|extended|workstation|everything|virt|cinnamon|mate|xfce|kde|plasma|budgie|cosmic)\b"#

    /// Known arch tokens -> normalized arch.
    static let archMap: [String: String] = [
        "amd64": "x86_64", "x86_64": "x86_64", "x64": "x86_64", "x64v2": "x86_64",
        "x86-64": "x86_64", "x86": "i386", "i386": "i386", "i686": "i386",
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
