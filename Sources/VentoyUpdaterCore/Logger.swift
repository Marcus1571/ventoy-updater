import Foundation
import os

/// Rich logging: os_log + a rolling text file under ~/Library/Logs/.
public enum Log {
    static let osLogger = Logger(subsystem: "org.ventoy-updater", category: "app")
    static let logURL = FileManager.default
        .urls(for: .libraryDirectory, in: .userDomainMask).first?
        .appendingPathComponent("Logs/ventoy-updater.log")

    static func write(_ level: String, _ message: String) {
        let line = "[\(timestamp())] [\(level)] \(message)"
        switch level {
        case "ERROR": osLogger.error("\(line, privacy: .public)")
        default: osLogger.info("\(line, privacy: .public)")
        }
        guard let url = logURL else { return }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: url.path),
           FileManager.default.createFile(atPath: url.path, contents: nil) {
            try? "\(line)\n".write(to: url, atomically: false, encoding: .utf8)
            return
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data("\(line)\n".utf8))
        }
    }

    static func timestamp() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        fmt.timeZone = .current
        return fmt.string(from: Date())
    }

    public static func info(_ message: String) { write("INFO", message) }
    public static func error(_ message: String) { write("ERROR", message) }
}
