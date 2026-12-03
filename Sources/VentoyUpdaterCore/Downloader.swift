import Foundation
import CryptoKit

/// Streams a new ISO directly onto the Ventoy volume (never to the Mac's own
/// disk), verifies size + published sha256, and finishes with either Replace
/// (old ISO removed, new one in place) or Keep both.
public enum Downloader {
    public typealias Progress = @Sendable (Int64, Int64?) -> Void

    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 24 * 3600
        return URLSession(configuration: config)
    }()

    /// Downloads into a hidden temp folder on the volume; returns the .part temp URL.
    public static func download(candidate: UpdateCandidate, volume: VentoyVolume,
                                progress: Progress) async throws -> URL {
        if let size = candidate.sizeBytes, size + margin > volume.freeBytes {
            throw DownloadError.insufficientSpace(free: volume.freeBytes, needed: size + margin)
        }
        let tempDir = volume.url.appendingPathComponent(".ventoy-updater-tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let tempFile = tempDir.appendingPathComponent(candidate.fileName + ".part")
        if FileManager.default.fileExists(atPath: tempFile.path) {
            try FileManager.default.removeItem(at: tempFile)
        }
        guard FileManager.default.createFile(atPath: tempFile.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: tempFile) else {
            throw DownloadError.cannotCreateTemp(tempFile.path)
        }
        Log.info("Download start: \(candidate.url) → \(tempFile.path)")

        let (bytes, response) = try await session.bytes(from: candidate.url)
        let expected = candidate.sizeBytes
            ?? (response.expectedContentLength > 0 ? response.expectedContentLength : nil)

        var hasher = SHA256()
        var buffer = Data()
        buffer.reserveCapacity(chunkSize)
        var written: Int64 = 0
        do {
            for try await byte in bytes {
                buffer.append(byte)
                guard buffer.count >= chunkSize else { continue }
                hasher.update(data: buffer)
                try handle.write(contentsOf: buffer)
                written += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                progress(written, expected)
            }
            if !buffer.isEmpty {
                hasher.update(data: buffer)
                try handle.write(contentsOf: buffer)
                written += Int64(buffer.count)
                progress(written, expected)
            }
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: tempFile)
            Log.error("Download failed at \(written) bytes: \(error)")
            throw error
        }
        try handle.close()

        if let expected, written != expected {
            try? FileManager.default.removeItem(at: tempFile)
            Log.error("Size mismatch for \(candidate.fileName): expected \(expected), got \(written)")
            throw DownloadError.sizeMismatch(expected: expected, got: written)
        }
        if let sha = candidate.sha256, !sha.isEmpty {
            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            guard digest == sha.lowercased() else {
                try? FileManager.default.removeItem(at: tempFile)
                Log.error("SHA256 mismatch for \(candidate.fileName)")
                throw DownloadError.hashMismatch
            }
            Log.info("SHA256 verified for \(candidate.fileName)")
        }
        Log.info("Download done: \(written) bytes → \(tempFile.path)")
        return tempFile
    }

    /// REPLACE: remove the old ISO, then move the downloaded file into place.
    public static func replace(oldURL: URL, downloadedTemp: URL) throws {
        let finalURL = destinationURL(for: downloadedTemp, beside: oldURL)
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

    static let chunkSize = 1 << 20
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

public enum DownloadError: LocalizedError {
    case insufficientSpace(free: Int64, needed: Int64)
    case cannotCreateTemp(String)
    case sizeMismatch(expected: Int64, got: Int64)
    case hashMismatch
    case destinationExists(String)

    public var errorDescription: String? {
        switch self {
        case .insufficientSpace(let free, let needed):
            return "Not enough space on the Ventoy volume (free \((free / 1024) / 1024) MB, need \((needed / 1024) / 1024) MB)"
        case .cannotCreateTemp(let path):
            return "Could not create the temp file on the volume: \(path)"
        case .sizeMismatch(let expected, let got):
            return "Downloaded size mismatch: expected \(expected) bytes, got \(got)"
        case .hashMismatch:
            return "SHA256 checksum mismatch — the download does not match the published hash"
        case .destinationExists(let name):
            return "\(name) already exists on the volume"
        }
    }
}
