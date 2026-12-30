// Renders the app's screens to PNG files on a Mac without Xcode. Not part of the app.
import HeadroomKit
import SwiftUI
import UIKit

@MainActor func demoStore(weeks: Int) -> Store {
    let calendar = Training.calendar
    let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 18))!
    let start = calendar.date(byAdding: .day, value: -7 * weeks, to: now)!
    let profile = Profile()
    let empty = AppData(profile: profile, plan: PlanState(days: [], weekStart: start))
    var data = AppData(profile: profile, plan: Planner.newPlan(days: StarterPlan.days(perWeek: 4), profile: profile,
                                                               limits: RecoveryModel.limits(for: empty, now: start), now: start))
    let truth: [Muscle: Double] = [.chest: 15, .back: 21, .shoulders: 19, .biceps: 16, .triceps: 15, .quads: 13, .hamstrings: 11, .glutes: 14, .calves: 18, .abs: 18]
    var lifter = SyntheticLifter(trueLimits: truth, seed: 4)
    lifter.train(&data, from: start, until: now, weekdays: [0, 1, 3, 4])
    let storage = Storage(url: URL.temporaryDirectory.appending(path: "snapshot-\(UUID().uuidString).json"))
    try! storage.save(data)
    return Store(storage: storage, clock: { now })
}

@MainActor func emptyStore() -> Store {
    Store(storage: Storage(url: URL.temporaryDirectory.appending(path: "none-\(UUID().uuidString).json")))
}

final class Delegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            await run()
            exit(0)
        }
        return true
    }

    func run() async {
        let out = URL(filePath: ProcessInfo.processInfo.environment["SNAPSHOT_DIR"]!)
        let store = demoStore(weeks: 10)
        let day = store.data!.plan.nextDay!
        let muscle = ExerciseLibrary[day.exerciseIDs[0]]!.primary[0]
        let working = demoStore(weeks: 10)
        working.start(working.data!.plan.nextDay!, checkIn: CheckIn(soreness: [muscle: .stillSore]))
        if let log = working.data?.active?.exercises.first { for set in log.sets.prefix(2) { working.toggleDone(set.id, in: log.id) } }
        working.restStarted = .now; working.restEnds = .now + 100
        let first = emptyStore()
        first.setUp(profile: Profile(), daysPerWeek: 3)

        await shoot(SetupView().environment(emptyStore()), "1-setup", out)
        await shoot(TodayView().environment(store), "2-today", out)
        await shoot(TodayView().environment(store), "2-today-dark", out, dark: true)
        await shoot(TodayView().environment(first), "3-today-first", out)
        await shoot(CheckInView(day: day, soreness: [muscle: .stillSore]).environment(Whoop(demo: WhoopRecovery(score: 28, date: .now))).environment(store), "4-checkin", out)
        await shoot(WorkoutView().environment(working), "5-workout", out)
        await shoot(LimitsView().environment(store), "6-limits", out)
        await shoot(NavigationStack { MuscleDetailView(muscle: .quads) }.environment(store), "7-muscle", out)
        await shoot(PlanView().environment(store), "8-plan", out)
        await shoot(NavigationStack { SettingsView() }.environment(Whoop(demo: WhoopRecovery(score: 72, date: .now))).environment(store), "a-settings", out)
        await shoot(HistoryView().environment(store), "9-history", out)
        await shoot(NavigationStack { SessionDetailView(sessionID: store.data!.sessions.last!.id) }.environment(store), "9-session", out)
        await shoot(ProgressTabView().environment(store), "b-progress", out)
        await shoot(ProgressTabView().environment(store), "b-progress-dark", out, dark: true)
        await shoot(ProgressTabView().environment(first), "b-progress-first", out)
        await shoot(NavigationStack { ExerciseProgressView(exercise: ExerciseLibrary["bench"]!) }.environment(store), "c-exercise", out)
        await shoot(NavigationStack { MuscleProgressView(muscle: .chest) }.environment(store), "d-muscle-progress", out)
        await shoot(NavigationStack { MuscleProgressView(muscle: .chest) }.environment(store), "d-muscle-progress-dark", out, dark: true)
        await shoot(ProgressTabView().environment(\.dynamicTypeSize, .accessibility2).environment(store), "x-progress-large", out)
        await shoot(TodayView().environment(\.dynamicTypeSize, .accessibility2).environment(store), "x-today-large", out)
        await shoot(WorkoutView().environment(\.dynamicTypeSize, .accessibility1).environment(working), "x-workout-large", out)
    }

    func shoot(_ view: some View, _ name: String, _ out: URL, dark: Bool = false) async {
        let size = CGSize(width: 402, height: 874)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { print("no scene"); return }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        let host = UIHostingController(rootView: view.tint(.plateBlue).environment(Whoop(demo: nil)).environment(\.horizontalSizeClass, .compact))
        host.traitOverrides.userInterfaceIdiom = .phone
        host.traitOverrides.horizontalSizeClass = .compact
        window.rootViewController = host
        window.makeKeyAndVisible()
        try? await Task.sleep(for: .milliseconds(700))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try? image.pngData()?.write(to: out.appending(path: "\(name).png"))
        window.isHidden = true
    }
}

@main struct Main {
    static func main() { UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(Delegate.self)) }
}
