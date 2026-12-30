import Foundation

public typealias SetPlan = [UUID: [String: Int]]

public enum Planner {
    public static let maxSetsPerExercise = 6
    /// More than this for one muscle in one session adds little.
    public static let maxMuscleSetsPerSession = 10.0
    public static let minimumTarget = 4
    public static let maintenanceTarget = 6
    /// New blocks start at this share of the ceiling. The limit is a cap, not a goal.
    static let startingShare = 0.6

    // MARK: Weekly targets

    public static func newPlan(days: [TrainingDay], profile: Profile, limits: [Muscle: RecoveryLimit], now: Date) -> PlanState {
        var plan = PlanState(days: days, weekStart: Training.calendar.startOfDay(for: now))
        startBlock(&plan, profile: profile, limits: limits, change: .start)
        return plan
    }

    static func startBlock(_ plan: inout PlanState, profile: Profile, limits: [Muscle: RecoveryLimit], change: TargetChange) {
        plan.phase = .build
        plan.week = 1
        for muscle in Muscle.allCases {
            let ceiling = limits[muscle]!.ceiling
            if profile.priority(muscle) == .maintain {
                plan.targets[muscle] = min(maintenanceTarget, ceiling)
                plan.changes[muscle] = .maintain
            } else {
                plan.targets[muscle] = min(ceiling, max(minimumTarget, Int((Double(ceiling) * startingShare).rounded())))
                plan.changes[muscle] = change
            }
        }
    }

    /// Moves the plan on when a week has passed. Returns true if anything changed.
    @discardableResult
    public static func advance(_ data: inout AppData, now: Date) -> Bool {
        let calendar = Training.calendar
        let today = calendar.startOfDay(for: now)
        let elapsed = calendar.dateComponents([.day], from: data.plan.weekStart, to: today).day ?? 0
        guard elapsed >= 7 else { return false }

        let limits = RecoveryModel.limits(for: data, now: now)
        let sessions = data.sessions
        let weekStart = data.plan.weekStart
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStart)!
        // Keep the same weekday unless the lifter has been away.
        let newStart = calendar.date(byAdding: .day, value: elapsed / 7 * 7, to: weekStart)!
        defer { data.plan.weekStart = newStart }

        if let last = sessions.last?.date, now.timeIntervalSince(last) > 14 * 86_400 {
            startBlock(&data.plan, profile: data.profile, limits: limits, change: .restart)
            return true
        }
        if data.plan.phase == .deload {
            // Go back to the sets that were working before the easy week.
            data.plan.phase = .build
            data.plan.week = 1
            for muscle in Muscle.allCases {
                data.plan.targets[muscle] = min(data.plan.targets[muscle] ?? minimumTarget, limits[muscle]!.ceiling)
                data.plan.changes[muscle] = data.profile.priority(muscle) == .maintain ? .maintain : .afterDeload
            }
            return true
        }
        let thisWeek = sessions.filter { $0.date >= weekStart && $0.date < weekEnd }
        guard !thisWeek.isEmpty else { return true }

        var strainByMuscle: [Muscle: Double] = [:]
        // Anyone can have a bad day, so sets come down only after two bad sessions in a row.
        var overreached: Set<Muscle> = []
        for muscle in Muscle.allCases {
            let all = Evidence.observations(for: muscle, sessions: sessions)
            let recent = all.filter { $0.date >= weekStart }
            guard !recent.isEmpty else { continue }
            let strain = recent.map(\.strain).reduce(0, +) / Double(recent.count)
            strainByMuscle[muscle] = strain
            let twoInARow = zip(all, all.dropFirst()).contains { $0.strained && $1.strained && $1.date >= weekStart }
            if strain > 0.6, twoInARow { overreached.insert(muscle) }
        }

        let strained = overreached.count
        // An easy week is for fatigue that has built up. Time alone is no reason for one.
        if strained >= 3, strained * 2 >= strainByMuscle.count {
            data.plan.phase = .deload
            data.plan.week = 1
            return true
        }

