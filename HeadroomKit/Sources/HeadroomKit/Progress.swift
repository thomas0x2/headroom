import Foundation

/// A set that beat everything the lifter had done before on that exercise.
public struct PersonalRecord: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        /// Heavier than ever.
        case weight
        /// More reps than ever at this weight or more.
        case reps
    }
    public var id: UUID { setID }
    public var kind: Kind
    public var exerciseID: String
    public var sessionID: UUID
    public var setID: UUID
    public var date: Date
    public var weightKg: Double
    public var reps: Int
    /// The weight or number of reps it beat.
    public var previous: Double
}

public struct ExerciseBests: Hashable, Sendable {
    public struct Lift: Hashable, Sendable {
        public var weightKg: Double
        public var reps: Int
        public var date: Date
    }
    public struct Estimate: Hashable, Sendable {
        public var kg: Double
        public var date: Date
    }
    public var heaviest: Lift
    public var mostReps: Lift
    public var estimatedMax: Estimate?
}

/// Records are worked out from the log each time, so editing or deleting a workout corrects them.
public enum Records {
    /// Most reps done at each weight, for one exercise.
    private struct Past {
        var reps: [Int: Int] = [:]
        /// Weights entered in pounds can differ in the last decimals.
        static func key(_ kg: Double) -> Int { Int((kg * 100).rounded()) }

        mutating func add(_ set: SetLog) {
            let key = Self.key(set.weightKg ?? 0)
            reps[key] = max(reps[key] ?? 0, set.reps)
        }

        func record(_ set: SetLog, exerciseID: String, session: WorkoutSession) -> PersonalRecord? {
            guard let heaviest = reps.keys.max() else { return nil }
            let key = Self.key(set.weightKg ?? 0)
            func make(_ kind: PersonalRecord.Kind, _ previous: Double) -> PersonalRecord {
                PersonalRecord(kind: kind, exerciseID: exerciseID, sessionID: session.id, setID: set.id, date: session.date,
                               weightKg: set.weightKg ?? 0, reps: set.reps, previous: previous)
            }
            if key > heaviest { return make(.weight, Double(heaviest) / 100) }
            // A weight that was never tried has nothing to beat.
            guard reps[key] != nil, let most = reps.filter({ $0.key >= key }).values.max(), set.reps > most else { return nil }
            return make(.reps, Double(most))
        }
    }

    private static func doneSets(_ log: ExerciseLog) -> [SetLog] { log.sets.filter { $0.isDone && $0.reps > 0 } }

    /// Every record, oldest first, with at most one for each exercise in a workout. Sessions must be in date order.
    public static func all(in sessions: [WorkoutSession]) -> [PersonalRecord] {
        var past: [String: Past] = [:]
        return sessions.flatMap { session in
            let found = new(in: session, past: past)
            for log in session.exercises { for set in doneSets(log) { past[log.exerciseID, default: Past()].add(set) } }
            return found
        }
    }

    /// Records in a workout, compared with the workouts before it.
    public static func new(in session: WorkoutSession, after earlier: [WorkoutSession]) -> [PersonalRecord] {
        let ids = Set(session.exercises.map(\.exerciseID))
        var past: [String: Past] = [:]
        for log in earlier.flatMap(\.exercises) where ids.contains(log.exerciseID) {
            for set in doneSets(log) { past[log.exerciseID, default: Past()].add(set) }
        }
        return new(in: session, past: past)
    }

    private static func new(in session: WorkoutSession, past: [String: Past]) -> [PersonalRecord] {
        var seen: Set<String> = []
        return session.exercises.map(\.exerciseID).filter { seen.insert($0).inserted }.compactMap { id in
            guard let past = past[id] else { return nil }
            return session.exercises.filter { $0.exerciseID == id }.flatMap(doneSets)
                .compactMap { past.record($0, exerciseID: id, session: session) }
                // The first of equal sets is the one that set the record.
                .reduce(nil) { best, next -> PersonalRecord? in
                    guard let best else { return next }
                    return (next.weightKg, next.reps) > (best.weightKg, best.reps) ? next : best
                }
        }
    }

