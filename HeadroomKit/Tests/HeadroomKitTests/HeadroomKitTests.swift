import Foundation
import Testing
@testable import HeadroomKit

let start = Training.calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 18))!
func day(_ n: Int) -> Date { Training.calendar.date(byAdding: .day, value: n, to: start)! }

func benchSession(_ n: Int, sets: Int = 4, weight: Double = 80, reps: Int = 6, rir: Int = 2,
                  sore: Soreness? = nil, energy: Energy = .normal, deload: Bool = false) -> WorkoutSession {
    WorkoutSession(date: day(n), name: "Test", checkIn: sore.map { CheckIn(energy: energy, soreness: [.chest: $0]) },
                   exercises: [ExerciseLog(exerciseID: "bench", sets: (0..<sets).map { _ in
                       SetLog(weightKg: weight, reps: reps, rir: rir, isDone: true) })], isDeload: deload)
}

func newData(days: Int = 4, profile: Profile = Profile()) -> AppData {
    let empty = AppData(profile: profile, plan: PlanState(days: [], weekStart: start))
    let limits = RecoveryModel.limits(for: empty, now: start)
    return AppData(profile: profile, plan: Planner.newPlan(days: StarterPlan.days(perWeek: days), profile: profile, limits: limits, now: start))
}

@Suite struct VolumeTests {
    @Test func assistingMusclesCountHalf() {
        let s = benchSession(0)
        #expect(Training.sets(for: .chest, in: s) == 4)
        #expect(Training.sets(for: .triceps, in: s) == 2)
        #expect(Training.sets(for: .quads, in: s) == 0)
    }

    @Test func easyAndUnfinishedSetsDoNotCount() {
        var s = benchSession(0)
        s.exercises[0].sets[0].rir = 5
        s.exercises[0].sets[1].isDone = false
        #expect(Training.sets(for: .chest, in: s) == 2)
    }

    @Test func weekWindowIncludesSameWeekdayLastWeekAndNotToday() {
        let sessions = [benchSession(0), benchSession(1), benchSession(7), benchSession(8)]
        #expect(Training.sets(for: .chest, inDays: 7, before: day(7), sessions: sessions) == 8)
        #expect(Training.sets(for: .chest, inDays: 7, before: day(8), sessions: sessions) == 8)
    }

    @Test func libraryIsConsistent() {
        for perWeek in 2...6 {
            let days = StarterPlan.days(perWeek: perWeek)
            #expect(days.count == perWeek)
            for id in days.flatMap(\.exerciseIDs) { #expect(ExerciseLibrary[id] != nil, "\(id)") }
        }
    }
}

@Suite struct EvidenceTests {
    @Test func strongerAndFreshIsRecovered() throws {
        let o = Evidence.observations(for: .chest, sessions: [benchSession(0), benchSession(3, reps: 7, sore: .recovered)])
        let last = try #require(o.last)
        #expect(o.count == 1)
        #expect(last.sets == 4)
        #expect(last.strain == 0)
    }

    @Test func weakerAndSoreIsStrained() throws {
        let o = try #require(Evidence.observations(for: .chest, sessions: [benchSession(0), benchSession(3, reps: 4, sore: .stillSore)]).last)
        #expect(o.strained)
        #expect(o.performanceChange! < -0.04)
    }

    @Test func stayingWeakStaysStrained() throws {
        let sessions = [benchSession(0), benchSession(3, reps: 4), benchSession(7, reps: 4), benchSession(10, reps: 4)]
        #expect(try #require(Evidence.observations(for: .chest, sessions: sessions).last).strained)
    }

    @Test func lighterDeloadWeightsAreNotReadAsWeakness() throws {
        let o = try #require(Evidence.observations(for: .chest, sessions: [benchSession(0), benchSession(3, weight: 60, reps: 5, sore: .recovered, deload: true)]).last)
        #expect(o.performanceChange == nil)
        #expect(o.strain == 0)
    }

