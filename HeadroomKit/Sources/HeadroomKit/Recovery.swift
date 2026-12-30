import Foundation

public enum Training {
    public static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    /// Estimated one-rep max (Epley), counting the reps left in reserve.
    public static func estimatedMax(loadKg: Double, reps: Int, rir: Int) -> Double {
        loadKg * (1 + Double(reps + rir) / 30)
    }

    /// Best estimated max for an exercise in a session. Test sets are left out: they rest on a count and the others on a guess,
    /// so comparing them would make the next ordinary session look weak. Very high-rep sets are left out because the formula is unreliable there.
    public static func bestMax(of exercise: Exercise, in session: WorkoutSession) -> Double? {
        session.exercises.filter { $0.exerciseID == exercise.id }.flatMap(\.sets)
            .filter { $0.countsTowardVolume && !$0.isTestSet && $0.reps + $0.rir <= 24 }
            .compactMap { set -> Double? in
                let load = (set.weightKg ?? 0) + (exercise.usesBodyweight ? session.bodyweightKg : 0)
                return load > 0 ? estimatedMax(loadKg: load, reps: set.reps, rir: set.rir) : nil
            }.max()
    }

    /// Hard sets for a muscle in one session. Exercises that only assist the muscle count half.
    public static func sets(for muscle: Muscle, in session: WorkoutSession) -> Double {
        session.exercises.reduce(0) { total, log in
            guard let exercise = ExerciseLibrary[log.exerciseID] else { return total }
            return total + exercise.share(of: muscle) * Double(log.sets.filter(\.countsTowardVolume).count)
        }
    }

    /// Hard sets on the given number of calendar days before `date`, not counting that day itself.
    public static func sets(for muscle: Muscle, inDays days: Int, before date: Date, sessions: [WorkoutSession]) -> Double {
        let end = calendar.startOfDay(for: date)
        let start = calendar.date(byAdding: .day, value: -days, to: end)!
        return sessions.reduce(0) { $0 + ($1.date >= start && $1.date < end ? sets(for: muscle, in: $1) : 0) }
    }

    /// Hard sets on the last few calendar days, today included.
    public static func sets(for muscle: Muscle, inLastDays days: Int, now: Date, sessions: [WorkoutSession]) -> Double {
        sets(for: muscle, inDays: days, before: calendar.date(byAdding: .day, value: 1, to: now)!, sessions: sessions)
    }

    public static func isDirectlyTrained(_ muscle: Muscle, in session: WorkoutSession) -> Bool {
        session.exercises.contains { log in
            ExerciseLibrary[log.exerciseID]?.primary.contains(muscle) == true && log.sets.contains(where: \.countsTowardVolume)
        }
    }
}

/// One answer to the question "after this many sets in the past week, had the muscle recovered?"
public struct RecoveryRecord: Hashable, Sendable, Identifiable {
    public var id: Date { date }
    public var date: Date
    public var muscle: Muscle
    /// Sets in the seven days before the session.
    public var sets: Double
    /// 0 is fully recovered and 1 is not recovered.
    public var strain: Double
    /// How far the lifts were from their recent best, such as -0.03 for 3% down.
    public var performanceChange: Double?
    public var soreness: Soreness?
    public var weight: Double

    public var recovered: Bool { strain < 0.35 }
    public var strained: Bool { strain > 0.6 }
}

public enum Evidence {
    static let day: TimeInterval = 86_400

    /// What each session says about recovery from the week before it. Sessions must be in date order.
    public static func observations(for muscle: Muscle, sessions: [WorkoutSession]) -> [RecoveryRecord] {
        sessions.enumerated().compactMap { index, session in
            guard Training.isDirectlyTrained(muscle, in: session) else { return nil }
            let earlier = Array(sessions[..<index])
            let sets = Training.sets(for: muscle, inDays: 7, before: session.date, sessions: earlier)
            guard sets > 0 else { return nil }

            let change = session.isDeload ? nil : performanceChange(for: muscle, in: session, earlier: earlier)
            let soreness = session.checkIn?.soreness[muscle]
            let performanceStrain = change.map { min(1, max(0, -$0 / 0.045)) }
            let sorenessStrain = soreness.map { [0, 0.4, 1][$0.rawValue] }

            let strain: Double
            switch (performanceStrain, sorenessStrain) {
            case let (p?, s?): strain = 0.6 * p + 0.4 * s
            case let (p?, nil): strain = p
            case let (nil, s?): strain = s
            default: return nil
            }
            // A bad night's sleep also hurts performance, so such a day says less about volume.
            let weight = session.checkIn?.energy == .low ? 0.35 : 0.7
            return RecoveryRecord(date: session.date, muscle: muscle, sets: sets, strain: strain,
                               performanceChange: change, soreness: soreness, weight: weight)
        }
    }

