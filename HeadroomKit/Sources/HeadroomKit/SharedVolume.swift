import Foundation

/// Where the app leaves the weekly sets for its widget. A widget can't open the app's own files, so this is in a folder both can reach.
public enum SharedVolume {
    static let group = "group.com.thomas0x2.headroom"

    /// Nil when the app was signed without the shared folder.
    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appending(path: "weekly-volume.json")
    }

    public static func read() -> WeeklyVolume? { url.flatMap(read) }

    static func read(_ url: URL) -> WeeklyVolume? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(WeeklyVolume.self, from: $0) }
    }

    /// Returns true if the widget has something new to show. Nil clears it.
    public static func write(_ volume: WeeklyVolume?) -> Bool { url.map { write(volume, to: $0) } ?? false }

    static func write(_ volume: WeeklyVolume?, to url: URL) -> Bool {
        guard volume != read(url) else { return false }
        do {
            if let volume { try JSONEncoder().encode(volume).write(to: url, options: .atomic) } else { try FileManager.default.removeItem(at: url) }
            return true
        } catch { return false }
    }
}
