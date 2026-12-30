import HeadroomKit
import SwiftUI

struct WorkoutView: View {
    @Environment(Store.self) private var store
    @State private var finishing = false
    @State private var discarding = false
    @State private var adding = false
    @FocusState private var focus: UUID?

    var body: some View {
        if let session = store.data?.active {
            let done = session.doneSetCount
            let total = session.exercises.reduce(0) { $0 + $1.sets.count }
            NavigationStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        Text(session.isDeload ? "Easy week. Stop with about 4 reps left in each set." : "Stop each set with as many reps left as its row shows. The weight goes up next time once every set reaches the top of its rep range.")
                            .foregroundStyle(Color.steel)
                        ForEach(session.exercises) { log in
                            if let exercise = ExerciseLibrary[log.exerciseID] {
                                ExerciseCard(log: log, exercise: exercise, unit: store.unit, focus: $focus)
                            }
                        }
                        Button("Add exercise", systemImage: "plus") { adding = true }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .sheet(isPresented: $adding) {
                                ExercisePicker(title: "Add exercise", excluded: Set(session.exercises.map(\.exerciseID))) { store.addToWorkout($0) }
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
                }
                .safeAreaInset(edge: .bottom) { RestBar(focus: $focus) }
                .sensoryFeedback(.success, trigger: done) { $1 > $0 }
            }
        }
    }
}

/// The running rest. While a weight is being typed, it also holds the button that closes the keyboard,
/// because iOS's own row above the keyboard covers this bar.
struct RestBar: View {
    @Environment(Store.self) private var store
    var focus: FocusState<UUID?>.Binding

