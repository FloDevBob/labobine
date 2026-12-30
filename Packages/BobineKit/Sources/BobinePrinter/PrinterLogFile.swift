import Foundation

/// Journal sur disque, lisible hors de l'app : `~/Library/Logs/LaBobine/<app>.log` (Mac seulement).
/// Il contient tout ce qui passe par le Bluetooth, à la milliseconde.
nonisolated final class PrinterLogFile {
    private let handle: FileHandle
    private let formatter: DateFormatter
    private static let maxSize = 5_000_000

    init?(app: String) {
        #if os(macOS)
        // Dans le bac à sable, le dossier de départ est celui de l'app : on part du vrai.
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return nil }
        let folder = URL(fileURLWithPath: String(cString: home)).appendingPathComponent("Library/Logs/LaBobine")
        let url = folder.appendingPathComponent("\(app).log")
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let size = (try? files.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size > Self.maxSize || !files.fileExists(atPath: url.path) {
            guard files.createFile(atPath: url.path, contents: nil) else { return nil }
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return nil }
        _ = try? handle.seekToEnd()
        self.handle = handle
        formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        write("======== Ouverture de \(app) ========")
        #else
        return nil
        #endif
    }

    func write(_ line: String) {
        try? handle.write(contentsOf: Data("\(formatter.string(from: Date())) \(line)\n".utf8))
    }
}
