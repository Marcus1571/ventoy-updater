import Foundation
import VentoyUpdaterCore

// CLI companion: same engine as the GUI, for scripting and quick inspection.
//   ventoy-updater-cli list
//   ventoy-updater-cli check
//   ventoy-updater-cli download <index> [--lts] [--replace | --to <folder>]
//   ventoy-updater-cli delete <index> [--yes]

let args = Array(CommandLine.arguments.dropFirst())
let catalog = DistroCatalog()

func usage() -> Never {
    print("""
    ventoy-updater-cli

    Usage:
      list                        Parse every ISO on the Ventoy volume
      check                       Also ask each catalog rule for a newer release
      download <index> [--lts] [--replace | --to <folder>]
                                  Download the newer ISO onto the Ventoy volume;
                                  --replace swaps it in once verified;
                                  --to saves the newest release in <folder> instead,
                                  even when the one on the volume is up to date
      delete <index> [--yes]      Permanently remove an ISO from the Ventoy volume;
                                  refuses without --yes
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
    let catalogForPlain = catalog
    return VentoyDisk.allFiles(in: volume.url).map { file in
        let parsed = ISOParser.parse(fileName: file.url.lastPathComponent, sizeBytes: file.size,
                                     fileURL: file.url, catalog: catalogForPlain)
        let checkable = file.isISO || (catalogForPlain.rule(for: parsed.fileName)?.checks(plainFileNamed: parsed.fileName) ?? false)
        if !file.isISO && !checkable { return .plainFile(url: file.url, sizeBytes: file.size) }
        return parsed
    }
}

func isPlain(_ iso: ParsedISO) -> Bool {
    iso.osName.isEmpty && iso.rawName == iso.fileName
}

/// " v7.10" or "" — version-less rows (GitHub-latest files) print clean.
func versionLabel(_ iso: ParsedISO) -> String {
    iso.version.isEmpty ? "" : " v\(iso.version)"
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
    print("\(all.count) file(s):")
    for (i, iso) in all.enumerated() {
        if isPlain(iso) {
            print("[\(i)] \(iso.fileName) | file | \(humanSize(iso.sizeBytes))")
            continue
        }
        let os = iso.osName.isEmpty ? iso.rawName : iso.displayName
        print("[\(i)] \(os) | v\(iso.version.isEmpty ? "?" : iso.version) | \(iso.arch.isEmpty ? "arch?" : iso.arch) | \(iso.variant.isEmpty ? "-" : iso.variant) | \(humanSize(iso.sizeBytes)) | \(iso.fileName)")
    }
    exit(0)

case "check":
    guard let volume = pickVolume() else { exit(1) }
    let all = rows(volume: volume)
    print("Volume: \(volume.name), \(humanSize(volume.freeBytes)) free — \(all.count) file(s)")
    Task {
        for (i, iso) in all.enumerated() {
            if isPlain(iso) {
                print("[\(i)] \(iso.fileName): file — no update checks")
                continue
            }
            let rule = catalog.rule(for: iso.fileName)
            guard let rule else {
                print("[\(i)] \(iso.displayName): unrecognized — no update source")
                continue
            }
            guard rule.check != nil else {
                print("[\(i)] \(iso.displayName)\(versionLabel(iso)): no update source yet")
                continue
            }
            do {
                switch try await UpdateChecker.state(for: iso, rule: rule) {
                case .updateAvailable(let newest, let lts):
                    print("[\(i)] \(iso.displayName)\(versionLabel(iso)) → UPDATE AVAILABLE: v\(newest.version) (\(newest.fileName))")
                    if let lts { print("      or LTS: v\(lts.version) (\(lts.fileName)) — download \(i) --lts") }
                case .upToDate(let matched):
                    print("[\(i)] \(iso.displayName)\(versionLabel(iso)): up to date\(iso.version.isEmpty ? " (release v\(matched.version))" : "")")
                default:
                    print("[\(i)] \(iso.displayName)\(versionLabel(iso)): no matching release at source")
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
    let wantLTS = args.contains("--lts")
    var folder: URL?
    if let flag = args.firstIndex(of: "--to") {
        guard args.indices.contains(flag + 1), !replace else { usage() }
        folder = URL(fileURLWithPath: args[flag + 1], isDirectory: true)
    }
    let progress: Downloader.Progress = { written, expected in
        let total = expected.map { " / \(humanSize($0))" } ?? ""
        FileHandle.standardError.write(Data("\(humanSize(written))\(total)\r".utf8))
    }
    guard let volume = pickVolume() else { exit(1) }
    let all = rows(volume: volume)
    guard all.indices.contains(index) else {
        print("No ISO at index \(index) (run `list` to see indices)")
        exit(1)
    }
    let iso = all[index]
    let isPlain = isPlain(iso)
    guard !isPlain else {
        print("\(iso.fileName): a plain file — no update source")
        exit(1)
    }
    guard let rule = catalog.rule(for: iso.fileName), rule.check != nil else {
        print("\(iso.displayName): no update source")
        exit(1)
    }
    Task {
        do {
            let state = try await UpdateChecker.state(for: iso, rule: rule)
            if let folder {
                var release = state.newest
                if wantLTS {
                    if case .updateAvailable(_, let lts) = state { release = lts } else { release = nil }
                }
                guard let release else {
                    print("\(iso.displayName)\(versionLabel(iso)): no \(wantLTS ? "separate LTS offer" : "matching release at source")")
                    exit(1)
                }
                print("Downloading \(release.fileName) (v\(release.version), \(release.sizeBytes.map(humanSize) ?? "unknown size"))…")
                let saved = try await Downloader.save(candidate: release, to: folder, progress: progress)
                print("\nSaved \(saved.path)")
                sem.signal()
                return
            }
            guard case .updateAvailable(let newest, let lts) = state else {
                print("\(iso.displayName)\(versionLabel(iso)): no newer release")
                sem.signal()
                return
            }
            if wantLTS && lts == nil {
                print("\(iso.displayName): no separate LTS offer (newest v\(newest.version) is the one to get)")
                sem.signal()
                return
            }
            let candidate = wantLTS ? lts! : newest
            let sameName = candidate.fileName == iso.fileName
            if sameName && !replace {
                print("\(candidate.fileName) (v\(candidate.version)) carries the same file name as the ISO on the volume — use --replace to update it in place.")
                sem.signal()
                return
            }
            print("Downloading \(candidate.fileName) (v\(candidate.version), \(candidate.sizeBytes.map(humanSize) ?? "unknown size"))…")
            let temp = try await Downloader.download(candidate: candidate, volume: volume,
                                                     progress: progress, updating: iso.fileURL)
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

case "delete":
    guard args.count >= 2, let index = Int(args[1]) else { usage() }
    let assumeYes = args.contains("--yes")
    guard let volume = pickVolume() else { exit(1) }
    let all = rows(volume: volume)
    guard all.indices.contains(index) else {
        print("No ISO at index \(index) (run `list` to see indices)")
        exit(1)
    }
    let iso = all[index]
    guard assumeYes else {
        print("Would delete: \(iso.fileName) (\(humanSize(iso.sizeBytes))) from \(volume.name)")
        print("This permanently removes the file from the Ventoy volume.")
        print("Re-run with --yes to delete it.")
        exit(0)
    }
    do {
        try VentoyDisk.deleteFile(at: iso.fileURL)
        print("Deleted \(iso.fileName)")
    } catch {
        print("Delete failed: \(error.localizedDescription)")
        exit(1)
    }
    exit(0)

default:
    usage()
}
