import Foundation

/// A named set of training days. Weekly set targets aren't part of it: they belong to the lifter's muscles,
/// so they carry over when the lifter switches plans.
public struct TrainingPlan: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var days: [TrainingDay]
    public init(id: UUID = UUID(), name: String, days: [TrainingDay]) {
        self.id = id; self.name = name; self.days = days
    }

    /// Muscles that no exercise in the plan trains, not even as a helper.
    public var untrained: [Muscle] {
        let trained = Set(days.flatMap(\.exerciseIDs).compactMap { ExerciseLibrary[$0] }.flatMap { $0.primary + $0.secondary })
        return Muscle.allCases.filter { !trained.contains($0) }
    }
}

extension AppData {
    /// Stands in for the ID of a plan that was made before plans had one.
    private static let firstPlanID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    /// The plan the lifter is following.
    public var currentPlan: TrainingPlan {
        TrainingPlan(id: plan.planID ?? Self.firstPlanID, name: plan.planName ?? "My plan", days: plan.days)
    }

    public var otherPlans: [TrainingPlan] { savedPlans ?? [] }

    public func trainingPlan(_ id: UUID) -> TrainingPlan? {
        currentPlan.id == id ? currentPlan : otherPlans.first { $0.id == id }
    }

    public mutating func addPlan(_ new: TrainingPlan) { savedPlans = otherPlans + [new] }

    /// Changes a plan, whether or not it's the one being followed. The next workout stays the same day if that day still exists.
    public mutating func editPlan(_ id: UUID, _ change: (inout TrainingPlan) -> Void) {
        if currentPlan.id == id {
            var edited = currentPlan
            let next = plan.nextDay?.id
            let nextIndex = plan.days.isEmpty ? 0 : plan.nextDayIndex % plan.days.count
            change(&edited)
            plan.days = edited.days
            plan.planID = id
            plan.planName = edited.name
            // When the next day itself is deleted, the one after it takes its place.
            plan.nextDayIndex = edited.days.firstIndex { $0.id == next } ?? (nextIndex < edited.days.count ? nextIndex : 0)
        } else if let i = otherPlans.firstIndex(where: { $0.id == id }) {
            change(&savedPlans![i])
        }
    }

    /// Starts following another plan and keeps the old one. Weekly targets, limits, weights and the week of the block carry over.
    public mutating func follow(_ id: UUID) {
        guard let new = otherPlans.first(where: { $0.id == id }) else { return }
        let old = currentPlan
        savedPlans!.removeAll { $0.id == id }
        if !old.days.isEmpty { savedPlans!.append(old) }
        plan.days = new.days
        plan.planID = new.id
        plan.planName = new.name
        plan.nextDayIndex = 0
    }

    /// Only plans that aren't being followed can be deleted.
    public mutating func deletePlan(_ id: UUID) { savedPlans?.removeAll { $0.id == id } }

    /// Puts one exercise in another's place on a day of the current plan. Does nothing if the day already has it.
    public mutating func replaceInPlan(_ old: String, with new: String, dayID: UUID?) {
        guard let d = plan.days.firstIndex(where: { $0.id == dayID }), !plan.days[d].exerciseIDs.contains(new),
              let e = plan.days[d].exerciseIDs.firstIndex(of: old) else { return }
        plan.days[d].exerciseIDs[e] = new
    }

    // MARK: Changing the workout under way

    /// Gives a logged exercise's place to another one, with that exercise's own weight.
    public mutating func swapInWorkout(_ logID: UUID, to exercise: Exercise, now: Date) {
        guard let i = active?.exercises.firstIndex(where: { $0.id == logID }),
              !active!.exercises[i].sets.contains(where: \.isDone),
              !active!.exercises.contains(where: { $0.exerciseID == exercise.id }) else { return }
        let weight = Prescriber.weight(for: exercise, data: self, checkIn: active!.checkIn, now: now)
        active!.exercises[i].exerciseID = exercise.id
        active!.exercises[i].note = nil
        for s in active!.exercises[i].sets.indices {
            active!.exercises[i].sets[s].weightKg = weight
            active!.exercises[i].sets[s].reps = 0
            active!.exercises[i].sets[s].isTest = nil
        }
        updateEffort(at: i)
    }

