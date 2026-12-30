import HeadroomKit
import SwiftUI

struct WorkoutView: View {
    @Environment(Store.self) private var store
    @State private var finishing = false
    @State private var discarding = false
    @FocusState private var focus: UUID?

    var body: some View {
        if let session = store.data?.active {
            let done = session.doneSetCount
            let total = session.exercises.reduce(0) { $0 + $1.sets.count }
            NavigationStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        Text(session.isDeload ? "Easy week. Stop with about 4 reps left in each set." : "Stop each set with about 2 reps left.")
                            .foregroundStyle(Color.steel)
                        ForEach(session.exercises) { log in
                            if let exercise = ExerciseLibrary[log.exerciseID] {
                                ExerciseCard(log: log, exercise: exercise, unit: store.unit, focus: $focus)
                            }
                        }
                        Button("Discard workout", role: .destructive) { discarding = true }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .confirmationDialog("Discard this workout?", isPresented: $discarding, titleVisibility: .visible) {
                                Button("Discard workout", role: .destructive) { store.discardWorkout() }
                            } message: { Text("The \(done) sets you logged will be deleted.") }
                    }
                    .padding(16)
                }
                .foregroundStyle(Color.ink)
                .background(Color.chalk)
                .scrollDismissesKeyboard(.interactively)
                // Typing a new weight replaces the old one.
                .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                    let field = note.object as? UITextField
                    DispatchQueue.main.async { field?.selectAll(nil) }
                }
                .navigationTitle(session.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Text("\(done) of \(total)").font(.figure).fixedSize().padding(.horizontal, 6).accessibilityLabel("\(done) of \(total) sets done") }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Finish") { if done < total { finishing = true } else { store.finishWorkout() } }
                            .disabled(done == 0)
                            .confirmationDialog("Finish with \(total - done) sets left?", isPresented: $finishing, titleVisibility: .visible) {
                                Button("Finish workout") { store.finishWorkout() }
                            } message: { Text("Only the sets you ticked are saved.") }
                    }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focus = nil } }
                }
                .safeAreaInset(edge: .bottom) { RestBar() }
                .sensoryFeedback(.success, trigger: done) { $1 > $0 }
            }
        }
    }
}

struct RestBar: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let ends = store.restEnds {
            TimelineView(.periodic(from: store.restStarted, by: 1)) { timeline in
                let left = ends.timeIntervalSince(timeline.date)
                HStack(spacing: 14) {
                    if left > 0 {
                        Text("Rest").foregroundStyle(Color.steel)
                        Text(Duration.seconds(left.rounded(.up)).formatted(.time(pattern: .minuteSecond)))
                            .font(.title2.weight(.semibold).monospacedDigit())
                        Spacer()
                        Button("Add 30 s") { store.restEnds = ends.addingTimeInterval(30) }.frame(minHeight: 44)
                        Button("Skip") { store.restEnds = nil }.frame(minHeight: 44)
                    } else {
                        Text("Rest is over").font(.headline)
                        Spacer()
                        Button("Close") { store.restEnds = nil }.frame(minHeight: 44)
                    }
                }
                .sensoryFeedback(.impact, trigger: left <= 0)
            }
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(.bar)
        }
    }
}

struct ExerciseCard: View {
    @Environment(Store.self) private var store
    let log: ExerciseLog
    let exercise: Exercise
    let unit: WeightUnit
    var focus: FocusState<UUID?>.Binding

