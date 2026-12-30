import Foundation

public enum Muscle: String, Codable, CaseIterable, Sendable, Identifiable, CodingKeyRepresentable {
    case chest, back, shoulders, biceps, triceps, quads, hamstrings, glutes, calves, abs
    public var id: String { rawValue }
    public var name: String { rawValue.capitalized }
}

public enum ExperienceLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case beginner, intermediate, advanced
    public var id: String { rawValue }
    public var name: String { rawValue.capitalized }
}

public enum WeightUnit: String, Codable, CaseIterable, Sendable, Identifiable {
    case kg, lb
    public var id: String { rawValue }
    static let kgPerPound = 0.45359237
    public func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg / Self.kgPerPound }
    public func toKg(_ value: Double) -> Double { self == .kg ? value : value * Self.kgPerPound }

    public func format(_ kg: Double) -> String {
        let value = (fromKg(kg) * 100).rounded() / 100
        return value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
}

public enum Equipment: String, Codable, CaseIterable, Sendable, Identifiable {
    case barbell, dumbbells, cables, machines, bodyweight
    public var id: String { rawValue }
    public var name: String { rawValue.capitalized }
    /// What a gym may or may not have. Bodyweight exercises are always possible.
    public static let optional: [Equipment] = [.barbell, .dumbbells, .cables, .machines]
}

public struct Exercise: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var equipment: Equipment
    /// Muscles that get a full set from each set of this exercise.
    public var primary: [Muscle]
    /// Muscles that get half a set from each set of this exercise.
    public var secondary: [Muscle]
    /// Smallest sensible jump in weight, in kilograms.
    public var stepKg: Double
    public var repLow: Int
    public var repHigh: Int
    /// The lifter's bodyweight is part of the load, and logged weight is what they add.
    public var usesBodyweight: Bool

    public init(id: String, name: String, equipment: Equipment = .bodyweight, primary: [Muscle], secondary: [Muscle] = [],
                stepKg: Double = 2.5, repLow: Int = 8, repHigh: Int = 12, usesBodyweight: Bool = false) {
        self.id = id; self.name = name; self.equipment = equipment; self.primary = primary; self.secondary = secondary
        self.stepKg = stepKg; self.repLow = repLow; self.repHigh = repHigh; self.usesBodyweight = usesBodyweight
    }

    /// The reps to aim for in each set, such as "6–10".
    public var repRange: String { "\(repLow)–\(repHigh)" }

    /// Trains more than one muscle, so it needs longer rests.
    public var isCompound: Bool { primary.count + secondary.count > 1 }

    public func isAvailable(with equipment: Set<Equipment>) -> Bool {
        self.equipment == .bodyweight || equipment.contains(self.equipment)
    }

    public func share(of muscle: Muscle) -> Double {
        if primary.contains(muscle) { return 1 }
        return secondary.contains(muscle) ? 0.5 : 0
    }

    public func step(in unit: WeightUnit) -> Double {
        unit == .kg ? stepKg : (stepKg >= 2.5 ? 5 : 2.5) * WeightUnit.kgPerPound
    }

    public func rounded(_ kg: Double, unit: WeightUnit) -> Double {
        let step = step(in: unit)
        return max(0, (kg / step).rounded() * step)
    }
}

public struct SetLog: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var weightKg: Double?
    /// Zero until the lifter enters what they did.
    public var reps: Int
    /// Reps in reserve: how many more the lifter could have done.
    public var rir: Int
    public var isDone: Bool
    /// Reps in reserve the app asked for. This and the next two are optional so that older logs still open.
    var targetRir: Int?
    /// Taken to failure to see how well the lifter judges reps in reserve.
    var isTest: Bool?
    /// In a test, the rep at which it felt like two were left.
    public var feltTwoLeftAt: Int?
    public var target: Int { targetRir ?? 2 }

    public init(id: UUID = UUID(), weightKg: Double?, reps: Int = 0, rir: Int, isDone: Bool = false,
                targetRir: Int? = nil, isTest: Bool? = nil, feltTwoLeftAt: Int? = nil) {
        self.targetRir = targetRir; self.isTest = isTest; self.feltTwoLeftAt = feltTwoLeftAt
        self.id = id; self.weightKg = weightKg; self.reps = reps; self.rir = rir; self.isDone = isDone
    }

    /// Sets stopped five or more reps short are too easy to count.
    public var countsTowardVolume: Bool { isDone && reps > 0 && rir <= 4 }
}

public struct ExerciseLog: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var exerciseID: String
    public var sets: [SetLog]
    public var note: String?

    public init(id: UUID = UUID(), exerciseID: String, sets: [SetLog], note: String? = nil) {
        self.id = id; self.exerciseID = exerciseID; self.sets = sets; self.note = note
    }
}

public enum Soreness: Int, Codable, CaseIterable, Sendable {
    case recovered, slightlySore, stillSore
}

public enum Energy: Int, Codable, CaseIterable, Sendable {
    case low, normal, high
}

public struct CheckIn: Codable, Hashable, Sendable {
    public var energy: Energy
    public var soreness: [Muscle: Soreness]
    /// WHOOP's recovery score that day, from 0 to 100, if there was one.
    public var whoopScore: Int?
    public init(energy: Energy = .normal, soreness: [Muscle: Soreness] = [:], whoopScore: Int? = nil) {
        self.whoopScore = whoopScore
        self.energy = energy; self.soreness = soreness
    }
}

