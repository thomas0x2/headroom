import Foundation

public enum ExerciseLibrary {
    public static let all: [Exercise] = [
        .init(id: "bench", name: "Bench press", equipment: .barbell, primary: [.chest], secondary: [.triceps], repLow: 6, repHigh: 10),
        .init(id: "incline-db", name: "Incline dumbbell press", equipment: .dumbbells, primary: [.chest], secondary: [.triceps, .shoulders], stepKg: 2),
        .init(id: "machine-press", name: "Machine chest press", equipment: .machines, primary: [.chest], secondary: [.triceps]),
        .init(id: "cable-fly", name: "Cable fly", equipment: .cables, primary: [.chest], repLow: 10, repHigh: 15),
        .init(id: "dip", name: "Dip", primary: [.chest, .triceps], repLow: 6, repHigh: 12, usesBodyweight: true),
        .init(id: "push-up", name: "Push-up", primary: [.chest], secondary: [.triceps], repLow: 10, repHigh: 20, usesBodyweight: true),
        .init(id: "incline-bench", name: "Incline bench press", equipment: .barbell, primary: [.chest], secondary: [.triceps, .shoulders], repLow: 6, repHigh: 10),
        .init(id: "db-bench", name: "Dumbbell bench press", equipment: .dumbbells, primary: [.chest], secondary: [.triceps], stepKg: 2),
        .init(id: "db-fly", name: "Dumbbell fly", equipment: .dumbbells, primary: [.chest], stepKg: 1, repLow: 10, repHigh: 15),
        .init(id: "pec-deck", name: "Machine chest fly", equipment: .machines, primary: [.chest], repLow: 10, repHigh: 15),

        .init(id: "pull-up", name: "Pull-up", primary: [.back], secondary: [.biceps], repLow: 6, repHigh: 12, usesBodyweight: true),
        .init(id: "pulldown", name: "Lat pulldown", equipment: .cables, primary: [.back], secondary: [.biceps]),
        .init(id: "barbell-row", name: "Barbell row", equipment: .barbell, primary: [.back], secondary: [.biceps], repLow: 6, repHigh: 10),
        .init(id: "cable-row", name: "Seated cable row", equipment: .cables, primary: [.back], secondary: [.biceps]),
        .init(id: "db-row", name: "Dumbbell row", equipment: .dumbbells, primary: [.back], secondary: [.biceps], stepKg: 2),
        .init(id: "chest-row", name: "Chest-supported row", equipment: .machines, primary: [.back], secondary: [.biceps, .shoulders]),
        .init(id: "chin-up", name: "Chin-up", primary: [.back, .biceps], repLow: 6, repHigh: 12, usesBodyweight: true),
        .init(id: "inverted-row", name: "Inverted row", primary: [.back], secondary: [.biceps, .shoulders], repLow: 8, repHigh: 15, usesBodyweight: true),
        .init(id: "machine-row", name: "Machine row", equipment: .machines, primary: [.back], secondary: [.biceps]),
        .init(id: "t-bar-row", name: "T-bar row", equipment: .barbell, primary: [.back], secondary: [.biceps]),
        .init(id: "straight-arm-pulldown", name: "Straight-arm pulldown", equipment: .cables, primary: [.back], stepKg: 1.25, repLow: 10, repHigh: 15),

        .init(id: "ohp", name: "Overhead press", equipment: .barbell, primary: [.shoulders], secondary: [.triceps], stepKg: 1.25, repLow: 6, repHigh: 10),
        .init(id: "db-press", name: "Dumbbell shoulder press", equipment: .dumbbells, primary: [.shoulders], secondary: [.triceps], stepKg: 2),
        .init(id: "lateral-raise", name: "Lateral raise", equipment: .dumbbells, primary: [.shoulders], stepKg: 1, repLow: 12, repHigh: 20),
        .init(id: "rear-fly", name: "Rear delt fly", equipment: .dumbbells, primary: [.shoulders], stepKg: 1, repLow: 12, repHigh: 20),
        .init(id: "face-pull", name: "Face pull", equipment: .cables, primary: [.shoulders], secondary: [.back], repLow: 12, repHigh: 20),
        .init(id: "machine-shoulder-press", name: "Machine shoulder press", equipment: .machines, primary: [.shoulders], secondary: [.triceps]),
        .init(id: "cable-lateral-raise", name: "Cable lateral raise", equipment: .cables, primary: [.shoulders], stepKg: 1.25, repLow: 12, repHigh: 20),
        .init(id: "reverse-pec-deck", name: "Machine rear delt fly", equipment: .machines, primary: [.shoulders], repLow: 12, repHigh: 20),
        .init(id: "pike-push-up", name: "Pike push-up", primary: [.shoulders], secondary: [.triceps], repLow: 6, repHigh: 15, usesBodyweight: true),

        .init(id: "curl", name: "Barbell curl", equipment: .barbell, primary: [.biceps], stepKg: 1.25),
        .init(id: "db-curl", name: "Dumbbell curl", equipment: .dumbbells, primary: [.biceps], stepKg: 1, repLow: 8, repHigh: 14),
        .init(id: "hammer-curl", name: "Hammer curl", equipment: .dumbbells, primary: [.biceps], stepKg: 1, repLow: 8, repHigh: 14),
        .init(id: "incline-curl", name: "Incline dumbbell curl", equipment: .dumbbells, primary: [.biceps], stepKg: 1, repLow: 8, repHigh: 14),
        .init(id: "preacher-curl", name: "Preacher curl", equipment: .barbell, primary: [.biceps], stepKg: 1.25),
        .init(id: "cable-curl", name: "Cable curl", equipment: .cables, primary: [.biceps], stepKg: 1.25, repLow: 10, repHigh: 15),
        .init(id: "pushdown", name: "Triceps pushdown", equipment: .cables, primary: [.triceps], stepKg: 1.25, repLow: 10, repHigh: 15),
        .init(id: "overhead-ext", name: "Overhead triceps extension", equipment: .cables, primary: [.triceps], stepKg: 1.25, repLow: 10, repHigh: 15),
        .init(id: "skull-crusher", name: "Skull crusher", equipment: .barbell, primary: [.triceps], stepKg: 1.25),
        .init(id: "close-grip-bench", name: "Close-grip bench press", equipment: .barbell, primary: [.triceps], secondary: [.chest], repLow: 6, repHigh: 10),
        .init(id: "db-overhead-ext", name: "Dumbbell overhead extension", equipment: .dumbbells, primary: [.triceps], stepKg: 1, repLow: 10, repHigh: 15),
        .init(id: "diamond-push-up", name: "Diamond push-up", primary: [.triceps], secondary: [.chest], repLow: 8, repHigh: 20, usesBodyweight: true),

        .init(id: "squat", name: "Back squat", equipment: .barbell, primary: [.quads], secondary: [.glutes], repLow: 6, repHigh: 10),
        .init(id: "front-squat", name: "Front squat", equipment: .barbell, primary: [.quads], secondary: [.glutes], repLow: 6, repHigh: 10),
        .init(id: "leg-press", name: "Leg press", equipment: .machines, primary: [.quads], secondary: [.glutes], stepKg: 5),
        .init(id: "hack-squat", name: "Hack squat", equipment: .machines, primary: [.quads], secondary: [.glutes], stepKg: 5),
        .init(id: "split-squat", name: "Bulgarian split squat", equipment: .dumbbells, primary: [.quads, .glutes], stepKg: 2),
        .init(id: "leg-extension", name: "Leg extension", equipment: .machines, primary: [.quads], repLow: 10, repHigh: 15),
        .init(id: "goblet-squat", name: "Goblet squat", equipment: .dumbbells, primary: [.quads], secondary: [.glutes], stepKg: 2, repLow: 8, repHigh: 15),
        .init(id: "walking-lunge", name: "Dumbbell walking lunge", equipment: .dumbbells, primary: [.quads, .glutes], stepKg: 2, repLow: 8, repHigh: 15),
        .init(id: "reverse-lunge", name: "Reverse lunge", primary: [.quads], secondary: [.glutes], repLow: 10, repHigh: 20, usesBodyweight: true),

        .init(id: "deadlift", name: "Deadlift", equipment: .barbell, primary: [.hamstrings, .glutes], secondary: [.back, .quads], repLow: 5, repHigh: 8),
        .init(id: "rdl", name: "Romanian deadlift", equipment: .barbell, primary: [.hamstrings], secondary: [.glutes], repLow: 6, repHigh: 10),
        .init(id: "leg-curl", name: "Lying leg curl", equipment: .machines, primary: [.hamstrings], repLow: 10, repHigh: 15),
        .init(id: "seated-leg-curl", name: "Seated leg curl", equipment: .machines, primary: [.hamstrings], repLow: 10, repHigh: 15),
        .init(id: "db-rdl", name: "Dumbbell Romanian deadlift", equipment: .dumbbells, primary: [.hamstrings], secondary: [.glutes], stepKg: 2),
        .init(id: "nordic-curl", name: "Nordic curl", primary: [.hamstrings], repLow: 4, repHigh: 10, usesBodyweight: true),
        .init(id: "back-extension", name: "Back extension", primary: [.hamstrings, .glutes], repLow: 10, repHigh: 20, usesBodyweight: true),
        .init(id: "hip-thrust", name: "Hip thrust", equipment: .barbell, primary: [.glutes], secondary: [.hamstrings], stepKg: 5),
        .init(id: "glute-bridge", name: "Single-leg glute bridge", primary: [.glutes], secondary: [.hamstrings], repLow: 10, repHigh: 20, usesBodyweight: true),
        .init(id: "hip-abduction", name: "Hip abduction", equipment: .machines, primary: [.glutes], repLow: 12, repHigh: 20),
        .init(id: "cable-kickback", name: "Cable glute kickback", equipment: .cables, primary: [.glutes], stepKg: 1.25, repLow: 10, repHigh: 15),
        .init(id: "calf-raise", name: "Standing calf raise", equipment: .machines, primary: [.calves], repLow: 10, repHigh: 15),
        .init(id: "seated-calf", name: "Seated calf raise", equipment: .machines, primary: [.calves], repLow: 12, repHigh: 20),
        .init(id: "leg-press-calf", name: "Leg press calf raise", equipment: .machines, primary: [.calves], stepKg: 5, repLow: 10, repHigh: 15),
        .init(id: "single-leg-calf", name: "Single-leg calf raise", primary: [.calves], repLow: 8, repHigh: 20, usesBodyweight: true),

        .init(id: "cable-crunch", name: "Cable crunch", equipment: .cables, primary: [.abs], repLow: 10, repHigh: 15),
        .init(id: "leg-raise", name: "Hanging leg raise", primary: [.abs], repLow: 8, repHigh: 15, usesBodyweight: true),
        .init(id: "crunch-machine", name: "Machine crunch", equipment: .machines, primary: [.abs], repLow: 10, repHigh: 15),
        .init(id: "crunch", name: "Crunch", primary: [.abs], repLow: 12, repHigh: 25, usesBodyweight: true),
        .init(id: "ab-wheel", name: "Ab wheel rollout", primary: [.abs], repLow: 6, repHigh: 15, usesBodyweight: true),
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static subscript(id: String) -> Exercise? { byID[id] }

    /// Other exercises that train the same muscles directly, closest first.
    public static func alternatives(to exercise: Exercise, equipment: Set<Equipment> = Set(Equipment.allCases)) -> [Exercise] {
        func score(_ other: Exercise) -> Double {
            Double(Set(other.primary).intersection(exercise.primary).count * 2)
                + (other.primary.first == exercise.primary.first ? 1 : 0)
                + (other.isCompound == exercise.isCompound ? 1.5 : 0)
                + Double(Set(other.secondary).intersection(exercise.secondary).count) * 0.5
        }
        return all.enumerated()
            .filter { $1.id != exercise.id && $1.isAvailable(with: equipment) && !Set($1.primary).isDisjoint(with: exercise.primary) }
            .sorted { (-score($0.element), $0.offset) < (-score($1.element), $1.offset) }
            .map(\.element)
    }
}

public enum StarterPlan {
    /// A starting split with one training day for each day per week.
    public static func days(perWeek: Int) -> [TrainingDay] {
        let fullA = TrainingDay(name: "Full body A", exerciseIDs: ["squat", "bench", "cable-row", "leg-curl", "lateral-raise", "db-curl", "calf-raise"])
        let fullB = TrainingDay(name: "Full body B", exerciseIDs: ["rdl", "db-press", "pulldown", "leg-press", "cable-fly", "pushdown", "cable-crunch"])
        let fullC = TrainingDay(name: "Full body C", exerciseIDs: ["hip-thrust", "incline-db", "chest-row", "leg-extension", "rear-fly", "hammer-curl", "overhead-ext"])
        let upperA = TrainingDay(name: "Upper A", exerciseIDs: ["bench", "barbell-row", "cable-fly", "pulldown", "lateral-raise", "curl", "pushdown"])
        let lowerA = TrainingDay(name: "Lower A", exerciseIDs: ["squat", "rdl", "leg-extension", "calf-raise", "cable-crunch"])
        let upperB = TrainingDay(name: "Upper B", exerciseIDs: ["db-press", "pull-up", "incline-db", "cable-row", "rear-fly", "hammer-curl", "overhead-ext"])
        let lowerB = TrainingDay(name: "Lower B", exerciseIDs: ["leg-press", "hip-thrust", "leg-curl", "seated-calf", "leg-raise"])
        let push = TrainingDay(name: "Push", exerciseIDs: ["bench", "db-press", "cable-fly", "lateral-raise", "pushdown"])
        let pull = TrainingDay(name: "Pull", exerciseIDs: ["barbell-row", "pulldown", "rear-fly", "curl", "hammer-curl"])
        let legs = TrainingDay(name: "Legs", exerciseIDs: ["squat", "rdl", "leg-extension", "leg-curl", "calf-raise", "cable-crunch"])
        switch perWeek {
        case ...2: return [fullA, fullB]
        case 3: return [fullA, fullB, fullC]
        case 4: return [upperA, lowerA, upperB, lowerB]
        case 5: return [push, pull, legs, upperB, lowerB]
        default:
            return [push, pull, legs,
                    TrainingDay(name: "Push 2", exerciseIDs: ["incline-db", "machine-press", "lateral-raise", "overhead-ext"]),
                    TrainingDay(name: "Pull 2", exerciseIDs: ["pull-up", "cable-row", "face-pull", "db-curl"]),
                    TrainingDay(name: "Legs 2", exerciseIDs: ["leg-press", "hip-thrust", "leg-curl", "seated-calf", "leg-raise"])]
        }
    }
}