    var body: some View {
        let isTyping = focus.wrappedValue != nil
        if store.restEnds != nil || isTyping {
            HStack(spacing: 14) {
                if let ends = store.restEnds {
                    TimelineView(.periodic(from: store.restStarted, by: 1)) { timeline in
                        let left = ends.timeIntervalSince(timeline.date)
                        HStack(spacing: 14) {
                            if left > 0 {
                                Text("Rest").foregroundStyle(Color.steel)
                                Text(Duration.seconds(left.rounded(.up)).formatted(.time(pattern: .minuteSecond)))
                                    .font(.title2.weight(.semibold).monospacedDigit())
                            } else {
                                Text("Rest is over").font(.headline)
                            }
                            Spacer()
                            if !isTyping {
                                if left > 0 { Button("Add 30 s") { store.extendRest() }.frame(minHeight: 44) }
                                Button(left > 0 ? "Skip" : "Close") { store.endRest() }.frame(minHeight: 44)
                            }
                        }
                        .sensoryFeedback(.impact, trigger: left <= 0)
                    }
                } else {
                    Spacer()
                }
                if isTyping {
                    Button("Done") { focus.wrappedValue = nil }.fontWeight(.semibold).frame(minHeight: 44)
                }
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
    @State private var swapping = false
    @State private var swapInPlan = false
    @State private var showingTechnique = false
    @Environment(\.dynamicTypeSize) private var textSize

    private var isFirstTime: Bool {
        !exercise.usesBodyweight && !log.sets.contains(where: \.isDone)
            && store.data?.sessions.contains { $0.exercises.contains { $0.exerciseID == exercise.id } } == false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let header = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            header {
                if let clip = TechniqueFiles.clips(for: exercise.id).first {
                    Button { showingTechnique = true } label: {
                        ClipThumbnail(url: clip.url).frame(width: 128, height: 96)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "info.circle.fill").symbolRenderingMode(.palette)
                                    .foregroundStyle(Color.onBlue, Color.plateBlue).padding(5)
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Technique for \(exercise.name)")
                }
                HStack(alignment: .top) {
                    Text(exercise.name).font(.title3.weight(.semibold)).padding(.top, 9)
                    Spacer()
                    if TechniqueFiles.clips(for: exercise.id).isEmpty {
                        Button { showingTechnique = true } label: { Image(systemName: "info.circle").frame(width: 44, height: 44).contentShape(.rect) }
                            .accessibilityLabel("About \(exercise.name)")
                    }
                    options
                }
            }
            if let note = log.note { Text(note).font(.footnote).foregroundStyle(Color.plateBlue) }
            if isFirstTime {
                Text("First time: pick a weight you could lift \(exercise.repLow + 2) to \(exercise.repHigh + 2) times.").font(.footnote).foregroundStyle(Color.steel)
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
            EffortHint(log: log, exercise: exercise)
            RecordNotice(log: log, exercise: exercise)
            RestPicker(log: log, exercise: exercise)
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 8)
        .background(Color.surface, in: .rect(cornerRadius: 14))
        .sheet(isPresented: $showingTechnique) { ExerciseSheet(exercise: exercise) }
        .sheet(isPresented: $swapping) {
            let session = store.data?.active
            let isInPlan = store.data?.plan.days.first { $0.id == session?.dayID }?.exerciseIDs.contains(exercise.id) == true
            ExercisePicker(title: "Swap \(exercise.name)", excluded: Set(session?.exercises.map(\.exerciseID) ?? []), replacing: exercise,
                           alsoInPlan: isInPlan ? $swapInPlan : nil) { store.swap(log, to: $0, inPlanToo: isInPlan && swapInPlan) }
        }
    }

    private var hasDoneSets: Bool { log.sets.contains(where: \.isDone) }

    private var options: some View {
        Menu {
            if !hasDoneSets { Button("Swap exercise", systemImage: "arrow.left.arrow.right") { swapInPlan = false; swapping = true } }
            Button("Add a set") {
                store.edit(refreshing: false) { $0.addSet(to: log.id) }
            }
            if log.sets.count > 1, log.sets.last?.isDone == false {
                Button("Remove last set", role: .destructive) {
                    store.edit(refreshing: false) { $0.removeLastSet(from: log.id) }
                }
            }
            if !hasDoneSets, (store.data?.active?.exercises.count ?? 0) > 1 {
                Button("Remove exercise", role: .destructive) { store.edit(refreshing: false) { $0.removeFromWorkout(log.id) } }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(.rect)
        }
        .accessibilityLabel("Options for \(exercise.name)")
    }
}

/// What to do differently in the last set: go close to failure, or all the way for a test.
struct EffortHint: View {
    @Environment(Store.self) private var store
    let log: ExerciseLog
    let exercise: Exercise

    var body: some View {
        if let set = log.sets.last(where: \.isTestSet) {
            VStack(alignment: .leading, spacing: 4) {
                if !set.isDone {
                    Text("The last set is a test").font(.subheadline.weight(.semibold))
                    Text("Keep going until you can't do another good rep. Remember the rep where it feels like you have 2 left.")
                        .font(.footnote).foregroundStyle(Color.steel)
                    Button("Skip the test") { store.edit(refreshing: false) { $0.skipTest(in: log.id, now: store.now) } }
                        .font(.subheadline).foregroundStyle(Color.plateBlue).frame(minHeight: 44)
                } else {
                    Menu {
                        Picker("Rep where it felt like 2 left", selection: Binding(get: { set.feltTwoLeftAt }, set: { rep in store.updateSet(set.id, in: log.id) { $0.feltTwoLeftAt = rep } })) {
                            ForEach(max(1, set.reps - 8)...max(1, set.reps), id: \.self) { Text("Rep \($0)").tag(Int?.some($0)) }
                        }
                    } label: {
                        HStack {
                            Text("It felt like 2 left at")
                            Spacer()
                            Text(set.feltTwoLeftAt.map { "Rep \($0)" } ?? "Choose").font(.figure).foregroundStyle(Color.plateBlue)
                            Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Color.steel)
                        }
                        .foregroundStyle(Color.ink).frame(minHeight: 44).contentShape(.rect)
                    }
                    if let felt = set.feltTwoLeftAt, felt <= set.reps { Text(result(set.reps - felt)).font(.footnote).foregroundStyle(Color.steel) }
                }
            }
        } else if let last = log.sets.last, last.target < 2, exercise.canPushLastSet, !log.sets.dropLast().contains(where: { $0.target <= last.target }) {
            Text("Push the last set: \(last.target == 0 ? "stop when it feels like none are left" : "stop with 0 or 1 rep left").")
                .font(.footnote).foregroundStyle(Color.steel)
        }
    }

    private func result(_ left: Int) -> String {
        let had = "You had \(left == 0 ? "none" : "\(left)") left when it felt like 2."
        return left == 2 ? had + " Good judgement." : had + " If your tests keep showing this, the app adjusts how many reps left it asks for."
    }
}

/// The rest that starts when a set is ticked: the app's suggestion, or a time the lifter picks for this exercise.
struct RestPicker: View {
    @Environment(Store.self) private var store
    let log: ExerciseLog
    let exercise: Exercise

    var body: some View {
        let chosen = store.data?.chosenRest(for: exercise.id)
        let suggested = Rest.suggestion(for: exercise, after: log.sets.last(where: \.isDone))
        Menu {
            Picker("Rest between sets", selection: Binding(get: { chosen }, set: { store.chooseRest($0, for: log) })) {
                Text("Suggested, \(restText(suggested))").tag(Int?.none)
                ForEach(Rest.choices, id: \.self) { Text(restText($0)).tag(Int?.some($0)) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "timer").foregroundStyle(Color.plateBlue)
                Text("Rest \(restText(chosen ?? suggested))").font(.figure)
                Text(chosen == nil ? "suggested" : "your choice").font(.subheadline).foregroundStyle(Color.steel)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(Color.steel)
            }
            .foregroundStyle(Color.ink)
            .frame(minHeight: 44).contentShape(.rect)
        }
        .accessibilityLabel("Rest between sets of \(exercise.name)")
        .accessibilityValue("\(restText(chosen ?? suggested)), \(chosen == nil ? "suggested" : "your choice")")
    }
}

func restText(_ seconds: Int) -> String { Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond)) }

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
                // Text that couldn't be saved gives way to the saved weight.
                .onChange(of: focus.wrappedValue) { old, _ in if old == set.id { show(set.weightKg) } }
            Menu {
                Picker("Reps", selection: Binding(get: { hasReps ? set.reps : nil }, set: { reps in store.updateSet(set.id, in: logID) { $0.reps = reps ?? 0 } })) {
                    ForEach(1...40, id: \.self) { Text("\($0)").tag(Int?.some($0)) }
                }
            } label: { cell(hasReps ? "\(set.reps)" : exercise.repRange, isEntered: hasReps) }
                .accessibilityLabel("Reps, set \(number)").accessibilityValue(hasReps ? "\(set.reps)" : "Aim for \(exercise.repLow) to \(exercise.repHigh)")
            Menu {
                Picker("Reps you had left", selection: Binding(get: { set.rir }, set: { rir in store.updateSet(set.id, in: logID) { $0.rir = rir } })) {
                    ForEach(0...5, id: \.self) { Text($0 == 0 ? "None left" : $0 == 5 ? "5 or more" : "\($0) left").tag($0) }
                }
            } label: { cell(set.rir == 5 ? "5+" : "\(set.rir)") }
                .accessibilityLabel("Reps left, set \(number)").accessibilityValue("\(set.rir)")
            Group {
                if hasReps {
                    Button {
                        focus.wrappedValue = nil
                        store.toggleDone(set.id, in: logID)
                    } label: { tick }
                } else {
                    // The range is only a goal, so ticking asks what was really done.
                    Menu {
                        Section("Reps you did") {
                            ForEach(max(1, exercise.repLow - 3)...(exercise.repHigh + (set.isTestSet ? 10 : 3)), id: \.self) { reps in
                                Button("\(reps)") {
                                    focus.wrappedValue = nil
                                    store.finishSet(set.id, reps: reps, in: logID)
                                }
                            }
                        }
                    } label: { tick }
                    .menuOrder(.fixed)
                }
            }
            .buttonStyle(.plain)
            .disabled(!set.isDone && set.weightKg == nil && !exercise.usesBodyweight)
            .accessibilityLabel(set.isDone ? "Set \(number) done" : "Mark set \(number) done")
            .accessibilityRemoveTraits(set.isDone ? [] : .isSelected)
        }
    }

    private var hasReps: Bool { self.set.reps > 0 || self.set.isDone }

    private var tick: some View {
        Image(systemName: "checkmark")
            .font(.body.weight(.bold))
            .foregroundStyle(set.isDone ? Color.onBlue : .shaft)
            .frame(width: 50, height: 46)
            .background(set.isDone ? Color.plateBlue : .chalk, in: .rect(cornerRadius: 8))
    }

    private func cell(_ text: String, isEntered: Bool = true) -> some View {
        Text(text).font(.figure).foregroundStyle(isEntered ? Color.ink : .steel)
            .lineLimit(1).minimumScaleFactor(0.7)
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
