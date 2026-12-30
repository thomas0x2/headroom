import Foundation

/// How close to failure to take each set, and how well the lifter judges that.
public enum Effort {
    static let standard = 2
    static let easy = 4
    /// Days between tests: closer together until there are a few, then only now and then.
    static let daysBetweenFirstTests = 14.0
    static let daysBetweenTests = 42.0

    /// Reps left to aim for in each set, as the lifter feels them.
    static func targets(for exercise: Exercise, sets: Int, deload: Bool, holdBack: Bool, correction: Int) -> [Int] {
        guard !deload else { return Array(repeating: easy, count: sets) }
        // What is learned on small lifts never pushes a heavy barbell lift closer to failure.
        let correction = exercise.equipment == .barbell && exercise.isCompound ? min(0, correction) : correction
        let base = max(1, standard - correction)
        var result = Array(repeating: base, count: sets)
        if sets > 0, !holdBack, exercise.canPushLastSet { result[sets - 1] = base - 1 }
        return result
    }

    /// How many more reps the lifter really had than they thought, from their latest tests. Positive means they stop too early.
    /// Pulled toward zero while there are few tests.
    static func error(sessions: [WorkoutSession]) -> Double {
        let errors = tests(in: sessions).compactMap(\.set.guessError).suffix(6)
        return Double(errors.reduce(0, +)) / Double(errors.count + 2)
    }

    /// The error in whole reps. One odd test can't move it far.
    static func correction(sessions: [WorkoutSession]) -> Int {
        min(2, max(-1, Int(error(sessions: sessions).rounded())))
    }

    static func tests(in sessions: [WorkoutSession]) -> [(date: Date, exerciseID: String, set: SetLog)] {
        sessions.flatMap { session in
            session.exercises.flatMap { log in
                log.sets.filter { $0.isTestSet && $0.isDone }.map { (session.date, log.exerciseID, $0) }
            }
        }
    }

    /// The exercise whose last set should be taken to failure today, if a test is due. At most one per workout.
    static func test(among candidates: [Exercise], data: AppData, now: Date) -> String? {
        guard data.plan.phase == .build else { return nil }
        let done = tests(in: data.sessions)
        let wait = done.count < 3 ? daysBetweenFirstTests : daysBetweenTests
        if let last = [done.last?.date, data.testSkipped].compactMap({ $0 }).max(), now.timeIntervalSince(last) < wait * 86_400 { return nil }
        // The weight has to be a familiar one.
        let known = candidates.filter { exercise in
            exercise.canTestToFailure && data.sessions.filter { s in !s.isDeload && s.exercises.contains { $0.exerciseID == exercise.id } }.count >= 2
        }
        func lastTested(_ e: Exercise) -> Date { done.last { $0.exerciseID == e.id }?.date ?? .distantPast }
        return known.enumerated().min { (lastTested($0.element), $0.offset) < (lastTested($1.element), $1.offset) }?.element.id
    }
}

extension Exercise {
    /// Failing a rep here is harmless, so the last set can go close to failure.
    public var canPushLastSet: Bool {
        if equipment == .machines || equipment == .cables { return true }
        let risky: Set<String> = ["skull-crusher", "db-overhead-ext", "db-fly", "nordic-curl", "ab-wheel"]
        return !isCompound && !risky.contains(id)
    }

    var canTestToFailure: Bool { canPushLastSet && !isCompound }
}

extension SetLog {
    public var isTestSet: Bool { isTest == true }

    /// For a finished test: reps the lifter really had left when it felt like two, minus those two.
    var guessError: Int? {
        guard isTestSet, isDone, let feltAt = feltTwoLeftAt, feltAt <= reps else { return nil }
        return reps - feltAt - Effort.standard
    }
}

extension AppData {
    /// Low energy and sore muscles are reasons to keep today's effort down.
    static func holdsBack(_ exercise: Exercise, checkIn: CheckIn?) -> Bool {
        checkIn?.energy == .low || exercise.primary.contains { (checkIn?.soreness[$0] ?? .recovered) != .recovered }
    }

    /// Gives the unfinished sets of an exercise the right effort after sets were added, removed or swapped.
    /// Keeps a number the lifter has changed.
    mutating func updateEffort(at i: Int) {
        guard let session = active, let exercise = ExerciseLibrary[session.exercises[i].exerciseID] else { return }
        var sets = session.exercises[i].sets
        let targets = Effort.targets(for: exercise, sets: sets.count, deload: session.isDeload,
                                     holdBack: Self.holdsBack(exercise, checkIn: session.checkIn), correction: Effort.correction(sessions: sessions))
        let hasTest = sets.contains { $0.isTestSet && !$0.isDone }
        for s in sets.indices where !sets[s].isDone {
            let isTest = hasTest && s == sets.count - 1
            let target = isTest ? 0 : targets[s]
            if sets[s].rir == sets[s].target { sets[s].rir = target }
            sets[s].targetRir = target
            sets[s].isTest = isTest ? true : nil
        }
        active!.exercises[i].sets = sets
    }

    public mutating func addSet(to logID: UUID) {
        guard let i = active?.exercises.firstIndex(where: { $0.id == logID }), let last = active!.exercises[i].sets.last else { return }
        active!.exercises[i].sets.append(SetLog(weightKg: last.weightKg, rir: last.target, targetRir: last.target))
        updateEffort(at: i)
    }

    /// Finished sets stay, and so does the only one.
    public mutating func removeLastSet(from logID: UUID) {
        guard let i = active?.exercises.firstIndex(where: { $0.id == logID }), active!.exercises[i].sets.count > 1,
              let last = active!.exercises[i].sets.last, !last.isDone else { return }
        active!.exercises[i].sets.removeLast()
        // The test moves to the set that is last now.
        if last.isTestSet, !active!.exercises[i].sets.last!.isDone { active!.exercises[i].sets[active!.exercises[i].sets.count - 1].isTest = true }
        updateEffort(at: i)
    }

    /// Makes the test an ordinary set and waits a while before asking again.
    public mutating func skipTest(in logID: UUID, now: Date) {
        guard let i = active?.exercises.firstIndex(where: { $0.id == logID }) else { return }
        for s in active!.exercises[i].sets.indices where !active!.exercises[i].sets[s].isDone { active!.exercises[i].sets[s].isTest = nil }
        updateEffort(at: i)
        testSkipped = now
    }
}
