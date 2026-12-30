import HeadroomKit
import SwiftUI

struct HistoryView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            Group {
                if let data = store.data, !data.sessions.isEmpty {
                    let records = Dictionary(grouping: Records.all(in: data.sessions), by: \.sessionID).mapValues(\.count)
                    List(Array(data.sessions.reversed())) { session in
                        NavigationLink(value: session.id) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.name).font(.headline)
                                Text("\(session.date.formatted(.dateTime.weekday(.wide).day().month())), \(setCount(Double(session.doneSetCount)))\(recordCount(records[session.id] ?? 0))")
                                    .font(.subheadline).foregroundStyle(Color.steel)
                            }
                        }
                        .listRowBackground(Color.surface)
                    }
                    .scrollContentBackground(.hidden)
                } else {
                    ContentUnavailableView("No workouts yet", systemImage: "clock", description: Text("Finish a workout and it shows up here."))
                }
            }
            .foregroundStyle(Color.ink)
            .background(Color.chalk)
            .navigationTitle("History")
            .navigationDestination(for: UUID.self) { SessionDetailView(sessionID: $0) }
            .navigationDestination(for: Exercise.self) { ExerciseProgressView(exercise: $0) }
        }
    }

    private func recordCount(_ count: Int) -> String {
        count == 0 ? "" : count == 1 ? ", 1 record" : ", \(count) records"
    }
}

struct SessionDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let sessionID: UUID
    @State private var deleting = false

    var body: some View {
        if let session = store.data?.sessions.first(where: { $0.id == sessionID }) {
            let records = Set(Records.all(in: store.data?.sessions ?? []).map(\.setID))
            List {
                ForEach(session.exercises) { log in
                    if let exercise = ExerciseLibrary[log.exerciseID] {
                        Section {
                            ForEach(log.sets) { set in
                                HStack {
                                    Text("\(weightText(set.weightKg ?? 0, exercise: exercise, unit: store.unit)) × \(set.reps)").font(.figure)
                                    if records.contains(set.id) {
                                        Image(systemName: "trophy.fill").font(.footnote).foregroundStyle(Color.plateBlue).accessibilityLabel("Record")
                                    }
                                    Spacer()
                                    Text(set.rir == 0 ? "None left" : "\(set.rir == 5 ? "5+" : "\(set.rir)") left").foregroundStyle(Color.steel)
                                }
                            }
                            NavigationLink("Progress", value: exercise).foregroundStyle(Color.plateBlue)
                        } header: { Text(exercise.name) }
                    }
                }
                Section { Button("Delete workout", role: .destructive) { deleting = true } }
            }
            .navigationTitle(session.name)
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Delete this workout?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete workout", role: .destructive) {
                    dismiss()
                    store.edit { $0.sessions.removeAll { $0.id == sessionID } }
                }
            } message: { Text("Your limits will be worked out again without it.") }
        }
    }
}
