import SwiftUI
import VentoyUpdaterCore

struct Row: Identifiable {
    let id = UUID()
    let parsed: ParsedISO
    var state: UpdateState
}

enum ReplaceChoice {
    case replace
    case keepBoth
}

@MainActor
final class AppModel: ObservableObject {
    @Published var entries: [Row] = []
    @Published var volumeName: String?
    @Published var freeBytes: Int64 = 0
    @Published var status = "Insert the Ventoy stick, then click Rescan."
    @Published var busy = false
    @Published var downloadProgress: (written: Int64, expected: Int64?)?

    var volumes: [VentoyVolume] = []

    // MARK: - scan

    func scan() async {
        busy = true
        status = "Scanning for Ventoy volumes…"
        let volumes = VentoyDisk.discover()
        defer { busy = false }
        self.volumes = volumes
        guard let volume = volumes.first else {
            volumeName = nil
            freeBytes = 0
            entries = []
            status = "No Ventoy volume found. Insert the stick and click Rescan."
            return
        }
        volumeName = volume.name
        freeBytes = volume.freeBytes
        let catalog = DistroCatalog()
        let files = VentoyDisk.allFiles(in: volume.url)
        entries = files.map { file in
            let parsed = ISOParser.parse(fileName: file.url.lastPathComponent, sizeBytes: file.size,
                                         fileURL: file.url, catalog: catalog)
            // Non-ISO files are checked only when their rule opts the extension in.
            let rule = catalog.rule(for: parsed.fileName)
            let checkable = file.isISO || (rule?.checks(plainFileNamed: parsed.fileName) ?? false)
            if !file.isISO && !checkable {
                return Row(parsed: .plainFile(url: file.url, sizeBytes: file.size), state: .plainFile)
            }
            return Row(parsed: parsed, state: checkable ? .unchecked : .plainFile)
        }
        status = "\(volume.name): \(entries.count) file(s), \(humanSize(volume.freeBytes)) free"
    }

    // MARK: - update check

    func checkAll() async {
        busy = true
        defer { busy = false }
        status = "Checking for newer releases…"
        let catalog = DistroCatalog()
        var updates = 0
        for index in entries.indices {
            let parsed = entries[index].parsed
            guard entries[index].state != .plainFile else { continue }   // non-ISO files are never checked
            guard let rule = catalog.rule(for: parsed.fileName) else {
                entries[index].state = .unknown
                continue
            }
            guard rule.check != nil else {
                entries[index].state = .noUpdateSource
                continue
            }
            entries[index].state = .checking
            do {
                let state = try await UpdateChecker.state(for: parsed, rule: rule)
                entries[index].state = state
                if case .updateAvailable = state { updates += 1 }
            } catch {
                entries[index].state = .checkFailed(error.localizedDescription)
            }
        }
        status = updates == 0 ? "All images are up to date."
            : "\(updates) update(s) available."
    }

    // MARK: - download + replace

    func download(_ row: Row, _ candidate: UpdateCandidate) async {
        guard let volume = volumes.first else { return }
        busy = true
        status = "Downloading \(candidate.fileName) onto the Ventoy volume…"
        defer { downloadProgress = nil; busy = false }
        do {
            let temp = try await Downloader.download(candidate: candidate, volume: volume,
                                                     progress: { written, expected in
                Task { @MainActor in
                    self.downloadProgress = (written, expected)
                }
            }, updating: row.parsed.fileURL)
            downloadProgress = nil
            let sameName = candidate.fileName == row.parsed.fileName
            if sameName {
                // Same-name updates (TryOmarchy.exe → a newer TryOmarchy.exe) can
                // only be replaced — "keep both" would need two files, one name.
                if Self.confirmSameNameReplace(old: row.parsed, candidate: candidate) {
                    try Downloader.replace(oldURL: row.parsed.fileURL, downloadedTemp: temp)
                    status = "Replaced \(row.parsed.fileName) with \(candidate.fileName)."
                } else {
                    try? FileManager.default.removeItem(at: temp)
                    status = "Cancelled — \(row.parsed.fileName) left as it was."
                }
            } else {
                let choice = Self.promptReplace(old: row.parsed.fileName, candidate: candidate)
                switch choice {
                case .replace:
                    try Downloader.replace(oldURL: row.parsed.fileURL, downloadedTemp: temp)
                    status = "Replaced \(row.parsed.fileName) with \(candidate.fileName)."
                case .keepBoth:
                    try Downloader.keepBoth(oldURL: row.parsed.fileURL, downloadedTemp: temp)
                    status = "Kept both: \(row.parsed.fileName) + \(candidate.fileName)."
                }
            }
            await scan()
            await checkAll()
        } catch {
            status = "Download failed: \(error.localizedDescription)"
        }
    }

