import HeadroomKit
import SwiftUI

/// Finds an exercise's technique files by name: `bench.json`, `bench-side.mp4` and `bench-front.mp4`.
/// Add files to the Technique folder and the app picks them up.
@MainActor enum TechniqueFiles {
    struct Clip: Hashable { let name: String; let url: URL }
    private static var techniques: [String: Technique?] = [:]
    private static var clips: [String: [Clip]] = [:]

    static func technique(for id: String) -> Technique? {
        if let known = techniques[id] { return known }
        let loaded = Bundle.main.url(forResource: id, withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode(Technique.self, from: $0) }
        techniques[id] = .some(loaded)
        return loaded
    }

    static func clips(for id: String) -> [Clip] {
        if let known = clips[id] { return known }
        let found = ["Side", "Front"].compactMap { view in
            Bundle.main.url(forResource: "\(id)-\(view.lowercased())", withExtension: "mp4").map { Clip(name: view, url: $0) }
        }
        clips[id] = found
        return found
    }
}

struct ExerciseSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise

    var body: some View {
        NavigationStack {
            ExerciseDetail(exercise: exercise)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// How to do an exercise, and what it trains.
struct ExerciseDetail: View {
    @Environment(Store.self) private var store
    let exercise: Exercise
    var canAddToPlan = false

    var body: some View {
        let technique = TechniqueFiles.technique(for: exercise.id)
        let clips = TechniqueFiles.clips(for: exercise.id)
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text(exercise.name).font(.screenTitle)
                if !clips.isEmpty { TechniquePlayer(clips: clips, technique: technique) }
                if let technique {
                    part("How to do it") {
                        ForEach(Array(technique.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text("\(index + 1)").font(.figure).foregroundStyle(Color.plateBlue)
                                point(step)
                            }
                        }
                        if let note = technique.note { Text(note).foregroundStyle(Color.steel) }
                    }
                    part("Common mistakes") {
                        ForEach(technique.mistakes, id: \.self) { point($0) }
                    }
                }
                part("About this exercise") {
                    fact("Trains", exercise.primary.map(\.name).joined(separator: ", "))
                    if !exercise.secondary.isEmpty { fact("Also works", exercise.secondary.map(\.name).joined(separator: ", ")) }
                    fact("Equipment", exercise.equipment.name)
                    fact("Reps", "\(exercise.repLow) to \(exercise.repHigh)")
                    if let data = store.data { fact("Rest between sets", restText(data.rest(for: exercise, after: nil))) }
                    if technique == nil { Text("Technique for this exercise isn't in the app yet.").foregroundStyle(Color.steel) }
                }
                if let sources = technique?.sources, !sources.isEmpty {
                    part("Sources") {
                        ForEach(sources, id: \.self) { Link($0.title, destination: $0.url).frame(minHeight: 32) }
                    }
                    .font(.subheadline)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color.ink)
        .background(Color.chalk)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canAddToPlan, let data = store.data {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Add to plan") {
                        ForEach(data.plan.days) { day in
                            let isThere = day.exerciseIDs.contains(exercise.id)
                            Button(day.name, systemImage: isThere ? "checkmark" : "plus") {
                                store.edit { data in
                                    data.editPlan(data.currentPlan.id) { plan in
                                        if let i = plan.days.firstIndex(where: { $0.id == day.id }) { plan.days[i].exerciseIDs.append(exercise.id) }
                                    }
                                }
                            }
                            .disabled(isThere)
                        }
                    }
                }
            }
        }
    }

    private func part(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.sectionTitle).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func point(_ point: Technique.Point) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(point.title).font(.headline)
            Text(point.text).foregroundStyle(Color.steel)
        }
        .accessibilityElement(children: .combine)
    }

    private func fact(_ name: String, _ value: String) -> some View {
        LabeledContent(name) { Text(value).foregroundStyle(Color.ink).multilineTextAlignment(.trailing) }.foregroundStyle(Color.steel)
    }
}
