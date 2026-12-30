import Foundation

public enum ExerciseLibrary {
    public static let all: [Exercise] = [
        .init(id: "bench", name: "Bench press", primary: [.chest], secondary: [.triceps], repLow: 6, repHigh: 10),
        .init(id: "incline-db", name: "Incline dumbbell press", primary: [.chest], secondary: [.triceps, .shoulders], stepKg: 2),
        .init(id: "machine-press", name: "Machine chest press", primary: [.chest], secondary: [.triceps]),
        .init(id: "cable-fly", name: "Cable fly", primary: [.chest], repLow: 10, repHigh: 15),
        .init(id: "dip", name: "Dip", primary: [.chest, .triceps], repLow: 6, repHigh: 12, usesBodyweight: true),
        .init(id: "push-up", name: "Push-up", primary: [.chest], secondary: [.triceps], repLow: 10, repHigh: 20, usesBodyweight: true),

        .init(id: "pull-up", name: "Pull-up", primary: [.back], secondary: [.biceps], repLow: 6, repHigh: 12, usesBodyweight: true),
        .init(id: "pulldown", name: "Lat pulldown", primary: [.back], secondary: [.biceps]),
        .init(id: "barbell-row", name: "Barbell row", primary: [.back], secondary: [.biceps], repLow: 6, repHigh: 10),
        .init(id: "cable-row", name: "Seated cable row", primary: [.back], secondary: [.biceps]),
        .init(id: "db-row", name: "Dumbbell row", primary: [.back], secondary: [.biceps], stepKg: 2),
        .init(id: "chest-row", name: "Chest-supported row", primary: [.back], secondary: [.biceps, .shoulders]),

        .init(id: "ohp", name: "Overhead press", primary: [.shoulders], secondary: [.triceps], stepKg: 1.25, repLow: 6, repHigh: 10),
        .init(id: "db-press", name: "Dumbbell shoulder press", primary: [.shoulders], secondary: [.triceps], stepKg: 2),
        .init(id: "lateral-raise", name: "Lateral raise", primary: [.shoulders], stepKg: 1, repLow: 12, repHigh: 20),
        .init(id: "rear-fly", name: "Rear delt fly", primary: [.shoulders], stepKg: 1, repLow: 12, repHigh: 20),
        .init(id: "face-pull", name: "Face pull", primary: [.shoulders], secondary: [.back], repLow: 12, repHigh: 20),

        .init(id: "curl", name: "Barbell curl", primary: [.biceps], stepKg: 1.25),
        .init(id: "db-curl", name: "Dumbbell curl", primary: [.biceps], stepKg: 1, repLow: 8, repHigh: 14),
        .init(id: "hammer-curl", name: "Hammer curl", primary: [.biceps], stepKg: 1, repLow: 8, repHigh: 14),
        .init(id: "pushdown", name: "Triceps pushdown", primary: [.triceps], stepKg: 1.25, repLow: 10, repHigh: 15),
        .init(id: "overhead-ext", name: "Overhead triceps extension", primary: [.triceps], stepKg: 1.25, repLow: 10, repHigh: 15),
        .init(id: "skull-crusher", name: "Skull crusher", primary: [.triceps], stepKg: 1.25),

        .init(id: "squat", name: "Back squat", primary: [.quads], secondary: [.glutes], repLow: 6, repHigh: 10),
        .init(id: "front-squat", name: "Front squat", primary: [.quads], secondary: [.glutes], repLow: 6, repHigh: 10),
        .init(id: "leg-press", name: "Leg press", primary: [.quads], secondary: [.glutes], stepKg: 5),
        .init(id: "hack-squat", name: "Hack squat", primary: [.quads], secondary: [.glutes], stepKg: 5),
        .init(id: "split-squat", name: "Bulgarian split squat", primary: [.quads, .glutes], stepKg: 2),
        .init(id: "leg-extension", name: "Leg extension", primary: [.quads], repLow: 10, repHigh: 15),

        .init(id: "deadlift", name: "Deadlift", primary: [.hamstrings, .glutes], secondary: [.back, .quads], repLow: 5, repHigh: 8),
        .init(id: "rdl", name: "Romanian deadlift", primary: [.hamstrings], secondary: [.glutes], repLow: 6, repHigh: 10),
        .init(id: "leg-curl", name: "Leg curl", primary: [.hamstrings], repLow: 10, repHigh: 15),
        .init(id: "hip-thrust", name: "Hip thrust", primary: [.glutes], secondary: [.hamstrings], stepKg: 5),
        .init(id: "calf-raise", name: "Standing calf raise", primary: [.calves], repLow: 10, repHigh: 15),
        .init(id: "seated-calf", name: "Seated calf raise", primary: [.calves], repLow: 12, repHigh: 20),

        .init(id: "cable-crunch", name: "Cable crunch", primary: [.abs], repLow: 10, repHigh: 15),
        .init(id: "leg-raise", name: "Hanging leg raise", primary: [.abs], repLow: 8, repHigh: 15, usesBodyweight: true),
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static subscript(id: String) -> Exercise? { byID[id] }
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
