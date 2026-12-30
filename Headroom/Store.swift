import Foundation
import HeadroomKit
import Observation
import WidgetKit

@MainActor @Observable
final class Store {
    private(set) var data: AppData?
    private(set) var limits: [Muscle: RecoveryLimit] = [:]
    /// Estimated fatigue left in each muscle, from 0 to 1.
    private(set) var fatigue: [Muscle: Double] = [:]
    private(set) var loadProblem: String?
    var saveProblem: String?
    private(set) var restEnds: Date?
    private(set) var restStarted: Date = .now
    private var restingSet: (set: UUID, log: UUID)?

    @ObservationIgnored private let storage: Storage
    @ObservationIgnored let clock: () -> Date

    init(storage: Storage, clock: @escaping () -> Date = { Date() }) {
        self.storage = storage
        self.clock = clock
        load()
    }

    var now: Date { clock() }
    var unit: WeightUnit { data?.profile.unit ?? .kg }

    func load() {
        do {
            data = try storage.load()
            loadProblem = nil
            refresh()
        } catch {
            loadProblem = error.localizedDescription
        }
    }

    /// Updates the limits and fatigue, and moves the plan to a new week if one has started.
    func refresh() {
        guard var current = data else { return }
        defer { updateWidget() }
        // The plan must not change while a workout is under way.
        if current.active == nil, Planner.advance(&current, now: now) {
            data = current
            save()
        }
        limits = RecoveryModel.limits(for: current, now: now)
        fatigue = Fatigue.current(for: current, limits: limits, now: now)
    }

    private func updateWidget() {
        let volume = data.map { WeeklyVolume(sessions: $0.sessions, anchor: $0.plan.weekStart, limits: limits.mapValues(\.ceiling)) }
        if SharedVolume.write(volume) { WidgetCenter.shared.reloadAllTimelines() }
    }

    func save() {
        guard let data else { return }
        do { try storage.save(data) } catch { saveProblem = error.localizedDescription }
    }

    func setUp(profile: Profile, daysPerWeek: Int) {
        let empty = AppData(profile: profile, plan: PlanState(days: [], weekStart: now))
        let start = RecoveryModel.limits(for: empty, now: now)
        data = AppData(profile: profile, plan: Planner.newPlan(days: [], profile: profile, limits: start, now: now))
        let plan = PlanSuggester.suggest(daysPerWeek: daysPerWeek, equipment: profile.equipment)
        data!.addPlan(plan)
        data!.follow(plan.id)
        save()
        refresh()
    }

    func setAsideAndStartOver() {
        let name = "training-unreadable-\(Int(now.timeIntervalSince1970)).json"
        do {
            try FileManager.default.moveItem(at: storage.url, to: storage.url.deletingLastPathComponent().appending(path: name))
            loadProblem = nil
            data = nil
            updateWidget()
        } catch { loadProblem = error.localizedDescription }
    }

    func edit(refreshing: Bool = true, _ change: (inout AppData) -> Void) {
        guard var current = data else { return }
        change(&current)
        data = current
        save()
        if refreshing { refresh() }
    }

    func exportFile() -> URL? {
        guard let data, let bytes = try? Storage.encode(data) else { return nil }
        let url = URL.temporaryDirectory.appending(path: "Headroom training log.json")
        do { try bytes.write(to: url, options: .atomic) } catch { return nil }
        return url
    }

    // MARK: Workout

    func prescriptions(for day: TrainingDay, checkIn: CheckIn? = nil) -> [Prescription] {
        guard let data else { return [] }
        return Prescriber.prescribe(day: day, data: data, limits: limits, checkIn: checkIn, now: now)
    }

    var setPlan: SetPlan {
        guard let data else { return [:] }
        return Planner.setPlan(for: data.plan, maxSetsPerSession: data.profile.maxSetsPerSession, limits: limits)
    }

    /// Sets for each exercise if the lifter followed these days now.
    func sets(for days: [TrainingDay]) -> SetPlan {
        guard let data else { return [:] }
        return Planner.setPlan(for: days, data: data, limits: limits)
    }

