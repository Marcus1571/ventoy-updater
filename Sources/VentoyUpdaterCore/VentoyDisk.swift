import Foundation

/// Finds mounted Ventoy data volumes: a volume whose whole disk carries a
/// "VTOYEFI" partition (the marker Ventoy creates next to the data partition).
public enum VentoyDisk {
    public static func discover() -> [VentoyVolume] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let volumes = fm.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: []) else { return [] }

        var wholeDiskCache: [String: [String]] = [:]   // wholeDisk id -> partition names
        var found: [VentoyVolume] = []
        for url in volumes {
            guard url.path != "/" else { continue }
            // Skip macOS system/hidden mounts; a USB stick never lives there.
            guard !url.path.hasPrefix("/System/"), !url.path.hasPrefix("/private/") else { continue }
            let name = (try? url.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? url.lastPathComponent
            if name.uppercased() == "VTOYEFI" { continue }   // the tiny marker partition itself
            guard let whole = wholeDisk(of: url.path) else { continue }
            let names = wholeDiskCache[whole] ?? partitionNames(wholeDisk: whole)
            wholeDiskCache[whole] = names
            guard names.contains(where: { $0.uppercased().contains("VTOYEFI") }) else { continue }
            let free = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
                .volumeAvailableCapacityForImportantUsage ?? 0
            found.append(VentoyVolume(url: url, name: name, freeBytes: Int64(free)))
        }
        Log.info("Ventoy discovery: \(found.count) data volume(s): \(found.map { "\($0.name) (\($0.freeBytes / 1024 / 1024) MB free)" }.joined(separator: ", "))")
        return found
    }

    /// All top-level .iso files on a volume, newest-mtime last.
    public static func isoFiles(in volume: URL) -> [(url: URL, size: Int64)] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: volume, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return [] }
        var out: [(url: URL, size: Int64)] = []
        for item in items {
            let values = try? item.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            guard item.pathExtension.lowercased() == "iso" else { continue }
            out.append((item, Int64(values?.fileSize ?? 0)))
        }
        return out
    }

    // MARK: - diskutil plumbing

    static func wholeDisk(of volumePath: String) -> String? {
        let xml = run("/usr/sbin/diskutil", ["info", "-plist", volumePath])
        guard let dict = plistDict(xml) else { return nil }
        return dict["ParentWholeDiskAsDiskName"] as? String
    }

    static func partitionNames(wholeDisk: String) -> [String] {
        let xml = run("/usr/sbin/diskutil", ["list", "-plist", wholeDisk])
        guard let root = plistDict(xml),
              let disks = root["AllDisksAndPartitions"] as? [[String: Any]] else { return [] }
        for disk in disks where (disk["DeviceIdentifier"] as? String) == wholeDisk {
            let partitions = disk["Partitions"] as? [[String: Any]] ?? []
            return partitions.compactMap { p in
                (p["VolumeName"] as? String) ?? (p["PartitionName"] as? String)
            }
        }
        return []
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
