import Foundation

public struct Storage: Sendable {
    public var url: URL
    public init(url: URL) { self.url = url }

    public static var standard: Storage {
        Storage(url: URL.applicationSupportDirectory.appending(path: "Headroom/training.json"))
    }

    /// Nil when nothing has been saved. Throws when the file exists but cannot be read, so it is never silently replaced.
    public func load() throws -> AppData? {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return nil }
        return try Self.decode(Data(contentsOf: url))
    }

    public func save(_ data: AppData) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encode(data).write(to: url, options: .atomic)
    }

    public static func encode(_ data: AppData) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(data)
    }

    public static func decode(_ data: Data) throws -> AppData {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AppData.self, from: data)
    }
}
