import Foundation

/// A made-up lifter with a known recovery limit, used to test the model and to fill the demo.
public struct SyntheticLifter {
    public var trueLimits: [Muscle: Double]
    /// Reps they really have left beyond what they feel.
    var guessError = 0
    var random: SeededRandom
    var strength: [String: Double] = [:]
    var timesDone: [String: Double] = [:]

    public init(trueLimits: [Muscle: Double], seed: UInt64) {
        self.trueLimits = trueLimits
        random = SeededRandom(state: seed)
    }

    static let startingMax: [String: Double] = [
        "bench": 100, "squat": 140, "rdl": 130, "barbell-row": 95, "leg-press": 240, "hip-thrust": 170, "deadlift": 170,
        "ohp": 62, "db-press": 30, "incline-db": 38, "lateral-raise": 16, "rear-fly": 15, "curl": 45, "hammer-curl": 21,
        "db-curl": 20, "pushdown": 45, "overhead-ext": 40, "pulldown": 88, "cable-row": 88, "leg-extension": 85,
        "leg-curl": 70, "calf-raise": 120, "seated-calf": 75, "cable-crunch": 70, "cable-fly": 30, "pull-up": 100, "leg-raise": 100,
    ]

    /// Trains the plan as prescribed from `start` until `end`, on the given days of each week.
    public mutating func train(_ data: inout AppData, from start: Date, until end: Date, weekdays: [Int]) {
        var date = start
        var dayNumber = 0
        while date < end {
            Planner.advance(&data, now: date)
            if weekdays.contains(dayNumber % 7), let day = data.plan.nextDay {
                trainOnce(day, data: &data, now: date)
            }
            date = Training.calendar.date(byAdding: .day, value: 1, to: date)!
            dayNumber += 1
        }
    }

    mutating func trainOnce(_ day: TrainingDay, data: inout AppData, now: Date) {
        var overload: [Muscle: Double] = [:]
        for m in Muscle.allCases {
            let sets = Training.sets(for: m, inDays: 7, before: now, sessions: data.sessions)
            overload[m] = 1 / (1 + exp(-(sets - (trueLimits[m] ?? 20)) / 1.5))
        }
        let trained = Set(day.exerciseIDs.compactMap { ExerciseLibrary[$0] }.flatMap(\.primary))
        var soreness: [Muscle: Soreness] = [:]
        for m in Muscle.allCases where trained.contains(m) {
            let feeling = overload[m]! + random.normal() * 0.15
            soreness[m] = feeling > 0.75 ? .stillSore : feeling > 0.35 ? .slightlySore : .recovered
        }
        let checkIn = CheckIn(energy: random.unit() < 0.08 ? .low : .normal, soreness: soreness)
        let limits = RecoveryModel.limits(for: data, now: now)
        let items = Prescriber.prescribe(day: day, data: data, limits: limits, checkIn: checkIn, now: now)
        var session = Prescriber.makeSession(day: day, prescriptions: items, checkIn: checkIn, data: data, now: now)

        for i in session.exercises.indices {
            let exercise = ExerciseLibrary[session.exercises[i].exerciseID]!
            let fatigue = exercise.primary.map { overload[$0]! }.max() ?? 0
            let base = strength[exercise.id] ?? Self.startingMax[exercise.id] ?? 60
            // Gains come quickly at first and then level off.
            let times = timesDone[exercise.id, default: 0]
            timesDone[exercise.id] = times + 1
            strength[exercise.id] = base * (1 + 0.012 * exp(-times / 8) * (1 - fatigue))
            let max = base * (1 - 0.06 * fatigue + random.normal() * 0.008)
            let own = exercise.usesBodyweight ? session.bodyweightKg : 0
            for j in session.exercises[i].sets.indices {
                var set = session.exercises[i].sets[j]
                let weight = set.weightKg ?? exercise.rounded(max / (1 + Double(exercise.repLow + 3) / 30), unit: data.profile.unit)
                let possible = Swift.max(1, Int((30 * (max / (weight + own) - 1)).rounded()))
                set.weightKg = weight
                if set.isTestSet {
                    set.reps = possible
                    set.feltTwoLeftAt = possible - 2 - guessError
                } else {
                    set.reps = min(exercise.repHigh, Swift.max(1, possible - set.rir - guessError))
                    set.rir = min(4, Swift.max(0, possible - set.reps - guessError))
                }
                set.isDone = true
                session.exercises[i].sets[j] = set
            }
        }
        data.active = session
        data.finishActive()
    }
}

struct SeededRandom {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func normal() -> Double {
        (-2 * log(Swift.max(unit(), 1e-12))).squareRoot() * cos(2 * .pi * unit())
    }
}