        let planned = volumes(setPlan(for: data.plan, maxSetsPerSession: data.profile.maxSetsPerSession, limits: limits), days: data.plan.days)
        for muscle in Muscle.allCases {
            let ceiling = limits[muscle]!.ceiling
            let current = data.plan.targets[muscle] ?? minimumTarget
            if data.profile.priority(muscle) == .maintain {
                data.plan.targets[muscle] = min(maintenanceTarget, ceiling)
                data.plan.changes[muscle] = .maintain
                continue
            }
            let done = thisWeek.reduce(0) { $0 + Training.sets(for: muscle, in: $1) }
            let strain = strainByMuscle[muscle] ?? 0.4
            var (next, change): (Int, TargetChange)
            if overreached.contains(muscle) { (next, change) = (current - 2, .down) }
            else if done < 0.75 * (planned[muscle] ?? 0) { (next, change) = (current, .missed) }
            else if strain >= 0.35 { (next, change) = (current, .hold) }
            else if (planned[muscle] ?? 0) + 1 < Double(current) { (next, change) = (Int((planned[muscle] ?? 0).rounded(.up)) + 1, .planFull) }
            else if Evidence.isProgressing(muscle, sessions: sessions, now: now) ?? true { (next, change) = (current, .progressing) }
            // Give an added set a week to work before adding another.
            else if data.plan.changes[muscle] == .up { (next, change) = (current, .hold) }
            else { (next, change) = (current + 1, .up) }
            if next > ceiling {
                change = current > ceiling ? .down : .atLimit
                next = ceiling
            }
            data.plan.targets[muscle] = max(min(minimumTarget, ceiling), next)
            data.plan.changes[muscle] = change
        }
        data.plan.week += 1
        return true
    }

    // MARK: Sets per exercise

    /// Spreads the weekly targets over the plan's exercises without taking any muscle past its ceiling.
    public static func setPlan(for plan: PlanState, maxSetsPerSession: Int, limits: [Muscle: RecoveryLimit]) -> SetPlan {
        struct Slot { var day: Int; var exercise: Exercise; var sets: Int }
        var slots: [Slot] = []
        for (d, day) in plan.days.enumerated() {
            for id in day.exerciseIDs { if let e = ExerciseLibrary[id] { slots.append(Slot(day: d, exercise: e, sets: 2)) } }
        }
        func weekly(_ m: Muscle) -> Double { slots.reduce(0) { $0 + $1.exercise.share(of: m) * Double($1.sets) } }
        func daily(_ m: Muscle, _ d: Int) -> Double {
            slots.reduce(0) { $0 + ($1.day == d ? $1.exercise.share(of: m) * Double($1.sets) : 0) }
        }
        func ceiling(_ m: Muscle) -> Double { Double(limits[m]!.ceiling) }

        // Trim first if even two sets each is too much.
        for muscle in Muscle.allCases {
            while weekly(muscle) > ceiling(muscle) {
                guard let i = slots.indices.filter({ slots[$0].sets > 0 && slots[$0].exercise.share(of: muscle) > 0 })
                    .max(by: { (slots[$0].exercise.share(of: muscle), slots[$0].sets, $0) < (slots[$1].exercise.share(of: muscle), slots[$1].sets, $1) })
                else { break }
                slots[i].sets -= 1
            }
        }

        while true {
            var volume: [Muscle: Double] = [:]
            for m in Muscle.allCases { volume[m] = weekly(m) }
            var best: (index: Int, score: Double)?
            for i in slots.indices {
                let slot = slots[i]
                guard slot.sets < maxSetsPerExercise,
                      slots.reduce(0, { $0 + ($1.day == slot.day ? $1.sets : 0) }) < maxSetsPerSession else { continue }
                var gain = 0.0
                var allowed = true
                for m in slot.exercise.primary + slot.exercise.secondary {
                    let share = slot.exercise.share(of: m)
                    let need = max(0, Double(plan.targets[m] ?? 0) - volume[m]!)
                    gain += min(share, need) - 0.5 * (share - min(share, need))
                    if volume[m]! + share > ceiling(m) || daily(m, slot.day) + share > maxMuscleSetsPerSession { allowed = false }
                }
                guard allowed, gain > 0 else { continue }
                let score = gain - 0.15 * Double(slot.sets)
                if best == nil || score > best!.score + 1e-9 { best = (i, score) }
            }
            guard let best else { break }
            slots[best.index].sets += 1
        }

        var result: SetPlan = [:]
        for day in plan.days { result[day.id] = [:] }
        for slot in slots {
            let sets = plan.phase == .deload ? Int((Double(slot.sets) / 2).rounded(.up)) : slot.sets
            result[plan.days[slot.day].id]![slot.exercise.id, default: 0] += sets
        }
        return result
    }

    /// Weekly sets for each muscle if every day of the plan is done once.
    public static func volumes(_ setPlan: SetPlan, days: [TrainingDay]) -> [Muscle: Double] {
        var result: [Muscle: Double] = [:]
        for day in days {
            for (id, sets) in setPlan[day.id] ?? [:] {
                guard let e = ExerciseLibrary[id] else { continue }
                for m in e.primary + e.secondary { result[m, default: 0] += e.share(of: m) * Double(sets) }
            }
        }
        return result
    }
}