    @Test func lowEnergyDaysCountLess() throws {
        let o = try #require(Evidence.observations(for: .chest, sessions: [benchSession(0), benchSession(3, sore: .stillSore, energy: .low)]).last)
        #expect(o.weight < 0.7)
    }
}

@Suite struct RecoveryModelTests {
    func limit(_ sets: Double, _ strain: Double, count: Int) -> RecoveryLimit {
        let obs = (0..<count).map { RecoveryRecord(date: day($0 * 3), muscle: .chest, sets: sets, strain: strain, weight: 0.7) }
        return RecoveryModel.limit(for: .chest, level: .intermediate, observations: obs, now: day(count * 3))
    }

    @Test func startsFromTypicalValue() {
        let l = limit(0, 0, count: 0)
        #expect(abs(l.estimate - 19) < 0.5)
        #expect(l.confidence == .guess)
        #expect(Double(l.ceiling) < l.estimate)
    }

    @Test func strainLowersItAndRecoveryRaisesIt() {
        #expect(limit(14, 1, count: 6).estimate < 15)
        #expect(limit(20, 0, count: 6).estimate > 22)
    }

    @Test func oneBadDayAtLowVolumeBarelyMatters() {
        #expect(limit(5, 1, count: 1).estimate > 17)
    }

    @Test func evidenceNarrowsTheRange() {
        let few = limit(18, 0.5, count: 1), many = limit(18, 0.5, count: 16)
        #expect(many.high - many.low < few.high - few.low)
    }
}

@Suite struct PlannerTests {
    @Test(arguments: 2...6) func neverPlansPastTheCeiling(perWeek: Int) {
        for level in ExperienceLevel.allCases {
            var data = newData(days: perWeek, profile: Profile(level: level))
            let limits = RecoveryModel.limits(for: data, now: start)
            for m in Muscle.allCases { data.plan.targets[m] = 40 }
            let sets = Planner.setPlan(for: data.plan, maxSetsPerSession: 26, limits: limits)
            for (m, v) in Planner.volumes(sets, days: data.plan.days) { #expect(v <= Double(limits[m]!.ceiling)) }
            for d in sets.values { #expect(d.values.reduce(0, +) <= 26) }
        }
    }

    @Test func firstWeekComesCloseToItsTargets() {
        let data = newData()
        let limits = RecoveryModel.limits(for: data, now: start)
        let v = Planner.volumes(Planner.setPlan(for: data.plan, maxSetsPerSession: 26, limits: limits), days: data.plan.days)
        for m in Muscle.allCases { #expect(abs((v[m] ?? 0) - Double(data.plan.targets[m]!)) <= 4, "\(m) \(v[m] ?? 0) of \(data.plan.targets[m]!)") }
    }

    @Test func deloadHalvesSets() {
        var data = newData()
        let limits = RecoveryModel.limits(for: data, now: start)
        let build = Planner.setPlan(for: data.plan, maxSetsPerSession: 26, limits: limits).values.flatMap(\.values).reduce(0, +)
        data.plan.phase = .deload
        let deload = Planner.setPlan(for: data.plan, maxSetsPerSession: 26, limits: limits).values.flatMap(\.values).reduce(0, +)
        #expect(Double(deload) <= Double(build) * 0.7)
    }

    @Test func nothingMovesBeforeAWeekIsOver() {
        var data = newData()
        let before = data
        #expect(!Planner.advance(&data, now: day(6)))
        #expect(data == before)
    }

    @Test func aWeekOffChangesNoTargets() {
        var data = newData()
        let targets = data.plan.targets
        Planner.advance(&data, now: day(7))
        #expect(data.plan.targets == targets)
        #expect(Training.calendar.isDate(data.plan.weekStart, inSameDayAs: day(7)))
    }

    /// Two bench sessions a week that never need more recovery, with the given reps each week.
    func afterWeeks(_ reps: [Int], sore: Soreness = .recovered) -> AppData {
        var data = newData()
        data.plan.days = [TrainingDay(name: "Chest", exerciseIDs: ["bench", "cable-fly"])]
        for (w, r) in reps.enumerated() {
            data.sessions.append(benchSession(w * 7, sets: 5, reps: r, sore: sore))
            data.sessions.append(benchSession(w * 7 + 3, sets: 5, reps: r, sore: sore))
            Planner.advance(&data, now: day(w * 7 + 7))
        }
        return data
    }

    @Test func setsStayWhileLiftsImprove() {
        let start = newData().plan.targets[.chest]!
        let data = afterWeeks([6, 7, 8, 9, 10])
        #expect(data.plan.targets[.chest] == start)
        #expect(data.plan.changes[.chest] == .progressing)
    }

    @Test func aStallWithGoodRecoveryAddsASet() {
        let start = newData().plan.targets[.chest]!
        let data = afterWeeks([8, 8, 8, 8, 8])
        #expect(data.plan.targets[.chest]! > start)
        #expect(data.plan.targets[.chest]! <= RecoveryModel.limits(for: data, now: day(35))[.chest]!.ceiling)
    }

    @Test func poorRecoveryTakesSetsAway() {
        let start = newData().plan.targets[.chest]!
        let data = afterWeeks([10, 7], sore: .stillSore)
        #expect(data.plan.targets[.chest]! < start)
        #expect(data.plan.changes[.chest] == .down)
    }

    /// One bench session a week, with the given reps.
    func weekly(_ reps: [Int], sets: Int = 5) -> AppData {
        var data = newData()
        data.plan.days = [TrainingDay(name: "Chest", exerciseIDs: ["bench", "cable-fly"])]
        for (w, r) in reps.enumerated() {
            data.sessions.append(benchSession(w * 7, sets: sets, reps: r))
            data.plan.targets[.chest] = min(data.plan.targets[.chest]!, 8)
            Planner.advance(&data, now: day(w * 7 + 7))
        }
        return data
    }

    @Test func oneBadSessionAWeekHoldsSetsAndTwoTakeThemAway() {
        let bad = weekly([8, 8, 4])
        #expect(Evidence.observations(for: .chest, sessions: bad.sessions).last!.strained)
        #expect(bad.plan.targets[.chest] == 8)
        #expect(bad.plan.changes[.chest] != .down)
        let twice = weekly([8, 8, 4, 4])
        #expect(twice.plan.targets[.chest] == 6)
        #expect(twice.plan.changes[.chest] == .down)
        #expect(weekly([8, 8, 4, 8, 4]).plan.changes[.chest] != .down)
    }

    @Test func oneBadSessionLeavesTheLimitAlone() {
        func ceiling(_ reps: [Int]) -> Int {
            var data = newData()
            data.sessions = reps.enumerated().map { benchSession($0 * 7, sets: 12, reps: $1) }
            return RecoveryModel.limits(for: data, now: day(reps.count * 7))[.chest]!.ceiling
        }
        #expect(ceiling([8, 8, 4]) >= ceiling([8, 8]))
        #expect(ceiling([8, 8, 4, 4]) < ceiling([8, 8]))
    }

    @Test func maintainedMusclesStayLow() {
        #expect(newData(profile: Profile(priorities: [.calves: .maintain])).plan.targets[.calves] == Planner.maintenanceTarget)
    }
}

@Suite struct PrescriberTests {
    func next(_ sessions: [WorkoutSession], hold: Bool = false, deload: Bool = false, at n: Int = 7, unit: WeightUnit = .kg) -> Double? {
        Prescriber.nextWeight(for: ExerciseLibrary["bench"]!, sessions: sessions, unit: unit, hold: hold, deload: deload, now: day(n))
    }

    @Test func progression() {
        // Bench press uses 6 to 10 reps.
        #expect(next([]) == nil)
        #expect(next([benchSession(0, reps: 7)]) == 80)
        #expect(next([benchSession(0, reps: 10)]) == 82.5)
        #expect(next([benchSession(0, reps: 10, rir: 0)]) == 80)
        #expect(next([benchSession(0, reps: 4, rir: 0)]) == 80)
        #expect(next([benchSession(0, reps: 4, rir: 0), benchSession(3, reps: 4, rir: 0)]) == 75)
        #expect(next([benchSession(0, reps: 10)], hold: true) == 80)
        #expect(next([benchSession(0, reps: 10)], deload: true) == 72.5)
        #expect(next([benchSession(0, reps: 10)], at: 30) == 72.5)
    }

    @Test func weightFollowsAllSetsInTheRange() {
        func after(_ reps: [Int]) -> Double? {
            next([0, 3].map { n in
                var session = benchSession(n, sets: reps.count)
                for (i, r) in reps.enumerated() { session.exercises[0].sets[i].reps = r }
                return session
            })
        }
        #expect(after([10, 10, 10, 10]) == 82.5)
        #expect(after([12, 11, 10, 10]) == 82.5)
        #expect(after([10, 10, 10, 9]) == 80)
        // One short set at the end is ordinary fatigue. Half of them means the weight is too heavy.
        #expect(after([9, 8, 7, 5]) == 80)
        #expect(after([7, 6, 5, 5]) == 75)
    }

    @Test func aBadDayOnlyHoldsTheWeight() {
        let good = benchSession(0, reps: 8), bad = benchSession(3, reps: 4, rir: 0, sore: .recovered, energy: .low)
        #expect(next([good, bad]) == 80)
        #expect(next([good, bad], hold: true) == 80)
        #expect(next([benchSession(0, reps: 4, rir: 0), benchSession(3, reps: 8), benchSession(5, reps: 4, rir: 0)]) == 80)
        #expect(next([good, bad, benchSession(5, reps: 4, rir: 0)]) == 75)
    }

    @Test func aNewWorkoutHasNoRepsFilledIn() {
        let data = newData()
        let items = Prescriber.prescribe(day: data.plan.days[0], data: data, limits: RecoveryModel.limits(for: data, now: start), checkIn: nil, now: start)
        let session = Prescriber.makeSession(day: data.plan.days[0], prescriptions: items, checkIn: nil, data: data, now: start)
        #expect(session.exercises.flatMap(\.sets).allSatisfy { $0.reps == 0 && !$0.isDone })
        #expect(ExerciseLibrary["bench"]!.repRange == "6–10")
    }

    @Test func poundsMoveInPounds() {
        let kg = WeightUnit.lb.toKg(185)
        let r = next([benchSession(0, weight: kg, reps: 10)], unit: .lb)
        #expect(WeightUnit.lb.format(r!) == "190")
    }

    @Test func soreMusclesGetFewerSets() {
        let data = newData()
        let limits = RecoveryModel.limits(for: data, now: start)
        let d = data.plan.days[0]
        let fresh = Prescriber.prescribe(day: d, data: data, limits: limits, checkIn: CheckIn(), now: start)
        let sore = Prescriber.prescribe(day: d, data: data, limits: limits, checkIn: CheckIn(soreness: [.chest: .stillSore]), now: start)
        #expect(sore[0].sets < fresh[0].sets)
        #expect(sore[0].note != nil)
        #expect(sore[1].sets == fresh[1].sets)
    }

    @Test func extraSessionsCannotPassTheRollingLimit() {
        var data = newData()
        data.sessions = [benchSession(-3, sets: 9), benchSession(-1, sets: 7)]
        let limits = RecoveryModel.limits(for: data, now: start)
        let items = Prescriber.prescribe(day: data.plan.days[0], data: data, limits: limits, checkIn: nil, now: start)
        let chest = items.reduce(0) { $0 + $1.exercise.share(of: .chest) * Double($1.sets) }
        #expect(chest + 16 <= Double(max(16, limits[.chest]!.ceiling)))
    }

    @Test func setsFromEarlierTodayCountTowardTheLimit() {
        var data = newData()
        data.sessions = [benchSession(0, sets: 16)]
        let limits = RecoveryModel.limits(for: data, now: day(0).addingTimeInterval(3600))
        let items = Prescriber.prescribe(day: data.plan.days[0], data: data, limits: limits, checkIn: nil, now: day(0).addingTimeInterval(3600))
        #expect(!items.contains { $0.exercise.primary.contains(.chest) })
    }

    @Test func finishingKeepsOnlyDoneSetsAndMovesOn() {
        var data = newData()
        let limits = RecoveryModel.limits(for: data, now: start)
        let items = Prescriber.prescribe(day: data.plan.days[0], data: data, limits: limits, checkIn: nil, now: start)
        data.active = Prescriber.makeSession(day: data.plan.days[0], prescriptions: items, checkIn: nil, data: data, now: start)
        data.active!.exercises[0].sets[0].isDone = true
        data.finishActive()
        #expect(data.sessions.count == 1)
        #expect(data.sessions[0].doneSetCount == 1)
        #expect(data.plan.nextDayIndex == 1)
        #expect(data.active == nil)
    }
}

@Suite struct WhoopTests {
    func page(_ date: String, _ score: Int, state: String = "SCORED") -> Data {
        Data(#"{"records":[{"cycle_id":1,"created_at":"\#(date)","score_state":"\#(state)","score":{"recovery_score":\#(score)}}]}"#.utf8)
    }

    @Test func readsOnlyTodaysScore() throws {
        let now = try Date("2026-04-24T14:00:00Z", strategy: .iso8601)
        #expect(try WhoopRecovery.today(from: page("2026-04-24T11:25:44.774Z", 28), now: now)?.score == 28)
        #expect(try WhoopRecovery.today(from: page("2026-04-24T11:25:44Z", 70), now: now)?.energy == .high)
        #expect(try WhoopRecovery.today(from: page("2026-04-22T11:25:44.774Z", 28), now: now) == nil)
        #expect(try WhoopRecovery.today(from: page("2026-04-24T11:25:44.774Z", 28, state: "PENDING_SCORE"), now: now) == nil)
        #expect(try WhoopRecovery.today(from: Data(#"{"records":[]}"#.utf8), now: now) == nil)
    }

    @Test func aRedScoreMakesTheDayEasier() {
        let data = newData()
        let limits = RecoveryModel.limits(for: data, now: start)
        func total(_ score: Int) -> Int {
            let check = CheckIn(energy: WhoopRecovery(score: score, date: start).energy)
            return Prescriber.prescribe(day: data.plan.days[1], data: data, limits: limits, checkIn: check, now: start).reduce(0) { $0 + $1.sets }
        }
        #expect(total(33) < total(34))
        #expect(total(34) == total(90))
    }
}

@Suite struct RestTests {
    func suggested(_ id: String, rir: Int? = nil) -> Int {
        Rest.suggestion(for: ExerciseLibrary[id]!, after: rir.map { SetLog(weightKg: 50, reps: 8, rir: $0, isDone: true) })
    }

    @Test func biggerLiftsGetLongerRests() {
        #expect(suggested("lateral-raise") == 90)
        #expect(suggested("bench") == 120)
        #expect(suggested("squat") == 180)
        #expect(suggested("leg-extension") == 90)
    }

    @Test func anAllOutSetEarnsHalfAMinute() {
        #expect(suggested("bench", rir: 0) == 150)
        #expect(suggested("bench", rir: 1) == 120)
    }

    @Test func aChosenTimeReplacesTheSuggestionUntilItIsCleared() {
        var data = newData()
        let bench = ExerciseLibrary["bench"]!
        #expect(data.rest(for: bench, after: nil) == 120)
        data.chooseRest(240, for: "bench")
        #expect(data.rest(for: bench, after: nil) == 240)
        #expect(data.rest(for: ExerciseLibrary["squat"]!, after: nil) == 180)
        data.chooseRest(nil, for: "bench")
        #expect(data.rest(for: bench, after: nil) == 120)
    }
}

@Suite struct StorageTests {
    @Test func opensLogsSavedBeforeRestTimesExisted() throws {
        var data = newData()
        data.chooseRest(240, for: "bench")
        var json = try JSONSerialization.jsonObject(with: Storage.encode(data)) as! [String: Any]
        #expect(json.removeValue(forKey: "restChoices") != nil)
        let old = try Storage.decode(JSONSerialization.data(withJSONObject: json))
        #expect(old.chosenRest(for: "bench") == nil)
    }

    @Test func roundTrip() throws {
        let url = URL.temporaryDirectory.appending(path: "headroom-\(UUID().uuidString)/training.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let storage = Storage(url: url)
        #expect(try storage.load() == nil)
        var data = newData()
        data.sessions = [benchSession(0, sore: .slightlySore)]
        try storage.save(data)
        #expect(try storage.load() == data)
        try Data("broken".utf8).write(to: url)
        #expect(throws: (any Error).self) { try storage.load() }
    }
}

/// Lifters whose real limit is known. The model only sees their logs, as it would in real use.
@Suite struct SimulationTests {
    static func run(offset: Double, seed: UInt64, weeks: Int = 40, maxSets: Int = 26) -> (data: AppData, truth: [Muscle: Double]) {
        var truth: [Muscle: Double] = [:]
        for m in Muscle.allCases { truth[m] = RecoveryModel.startingGuess(for: m, level: .intermediate) + offset }
        var data = newData(profile: Profile(maxSetsPerSession: maxSets))
        var lifter = SyntheticLifter(trueLimits: truth, seed: seed)
        lifter.train(&data, from: start, until: day(7 * weeks), weekdays: [0, 1, 3, 4])
        return (data, truth)
    }

    static func weekly(_ m: Muscle, _ data: AppData, _ week: Int) -> Double {
        Training.sets(for: m, inDays: 7, before: day(week * 7 + 7), sessions: data.sessions)
    }

    @Test(arguments: [(-6.0, UInt64(1)), (-6, 2), (-3, 7), (0, 3), (0, 4), (6, 5), (6, 6)])
    func keepsTheLifterUnderTheirRealLimit(offset: Double, seed: UInt64) {
        let (data, truth) = Self.run(offset: offset, seed: seed)
        let limits = RecoveryModel.limits(for: data, now: day(7 * 40))
        var over = 0.0, count = 0.0
        for m in Muscle.allCases {
            let volumes = (20..<40).map { Self.weekly(m, data, $0) }
            count += 20
            over += Double(volumes.filter { $0 > truth[m]! + 0.5 }.count)
            let peak = (0..<40).map { Self.weekly(m, data, $0) }.max()!
            print("SIM \(offset)/\(seed) \(m) true \(truth[m]!) est \((limits[m]!.estimate * 10).rounded() / 10) ceiling \(limits[m]!.ceiling) peak \(peak) late \(volumes)")
            // Only volumes the lifter has reached can show where the limit is.
            if peak >= truth[m]! { #expect(Double(limits[m]!.ceiling) <= truth[m]! + 1.5, "\(m)") }
        }
        print("SIM \(offset)/\(seed) over \(over / count)")
        #expect(over / count <= 0.1)
    }

    @Test func fasterRecoveryEarnsMoreSets() {
        func late(_ offset: Double) -> Double {
            let data = Self.run(offset: offset, seed: 11, maxSets: 34).data
            return Muscle.allCases.reduce(0) { t, m in t + (20..<40).reduce(0) { $0 + Self.weekly(m, data, $1) } }
        }
        let slow = late(-6), fast = late(6)
        print("SIM total sets slow \(slow) fast \(fast)")
        #expect(fast > slow * 1.2)
    }

    @Test(arguments: [10.0, 14, 19, 25]) func findsTheLimitFromVariedWeeks(truth: Double) {
        let obs = (0..<40).map { i in
            let sets = truth - 6 + Double(i * 7 % 13)
            return RecoveryRecord(date: day(i * 3), muscle: .chest, sets: sets, strain: 1 / (1 + exp(-(sets - truth) / 1.5)), weight: 0.7)
        }
        let l = RecoveryModel.limit(for: .chest, level: .intermediate, observations: obs, now: day(120))
        #expect(abs(l.estimate - truth) < 1.5)
        #expect(l.low < truth && truth < l.high)
    }
}
