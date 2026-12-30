import Foundation

/// A rough estimate of how much fatigue each muscle still carries from recent training. It is only shown, and the plan doesn't use it.
///
/// Every hard set adds fatigue, more when it ends closer to failure, and the total fades with time. When a workout shows how
/// recovered the muscle was, through soreness and strength, the estimate moves toward that.
public enum Fatigue {
    /// Studies of trained lifters find most of the fatigue gone after about two days, so a quarter is left by then.
    static let halfLifeDays = 1.0
    /// Fatigue older than this has faded to almost nothing.
    static let windowDays = 14.0
    /// How tiring a set is with 0, 1, 2, 3 or 4 reps left, compared with one that has 2 left.
    static let effort = [1.5, 1.2, 1.0, 0.8, 0.7]
    /// Full fatigue is what two workouts a week right at the muscle's limit leave just after one of them.
    static let fullShareOfLimit = 0.5 / (1 - pow(0.5, 3.5 / halfLifeDays))

    public enum Level: Hashable, Sendable {
        case fresh, low, medium, high
        public init(_ fatigue: Double) {
            self = switch fatigue { case ..<0.1: .fresh; case ..<0.35: .low; case ..<0.65: .medium; default: .high }
        }
    }

    /// Fatigue left at `now`, from 0 to 1. Sessions must be in date order.
    public static func current(for muscle: Muscle, sessions: [WorkoutSession], limit: RecoveryLimit, now: Date) -> Double {
        // Strength is compared with up to six weeks earlier, so older sessions can't change the result.
        let relevant = sessions.filter { $0.date <= now && age($0.date, now) <= windowDays + 43 }
        let evidence = Dictionary(Evidence.observations(for: muscle, sessions: relevant).map { ($0.date, $0) }) { a, _ in a }
        var fatigue = 0.0
        var last: Date?
        for session in relevant where age(session.date, now) <= windowDays {
            if let last { fatigue *= remaining(after: age(last, session.date)) }
            last = session.date
            // The evidence describes the muscle before this session's sets.
            if let seen = evidence[session.date] { fatigue += seen.weight * (seen.strain - fatigue) }
            fatigue += load(on: muscle, in: session) / (limit.estimate * fullShareOfLimit)
        }
        guard let last else { return 0 }
        return min(1, fatigue * remaining(after: age(last, now)))
    }

    public static func current(for data: AppData, limits: [Muscle: RecoveryLimit], now: Date) -> [Muscle: Double] {
        limits.reduce(into: [:]) { $0[$1.key] = current(for: $1.key, sessions: data.sessions, limit: $1.value, now: now) }
    }

    /// Hard sets, weighted by how close to failure they were. Exercises that only assist the muscle count half.
    static func load(on muscle: Muscle, in session: WorkoutSession) -> Double {
        session.exercises.reduce(0) { total, log in
            guard let exercise = ExerciseLibrary[log.exerciseID] else { return total }
            return total + exercise.share(of: muscle) * log.sets.filter(\.countsTowardVolume).reduce(0) { $0 + effort[max(0, $1.rir)] }
        }
    }

    private static func age(_ date: Date, _ now: Date) -> Double { now.timeIntervalSince(date) / 86_400 }
    private static func remaining(after days: Double) -> Double { pow(0.5, days / halfLifeDays) }
}
