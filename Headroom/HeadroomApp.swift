import SwiftUI

@main
struct HeadroomApp: App {
    @State private var store = Store(storage: .standard)
    @State private var whoop = Whoop()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(whoop)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        store.refresh()
                        Task { await whoop.refresh() }
                    }
                }
        }
    }
}
