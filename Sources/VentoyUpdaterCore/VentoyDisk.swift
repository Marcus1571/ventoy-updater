import Foundation

/// Finds mounted Ventoy data volumes: a volume whose whole disk carries Ventoy's
/// 32 MiB VTOYEFI marker partition (named on GPT; unnamed type 0xEF on MBR).
public enum VentoyDisk {
    public static func discover() -> [VentoyVolume] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeAvailableCapacityKey]
        guard let volumes = fm.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: []) else { return [] }

        var wholeDiskCache: [String: Bool] = [:]   // wholeDisk id -> carries VTOYEFI
        var found: [VentoyVolume] = []
        for url in volumes {
            guard url.path != "/" else { continue }
            // Skip macOS system/hidden mounts; a USB stick never lives there.
            guard !url.path.hasPrefix("/System/"), !url.path.hasPrefix("/private/") else { continue }
            let name = (try? url.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? url.lastPathComponent
            if name.uppercased() == "VTOYEFI" { continue }   // the tiny marker partition itself
            guard let whole = wholeDisk(of: url.path) else { continue }
            let isVentoy = wholeDiskCache[whole] ?? hasVentoyEFI(wholeDisk: whole)
            wholeDiskCache[whole] = isVentoy
            guard isVentoy else { continue }
            let free = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey]))?
                .volumeAvailableCapacity ?? 0
            found.append(VentoyVolume(url: url, name: name, freeBytes: Int64(free)))
        }
        Log.info("Ventoy discovery: \(found.count) data volume(s): \(found.map { "\($0.name) (\($0.freeBytes / 1024 / 1024) MB free)" }.joined(separator: ", "))")
        return found
    }

    /// All top-level .iso files on a volume, alphabetically by file name
    /// (case-insensitive), so the GUI list and CLI indices are stable and scannable.
    public static func isoFiles(in volume: URL) -> [(url: URL, size: Int64)] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: volume, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return [] }
        var out: [(url: URL, size: Int64)] = []
        for item in items {
            let values = try? item.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            guard item.pathExtension.lowercased() == "iso" else { continue }
            guard !item.lastPathComponent.hasPrefix("._") else { continue }   // AppleDouble sidecars on exFAT
            out.append((item, Int64(values?.fileSize ?? 0)))
        }
        return out.sorted { $0.url.lastPathComponent.lowercased() < $1.url.lastPathComponent.lowercased() }
    }

    /// Deletes a top-level ISO from a Ventoy volume. Guarded: only a file that a
    /// fresh listing on a freshly discovered Ventoy volume shows may go, so a stray
    /// path can never reach removeItem. Also removes the AppleDouble `._<name>`
    /// sidecar exFAT leaves behind, best effort.
    public static func deleteISO(at url: URL) throws {
        let name = url.lastPathComponent
        guard name.lowercased().hasSuffix(".iso") else { throw DeleteError.notAnISO(name) }
        let volumeURL = url.deletingLastPathComponent()
        guard discover().contains(where: { $0.url.path == volumeURL.path }) else {
            throw DeleteError.notOnVentoyVolume(name)
        }
        guard isoFiles(in: volumeURL).contains(where: { $0.url.path == url.path }) else {
            throw DeleteError.notListed(name)
        }
        try FileManager.default.removeItem(at: url)
        let sidecar = volumeURL.appendingPathComponent("._" + name)
        if FileManager.default.fileExists(atPath: sidecar.path) {
            try? FileManager.default.removeItem(at: sidecar)
        }
        Log.info("Deleted ISO: \(name)")
    }

    // MARK: - diskutil plumbing

    static func wholeDisk(of volumePath: String) -> String? {
        let xml = run("/usr/sbin/diskutil", ["info", "-plist", volumePath])
        guard let dict = plistDict(xml) else { return nil }
        return dict["ParentWholeDisk"] as? String
    }

    static func hasVentoyEFI(wholeDisk: String) -> Bool {
        let xml = run("/usr/sbin/diskutil", ["list", "-plist", wholeDisk])
        guard let root = plistDict(xml),
              let disks = root["AllDisksAndPartitions"] as? [[String: Any]] else { return false }
        let partitions = disks.first { ($0["DeviceIdentifier"] as? String) == wholeDisk }?["Partitions"] as? [[String: Any]] ?? []
        return partitions.contains(where: isVentoyEFI)
    }

    /// GPT installs name the partition VTOYEFI; MBR installs leave it unnamed with
    /// type 0xEF and no file system macOS recognizes, so match type + exact size.
    static func isVentoyEFI(_ p: [String: Any]) -> Bool {
        let name = (p["VolumeName"] as? String) ?? (p["PartitionName"] as? String) ?? ""
        if name.uppercased().contains("VTOYEFI") { return true }
        let content = (p["Content"] as? String) ?? ""
        return (p["Size"] as? Int) == 32 * 1024 * 1024 && (content == "0xEF" || content == "EFI")
    }

    static func plistDict(_ xml: String) -> [String: Any]? {
        guard let data = xml.data(using: .utf8) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any]
    }

    static func run(_ launchPath: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            Log.error("Could not run \(launchPath): \(error)")
            return ""
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

public enum DeleteError: LocalizedError {
    case notAnISO(String)
    case notOnVentoyVolume(String)
    case notListed(String)

    public var errorDescription: String? {
        switch self {
        case .notAnISO(let name):
            return "Refusing to delete '\(name)': not an ISO file"
        case .notOnVentoyVolume(let name):
            return "Refusing to delete '\(name)': it is not on a discovered Ventoy volume"
        case .notListed(let name):
            return "Refusing to delete '\(name)': it is not a top-level ISO on the volume (anymore?)"
        }
    }
}