    func start(_ day: TrainingDay, checkIn: CheckIn) {
        refresh()
        let items = prescriptions(for: day, checkIn: checkIn)
        edit(refreshing: false) {
            $0.active = Prescriber.makeSession(day: day, prescriptions: items, checkIn: checkIn, data: $0, now: now)
        }
    }

    func updateSet(_ setID: UUID, in logID: UUID, _ change: (inout SetLog) -> Void) {
        edit(refreshing: false) { data in
            guard let e = data.active?.exercises.firstIndex(where: { $0.id == logID }),
                  let s = data.active?.exercises[e].sets.firstIndex(where: { $0.id == setID }) else { return }
            change(&data.active!.exercises[e].sets[s])
        }
    }

    /// Changes a set's weight, and the sets after it that aren't done yet.
    func setWeight(_ kg: Double, for setID: UUID, in logID: UUID) {
        edit(refreshing: false) { data in
            guard let e = data.active?.exercises.firstIndex(where: { $0.id == logID }),
                  let s = data.active?.exercises[e].sets.firstIndex(where: { $0.id == setID }) else { return }
            let count = data.active!.exercises[e].sets.count
            for i in s..<count where i == s || !data.active!.exercises[e].sets[i].isDone {
                data.active!.exercises[e].sets[i].weightKg = kg
            }
        }
    }

    func toggleDone(_ setID: UUID, in logID: UUID) {
        var isDone = false
        updateSet(setID, in: logID) { $0.isDone.toggle(); isDone = $0.isDone }
        if isDone { startRest(after: setID, in: logID) } else if restingSet?.set == setID { endRest() }
    }

    /// Ticks a set with the reps the lifter did.
    func finishSet(_ setID: UUID, reps: Int, in logID: UUID) {
        updateSet(setID, in: logID) { $0.reps = reps }
        toggleDone(setID, in: logID)
    }

    // MARK: Rest

    private func startRest(after setID: UUID, in logID: UUID) {
        guard let active = data?.active, active.exercises.contains(where: { $0.sets.contains { !$0.isDone } }) else { return endRest() }
        restingSet = (setID, logID)
        restStarted = now
        setRestEnd()
    }

    /// Ends the current rest the right time after it started.
    private func setRestEnd() {
        guard let data, let restingSet, let log = data.active?.exercises.first(where: { $0.id == restingSet.log }),
              let exercise = ExerciseLibrary[log.exerciseID] else { return }
        let seconds = data.rest(for: exercise, after: log.sets.first { $0.id == restingSet.set })
        restEnds = restStarted.addingTimeInterval(Double(seconds))
        RestAlert.schedule(at: restEnds!)
    }

    /// Nil goes back to the suggested time. A rest that is running for this exercise changes with it.
    func chooseRest(_ seconds: Int?, for log: ExerciseLog) {
        edit(refreshing: false) { $0.chooseRest(seconds, for: log.exerciseID) }
        if let restEnds, restEnds > now, restingSet?.log == log.id { setRestEnd() }
    }

    func extendRest() {
        guard let ends = restEnds else { return }
        restEnds = ends.addingTimeInterval(30)
        RestAlert.schedule(at: restEnds!)
    }

    func endRest() {
        restEnds = nil
        restingSet = nil
        RestAlert.cancel()
    }

    /// Swaps an exercise in this workout, and in the plan too if the lifter wants the change to last.
    func swap(_ log: ExerciseLog, to exercise: Exercise, inPlanToo: Bool) {
        edit(refreshing: false) { data in
            data.swapInWorkout(log.id, to: exercise, now: now)
            if inPlanToo { data.replaceInPlan(log.exerciseID, with: exercise.id, dayID: data.active?.dayID) }
        }
    }

    func addToWorkout(_ exercise: Exercise) {
        edit(refreshing: false) { $0.addToWorkout(exercise, limits: limits, now: now) }
    }

    func finishWorkout() {
        endRest()
        edit { $0.finishActive() }
    }

    func discardWorkout() {
        endRest()
        edit { $0.active = nil }
    }
}
