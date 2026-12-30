import HeadroomKit
import SwiftUI

/// Search and filters shared by the library and the picker.
struct ExerciseFilter {
    enum Kit: Hashable { case mine, all, only(Equipment) }
    var search = ""
    var muscle: Muscle?
    var kit = Kit.mine

    func matches(_ exercise: Exercise, owned: Set<Equipment>) -> Bool {
        let fits = switch kit {
        case .mine: exercise.isAvailable(with: owned)
        case .all: true
        case .only(let equipment): exercise.equipment == equipment
        }
        return fits && (muscle.map(exercise.primary.contains) ?? true) && matchesSearch(exercise)
    }

    func matchesSearch(_ exercise: Exercise) -> Bool {
        let words = "\(exercise.name) \(exercise.primary.map(\.name).joined(separator: " ")) \(exercise.equipment.name)"
        return search.split(separator: " ").allSatisfy { words.localizedStandardContains($0) }
    }
}

struct ExerciseFilterRow: View {
    @Binding var filter: ExerciseFilter
    let ownsEverything: Bool

    var body: some View {
        Section {
            Picker("Muscle", selection: $filter.muscle) {
                Text("All").tag(Muscle?.none)
                ForEach(Muscle.allCases) { Text($0.name).tag(Muscle?.some($0)) }
            }
            Picker("Equipment", selection: $filter.kit) {
                Text(ownsEverything ? "All" : "What I have").tag(ExerciseFilter.Kit.mine)
                if !ownsEverything { Text("All").tag(ExerciseFilter.Kit.all) }
                ForEach(Equipment.allCases) { Text($0.name).tag(ExerciseFilter.Kit.only($0)) }
            }
        }
        .tint(.plateBlue)
    }
}

struct ExerciseLibraryView: View {
    @Environment(Store.self) private var store
    @State private var filter = ExerciseFilter()

    var body: some View {
        let owned = store.data?.profile.equipment ?? Set(Equipment.allCases)
        let matches = ExerciseLibrary.all.filter { filter.matches($0, owned: owned) }
        List {
            ExerciseFilterRow(filter: $filter, ownsEverything: owned.count == Equipment.allCases.count)
            ForEach(Muscle.allCases) { muscle in
                let group = matches.filter { filter.muscle == nil ? $0.primary.first == muscle : filter.muscle == muscle }
                if !group.isEmpty {
                    Section(muscle.name) {
                        ForEach(group) { exercise in
                            NavigationLink { ExerciseDetail(exercise: exercise, canAddToPlan: true) } label: { ExerciseRow(exercise: exercise) }
                        }
                    }
                }
            }
            if matches.isEmpty { NoMatches() }
        }
        .planListStyle()
        .searchable(text: $filter.search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
        .navigationTitle("Exercise library")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct NoMatches: View {
    var body: some View {
        Text("No exercise matches. Try another word, muscle or equipment.").foregroundStyle(Color.steel)
    }
}

struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name).foregroundStyle(Color.ink)
            Text(([exercise.equipment.name] + (exercise.primary + exercise.secondary).map(\.name)).joined(separator: ", "))
                .font(.subheadline).foregroundStyle(Color.steel)
        }
    }
}

/// Picks one exercise to add, or to take another's place.
struct ExercisePicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let title: String
    let excluded: Set<String>
    var replacing: Exercise?
    /// Set when the swap could also change the plan.
    var alsoInPlan: Binding<Bool>?
    let pick: (Exercise) -> Void
    @State private var filter = ExerciseFilter()
    @State private var shown: Exercise?

    var body: some View {
        let owned = store.data?.profile.equipment ?? Set(Equipment.allCases)
        let matches = ExerciseLibrary.all.filter { !excluded.contains($0.id) && filter.matches($0, owned: owned) }
        let close = replacing.map { old in
            ExerciseLibrary.alternatives(to: old, equipment: owned).filter { !excluded.contains($0.id) }.prefix(5)
        } ?? []
        NavigationStack {
            List {
                if let alsoInPlan {
                    Section { Toggle("Change it in my plan too", isOn: alsoInPlan) } footer: { Text("Otherwise only today's workout changes.") }
                }
                if !close.isEmpty, filter.search.isEmpty, filter.muscle == nil {
                    Section("Closest matches") { ForEach(close) { row($0) } }
                }
                ExerciseFilterRow(filter: $filter, ownsEverything: owned.count == Equipment.allCases.count)
                ForEach(Muscle.allCases) { muscle in
                    let group = matches.filter { filter.muscle == nil ? $0.primary.first == muscle : filter.muscle == muscle }
                    if !group.isEmpty { Section(muscle.name) { ForEach(group) { row($0) } } }
                }
                if matches.isEmpty { NoMatches() }
            }
            .planListStyle()
            .searchable(text: $filter.search, prompt: "Search exercises")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .navigationDestination(item: $shown) { ExerciseDetail(exercise: $0) }
        }
    }

    private func row(_ exercise: Exercise) -> some View {
        HStack {
            Button { pick(exercise); dismiss() } label: {
                ExerciseRow(exercise: exercise).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            Button { shown = exercise } label: { Image(systemName: "info.circle").frame(width: 44, height: 44).contentShape(.rect) }
                .accessibilityLabel("About \(exercise.name)")
        }
        .buttonStyle(.borderless)
    }
}