    /// Whether the muscle's lifts have reached a new best in the past two weeks, compared with the six weeks before.
    /// Nil until there is enough to compare.
    public static func isProgressing(_ muscle: Muscle, sessions: [WorkoutSession], now: Date) -> Bool? {
        var recent: [String: Double] = [:], before: [String: Double] = [:]
        for session in sessions where !session.isDeload {
            let age = now.timeIntervalSince(session.date) / day
            guard age <= 56 else { continue }
            for id in Set(session.exercises.map(\.exerciseID)) {
                guard let exercise = ExerciseLibrary[id], exercise.primary.contains(muscle),
                      let best = Training.bestMax(of: exercise, in: session) else { continue }
                if age <= 14 { recent[id] = max(recent[id] ?? 0, best) } else { before[id] = max(before[id] ?? 0, best) }
            }
        }
        let changes = recent.compactMap { id, best in before[id].map { best / $0 - 1 } }
        guard !changes.isEmpty else { return nil }
        return changes.reduce(0, +) / Double(changes.count) > 0.005
    }

    /// Average change from the best of the last six sessions of each exercise that trains the muscle directly.
    static func performanceChange(for muscle: Muscle, in session: WorkoutSession, earlier: [WorkoutSession]) -> Double? {
        var changes: [Double] = []
        for id in Set(session.exercises.map(\.exerciseID)) {
            guard let exercise = ExerciseLibrary[id], exercise.primary.contains(muscle),
                  let today = Training.bestMax(of: exercise, in: session) else { continue }
            let past = earlier.reversed().lazy
                .filter { !$0.isDeload && session.date.timeIntervalSince($0.date) <= 42 * day }
                .compactMap { s in Training.bestMax(of: exercise, in: s).map { (s.date, $0) } }
                .prefix(6)
            // After a longer break, a drop means lost practice and not poor recovery.
            guard let last = past.first, session.date.timeIntervalSince(last.0) <= 21 * day,
                  let best = past.map(\.1).max() else { continue }
            changes.append(today / best - 1)
        }
        return changes.isEmpty ? nil : changes.reduce(0, +) / Double(changes.count)
    }
}

public struct RecoveryLimit: Hashable, Sendable {
    public var muscle: Muscle
    /// Weekly sets at which the lifter is about as likely to be strained as recovered.
    public var estimate: Double
    public var low: Double
    public var high: Double
    /// The most weekly sets the plan will use.
    public var ceiling: Int
    public var observationCount: Int

    public enum Confidence: String, Sendable { case guess, learning, solid }
    public var confidence: Confidence {
        if observationCount < 3 { return .guess }
        return high - low > 7 ? .learning : .solid
    }
}

/// Estimates a weekly set limit for each muscle. It starts from a typical value and shifts toward what the log shows.
public enum RecoveryModel {
    static let grid: [Double] = Array(stride(from: 3.0, through: 45.0, by: 0.25))
    /// How gradually recovery fails around the limit, in sets.
    static let slope = 2.0
    static let priorSpread = 4.5
    static let halfLifeDays = 56.0
    /// The plan always stays this many sets or more under the estimate.
    static let margin = 2.5
    /// Share of sessions that go badly, or well, for reasons that have nothing to do with volume.
    static let chance = 0.05

    /// Rough starting guesses for an intermediate lifter, with assisting exercises counted as half sets.
    static let typical: [Muscle: Double] = [
        .chest: 19, .back: 22, .shoulders: 21, .biceps: 20, .triceps: 19,
        .quads: 18, .hamstrings: 15, .glutes: 17, .calves: 17, .abs: 18,
    ]

    public static func startingGuess(for muscle: Muscle, level: ExperienceLevel) -> Double {
        let factor = switch level { case .beginner: 0.8; case .intermediate: 1.0; case .advanced: 1.1 }
        return typical[muscle]! * factor
    }

    public static func limit(for muscle: Muscle, level: ExperienceLevel, observations: [RecoveryRecord], now: Date) -> RecoveryLimit {
        let prior = startingGuess(for: muscle, level: level)
        var logs = grid.map { -pow(($0 - prior) / priorSpread, 2) / 2 }
        for o in observations {
            let age = max(0, now.timeIntervalSince(o.date)) / 86_400
            let w = o.weight * pow(0.5, age / halfLifeDays)
            for i in grid.indices {
                let p = chance + (1 - 2 * chance) / (1 + exp(-(o.sets - grid[i]) / slope))
                logs[i] += w * (o.strain * log(p) + (1 - o.strain) * log(1 - p))
            }
        }
        let top = logs.max()!
        let weights = logs.map { exp($0 - top) }
        let total = weights.reduce(0, +)
        func quantile(_ q: Double) -> Double {
            var sum = 0.0
            for (x, w) in zip(grid, weights) {
                sum += w / total
                if sum >= q { return x }
            }
            return grid.last!
        }
        let mean = zip(grid, weights).reduce(0) { $0 + $1.0 * $1.1 } / total
        return RecoveryLimit(muscle: muscle, estimate: mean, low: quantile(0.1), high: quantile(0.9),
                             ceiling: max(4, Int(min(quantile(0.3), mean - margin))), observationCount: observations.count)
    }

    public static func limits(for data: AppData, now: Date) -> [Muscle: RecoveryLimit] {
        Dictionary(uniqueKeysWithValues: Muscle.allCases.map { muscle in
            let all = Evidence.observations(for: muscle, sessions: data.sessions)
            // A bad latest session may just be a bad day, so it waits for the next one before it can lower the limit.
            let isLoneBadDay = all.last?.strained == true && all.dropLast().last?.strained != true
            var result = limit(for: muscle, level: data.profile.level, observations: isLoneBadDay ? all.dropLast() : all, now: now)
            result.observationCount = all.count
            return (muscle, result)
        })
    }
}