    static func promptReplace(old oldName: String, candidate: UpdateCandidate) -> ReplaceChoice {
        let alert = NSAlert()
        alert.messageText = "Replace \(oldName)?"
        alert.informativeText = "\(candidate.fileName) (v\(candidate.version)) is downloaded on the Ventoy volume.\nReplace the old ISO, or keep both?"
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Keep both")
        let response = alert.runModal()
        return response == .alertFirstButtonReturn ? .replace : .keepBoth
    }

    /// Same-name updates (TryOmarchy.exe → a newer TryOmarchy.exe) can only be
    /// replaced — "keep both" would need two files with one name.
    static func confirmSameNameReplace(old: ParsedISO, candidate: UpdateCandidate) -> Bool {
        let size = ByteCountFormatter.string(fromByteCount: candidate.sizeBytes ?? old.sizeBytes, countStyle: .file)
        let alert = NSAlert()
        alert.messageText = "Replace \(old.fileName)?"
        alert.informativeText = "The newer release is v\(candidate.version) (\(size)) and carries the same file name,\nso it can only replace the one on the volume."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: - download to a folder

    /// Saves a release to a folder the user picks; the stick is not touched.
    func save(_ candidate: UpdateCandidate) async {
        guard let folder = Self.chooseFolder(for: candidate) else { return }
        busy = true
        status = "Downloading \(candidate.fileName) to \(folder.path)…"
        defer { downloadProgress = nil; busy = false }
        do {
            let saved = try await Downloader.save(candidate: candidate, to: folder) { written, expected in
                Task { @MainActor in
                    self.downloadProgress = (written, expected)
                }
            }
            status = "Saved \(saved.path)."
        } catch {
            status = "Download failed: \(error.localizedDescription)"
        }
    }

    static func chooseFolder(for candidate: UpdateCandidate) -> URL? {
        let size = candidate.sizeBytes.map { ", " + ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? ""
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.message = "Choose a folder for \(candidate.fileName) (v\(candidate.version)\(size))"
        panel.prompt = "Download"
        return panel.runModal() == .OK ? panel.url : nil
    }

    // MARK: - delete an ISO

    func delete(_ row: Row) async {
        guard !Self.confirmDelete(row.parsed) else { return }
        guard volumes.first != nil else { return }
        busy = true
        defer { busy = false }
        do {
            try VentoyDisk.deleteFile(at: row.parsed.fileURL)
            status = "Deleted \(row.parsed.fileName)."
            await scan()
        } catch {
            status = "Delete failed: \(error.localizedDescription)"
        }
    }

    static func confirmDelete(_ iso: ParsedISO) -> Bool {
        let size = ByteCountFormatter.string(fromByteCount: iso.sizeBytes, countStyle: .file)
        let alert = NSAlert()
        alert.messageText = "Delete \(iso.fileName)?"
        alert.informativeText = "\(size) on the Ventoy volume.\nThe file is removed permanently — this cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        return alert.runModal() != .alertFirstButtonReturn
    }

    // MARK: - formatting

    func humanSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
