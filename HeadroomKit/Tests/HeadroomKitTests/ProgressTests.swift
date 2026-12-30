import Foundation
import Testing
@testable import HeadroomKit

private func lift(_ n: Int, _ id: String, _ sets: [(Double, Int)], done: Bool = true, deload: Bool = false) -> WorkoutSession {
    WorkoutSession(date: day(n), name: "Test", exercises: [ExerciseLog(exerciseID: id, sets: sets.map {
        SetLog(weightKg: $0.0, reps: $0.1, rir: 2, isDone: done)
    })], isDeload: deload)
}

private func lift(_ n: Int, _ sets: [(Double, Int)], done: Bool = true, deload: Bool = false) -> WorkoutSession {
    lift(n, "bench", sets, done: done, deload: deload)
}

@Suite struct RecordTests {
    @Test func firstWorkoutHasNothingToBeat() {
        #expect(Records.all(in: [lift(0, [(80, 6), (80, 7)])]).isEmpty)
    }

    @Test func heavierWeightIsARecord() throws {
        let r = Records.all(in: [lift(0, [(80, 10)]), lift(3, [(82.5, 6), (82.5, 7)])])
        let record = try #require(r.first)
        #expect(r.count == 1)
        #expect(record.kind == .weight)
        #expect(record.weightKg == 82.5)
        #expect(record.reps == 7)
        #expect(record.previous == 80)
    }

    @Test func moreRepsAtAWeightIsARecord() throws {
        let r = Records.all(in: [lift(0, [(80, 6)]), lift(3, [(80, 7), (80, 6)])])
        let record = try #require(r.first)
        #expect(r.count == 1)
        #expect(record.kind == .reps)
        #expect(record.reps == 7)
        #expect(record.previous == 6)
    }

    @Test func matchingOrDoingLessIsNotARecord() {
        #expect(Records.all(in: [lift(0, [(80, 8)]), lift(3, [(80, 8)]), lift(7, [(80, 6)])]).isEmpty)
    }

    @Test func lighterSetsAreJudgedAgainstHeavierOnes() {
        // Nine reps at 75 is no record after ten at 80, and an untried light weight has nothing to beat.
        #expect(Records.all(in: [lift(0, [(75, 6), (80, 10)]), lift(3, [(75, 9), (40, 20)])]).isEmpty)
    }

    @Test func unfinishedSetsDoNotCount() {
        #expect(Records.all(in: [lift(0, [(80, 6)]), lift(3, [(100, 6)], done: false)]).isEmpty)
    }

    @Test func bodyweightExercisesCountRepsWithNoAddedWeight() throws {
        let r = Records.all(in: [lift(0, "pull-up", [(0, 8)]), lift(3, "pull-up", [(0, 9)]), lift(7, "pull-up", [(2.5, 6)])])
        #expect(r.map(\.kind) == [.reps, .weight])
    }

    @Test func poundsThatRoundDifferentlyAreTheSameWeight() {
        let a = 175 * WeightUnit.kgPerPound, b = 35 * (5 * WeightUnit.kgPerPound) + 1e-12
        #expect(Records.all(in: [lift(0, [(a, 6)]), lift(3, [(b, 6)])]).isEmpty)
        #expect(Records.all(in: [lift(0, [(a, 6)]), lift(3, [(b, 7)])]).map(\.kind) == [.reps])
    }

    @Test func aWorkoutUnderWayIsComparedWithFinishedOnes() {
        let past = [lift(0, [(80, 6)])]
        #expect(Records.new(in: lift(3, [(80, 7)]), after: past).count == 1)
        #expect(Records.new(in: lift(3, [(80, 7)], done: false), after: past).isEmpty)
    }

    @Test func deletingAWorkoutTakesItsRecordAway() {
        let sessions = [lift(0, [(80, 6)]), lift(3, [(90, 6)]), lift(7, [(85, 6)])]
        #expect(Records.all(in: sessions).map(\.weightKg) == [90])
        #expect(Records.all(in: [sessions[0], sessions[2]]).map(\.weightKg) == [85])
    }

    @Test func bests() throws {
        let b = try #require(Records.bests(for: ExerciseLibrary["bench"]!, sessions: [lift(0, [(80, 10)]), lift(3, [(85, 5), (85, 6)])]))
        #expect(b.heaviest.weightKg == 85)
        #expect(b.heaviest.reps == 6)
        #expect(b.heaviest.date == day(3))
        #expect(b.estimatedMax?.kg == Training.estimatedMax(loadKg: 80, reps: 10, rir: 2))
        #expect(b.estimatedMax?.date == day(0))
        #expect(Records.bests(for: ExerciseLibrary["squat"]!, sessions: [lift(0, [(80, 10)])]) == nil)
    }
}

@Suite struct TrendTests {
    @Test func weeklySetsFollowThePlansWeekAndKeepEmptyWeeks() {
        let weeks = Trends.weeklySets(for: .chest, sessions: [benchSession(0), benchSession(6), benchSession(15)], anchor: day(14), now: day(16))
        #expect(weeks.map(\.value) == [8, 0, 4])
        #expect(weeks.last?.date == Training.calendar.startOfDay(for: day(14)))
    }

    @Test func weeklySetsWithNoWorkouts() {
        #expect(Trends.weeklySets(for: .chest, sessions: [], anchor: day(0), now: day(3)).isEmpty)
    }

    @Test func strengthOfOneExerciseIsItsOwnChange() throws {
        let t = Trends.strength(for: .chest, sessions: [benchSession(0, weight: 80), benchSession(7, weight: 84), benchSession(14, weight: 88)], anchor: day(0))
        #expect(t.count == 3)
        #expect(abs(try #require(t.last).value - 1.1) < 1e-9)
    }

    @Test func alternatingExercisesAreAveragedAndNotAddedUp() throws {
        // Each lift goes up 10% once, so the muscle is 10% stronger.
        let s = [lift(0, "bench", [(100, 8)]), lift(7, "machine-press", [(50, 8)]), lift(14, "bench", [(110, 8)]), lift(21, "machine-press", [(55, 8)])]
        #expect(abs(try #require(Trends.strength(for: .chest, sessions: s, anchor: day(0)).last).value - 1.1) < 1e-9)
    }

    @Test func startingANewExerciseIsNotAChangeInStrength() throws {
        let s = [lift(0, "bench", [(100, 8)]), lift(7, "cable-fly", [(20, 12)])]
        #expect(try #require(Trends.strength(for: .chest, sessions: s, anchor: day(0)).last).value == 1)
    }

    @Test func easyWeeksAreLeftOutOfStrength() {
        let s = [lift(0, [(100, 8)]), lift(7, [(60, 5)], deload: true), lift(14, [(100, 8)])]
        #expect(Trends.strength(for: .chest, sessions: s, anchor: day(0)).map(\.value) == [1, 1])
        #expect(Trends.exercise(ExerciseLibrary["bench"]!, sessions: s).map(\.isDeload) == [false, true, false])
    }
}
