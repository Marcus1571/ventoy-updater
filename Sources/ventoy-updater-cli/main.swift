import Foundation
import VentoyUpdaterCore

// CLI companion: same engine as the GUI, for scripting and quick inspection.
//   ventoy-updater-cli list
//   ventoy-updater-cli check
//   ventoy-updater-cli download <index> [--replace]

let args = Array(CommandLine.arguments.dropFirst())
let catalog = DistroCatalog()

func usage() -> Never {
    print("""
    ventoy-updater-cli

    Usage:
      list                        Parse every ISO on the Ventoy volume
      check                       Also ask each catalog rule for a newer release
      download <index> [--replace]
                                  Download the newer ISO onto the Ventoy volume;
                                  --replace swaps it in once verified
    """)
    exit(2)
}

func pickVolume() -> VentoyVolume? {
    let volumes = VentoyDisk.discover()
    guard !volumes.isEmpty else {
        print("No Ventoy volume found (is the stick mounted?)")
        return nil
    }
    if volumes.count > 1 {
        print("Multiple Ventoy volumes found; using '\(volumes[0].name)'")
    }
    return volumes[0]
}

func rows(volume: VentoyVolume) -> [ParsedISO] {
    VentoyDisk.isoFiles(in: volume.url).map { file in
        ISOParser.parse(fileName: file.url.lastPathComponent, sizeBytes: file.size,
                        fileURL: file.url, catalog: catalog)
    }
}

func humanSize(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

guard !args.isEmpty else { usage() }
let sem = DispatchSemaphore(value: 0)

switch args[0] {
case "list":
    guard let volume = pickVolume() else { exit(1) }
    let all = rows(volume: volume)
    print("Volume: \(volume.name), \(humanSize(volume.freeBytes)) free")
    print("\(all.count) ISO(s):")
    for (i, iso) in all.enumerated() {
        let os = iso.osName.isEmpty ? iso.rawName : iso.displayName
        print("[\(i)] \(os) | v\(iso.version.isEmpty ? "?" : iso.version) | \(iso.arch.isEmpty ? "arch?" : iso.arch) | \(iso.variant.isEmpty ? "-" : iso.variant) | \(humanSize(iso.sizeBytes)) | \(iso.fileName)")
    }
    exit(0)

case "check":
    guard let volume = pickVolume() else { exit(1) }
    let all = rows(volume: volume)
    print("Volume: \(volume.name), \(humanSize(volume.freeBytes)) free — \(all.count) ISO(s)")
    Task {
        for (i, iso) in all.enumerated() {
            let rule = catalog.rule(for: iso.fileName)
            guard let rule else {
                print("[\(i)] \(iso.displayName): unrecognized — no update source")
                continue
            }
            guard rule.check != nil else {
                print("[\(i)] \(iso.displayName) v\(iso.version): no update source yet")
                continue
            }
            do {
                if let candidate = try await UpdateChecker.latest(for: iso, rule: rule) {
                    if VersionCompare.isNewer(candidate.version, iso.version) {
                        print("[\(i)] \(iso.displayName) v\(iso.version) → UPDATE AVAILABLE: v\(candidate.version) (\(candidate.fileName))")
                    } else {
                        print("[\(i)] \(iso.displayName) v\(iso.version): up to date")
                    }
                } else {
                    print("[\(i)] \(iso.displayName) v\(iso.version): no matching release at source")
                }
            } catch {
                print("[\(i)] \(iso.displayName): check failed — \(error.localizedDescription)")
            }
        }
        sem.signal()
    }
    sem.wait()
    exit(0)

case "download":
    guard args.count >= 2, let index = Int(args[1]) else { usage() }
    let replace = args.contains("--replace")
    guard let volume = pickVolume() else { exit(1) }
    let all = rows(volume: volume)
    guard all.indices.contains(index) else {
        print("No ISO at index \(index) (run `list` to see indices)")
        exit(1)
    }
    let iso = all[index]
    guard let rule = catalog.rule(for: iso.fileName), rule.check != nil else {
        print("\(iso.displayName): no update source")
        exit(1)
    }
    Task {
        do {
            guard let candidate = try await UpdateChecker.latest(for: iso, rule: rule),
                  VersionCompare.isNewer(candidate.version, iso.version) else {
                print("\(iso.displayName) v\(iso.version): already up to date")
                sem.signal()
                return
            }
            print("Downloading \(candidate.fileName) (v\(candidate.version), \(candidate.sizeBytes.map(humanSize) ?? "unknown size"))…")
            let temp = try await Downloader.download(candidate: candidate, volume: volume) { written, expected in
                if let expected {
                    FileHandle.standardError.write(Data("\(humanSize(written)) / \(humanSize(expected))\r".utf8))
                } else {
                    FileHandle.standardError.write(Data("\(humanSize(written))\r".utf8))
                }
            }
            print("\nDownloaded and verified: \(candidate.fileName)")
            if replace {
                try Downloader.replace(oldURL: iso.fileURL, downloadedTemp: temp)
                print("Replaced \(iso.fileName) → \(candidate.fileName)")
            } else {
                try Downloader.keepBoth(oldURL: iso.fileURL, downloadedTemp: temp)
                print("Kept both: \(iso.fileName) + \(candidate.fileName)")
            }
        } catch {
            FileHandle.standardError.write(Data("\n\(error.localizedDescription)\n".utf8))
            exit(1)
        }
        sem.signal()
    }
    sem.wait()
    exit(0)

default:
    usage()
}
