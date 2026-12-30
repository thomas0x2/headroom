import Foundation
import HeadroomKit
import Observation

@MainActor @Observable
final class Store {
    private(set) var data: AppData?
    private(set) var limits: [Muscle: RecoveryLimit] = [:]
    private(set) var loadProblem: String?
    var saveProblem: String?
    var restEnds: Date?
    var restStarted: Date = .now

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

    /// Updates the limits and moves the plan to a new week if one has started.
    func refresh() {
        guard var current = data else { return }
        // The plan must not change while a workout is under way.
        if current.active == nil, Planner.advance(&current, now: now) {
            data = current
            save()
        }
        limits = RecoveryModel.limits(for: current, now: now)
    }

    func save() {
        guard let data else { return }
        do { try storage.save(data) } catch { saveProblem = error.localizedDescription }
    }

    func setUp(profile: Profile, daysPerWeek: Int) {
        let empty = AppData(profile: profile, plan: PlanState(days: [], weekStart: now))
        let start = RecoveryModel.limits(for: empty, now: now)
        data = AppData(profile: profile, plan: Planner.newPlan(days: StarterPlan.days(perWeek: daysPerWeek), profile: profile, limits: start, now: now))
        save()
        refresh()
    }

    func setAsideAndStartOver() {
        let name = "training-unreadable-\(Int(now.timeIntervalSince1970)).json"
        do {
            try FileManager.default.moveItem(at: storage.url, to: storage.url.deletingLastPathComponent().appending(path: name))
            loadProblem = nil
            data = nil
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
        if isDone {
            restStarted = now
            restEnds = now.addingTimeInterval(120)
        }
    }

    func swap(_ logID: UUID, to exercise: Exercise) {
        guard let data else { return }
        let load = Prescriber.load(for: exercise, data: data, checkIn: data.active?.checkIn, now: now)
        edit(refreshing: false) { data in
            guard let i = data.active?.exercises.firstIndex(where: { $0.id == logID }) else { return }
            data.active!.exercises[i].exerciseID = exercise.id
            data.active!.exercises[i].note = nil
            for s in data.active!.exercises[i].sets.indices {
                data.active!.exercises[i].sets[s].weightKg = load.weightKg
                data.active!.exercises[i].sets[s].reps = load.reps
            }
        }
    }

    func finishWorkout() {
        restEnds = nil
        edit { $0.finishActive() }
    }

    func discardWorkout() {
        restEnds = nil
        edit { $0.active = nil }
    }
}