public struct WorkoutSession: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var date: Date
    public var dayID: UUID?
    public var name: String
    public var checkIn: CheckIn?
    public var exercises: [ExerciseLog]
    public var isDeload: Bool
    public var bodyweightKg: Double

    public init(id: UUID = UUID(), date: Date, dayID: UUID? = nil, name: String, checkIn: CheckIn? = nil,
                exercises: [ExerciseLog], isDeload: Bool = false, bodyweightKg: Double = 75) {
        self.id = id; self.date = date; self.dayID = dayID; self.name = name; self.checkIn = checkIn
        self.exercises = exercises; self.isDeload = isDeload; self.bodyweightKg = bodyweightKg
    }

    public var doneSetCount: Int { exercises.reduce(0) { $0 + $1.sets.filter(\.isDone).count } }
}

public struct TrainingDay: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var exerciseIDs: [String]
    public init(id: UUID = UUID(), name: String, exerciseIDs: [String]) {
        self.id = id; self.name = name; self.exerciseIDs = exerciseIDs
    }
}

public enum Phase: String, Codable, Sendable { case build, deload }

public enum Priority: String, Codable, CaseIterable, Sendable {
    case grow, maintain
}

public enum TargetChange: String, Codable, Sendable {
    case start, progressing, up, hold, down, atLimit, missed, planFull, maintain, restart, afterDeload

    public var explanation: String {
        switch self {
        case .start: "Starting with a moderate number of sets"
        case .progressing: "You're getting stronger on these sets, so they stay the same"
        case .up: "You recovered but stopped getting stronger, so there's one more set"
        case .hold: "Staying the same to see how you respond"
        case .down: "You weren't recovering, so sets come down"
        case .atLimit: "This is the most your limit allows"
        case .missed: "Holding, because last week's sets weren't all done"
        case .planFull: "Your workouts are full. Add an exercise or allow longer workouts to go further"
        case .maintain: "Kept low to maintain"
        case .afterDeload: "Back to your usual sets after the easy week"
        case .restart: "Starting again with a moderate number of sets"
        }
    }
}

public struct PlanState: Codable, Hashable, Sendable {
    public var days: [TrainingDay]
    public var nextDayIndex: Int
    public var weekStart: Date
    /// Week within the current block, starting at 1.
    public var week: Int
    public var phase: Phase
    public var targets: [Muscle: Int]
    public var changes: [Muscle: TargetChange]
    /// Which training plan the days came from. Optional so that older logs still open.
    var planID: UUID?
    var planName: String?

    public init(days: [TrainingDay], nextDayIndex: Int = 0, weekStart: Date, week: Int = 1, phase: Phase = .build,
                targets: [Muscle: Int] = [:], changes: [Muscle: TargetChange] = [:]) {
        self.days = days; self.nextDayIndex = nextDayIndex; self.weekStart = weekStart; self.week = week
        self.phase = phase; self.targets = targets; self.changes = changes
    }

    public var nextDay: TrainingDay? { days.isEmpty ? nil : days[nextDayIndex % days.count] }
}

public struct Profile: Codable, Hashable, Sendable {
    public var level: ExperienceLevel
    public var unit: WeightUnit
    public var bodyweightKg: Double
    public var priorities: [Muscle: Priority]
    /// Keeps workouts to a sensible length.
    public var maxSetsPerSession: Int
    /// Nil means everything. Optional so that older logs still open.
    var equipmentChoice: [Equipment]?
    /// Grams a day. Nil follows bodyweight. Optional so that older logs still open.
    var proteinGoalChoice: Int?
    public var equipment: Set<Equipment> {
        get { Set(equipmentChoice ?? Equipment.allCases).union([.bodyweight]) }
        set { equipmentChoice = Equipment.allCases.filter(newValue.contains) }
    }
    public init(level: ExperienceLevel = .intermediate, unit: WeightUnit = .kg, bodyweightKg: Double = 75,
                priorities: [Muscle: Priority] = [:], maxSetsPerSession: Int = 26) {
        self.maxSetsPerSession = maxSetsPerSession
        self.level = level; self.unit = unit; self.bodyweightKg = bodyweightKg; self.priorities = priorities
    }
    public func priority(_ muscle: Muscle) -> Priority { priorities[muscle] ?? .grow }
}

/// Everything the app saves.
public struct AppData: Codable, Hashable, Sendable {
    public var version = 1
    public var profile: Profile
    public var plan: PlanState
    public var sessions: [WorkoutSession]
    public var active: WorkoutSession?
    /// Rest times the lifter picked, in seconds, by exercise. Optional so that older logs still open.
    var restChoices: [String: Int]?
    /// Plans the lifter keeps but isn't following now. Optional so that older logs still open.
    var savedPlans: [TrainingPlan]?
    /// When the lifter last turned down an effort test. Optional so that older logs still open.
    var testSkipped: Date?
    /// Protein the lifter logged. Optional so that older logs still open.
    var proteinLog: [ProteinEntry]?
    public init(profile: Profile, plan: PlanState, sessions: [WorkoutSession] = [], active: WorkoutSession? = nil) {
        self.profile = profile; self.plan = plan; self.sessions = sessions; self.active = active
    }
}
