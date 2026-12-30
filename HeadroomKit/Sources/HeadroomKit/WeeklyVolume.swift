import Foundation

/// Hard sets by week, in a small copy that the Home Screen widget reads. The training log stays the only original.
public struct WeeklyVolume: Codable, Hashable, Sendable {
    public struct Week: Codable, Hashable, Sendable, Identifiable {
        public var id: Date { start }
        public var start: Date
        /// Every hard set counted once, whatever it trains.
        public var total: Int
        /// Hard sets for each muscle. Exercises that only assist count half.
        public var muscles: [Muscle: Double]
    }

    /// The most weeks a widget can show.
    public static let weeksKept = 12

    /// The start of any week of the plan.
    var anchor: Date
    /// Weeks with a workout, by their distance from the anchor.
    var weeks: [Int: Week]
    /// The most sets a week for each muscle.
    public var limits: [Muscle: Int]

    public init(sessions: [WorkoutSession], anchor: Date, limits: [Muscle: Int]) {
        self.anchor = anchor
        self.limits = limits
        let byWeek = Dictionary(grouping: sessions) { Trends.week(of: $0.date, anchor: anchor) }
        weeks = [:]
        for index in byWeek.keys.sorted().suffix(Self.weeksKept) {
            let sessions = byWeek[index]!
            var muscles: [Muscle: Double] = [:]
            for muscle in Muscle.allCases {
                let sets = sessions.reduce(0) { $0 + Training.sets(for: muscle, in: $1) }
                if sets > 0 { muscles[muscle] = sets }
            }
            let total = sessions.flatMap(\.exercises).flatMap(\.sets).filter(\.countsTowardVolume).count
            weeks[index] = Week(start: Trends.start(ofWeek: index, anchor: anchor), total: total, muscles: muscles)
        }
    }

    public var isEmpty: Bool { weeks.isEmpty }

    /// The last few weeks with the current one at the end, weeks off included.
    public func recent(_ count: Int, now: Date) -> [Week] {
        let current = Trends.week(of: now, anchor: anchor)
        return (current - count + 1...current).map {
            weeks[$0] ?? Week(start: Trends.start(ofWeek: $0, anchor: anchor), total: 0, muscles: [:])
        }
    }

    public func nextWeek(after now: Date) -> Date {
        Trends.start(ofWeek: Trends.week(of: now, anchor: anchor) + 1, anchor: anchor)
    }
}
