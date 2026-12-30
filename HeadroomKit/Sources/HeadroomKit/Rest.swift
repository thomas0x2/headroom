/// How long to rest between sets, in seconds.
public enum Rest {
    public static let choices = [60, 90, 120, 150, 180, 240, 300]

    /// Muscle growth gains little from resting past 90 seconds (Singer et al. 2024, doi 10.3389/fspor.2024.1429789),
    /// so that is the shortest suggestion. Bigger lifts get longer so that reps don't fall off; those times are judgement calls.
    public static func suggestion(for exercise: Exercise, after set: SetLog?) -> Int {
        let isCompound = exercise.primary.count + exercise.secondary.count > 1
        let usesLegs = !Set(exercise.primary).isDisjoint(with: [.quads, .hamstrings, .glutes])
        let base = !isCompound ? 90 : usesLegs ? 180 : 120
        return set?.rir == 0 ? base + 30 : base
    }
}

extension AppData {
    public func chosenRest(for exerciseID: String) -> Int? { restChoices?[exerciseID] }

    /// The lifter's own choice, or the suggestion.
    public func rest(for exercise: Exercise, after set: SetLog?) -> Int {
        chosenRest(for: exercise.id) ?? Rest.suggestion(for: exercise, after: set)
    }

    /// Nil goes back to the suggestion.
    public mutating func chooseRest(_ seconds: Int?, for exerciseID: String) {
        restChoices = restChoices ?? [:]
        restChoices![exerciseID] = seconds
    }
}