    private var isFirstTime: Bool {
        !exercise.usesBodyweight && !log.sets.contains(where: \.isDone)
            && store.data?.sessions.contains { $0.exercises.contains { $0.exerciseID == exercise.id } } == false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(exercise.name).font(.title3.weight(.semibold))
                Spacer()
                Menu {
                    let used = Set(store.data?.active?.exercises.map(\.exerciseID) ?? [])
                    if !log.sets.contains(where: \.isDone) {
                        Menu("Swap for") {
                            ForEach(ExerciseLibrary.all.filter { !used.contains($0.id) && !Set($0.primary).isDisjoint(with: exercise.primary) }) { other in
                                Button(other.name) { store.swap(log.id, to: other) }
                            }
                        }
                    }
                    Button("Add a set") {
                        store.edit(refreshing: false) { data in
                            guard let i = data.active?.exercises.firstIndex(where: { $0.id == log.id }), let last = log.sets.last else { return }
                            data.active!.exercises[i].sets.append(SetLog(weightKg: last.weightKg, reps: last.reps, rir: last.rir))
                        }
                    }
                    if log.sets.count > 1, log.sets.last?.isDone == false {
                        Button("Remove last set", role: .destructive) {
                            store.edit(refreshing: false) { data in
                                guard let i = data.active?.exercises.firstIndex(where: { $0.id == log.id }) else { return }
                                data.active!.exercises[i].sets.removeLast()
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(.rect)
                }
                .accessibilityLabel("Options for \(exercise.name)")
            }
            if let note = log.note { Text(note).font(.footnote).foregroundStyle(Color.plateBlue) }
            if isFirstTime {
                Text("First time: pick a weight you could lift about \(exercise.repLow + 2) times.").font(.footnote).foregroundStyle(Color.steel)
            }
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    Text("Set")
                    Text(exercise.usesBodyweight ? "Added \(unit.rawValue)" : unit.rawValue)
                    Text("Reps")
                    Text("Reps left")
                    Text("Done").accessibilityHidden(true)
                }
                .font(.caption).foregroundStyle(Color.steel)
                ForEach(Array(log.sets.enumerated()), id: \.element.id) { index, set in
                    SetRow(number: index + 1, set: set, logID: log.id, exercise: exercise, unit: unit, focus: focus)
                }
            }
            RecordNotice(log: log, exercise: exercise)
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
        .background(Color.surface, in: .rect(cornerRadius: 14))
    }
}

struct SetRow: View {
    @Environment(Store.self) private var store
    let number: Int
    let set: SetLog
    let logID: UUID
    let exercise: Exercise
    let unit: WeightUnit
    var focus: FocusState<UUID?>.Binding
    @State private var weightField = ""

    var body: some View {
        GridRow {
            Text("\(number)").font(.figure).foregroundStyle(Color.steel).frame(minWidth: 22)
            TextField("0", text: $weightField)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .focused(focus, equals: set.id)
                .font(.figure)
                .frame(minWidth: 68, maxWidth: .infinity, minHeight: 46)
                .background(Color.chalk, in: .rect(cornerRadius: 8))
                .accessibilityLabel("Weight, set \(number)")
                .onAppear { show(set.weightKg) }
                .onChange(of: set.weightKg) { _, kg in if focus.wrappedValue != set.id { show(kg) } }
                .onChange(of: weightField) { if focus.wrappedValue == set.id { commit() } }
            Menu {
                Picker("Reps", selection: Binding(get: { set.reps }, set: { reps in store.updateSet(set.id, in: logID) { $0.reps = reps } })) {
                    ForEach(0...40, id: \.self) { Text("\($0)").tag($0) }
                }
            } label: { cell("\(set.reps)") }
                .accessibilityLabel("Reps, set \(number)").accessibilityValue("\(set.reps)")
            Menu {
                Picker("Reps you had left", selection: Binding(get: { set.rir }, set: { rir in store.updateSet(set.id, in: logID) { $0.rir = rir } })) {
                    ForEach(0...5, id: \.self) { Text($0 == 0 ? "None left" : $0 == 5 ? "5 or more" : "\($0) left").tag($0) }
                }
            } label: { cell(set.rir == 5 ? "5+" : "\(set.rir)") }
                .accessibilityLabel("Reps left, set \(number)").accessibilityValue("\(set.rir)")
            Button {
                focus.wrappedValue = nil
                store.toggleDone(set.id, in: logID)
            } label: {
                Image(systemName: "checkmark")
                    .font(.body.weight(.bold))
                    .foregroundStyle(set.isDone ? Color.onBlue : .shaft)
                    .frame(width: 50, height: 46)
                    .background(set.isDone ? Color.plateBlue : .chalk, in: .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .disabled(!set.isDone && set.weightKg == nil && !exercise.usesBodyweight)
            .accessibilityLabel(set.isDone ? "Set \(number) done" : "Mark set \(number) done")
            .accessibilityRemoveTraits(set.isDone ? [] : .isSelected)
        }
    }

    private func cell(_ text: String) -> some View {
        Text(text).font(.figure).foregroundStyle(Color.ink)
            .frame(minWidth: 48, maxWidth: .infinity, minHeight: 46)
            .background(Color.chalk, in: .rect(cornerRadius: 8))
    }

    private func show(_ kg: Double?) { weightField = kg.map(unit.format) ?? "" }

    private func commit() {
        guard let value = try? Double(weightField, format: .number), value >= 0, value < 2000 else { return }
        let kg = unit.toKg(value)
        if kg != set.weightKg { store.setWeight(kg, for: set.id, in: logID) }
    }
}
