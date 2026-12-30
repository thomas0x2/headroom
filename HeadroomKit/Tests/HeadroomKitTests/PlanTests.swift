import Foundation
import Testing
@testable import HeadroomKit

@Suite struct LibraryTests {
    @Test func alternativesTrainTheSameMuscleWithTheEquipmentAtHand() {
        for exercise in ExerciseLibrary.all {
            for other in ExerciseLibrary.alternatives(to: exercise, equipment: [.dumbbells]) {
                #expect(other.id != exercise.id)
                #expect([.dumbbells, .bodyweight].contains(other.equipment))
                #expect(!Set(other.primary).isDisjoint(with: exercise.primary))
            }
            #expect(!ExerciseLibrary.alternatives(to: exercise).isEmpty, "\(exercise.id)")
        }
        // A press is closer to a press than a fly is.
        let order = ExerciseLibrary.alternatives(to: ExerciseLibrary["bench"]!).map(\.id)
        #expect(order.firstIndex(of: "db-bench")! < order.firstIndex(of: "cable-fly")!)
    }

    /// Every file in the app's Technique folder must open and belong to an exercise, or the app would silently leave it out.
    @Test func techniqueFilesAreValid() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../Headroom/Technique").standardizedFileURL
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { !$0.lastPathComponent.hasPrefix(".") }
        #expect(!files.isEmpty)
        for file in files {
            let name = file.deletingPathExtension().lastPathComponent
            switch file.pathExtension {
            case "json":
                #expect(ExerciseLibrary[name] != nil, "\(name)")
                let technique = try JSONDecoder().decode(Technique.self, from: Data(contentsOf: file))
                #expect(!technique.steps.isEmpty)
                #expect((technique.cues ?? []).map(\.at) == (technique.cues ?? []).map(\.at).sorted())
            case "mp4":
                let view = try #require(["-side", "-front"].first(where: name.hasSuffix), "\(name)")
                #expect(ExerciseLibrary[String(name.dropLast(view.count))] != nil, "\(name)")
            default: Issue.record("Unexpected file \(file.lastPathComponent)")
            }
        }
    }
}

@Suite struct SuggestionTests {
    static let kits: [Set<Equipment>] = (0..<16).map { bits in
        Set(Equipment.optional.enumerated().filter { bits >> $0.offset & 1 == 1 }.map(\.element))
    }

    @Test(arguments: 2...6, kits) func fitsTheEquipmentAndTrainsEveryMuscle(days: Int, kit: Set<Equipment>) {
        let plan = PlanSuggester.suggest(daysPerWeek: days, equipment: kit)
        #expect(plan.days.count == days)
        #expect(plan.untrained.isEmpty, "\(plan.untrained)")
        for day in plan.days {
            #expect(Set(day.exerciseIDs).count == day.exerciseIDs.count)
            #expect(day.exerciseIDs.count >= 3)
            for id in day.exerciseIDs { #expect(ExerciseLibrary[id]!.isAvailable(with: kit), "\(id)") }
        }
        let data = newData()
        let limits = RecoveryModel.limits(for: data, now: start)
        for (m, v) in Planner.volumes(Planner.setPlan(for: plan.days, data: data, limits: limits), days: plan.days) {
            #expect(v <= Double(limits[m]!.ceiling), "\(m)")
        }
    }

    @Test func aFullGymGetsTheUsualSplit() {
        for days in 2...6 {
            #expect(PlanSuggester.suggest(daysPerWeek: days, equipment: Set(Equipment.allCases)).days.map(\.exerciseIDs)
                    == StarterPlan.days(perWeek: days).map(\.exerciseIDs))
        }
    }
}

@Suite struct PlanLibraryTests {
    @Test func switchingKeepsTargetsHistoryAndTheOldPlan() {
        var data = newData()
        data.sessions = [benchSession(0)]
        data.plan.nextDayIndex = 2
        data.plan.week = 3
        let before = data
        let mine = TrainingPlan(name: "Mine", days: [TrainingDay(name: "Only", exerciseIDs: ["db-bench"])])
        data.addPlan(mine)
        data.follow(mine.id)
        #expect(data.currentPlan == mine)
        #expect(data.plan.nextDay?.name == "Only")
        #expect(data.plan.targets == before.plan.targets)
        #expect(data.plan.week == 3)
        #expect(data.sessions == before.sessions)
        #expect(data.otherPlans.map(\.days) == [before.plan.days])

        data.follow(data.otherPlans[0].id)
        #expect(data.plan.days == before.plan.days)
        #expect(data.otherPlans == [mine])
        data.deletePlan(mine.id)
        #expect(data.otherPlans.isEmpty)
    }

    @Test func editingDaysKeepsTheNextWorkout() {
        var data = newData()
        data.plan.nextDayIndex = 2
        let next = data.plan.nextDay!.id, id = data.currentPlan.id
        data.editPlan(id) { $0.days.remove(at: 0) }
        #expect(data.plan.nextDay?.id == next)
        data.editPlan(id) { $0.days.swapAt(0, 2) }
        #expect(data.plan.nextDay?.id == next)
        let following = data.plan.days[2].id
        data.editPlan(id) { $0.days.removeAll { $0.id == next } }
        #expect(data.plan.nextDay?.id == following)
        data.editPlan(id) { $0.days = [] }
        #expect(data.plan.nextDay == nil)
        data.editPlan(id) { $0.days = [TrainingDay(name: "New", exerciseIDs: [])] }
        #expect(data.plan.nextDay?.name == "New")
    }

