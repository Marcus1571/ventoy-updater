import Foundation
import CoreServices
import CryptoKit

/// Streams a new ISO directly onto the Ventoy volume, verifies size + published
/// sha256, and finishes with either Replace (old ISO removed, new one in place) or
/// Keep both. `save` is the other destination: a folder the user picked.
public enum Downloader {
    public typealias Progress = @Sendable (Int64, Int64?) -> Void

    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 24 * 3600
        return URLSession(configuration: config)
    }()

    /// Downloads into a hidden temp folder on the volume; returns the .part temp URL.
    /// `updating`: the file this download will replace — a same-name update (e.g.
    /// TryOmarchy.exe → a newer TryOmarchy.exe) must not be refused because the
    /// destination already holds the old copy.
    public static func download(candidate: UpdateCandidate, volume: VentoyVolume,
                                progress: @escaping Progress, updating oldURL: URL? = nil) async throws -> URL {
        // The new release is already on the stick (e.g. an earlier Keep both): don't fetch GBs to fail at the end.
        let destination = volume.url.appendingPathComponent(candidate.fileName).path
        let sameNameUpdate = oldURL != nil && oldURL?.path == destination
        if !sameNameUpdate,
           FileManager.default.fileExists(atPath: destination) {
            throw DownloadError.destinationExists(candidate.fileName)
        }
        return try await fetch(candidate, into: volume.url, freeBytes: volume.freeBytes, progress: progress)
    }

    /// Downloads and verifies into any folder the user picked; returns the saved file.
    /// Never overwrites: an existing file of that name is refused before the download.
    public static func save(candidate: UpdateCandidate, to folder: URL,
                            progress: @escaping Progress) async throws -> URL {
        var destination = folder.appendingPathComponent(candidate.fileName)
        if FileManager.default.fileExists(atPath: destination.path) {
            throw DownloadError.destinationExists(candidate.fileName)
        }
        // "Important usage" counts the space macOS can purge, but reads 0 off APFS.
        let space = try folder.resourceValues(forKeys: [.volumeAvailableCapacityKey,
                                                        .volumeAvailableCapacityForImportantUsageKey])
        let free = max(Int64(space.volumeAvailableCapacity ?? 0), space.volumeAvailableCapacityForImportantUsage ?? 0)
        let temp = try await fetch(candidate, into: folder, freeBytes: free, progress: progress)
        defer {
            try? FileManager.default.removeItem(at: temp)   // only still there when the move failed
            cleanupTempDir(of: temp)
        }
        try FileManager.default.moveItem(at: temp, to: destination)
        // Mark as downloaded, as a browser would, so Gatekeeper still vets a .dmg opened on this Mac.
        var values = URLResourceValues()
        values.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String]
        do { try destination.setResourceValues(values) } catch { Log.error("Quarantine flag not set on \(destination.path): \(error)") }
        Log.info("Saved \(destination.path)")
        return destination
    }

    /// Shared by both destinations: streams into `<folder>/.ventoy-updater-tmp/`, then verifies.
    private static func fetch(_ candidate: UpdateCandidate, into folder: URL, freeBytes: Int64,
                              progress: @escaping Progress) async throws -> URL {
        // Windows: the signed link exists only now (fetched at download time, ~24 h valid).
        var url = candidate.url
        var expectedSize = candidate.sizeBytes
        if let request = candidate.microsoft {
            url = try await MicrosoftISO.link(for: request)
            expectedSize = try? await UpdateChecker.contentLength(of: url)
        }
        if let size = expectedSize, size + margin > freeBytes {
            throw DownloadError.insufficientSpace(free: freeBytes, needed: size + margin)
        }
        let tempDir = folder.appendingPathComponent(".ventoy-updater-tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let tempFile = tempDir.appendingPathComponent(candidate.fileName + ".part")
        var verified = false
        defer { if !verified { cleanupTempDir(of: tempFile) } }
        if FileManager.default.fileExists(atPath: tempFile.path) {
            try FileManager.default.removeItem(at: tempFile)
        }
        guard FileManager.default.createFile(atPath: tempFile.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: tempFile) else {
            throw DownloadError.cannotCreateTemp(tempFile.path)
        }
        Log.info("Download start: \(url) → \(tempFile.path)")

        let sink = ChunkSink(handle: handle, expected: expectedSize, progress: progress)
        do {
            try await sink.run(session: session, url: url)
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: tempFile)
            Log.error("Download failed at \(sink.written) bytes: \(error)")
            throw error
        }
        let (written, expected, digestBytes) = (sink.written, sink.expected, sink.hasher.finalize())
        try handle.close()

        if let expected, written != expected {
            try? FileManager.default.removeItem(at: tempFile)
            Log.error("Size mismatch for \(candidate.fileName): expected \(expected), got \(written)")
            throw DownloadError.sizeMismatch(expected: expected, got: written)
        }
        if let sha = candidate.sha256, !sha.isEmpty {
            let digest = digestBytes.map { String(format: "%02x", $0) }.joined()
            guard digest == sha.lowercased() else {
                try? FileManager.default.removeItem(at: tempFile)
                Log.error("SHA256 mismatch for \(candidate.fileName)")
                throw DownloadError.hashMismatch
            }
            Log.info("SHA256 verified for \(candidate.fileName)")
        }
        Log.info("Download done: \(written) bytes → \(tempFile.path)")
        verified = true
        return tempFile
    }

    /// REPLACE: remove the old ISO, then move the downloaded file into place.
    public static func replace(oldURL: URL, downloadedTemp: URL) throws {
        let finalURL = destinationURL(for: downloadedTemp, beside: oldURL)
        // Check before deleting anything: a failed move after removeItem would leave neither file in place.
        if finalURL.path != oldURL.path, FileManager.default.fileExists(atPath: finalURL.path) {
            throw DownloadError.destinationExists(finalURL.lastPathComponent)
        }
        try FileManager.default.removeItem(at: oldURL)
        try FileManager.default.moveItem(at: downloadedTemp, to: finalURL)
        Log.info("Replace: \(oldURL.lastPathComponent) → \(finalURL.lastPathComponent)")
        cleanupTempDir(of: downloadedTemp)
    }

    /// KEEP BOTH: keep the old ISO; move the downloaded file under its own name.
    public static func keepBoth(oldURL: URL, downloadedTemp: URL) throws {
        let finalURL = destinationURL(for: downloadedTemp, beside: oldURL)
        if FileManager.default.fileExists(atPath: finalURL.path) {
            Log.error("Keep both: \(finalURL.lastPathComponent) already exists on the volume")
            throw DownloadError.destinationExists(finalURL.lastPathComponent)
        }
        try FileManager.default.moveItem(at: downloadedTemp, to: finalURL)
        Log.info("Keep both: added \(finalURL.lastPathComponent)")
        cleanupTempDir(of: downloadedTemp)
    }

    // MARK: - internals

    static let margin: Int64 = 200 * 1024 * 1024

    static func destinationURL(for tempFile: URL, beside oldURL: URL) -> URL {
        let name = tempFile.deletingPathExtension().lastPathComponent   // drops ".part"
        return oldURL.deletingLastPathComponent().appendingPathComponent(name)
    }

    static func cleanupTempDir(of tempFile: URL) {
        let dir = tempFile.deletingLastPathComponent()
        let remaining = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        if remaining.isEmpty {
            try? FileManager.default.removeItem(at: dir)
        }
    }
}

