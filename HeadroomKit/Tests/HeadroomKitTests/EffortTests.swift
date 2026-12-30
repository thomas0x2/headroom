import Foundation
import Testing
@testable import HeadroomKit

@Suite struct EffortTests {
    let fly = ExerciseLibrary["cable-fly"]!, bench = ExerciseLibrary["bench"]!

    func targets(_ e: Exercise, deload: Bool = false, hold: Bool = false, correction: Int = 0) -> [Int] {
        Effort.targets(for: e, sets: 3, deload: deload, holdBack: hold, correction: correction)
    }

    func session(_ n: Int, _ id: String = "cable-fly", sets: [SetLog]) -> WorkoutSession {
        WorkoutSession(date: day(n), name: "Test", exercises: [ExerciseLog(exerciseID: id, sets: sets)])
    }

    func test(_ n: Int, reps: Int = 14, feltAt: Int?) -> WorkoutSession {
        session(n, sets: [SetLog(weightKg: 20, reps: reps, rir: 0, isDone: true, targetRir: 0, isTest: true, feltTwoLeftAt: feltAt)])
    }

    @Test func onlySafeLastSetsGoCloseToFailure() {
        #expect(targets(fly) == [2, 2, 1])
        #expect(targets(ExerciseLibrary["machine-press"]!) == [2, 2, 1])
        #expect(targets(ExerciseLibrary["lateral-raise"]!) == [2, 2, 1])
        for id in ["bench", "squat", "deadlift", "skull-crusher", "db-bench", "pull-up"] { #expect(targets(ExerciseLibrary[id]!) == [2, 2, 2], "\(id)") }
        #expect(targets(fly, hold: true) == [2, 2, 2])
        #expect(targets(fly, deload: true) == [4, 4, 4])
    }

    @Test func testsCorrectTheTargetButNeverPushHeavyBarbellLifts() {
        #expect(targets(fly, correction: 1) == [1, 1, 0])
        #expect(targets(fly, correction: -1) == [3, 3, 2])
        #expect(targets(bench, correction: 2) == [2, 2, 2])
        #expect(targets(bench, correction: -1) == [3, 3, 3])
    }

    @Test func theCorrectionNeedsMoreThanOneSmallMiss() {
        #expect(Effort.correction(sessions: []) == 0)
        #expect(Effort.correction(sessions: [test(0, feltAt: 11)]) == 0)
        #expect(Effort.correction(sessions: [test(0, feltAt: 11), test(14, feltAt: 11)]) == 1)
        #expect(Effort.correction(sessions: [test(0, feltAt: 14), test(14, feltAt: 14), test(28, feltAt: 14)]) == -1)
        #expect(Effort.correction(sessions: [test(0, feltAt: nil), test(1, feltAt: 20)]) == 0)
    }

    @Test func goingCloseToFailureOnPurposeStillRaisesTheWeight() {
        func next(_ sets: [SetLog]) -> Double? {
            Prescriber.nextWeight(for: fly, sessions: [session(0, sets: sets)], unit: .kg, hold: false, deload: false, now: day(3))
        }
        func set(_ target: Int, _ rir: Int, test: Bool? = nil) -> SetLog { SetLog(weightKg: 20, reps: 15, rir: rir, isDone: true, targetRir: target, isTest: test) }
        #expect(next([set(2, 2), set(2, 2), set(1, 0)]) == 22.5)
        #expect(next([set(1, 0)]) == 22.5)
        #expect(next([set(1, 1), set(1, 1), set(0, 0)]) == 22.5)
        #expect(next([set(2, 2), set(0, 0, test: true)]) == 22.5)
        #expect(next([set(2, 0), set(2, 0), set(1, 0)]) == 20)
    }

    @Test func aTestDoesNotMakeTheNextSessionLookWeak() {
        let normal = [SetLog(weightKg: 20, reps: 12, rir: 2, isDone: true)]
        var tested = test(3, reps: 17, feltAt: 12)
        tested.exercises[0].sets.insert(normal[0], at: 0)
        let o = Evidence.observations(for: .chest, sessions: [session(0, sets: normal), tested, session(6, sets: normal)])
        #expect(o.last!.performanceChange == 0)
    }

    /// A chest day with a familiar cable fly.
    func ready(_ extra: [WorkoutSession] = []) -> AppData {
        var data = newData()
        data.plan.days = [TrainingDay(name: "Chest", exerciseIDs: ["bench", "cable-fly"])]
        let normal = [SetLog(weightKg: 20, reps: 12, rir: 2, isDone: true)]
        data.sessions = [session(-20, sets: normal), session(-17, sets: normal)] + extra
        return data
    }

    func items(_ data: AppData, _ checkIn: CheckIn? = nil, at n: Int = 0) -> [Prescription] {
        Prescriber.prescribe(day: data.plan.days[0], data: data, limits: RecoveryModel.limits(for: data, now: day(n)), checkIn: checkIn, now: day(n))
    }

    @Test func testsComeNowAndThenOnFamiliarSafeExercises() {
        #expect(items(ready()).map(\.isTest) == [false, true])
        #expect(items(ready()).last!.targets.last == 0)
        #expect(!items(newData()).contains { $0.isTest })
        #expect(!items(ready([test(-10, feltAt: 12)])).contains { $0.isTest })
        #expect(items(ready([test(-15, feltAt: 12)])).contains { $0.isTest })
        #expect(!items(ready([test(-16, feltAt: 12), test(-16, feltAt: 12), test(-15, feltAt: 12)])).contains { $0.isTest })
        #expect(!items(ready(), CheckIn(energy: .low)).contains { $0.isTest })
        #expect(!items(ready(), CheckIn(soreness: [.chest: .slightlySore])).contains { $0.isTest })
        var easy = ready()
        easy.plan.phase = .deload
        #expect(!items(easy).contains { $0.isTest })
    }

    @Test func effortFollowsChangesToTheWorkout() {
        var data = ready()
        data.active = Prescriber.makeSession(day: data.plan.days[0], prescriptions: items(data), checkIn: nil, data: data, now: start)
        let id = data.active!.exercises[1].id
        func sets() -> [SetLog] { data.active!.exercises[1].sets }
        let count = sets().count
        data.addSet(to: id)
        #expect(sets().count == count + 1)
        #expect(sets().filter(\.isTestSet).count == 1 && sets().last!.isTestSet)
        #expect(sets().dropLast().allSatisfy { $0.rir == 2 })
        data.removeLastSet(from: id)
        #expect(sets().last!.isTestSet && sets().last!.rir == 0)
        data.skipTest(in: id, now: start)
        #expect(!sets().contains { $0.isTestSet } && sets().last!.rir == 1)
        #expect(!items(data, at: 10).contains { $0.isTest })
        data.swapInWorkout(id, to: ExerciseLibrary["db-bench"]!, now: start)
        #expect(sets().allSatisfy { $0.rir == 2 })
    }

    @Test func aLifterWhoStopsEarlyIsFoundOut() {
        var truth: [Muscle: Double] = [:]
        for m in Muscle.allCases { truth[m] = 20 }
        for error in [0, 2] {
            var data = newData()
            var lifter = SyntheticLifter(trueLimits: truth, seed: 9)
            lifter.guessError = error
            lifter.train(&data, from: start, until: day(7 * 30), weekdays: [0, 1, 3, 4])
            let count = Effort.tests(in: data.sessions).count
            #expect((5...9).contains(count), "\(count)")
            #expect(Effort.correction(sessions: data.sessions) == (error == 0 ? 0 : error), "\(Effort.error(sessions: data.sessions))")
        }
    }

    @Test func timeAloneStartsNoEasyWeek() {
        var data = newData()
        data.plan.days = [TrainingDay(name: "Chest", exerciseIDs: ["bench"])]
        for w in 0..<15 {
            data.sessions.append(benchSession(w * 7, reps: 6 + w / 4))
            Planner.advance(&data, now: day(w * 7 + 7))
            #expect(data.plan.phase == .build)
        }
        #expect(data.plan.week == 16)
    }

    @Test func builtUpFatigueStartsAnEasyWeek() {
        var data = newData()
        func full(_ n: Int, reps: Int) -> WorkoutSession {
            WorkoutSession(date: day(n), name: "Full", exercises: ["bench", "barbell-row", "squat", "rdl", "ohp"].map {
                ExerciseLog(exerciseID: $0, sets: [SetLog(weightKg: 60, reps: reps, rir: 2, isDone: true)])
            })
        }
        data.sessions = [full(-5, reps: 9), full(1, reps: 5)]
        Planner.advance(&data, now: day(7))
        #expect(data.plan.phase == .build)
        data.sessions.append(full(8, reps: 5))
        Planner.advance(&data, now: day(14))
        #expect(data.plan.phase == .deload)
    }

    @Test func opensLogsSavedBeforeEffortTargets() throws {
        let old = #"{"id":"6F0B9C2E-0B7A-4B57-9C39-1D1C2B3A4F50","weightKg":20,"reps":8,"rir":2,"isDone":true}"#
        let set = try JSONDecoder().decode(SetLog.self, from: Data(old.utf8))
        #expect(set.target == 2 && !set.isTestSet)
    }
}