    /// A new plan with new exercises must not read as a stall, a missed week or poor recovery.
    @Test func theAdaptivePlanGoesOnAfterASwitch() {
        var truth: [Muscle: Double] = [:]
        for m in Muscle.allCases { truth[m] = RecoveryModel.startingGuess(for: m, level: .intermediate) }
        var data = newData()
        var lifter = SyntheticLifter(trueLimits: truth, seed: 3)
        lifter.train(&data, from: start, until: day(28), weekdays: [0, 1, 3, 4])
        let new = PlanSuggester.suggest(daysPerWeek: 4, equipment: [.dumbbells])
        data.addPlan(new)
        data.follow(new.id)
        let switched = data.plan.targets
        lifter.train(&data, from: day(28), until: day(35), weekdays: [0, 1, 3, 4])
        Planner.advance(&data, now: day(35))
        for m in Muscle.allCases { #expect(abs(data.plan.targets[m]! - switched[m]!) <= 2, "\(m)") }
        let limits = RecoveryModel.limits(for: data, now: day(35))
        let items = Prescriber.prescribe(day: data.plan.nextDay!, data: data, limits: limits, checkIn: nil, now: day(35))
        #expect(items.contains { $0.weightKg != nil && !$0.exercise.usesBodyweight })
        lifter.train(&data, from: day(35), until: day(28 + 7 * 20), weekdays: [0, 1, 3, 4])
        for m in Muscle.allCases { #expect(Training.sets(for: m, inDays: 7, before: day(28 + 7 * 20), sessions: data.sessions) <= truth[m]! + 1, "\(m)") }
    }

    @Test func opensLogsSavedBeforePlansHadNames() throws {
        var data = newData()
        data.profile.equipment = [.dumbbells]
        data.addPlan(TrainingPlan(name: "Other", days: []))
        data.editPlan(data.currentPlan.id) { $0.name = "Named" }
        var json = try JSONSerialization.jsonObject(with: Storage.encode(data)) as! [String: Any]
        #expect(json.removeValue(forKey: "savedPlans") != nil)
        var plan = json["plan"] as! [String: Any], profile = json["profile"] as! [String: Any]
        #expect(plan.removeValue(forKey: "planID") != nil && plan.removeValue(forKey: "planName") != nil)
        #expect(profile.removeValue(forKey: "equipmentChoice") != nil)
        json["plan"] = plan; json["profile"] = profile
        let old = try Storage.decode(JSONSerialization.data(withJSONObject: json))
        #expect(old.currentPlan.name == "My plan")
        #expect(old.otherPlans.isEmpty)
        #expect(old.profile.equipment == Set(Equipment.allCases))
    }
}

@Suite struct WorkoutChangeTests {
    func working() -> AppData {
        var data = newData()
        let limits = RecoveryModel.limits(for: data, now: start)
        let items = Prescriber.prescribe(day: data.plan.days[0], data: data, limits: limits, checkIn: nil, now: start)
        data.active = Prescriber.makeSession(day: data.plan.days[0], prescriptions: items, checkIn: nil, data: data, now: start)
        return data
    }

    @Test func swappingUsesTheOtherExercisesOwnWeight() {
        var data = working()
        data.sessions = [WorkoutSession(date: day(-3), name: "Old", exercises: [ExerciseLog(exerciseID: "db-bench", sets: [SetLog(weightKg: 30, reps: 9, rir: 2, isDone: true)])])]
        let count = data.active!.exercises[0].sets.count
        data.swapInWorkout(data.active!.exercises[0].id, to: ExerciseLibrary["db-bench"]!, now: start)
        #expect(data.active!.exercises[0].exerciseID == "db-bench")
        #expect(data.active!.exercises[0].sets.map(\.weightKg) == Array(repeating: 30, count: count))
        #expect(data.active!.exercises[0].sets.allSatisfy { $0.reps == 10 })
    }

    @Test func finishedSetsAreNeverSwappedOrRemoved() {
        var data = working()
        data.active!.exercises[0].sets[0].isDone = true
        let before = data
        data.swapInWorkout(data.active!.exercises[0].id, to: ExerciseLibrary["db-bench"]!, now: start)
        data.removeFromWorkout(data.active!.exercises[0].id)
        #expect(data == before)
    }

    @Test func swappingInThePlanNeverMakesADuplicate() {
        var data = newData()
        let first = data.plan.days[0]
        data.replaceInPlan("bench", with: "db-bench", dayID: first.id)
        #expect(data.plan.days[0].exerciseIDs == ["db-bench"] + first.exerciseIDs.dropFirst())
        let after = data
        data.replaceInPlan("db-bench", with: first.exerciseIDs[1], dayID: first.id)
        #expect(data == after)
    }

    @Test func addingPastTheLimitSaysSo() {
        var data = working()
        var limits = RecoveryModel.limits(for: data, now: start)
        data.addToWorkout(ExerciseLibrary["leg-extension"]!, limits: limits, now: start)
        #expect(data.active!.exercises.last!.sets.count == 2)
        #expect(data.active!.exercises.last!.note == nil)
        limits[.calves]!.ceiling = 1
        data.addToWorkout(ExerciseLibrary["calf-raise"]!, limits: limits, now: start)
        #expect(data.active!.exercises.last!.note != nil)
        data.removeFromWorkout(data.active!.exercises.last!.id)
        #expect(data.active!.exercises.last!.exerciseID == "leg-extension")
    }
}