public struct Prescription: Hashable, Sendable, Identifiable {
    public var id: String { exercise.id }
    public var exercise: Exercise
    public var sets: Int
    /// Reps to leave in reserve in each set.
    public var targets: [Int] = []
    /// The last set goes to failure, to see how well the lifter judges reps in reserve.
    public var isTest = false
    /// Nil until the exercise has been logged once.
    public var weightKg: Double?
    public var note: String?
}

public enum Prescriber {
    /// Today's sets and weights for a training day, adjusted to how the lifter feels.
    public static func prescribe(day: TrainingDay, data: AppData, limits: [Muscle: RecoveryLimit],
                                 checkIn: CheckIn?, now: Date) -> [Prescription] {
        let plan = Planner.setPlan(for: data.plan, maxSetsPerSession: data.profile.maxSetsPerSession, limits: limits)[day.id] ?? [:]
        let deload = data.plan.phase == .deload
        let lowEnergy = checkIn?.energy == .low

        var items: [Prescription] = day.exerciseIDs.compactMap { id in
            guard let exercise = ExerciseLibrary[id] else { return nil }
            var sets = plan[id] ?? 0
            var note: String?
            let soreMuscle = exercise.primary.first { checkIn?.soreness[$0] == .stillSore }
            if let soreMuscle, sets > 1 {
                let cut = max(1, Int((Double(sets) * 0.4).rounded()))
                sets -= cut
                note = "\(soreMuscle.name) still sore: \(cut) \(cut == 1 ? "set" : "sets") off"
            } else if lowEnergy, sets > 2 {
                sets -= 1
                note = "Low energy: 1 set off"
            }
            let holdBack = AppData.holdsBack(exercise, checkIn: checkIn)
            let weight = nextWeight(for: exercise, sessions: data.sessions, unit: data.profile.unit,
                                    hold: holdBack, deload: deload, now: now)
            return Prescription(exercise: exercise, sets: sets, weightKg: weight, note: note)
        }

        // Extra sessions can bring the rolling week over the limit even when the plan itself is under it.
        for muscle in Muscle.allCases {
            let recent = Training.sets(for: muscle, inLastDays: 7, now: now, sessions: data.sessions)
            let room = Double(limits[muscle]!.ceiling) - recent
            func today() -> Double { items.reduce(0) { $0 + $1.exercise.share(of: muscle) * Double($1.sets) } }
            while today() > max(0, room) {
                guard let i = items.indices.last(where: { items[$0].sets > 0 && items[$0].exercise.primary.contains(muscle) }) else { break }
                items[i].sets -= 1
                items[i].note = "\(muscle.name) near its weekly limit: fewer sets"
            }
        }
        items.removeAll { $0.sets == 0 }

        let fresh = items.filter { $0.sets > 1 && !AppData.holdsBack($0.exercise, checkIn: checkIn) }.map(\.exercise)
        let test = Effort.test(among: fresh, data: data, now: now)
        let correction = Effort.correction(sessions: data.sessions)
        for i in items.indices {
            let exercise = items[i].exercise
            items[i].targets = Effort.targets(for: exercise, sets: items[i].sets, deload: deload,
                                              holdBack: AppData.holdsBack(exercise, checkIn: checkIn), correction: correction)
            if exercise.id == test {
                items[i].isTest = true
                items[i].targets[items[i].sets - 1] = 0
            }
        }
        return items
    }

    /// Weight for an exercise that replaces another one mid-workout.
    public static func weight(for exercise: Exercise, data: AppData, checkIn: CheckIn?, now: Date) -> Double? {
        return nextWeight(for: exercise, sessions: data.sessions, unit: data.profile.unit,
                          hold: AppData.holdsBack(exercise, checkIn: checkIn), deload: data.plan.phase == .deload, now: now)
    }

