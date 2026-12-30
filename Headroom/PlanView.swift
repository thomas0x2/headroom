import HeadroomKit
import SwiftUI

struct PlanView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            List {
                if let data = store.data {
                    let sets = store.setPlan
                    Section {
                        Text(data.plan.phase == .deload
                             ? "This is an easy week with about half the sets. A new block starts after it."
                             : "Week \(data.plan.week) of this block. Sets are recalculated each week from how you recovered.")
                            .foregroundStyle(Color.steel)
                            .listRowBackground(Color.clear).listRowInsets(.init(top: 0, leading: 4, bottom: 0, trailing: 4))
                    }
                    ForEach(data.plan.days) { day in
                        let count = sets[day.id]?.values.reduce(0, +) ?? 0
                        Section {
                            ForEach(day.exerciseIDs, id: \.self) { id in
                                HStack {
                                    Text(ExerciseLibrary[id]?.name ?? id)
                                    Spacer()
                                    Text("\(sets[day.id]?[id] ?? 0)").font(.figure).foregroundStyle(Color.steel)
                                        .accessibilityLabel(setCount(Double(sets[day.id]?[id] ?? 0)))
                                }
                            }
                            NavigationLink("Edit day") { DayEditor(dayID: day.id) }.foregroundStyle(Color.plateBlue)
                        } header: {
                            HStack(alignment: .firstTextBaseline) {
                                Text(day.name).font(.sectionTitle).foregroundStyle(Color.ink)
                                Spacer()
                                Text(day.id == data.plan.nextDay?.id ? "Next, \(count) sets" : "\(count) sets").font(.subheadline).foregroundStyle(Color.steel)
                            }
                            .textCase(nil)
                        }
                        .listRowBackground(Color.surface)
                    }
                    Section {
                        Button("Add a training day") {
                            store.edit { $0.plan.days.append(TrainingDay(name: "Day \($0.plan.days.count + 1)", exerciseIDs: [])) }
                        }
                    }
                    .listRowBackground(Color.surface)
                }
            }
            .foregroundStyle(Color.ink)
            .scrollContentBackground(.hidden)
            .background(Color.chalk)
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
                }
            }
        }
    }
}

struct DayEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let dayID: UUID
    @State private var adding = false
    @State private var deleting = false

    private func editDay(_ change: (inout TrainingDay) -> Void) {
        store.edit { data in
            guard let i = data.plan.days.firstIndex(where: { $0.id == dayID }) else { return }
            change(&data.plan.days[i])
        }
    }

    var body: some View {
        if let day = store.data?.plan.days.first(where: { $0.id == dayID }) {
            List {
                Section("Name") {
                    TextField("Name", text: Binding(get: { day.name }, set: { name in editDay { $0.name = name } }))
                }
                Section {
                    ForEach(day.exerciseIDs, id: \.self) { Text(ExerciseLibrary[$0]?.name ?? $0) }
                        .onMove { from, to in editDay { $0.exerciseIDs.move(fromOffsets: from, toOffset: to) } }
                        .onDelete { offsets in editDay { $0.exerciseIDs.remove(atOffsets: offsets) } }
                    Button("Add exercise") { adding = true }
                } header: { Text("Exercises") } footer: {
                    Text("Put the most important lifts first. Headroom works out the sets.")
                }
                Section {
                    if store.data?.plan.nextDay?.id != dayID {
                        Button("Do this day next") {
                            store.edit { data in
                                if let i = data.plan.days.firstIndex(where: { $0.id == dayID }) { data.plan.nextDayIndex = i }
                            }
                        }
                    }
                    Button("Delete day", role: .destructive) { deleting = true }
                }
            }
            .navigationTitle(day.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButton() }
            .sheet(isPresented: $adding) {
                ExercisePicker(excluded: Set(day.exerciseIDs)) { id in editDay { $0.exerciseIDs.append(id) } }
            }
            .confirmationDialog("Delete \(day.name)?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete day", role: .destructive) {
                    dismiss()
                    store.edit { data in
                        let next = data.plan.nextDay?.id
                        data.plan.days.removeAll { $0.id == dayID }
                        data.plan.nextDayIndex = data.plan.days.firstIndex { $0.id == next } ?? 0
                    }
                }
            } message: { Text("Workouts you already logged are kept.") }
        }
    }
}

struct ExercisePicker: View {
    @Environment(\.dismiss) private var dismiss
    let excluded: Set<String>
    let pick: (String) -> Void
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(Muscle.allCases) { muscle in
                    let matches = ExerciseLibrary.all.filter {
                        $0.primary.first == muscle && !excluded.contains($0.id) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
                    }
                    if !matches.isEmpty {
                        Section(muscle.name) {
                            ForEach(matches) { exercise in
                                Button(exercise.name) { pick(exercise.id); dismiss() }.foregroundStyle(Color.ink)
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let profile = store.data?.profile {
            Form {
                Section("You") {
                    Picker("Experience", selection: bind(profile, \.level)) { ForEach(ExperienceLevel.allCases) { Text($0.name).tag($0) } }
                    Picker("Weights in", selection: bind(profile, \.unit)) { ForEach(WeightUnit.allCases) { Text($0.rawValue).tag($0) } }
                    LabeledContent("Bodyweight (\(profile.unit.rawValue))") {
                        TextField("Bodyweight", value: Binding(
                            get: { (profile.unit.fromKg(profile.bodyweightKg) * 10).rounded() / 10 },
                            set: { v in store.edit { $0.profile.bodyweightKg = min(300, max(30, profile.unit.toKg(v))) } }), format: .number)
                            .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                    }
                }
                Section {
                    Stepper("Up to \(profile.maxSetsPerSession) sets", value: bind(profile, \.maxSetsPerSession), in: 10...40, step: 2)
                } header: { Text("Workout length") } footer: { Text("A set with rest takes about 3 minutes, so \(profile.maxSetsPerSession) sets is about \(profile.maxSetsPerSession * 3) minutes.") }
                Section {
                    if let url = store.exportFile() { ShareLink("Export training log", item: url) }
                } footer: { Text("Your log is stored only on this phone. Export it to keep a copy.") }
                WhoopSection()
                Section("How your plan works") {
                    Text("When you reach the top of an exercise's rep range, the weight goes up next time. Sets go up only when a muscle stops getting stronger, recovers well and is under its limit.")
                    Text("Before each workout, Headroom looks at how many hard sets a muscle did in the past seven days. Then it checks whether your lifts held up and whether you were still sore. Weeks you recovered from push the limit up. Weeks you didn't push it down.")
                    Text("Exercises that only assist a muscle count as half a set. Starting limits are rough guesses, not medical advice. If something hurts, stop.")
                }
                .font(.subheadline)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func bind<V>(_ profile: Profile, _ path: WritableKeyPath<Profile, V>) -> Binding<V> {
        Binding(get: { profile[keyPath: path] }, set: { new in store.edit { $0.profile[keyPath: path] = new } })
    }
}