    /// Nil until the exercise has been done.
    public static func bests(for exercise: Exercise, sessions: [WorkoutSession]) -> ExerciseBests? {
        var heaviest: ExerciseBests.Lift?, mostReps: ExerciseBests.Lift?, estimate: ExerciseBests.Estimate?
        for session in sessions {
            for set in session.exercises.filter({ $0.exerciseID == exercise.id }).flatMap(doneSets) {
                let lift = ExerciseBests.Lift(weightKg: set.weightKg ?? 0, reps: set.reps, date: session.date)
                if heaviest.map({ (lift.weightKg, lift.reps) > ($0.weightKg, $0.reps) }) ?? true { heaviest = lift }
                if mostReps.map({ (lift.reps, lift.weightKg) > ($0.reps, $0.weightKg) }) ?? true { mostReps = lift }
            }
            if let max = Training.bestMax(of: exercise, in: session), max > estimate?.kg ?? 0 {
                estimate = .init(kg: max, date: session.date)
            }
        }
        guard let heaviest, let mostReps else { return nil }
        return ExerciseBests(heaviest: heaviest, mostReps: mostReps, estimatedMax: estimate)
    }
}

public struct TrendPoint: Hashable, Sendable, Identifiable {
    public var id: Date { date }
    public var date: Date
    public var value: Double
    public init(date: Date, value: Double) { self.date = date; self.value = value }
}

/// One workout's best on an exercise.
public struct ExercisePoint: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    public var isDeload: Bool
    /// The heaviest set, and the most reps done at that weight.
    public var weightKg: Double
    public var reps: Int
    /// Nil when every set had too many reps for a fair estimate.
    public var estimatedMaxKg: Double?
}

public enum Trends {
    /// An exercise counts toward its muscle's trend for this long after it was last done.
    static let activeWeeks = 4

    public static func exercise(_ exercise: Exercise, sessions: [WorkoutSession]) -> [ExercisePoint] {
        sessions.compactMap { session in
            guard let best = Records.bests(for: exercise, sessions: [session]) else { return nil }
            return ExercisePoint(id: session.id, date: session.date, isDeload: session.isDeload,
                                 weightKg: best.heaviest.weightKg, reps: best.heaviest.reps, estimatedMaxKg: best.estimatedMax?.kg)
        }
    }

    /// Weeks from the anchor, which can be the start of any week of the plan. Negative before it.
    private static func week(of date: Date, anchor: Date) -> Int {
        let calendar = Training.calendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor), to: calendar.startOfDay(for: date)).day!
        return Int((Double(days) / 7).rounded(.down))
    }

    private static func start(ofWeek week: Int, anchor: Date) -> Date {
        Training.calendar.date(byAdding: .day, value: 7 * week, to: Training.calendar.startOfDay(for: anchor))!
    }

    /// Hard sets in every week from the first workout until now, weeks off included.
    public static func weeklySets(for muscle: Muscle, sessions: [WorkoutSession], anchor: Date, now: Date) -> [TrendPoint] {
        guard let first = sessions.first else { return [] }
        var totals: [Int: Double] = [:]
        for session in sessions { totals[week(of: session.date, anchor: anchor), default: 0] += Training.sets(for: muscle, in: session) }
        let from = week(of: first.date, anchor: anchor)
        return (from...max(from, week(of: now, anchor: anchor))).map {
            TrendPoint(date: start(ofWeek: $0, anchor: anchor), value: totals[$0] ?? 0)
        }
    }

    /// Strength on the exercises that train a muscle directly, by week, where 1 is the first week.
    /// Each exercise is only compared with itself, so switching exercises doesn't move the line. Easy weeks are left out.
    public static func strength(for muscle: Muscle, sessions: [WorkoutSession], anchor: Date) -> [TrendPoint] {
        var weeks: [Int: [String: Double]] = [:]
        for session in sessions where !session.isDeload {
            for id in Set(session.exercises.map(\.exerciseID)) {
                guard let exercise = ExerciseLibrary[id], exercise.primary.contains(muscle),
                      let best = Training.bestMax(of: exercise, in: session) else { continue }
                let w = week(of: session.date, anchor: anchor)
                weeks[w, default: [:]][id] = max(weeks[w]?[id] ?? 0, best)
            }
        }
        var last: [String: (week: Int, max: Double)] = [:]
        var level = 0.0
        return weeks.keys.sorted().map { w in
            let bests = weeks[w]!
            let compared = last.filter { bests[$0.key] != nil || w - $0.value.week <= activeWeeks }
            if !compared.isEmpty {
                level += compared.reduce(0) { $0 + log((bests[$1.key] ?? $1.value.max) / $1.value.max) } / Double(compared.count)
            }
            for (id, best) in bests { last[id] = (w, best) }
            return TrendPoint(date: start(ofWeek: w, anchor: anchor), value: exp(level))
        }
    }
}