    /// Keeps the weight until every set reaches the top of the rep range, then adds a step.
    static func nextWeight(for exercise: Exercise, sessions: [WorkoutSession], unit: WeightUnit,
                           hold: Bool, deload: Bool, now: Date) -> Double? {
        // The sets at the heaviest weight, from the last two workouts with this exercise.
        let lastTwo = Array(sessions.reversed().lazy.filter { !$0.isDeload }.compactMap { session -> (date: Date, weight: Double, top: [SetLog])? in
            let sets = session.exercises.filter { $0.exerciseID == exercise.id }.flatMap(\.sets).filter(\.countsTowardVolume)
            guard !sets.isEmpty else { return nil }
            let weight = sets.compactMap(\.weightKg).max() ?? 0
            return (session.date, weight, sets.filter { ($0.weightKg ?? 0) == weight })
        }.prefix(2))
        guard let (date, weight, top) = lastTwo.first else { return exercise.usesBodyweight ? 0 : nil }

        // Sets that were much harder than asked. Going close to failure on purpose doesn't count.
        let guessed = top.filter { !$0.isTestSet }
        let tooHard = guessed.reduce(0) { $0 + $1.target - $1.rir } > guessed.count
        let step = exercise.step(in: unit)
        func lighter(_ factor: Double) -> Double {
            max(0, min(exercise.rounded(weight * factor, unit: unit), weight - step))
        }

        if deload || now.timeIntervalSince(date) > 21 * 86_400 { return lighter(0.9) }
        // Reps drop from set to set, so one short set at the end doesn't mean the weight is too heavy.
        // One bad day doesn't either, so it takes two in a row.
        let tooHeavy = lastTwo.allSatisfy { $0.top.filter { $0.reps < exercise.repLow }.count * 2 >= $0.top.count }
        if lastTwo.count == 2, tooHeavy { return lighter(0.95) }
        if hold || tooHard { return weight }
        return top.allSatisfy { $0.reps >= exercise.repHigh } ? weight + step : weight
    }

    /// Turns a prescription into a session that is ready to log.
    public static func makeSession(day: TrainingDay, prescriptions: [Prescription], checkIn: CheckIn?,
                                   data: AppData, now: Date) -> WorkoutSession {
        WorkoutSession(date: now, dayID: day.id, name: day.name, checkIn: checkIn,
                       exercises: prescriptions.map { p in
                           ExerciseLog(exerciseID: p.exercise.id,
                                       sets: p.targets.enumerated().map { i, target in
                                           SetLog(weightKg: p.weightKg, rir: target, targetRir: target,
                                                  isTest: p.isTest && i == p.targets.count - 1 ? true : nil)
                                       },
                                       note: p.note)
                       },
                       isDeload: data.plan.phase == .deload, bodyweightKg: data.profile.bodyweightKg)
    }
}

extension AppData {
    /// Files the active session, keeping only the sets that were done, and moves on to the next day.
    public mutating func finishActive() {
        guard var session = active else { return }
        active = nil
        session.exercises = session.exercises.compactMap { log in
            var log = log
            log.sets.removeAll { !$0.isDone }
            return log.sets.isEmpty ? nil : log
        }
        guard !session.exercises.isEmpty else { return }
        sessions.append(session)
        sessions.sort { $0.date < $1.date }
        if let index = plan.days.firstIndex(where: { $0.id == session.dayID }) {
            plan.nextDayIndex = (index + 1) % plan.days.count
        }
    }
}

extension Planner {
    /// Changes a muscle's goal and gives it a fitting target straight away.
    public static func setPriority(_ priority: Priority, for muscle: Muscle, data: inout AppData, limits: [Muscle: RecoveryLimit]) {
        guard data.profile.priority(muscle) != priority, let ceiling = limits[muscle]?.ceiling else { return }
        data.profile.priorities[muscle] = priority
        if priority == .maintain {
            data.plan.targets[muscle] = min(maintenanceTarget, ceiling)
            data.plan.changes[muscle] = .maintain
        } else {
            data.plan.targets[muscle] = min(ceiling, max(minimumTarget, Int((Double(ceiling) * startingShare).rounded())))
            data.plan.changes[muscle] = .start
        }
    }
}
