import HeadroomKit
import SwiftUI

struct HistoryView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            Group {
                if let data = store.data, !data.sessions.isEmpty {
                    List(Array(data.sessions.reversed())) { session in
                        NavigationLink(value: session.id) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.name).font(.headline)
                                Text("\(session.date.formatted(.dateTime.weekday(.wide).day().month())), \(session.doneSetCount) sets")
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
        }
    }
}

struct SessionDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let sessionID: UUID
    @State private var deleting = false

    var body: some View {
        if let session = store.data?.sessions.first(where: { $0.id == sessionID }) {
            List {
                ForEach(session.exercises) { log in
                    if let exercise = ExerciseLibrary[log.exerciseID] {
                        Section(exercise.name) {
                            ForEach(log.sets) { set in
                                HStack {
                                    Text("\(weightText(set.weightKg ?? 0, exercise: exercise, unit: store.unit)) × \(set.reps)").font(.figure)
                                    Spacer()
                                    Text(set.rir == 0 ? "None left" : "\(set.rir == 5 ? "5+" : "\(set.rir)") left").foregroundStyle(Color.steel)
                                }
                            }
                        }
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