/// Receives the body chunk by chunk on URLSession's serial delegate queue and writes
/// + hashes each one there. Writing in the callback blocks further delivery, so a
/// stick slower than the network applies backpressure instead of buffering in RAM.
/// (Replaced a byte-by-byte `AsyncBytes` loop that cost ~11% CPU per MB/s.)
final class ChunkSink: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    let handle: FileHandle
    let progress: Downloader.Progress
    var expected: Int64?
    var written: Int64 = 0
    var reported: Int64 = 0
    var hasher = SHA256()
    var writeError: Error?
    var continuation: CheckedContinuation<Void, Error>?

    init(handle: FileHandle, expected: Int64?, progress: @escaping Downloader.Progress) {
        self.handle = handle
        self.expected = expected
        self.progress = progress
    }

    func run(session: URLSession, url: URL) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            continuation = c
            let task = session.dataTask(with: url)
            task.delegate = self
            task.resume()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            writeError = CheckError.httpStatus(http.statusCode)
            completionHandler(.cancel)
            return
        }
        if expected == nil, response.expectedContentLength > 0 { expected = response.expectedContentLength }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard writeError == nil else { return }
        do {
            try handle.write(contentsOf: data)
            hasher.update(data: data)
            written += Int64(data.count)
            if written - reported >= 1 << 20 || written == expected {   // throttle: GUI hops to the main actor per call
                reported = written
                progress(written, expected)
            }
        } catch {
            writeError = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let failure = writeError ?? error {
            continuation?.resume(throwing: failure)
        } else {
            continuation?.resume()
        }
        continuation = nil
    }
}

public enum DownloadError: LocalizedError {
    case insufficientSpace(free: Int64, needed: Int64)
    case cannotCreateTemp(String)
    case sizeMismatch(expected: Int64, got: Int64)
    case hashMismatch
    case destinationExists(String)

    public var errorDescription: String? {
        switch self {
        case .insufficientSpace(let free, let needed):
            return "Not enough free space (free \((free / 1024) / 1024) MB, need \((needed / 1024) / 1024) MB)"
        case .cannotCreateTemp(let path):
            return "Could not create the temp file: \(path)"
        case .sizeMismatch(let expected, let got):
            return "Downloaded size mismatch: expected \(expected) bytes, got \(got)"
        case .hashMismatch:
            return "SHA256 checksum mismatch — the download does not match the published hash"
        case .destinationExists(let name):
            return "\(name) already exists there"
        }
    }
}
