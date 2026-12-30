import HeadroomKit
import SwiftUI

enum AppTab: Hashable { case today, limits, plan, progress, history }

struct RootView: View {
    @Environment(Store.self) private var store
    @State var tab: AppTab = .today

    var body: some View {
        Group {
            if let problem = store.loadProblem {
                LoadProblemView(problem: problem)
            } else if store.data == nil {
                SetupView()
            } else {
                TabView(selection: $tab) {
                    Tab("Today", systemImage: "figure.strengthtraining.traditional", value: AppTab.today) { TodayView() }
                    Tab("Limits", systemImage: "gauge.with.needle", value: AppTab.limits) { LimitsView() }
                    Tab("Plan", systemImage: "calendar", value: AppTab.plan) { PlanView() }
                    Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) { ProgressTabView() }
                    Tab("History", systemImage: "clock", value: AppTab.history) { HistoryView() }
                }
                .fullScreenCover(isPresented: .constant(store.data?.active != nil)) { WorkoutView() }
            }
        }
        .tint(.plateBlue)
        // The widget opens the tab with the graphs.
        .onOpenURL { if $0.absoluteString == "headroom:progress" { tab = .progress } }
        .alert("Your last change wasn't saved", isPresented: Binding(get: { store.saveProblem != nil }, set: { if !$0 { store.saveProblem = nil } })) {
            Button("Try again") { store.save() }
            Button("Close", role: .cancel) {}
        } message: {
            Text(store.saveProblem ?? "")
        }
    }
}

struct LoadProblemView: View {
    @Environment(Store.self) private var store
    let problem: String
    @State private var confirming = false

    var body: some View {
        ContentUnavailableView {
            Label("Your training log can't be read", systemImage: "exclamationmark.triangle")
        } description: {
            Text("The file is still on this phone and hasn't been changed.\n\n\(problem)")
        } actions: {
            Button("Try again") { store.load() }.buttonStyle(.borderedProminent)
            Button("Start a new log") { confirming = true }
        }
        .confirmationDialog("Start a new log?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Start a new log") { store.setAsideAndStartOver() }
        } message: {
            Text("The unreadable file is kept next to the new one.")
        }
    }
}
