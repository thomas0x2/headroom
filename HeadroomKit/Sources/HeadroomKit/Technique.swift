import Foundation

/// How to do an exercise. Each one is a JSON file named after the exercise, so adding one needs no code.
public struct Technique: Codable, Hashable, Sendable {
    public struct Point: Codable, Hashable, Sendable {
        public var title: String
        public var text: String
    }
    public struct Cue: Codable, Hashable, Sendable {
        /// Seconds into the clip.
        public var at: Double
        public var text: String
    }
    public struct Source: Codable, Hashable, Sendable {
        public var title: String
        public var url: URL
    }
    public var cues: [Cue]?
    public var steps: [Point]
    public var mistakes: [Point]
    public var note: String?
    public var sources: [Source]

    public func cue(at time: Double) -> String? { cues?.last { $0.at <= time }?.text ?? cues?.first?.text }
}