    /// Adds two sets of an exercise to the end of the workout, and says so if they take a muscle past its limit.
    public mutating func addToWorkout(_ exercise: Exercise, limits: [Muscle: RecoveryLimit], now: Date) {
        guard let session = active, !session.exercises.contains(where: { $0.exerciseID == exercise.id }) else { return }
        let weight = Prescriber.weight(for: exercise, data: self, checkIn: session.checkIn, now: now)
        let set = { SetLog(weightKg: weight, rir: Effort.standard, targetRir: Effort.standard) }
        var log = ExerciseLog(exerciseID: exercise.id, sets: [set(), set()])
        let over = (exercise.primary + exercise.secondary).first { muscle in
            guard let limit = limits[muscle] else { return false }
            let planned = (session.exercises + [log]).reduce(0) {
                $0 + (ExerciseLibrary[$1.exerciseID]?.share(of: muscle) ?? 0) * Double($1.sets.count)
            }
            return Training.sets(for: muscle, inLastDays: 7, now: now, sessions: sessions) + planned > Double(limit.ceiling)
        }
        if let over { log.note = "This takes your \(over.name.lowercased()) past the weekly limit" }
        active!.exercises.append(log)
        updateEffort(at: active!.exercises.count - 1)
    }

    /// Takes an exercise out of the workout. One with finished sets stays, and so does the last one.
    public mutating func removeFromWorkout(_ logID: UUID) {
        guard let session = active, session.exercises.count > 1 else { return }
        active!.exercises.removeAll { $0.id == logID && !$0.sets.contains(where: \.isDone) }
    }
}

public enum PlanSuggester {
    /// A split for the number of days, using only exercises the lifter has the equipment for.
    public static func suggest(daysPerWeek: Int, equipment: Set<Equipment>) -> TrainingPlan {
        var timesUsed: [String: Int] = [:]
        let days = StarterPlan.days(perWeek: daysPerWeek).map { template in
            var day = template
            day.exerciseIDs = []
            for wanted in template.exerciseIDs.compactMap({ ExerciseLibrary[$0] }) {
                let choice: Exercise?
                if wanted.isAvailable(with: equipment), !day.exerciseIDs.contains(wanted.id) {
                    choice = wanted
                } else {
                    // The closest match that the week uses least. Something that only fits a second muscle isn't a replacement.
                    choice = ExerciseLibrary.alternatives(to: wanted, equipment: equipment)
                        .filter { $0.primary.contains(wanted.primary[0]) && !day.exerciseIDs.contains($0.id) && !template.exerciseIDs.contains($0.id) }
                        .enumerated().min { (timesUsed[$0.element.id, default: 0], $0.offset) < (timesUsed[$1.element.id, default: 0], $1.offset) }?.element
                }
                guard let choice else { continue }
                day.exerciseIDs.append(choice.id)
                timesUsed[choice.id, default: 0] += 1
            }
            return day
        }
        let name = switch daysPerWeek {
        case ...3: "Full body"
        case 4: "Upper and lower"
        case 5: "Push, pull, legs, upper, lower"
        default: "Push, pull, legs"
        }
        return TrainingPlan(name: name, days: days)
    }
}

extension Planner {
    /// Sets for each exercise if the lifter followed these days now, with their own targets and limits.
    public static func setPlan(for days: [TrainingDay], data: AppData, limits: [Muscle: RecoveryLimit]) -> SetPlan {
        var plan = data.plan
        plan.days = days
        return setPlan(for: plan, maxSetsPerSession: data.profile.maxSetsPerSession, limits: limits)
    }
}
