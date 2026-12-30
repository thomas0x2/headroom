import Foundation

/// A day's recovery score from WHOOP. It describes the whole body, so it sets the day's energy and not a muscle's soreness.
public struct WhoopRecovery: Codable, Hashable, Sendable {
    public var score: Int
    public var date: Date
    public init(score: Int, date: Date) { self.score = score; self.date = date }

    /// WHOOP's own bands: red up to 33, yellow up to 66, green above.
    public var energy: Energy { score <= 33 ? .low : score <= 66 ? .normal : .high }

    private struct Page: Decodable {
        struct Record: Decodable {
            struct Score: Decodable { var recovery_score: Double }
            var created_at: String
            var score_state: String
            var score: Score?
        }
        var records: [Record]
    }

    /// Today's score from WHOOP's recovery list, or nil if today's hasn't been scored yet.
    public static func today(from data: Data, now: Date) throws -> WhoopRecovery? {
        for record in try JSONDecoder().decode(Page.self, from: data).records where record.score_state == "SCORED" {
            let date = (try? Date(record.created_at, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
                ?? (try? Date(record.created_at, strategy: .iso8601))
            if let date, let score = record.score, Training.calendar.isDate(date, inSameDayAs: now) {
                return WhoopRecovery(score: Int(score.recovery_score.rounded()), date: date)
            }
        }
        return nil
    }
}
