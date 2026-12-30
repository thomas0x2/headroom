import Foundation
import Testing
@testable import HeadroomKit

@Suite struct FatigueTests {
    private func fatigue(_ sessions: [WorkoutSession], of muscle: Muscle = .chest, on now: Date) -> Double {
        let limit = RecoveryModel.limit(for: muscle, level: .intermediate, observations: [], now: now)
        return Fatigue.current(for: muscle, sessions: sessions, limit: limit, now: now)
    }

    @Test func noTrainingMeansNoFatigue() {
        #expect(fatigue([], on: day(0)) == 0)
        #expect(fatigue([benchSession(0)], of: .quads, on: day(0)) == 0)
    }

    @Test func fadesWithTime() {
        let sessions = [benchSession(0, sets: 6)]
        let after = fatigue(sessions, on: day(0))
        #expect(after > 0.4 && after < 0.8)
        #expect(abs(fatigue(sessions, on: day(2)) - after / 4) < 0.001)
        #expect(Fatigue.Level(fatigue(sessions, on: day(4))) == .fresh)
        #expect(fatigue(sessions, on: day(15)) == 0)
    }

    @Test func moreSetsAndHarderSetsTireMore() {
        let usual = fatigue([benchSession(0)], on: day(0))
        #expect(fatigue([benchSession(0, sets: 6)], on: day(0)) > usual)
        #expect(fatigue([benchSession(0, rir: 0)], on: day(0)) > usual)
        #expect(fatigue([benchSession(0, rir: 4)], on: day(0)) < usual)
    }

    @Test func assistingMusclesGetHalf() {
        let s = benchSession(0)
        #expect(Fatigue.load(on: .chest, in: s) == 4)
        #expect(Fatigue.load(on: .triceps, in: s) == 2)
    }

    @Test func setsThatDoNotCountAddNothing() {
        #expect(fatigue([benchSession(0, rir: 5)], on: day(0)) == 0)
    }

    @Test func workoutsAddUpButStayInRange() {
        #expect(fatigue([benchSession(0), benchSession(1)], on: day(1)) > fatigue([benchSession(1)], on: day(1)))
        #expect(fatigue([benchSession(0, sets: 40, rir: 0)], on: day(0)) == 1)
    }

    @Test func sorenessAndStrengthCorrectTheEstimate() {
        let first = benchSession(0)
        let fresh = fatigue([first, benchSession(2, sore: .recovered)], on: day(2))
        let unknown = fatigue([first, benchSession(2, sore: nil, deload: true)], on: day(2))
        let sore = fatigue([first, benchSession(2, sore: .stillSore)], on: day(2))
        let soreAndWeak = fatigue([first, benchSession(2, reps: 4, sore: .stillSore)], on: day(2))
        #expect(fresh < unknown)
        #expect(unknown < sore)
        #expect(sore < soreAndWeak)
    }

    @Test func laterSessionsAreIgnored() {
        #expect(fatigue([benchSession(0), benchSession(3)], on: day(1)) == fatigue([benchSession(0)], on: day(1)))
    }

    @Test func oldSessionsDoNotChangeTheResult() {
        let recent = [benchSession(60), benchSession(63, reps: 5, sore: .slightlySore)]
        #expect(fatigue([benchSession(0, weight: 100)] + recent, on: day(64)) == fatigue(recent, on: day(64)))
    }

    @Test func coversEveryMuscle() {
        var data = newData()
        data.sessions = [benchSession(0)]
        let all = Fatigue.current(for: data, limits: RecoveryModel.limits(for: data, now: day(0)), now: day(0))
        #expect(Set(all.keys) == Set(Muscle.allCases))
        #expect(all[.chest]! > all[.triceps]! && all[.triceps]! > 0 && all[.calves] == 0)
    }
}
