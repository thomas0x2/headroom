import HeadroomKit
import SwiftUI

/// Every plan the lifter has: the one they follow and the ones they keep.
struct PlansView: View {
    @Environment(Store.self) private var store
    @State private var opened: UUID?
    @State private var deleting: TrainingPlan?

    var body: some View {
        List {
            if let data = store.data {
                Section("Following now") { row(data.currentPlan) }
                if !data.otherPlans.isEmpty {
                    Section("Saved") {
                        ForEach(data.otherPlans) { plan in
                            row(plan).swipeActions { Button("Delete") { deleting = plan }.tint(.plateRed) }
                        }
                    }
                }
                Section {
                    Button("Create a plan", systemImage: "plus") {
                        let plan = TrainingPlan(name: "New plan", days: [TrainingDay(name: "Day 1", exerciseIDs: [])])
                        store.edit { $0.addPlan(plan) }
                        opened = plan.id
                    }
                    NavigationLink("Get a suggested plan") { SuggestionView() }
                } footer: {
                    Text("Your weights, limits and weekly set targets stay with you when you switch plans.")
                }
            }
        }
        .planListStyle()
        .navigationTitle("My plans")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { PlanEditor(planID: $0) }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { plan in
            Button("Delete plan", role: .destructive) { store.edit { $0.deletePlan(plan.id) } }
        } message: { _ in Text("Workouts you already logged are kept.") }
    }

    private func row(_ plan: TrainingPlan) -> some View {
        NavigationLink { PlanEditor(planID: plan.id) } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(plan.name)
                Text(plan.days.isEmpty ? "No days yet" : plan.days.map(\.name).joined(separator: ", "))
                    .font(.subheadline).foregroundStyle(Color.steel).lineLimit(2)
            }
        }
    }
}

struct PlanEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let planID: UUID
    @State private var deleting = false

    private func edit(_ change: (inout TrainingPlan) -> Void) { store.edit { $0.editPlan(planID, change) } }

    var body: some View {
        if let data = store.data, let plan = data.trainingPlan(planID) {
            let isCurrent = data.currentPlan.id == planID
            let hasExercises = plan.days.contains { !$0.exerciseIDs.isEmpty }
            List {
                Section("Name") { NameField(name: plan.name) { name in edit { $0.name = name } } }
                Section {
                    ForEach(plan.days) { day in
                        NavigationLink { DayEditor(planID: planID, dayID: day.id) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(day.name)
                                Text(day.exerciseIDs.isEmpty ? "No exercises yet" : day.exerciseIDs.compactMap { ExerciseLibrary[$0]?.name }.joined(separator: ", "))
                                    .font(.subheadline).foregroundStyle(Color.steel)
                            }
                        }
                    }
                    .onMove { from, to in edit { $0.days.move(fromOffsets: from, toOffset: to) } }
                    .onDelete { offsets in edit { $0.days.remove(atOffsets: offsets) } }
                    Button("Add a training day", systemImage: "plus") {
                        edit { $0.days.append(TrainingDay(name: "Day \($0.days.count + 1)", exerciseIDs: [])) }
                    }
                } header: { Text("Days") } footer: { Text("Do one day after the other, on whichever weekdays suit you.") }
                if hasExercises { WeeklySets(days: plan.days) }
                Section {
                    if isCurrent {
                        Text("You're following this plan.").foregroundStyle(Color.steel)
                    } else {
                        Button("Follow this plan") { store.edit { $0.follow(planID) } }.disabled(!hasExercises)
                        Button("Delete plan", role: .destructive) { deleting = true }
                    }
                    Button("Make a copy") {
                        store.edit { $0.addPlan(TrainingPlan(name: "\(plan.name) copy", days: plan.days.map { TrainingDay(name: $0.name, exerciseIDs: $0.exerciseIDs) })) }
                        dismiss()
                    }
                }
            }
            .planListStyle()
            .navigationTitle(plan.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButton() }
            .confirmationDialog("Delete \(plan.name)?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete plan", role: .destructive) { dismiss(); store.edit { $0.deletePlan(planID) } }
            } message: { Text("Workouts you already logged are kept.") }
        }
    }
}

/// Weekly sets per muscle that a plan gives this lifter, and the muscles it leaves out.
struct WeeklySets: View {
    @Environment(Store.self) private var store
    let days: [TrainingDay]

    var body: some View {
        let volumes = Planner.volumes(store.sets(for: days), days: days)
        let untrained = TrainingPlan(name: "", days: days).untrained
        Section {
            ForEach(Muscle.allCases.filter { !untrained.contains($0) }) { muscle in
                LabeledContent(muscle.name) {
                    Text(setCount(volumes[muscle] ?? 0)).font(.figure).foregroundStyle(Color.steel)
                }
            }
        } header: { Text("Sets a week") } footer: {
            Text("The number of sets comes from your recovery and stays under your limits."
                 + (untrained.isEmpty ? "" : " Nothing in this plan trains \(untrained.map { $0.name.lowercased() }.formatted(.list(type: .or)))."))
        }
    }
}

struct DayEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let planID: UUID
    let dayID: UUID
    @State private var adding = false
    @State private var deleting = false
    @State private var swapping: Exercise?
    @State private var shown: Exercise?

    private func editDay(_ change: (inout TrainingDay) -> Void) {
        store.edit { data in
            data.editPlan(planID) { plan in
                guard let i = plan.days.firstIndex(where: { $0.id == dayID }) else { return }
                change(&plan.days[i])
            }
        }
    }

    var body: some View {
        if let data = store.data, let day = data.trainingPlan(planID)?.days.first(where: { $0.id == dayID }) {
            List {
                Section("Name") { NameField(name: day.name) { name in editDay { $0.name = name } } }
                Section {
                    ForEach(day.exerciseIDs, id: \.self) { id in
                        HStack {
                            Button(ExerciseLibrary[id]?.name ?? id) { shown = ExerciseLibrary[id] }
                                .foregroundStyle(Color.ink)
                                .accessibilityHint("Shows how to do it")
                            Spacer()
                            Button { swapping = ExerciseLibrary[id] } label: {
                                Image(systemName: "arrow.left.arrow.right").frame(width: 44, height: 32).contentShape(.rect)
                            }
                            .accessibilityLabel("Swap \(ExerciseLibrary[id]?.name ?? id)")
                        }
                        .buttonStyle(.borderless)
                    }
                    .onMove { from, to in editDay { $0.exerciseIDs.move(fromOffsets: from, toOffset: to) } }
                    .onDelete { offsets in editDay { $0.exerciseIDs.remove(atOffsets: offsets) } }
                    Button("Add exercise", systemImage: "plus") { adding = true }
                } header: { Text("Exercises") } footer: {
                    Text("Put the most important lifts first. Headroom works out the sets.")
                }
                Section {
                    if data.currentPlan.id == planID, data.plan.nextDay?.id != dayID {
                        Button("Do this day next") {
                            store.edit { data in
                                if let i = data.plan.days.firstIndex(where: { $0.id == dayID }) { data.plan.nextDayIndex = i }
                            }
                        }
                    }
                    Button("Delete day", role: .destructive) { deleting = true }
                }
            }
            .planListStyle()
            .navigationTitle(day.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButton() }
            .sheet(isPresented: $adding) {
                ExercisePicker(title: "Add exercise", excluded: Set(day.exerciseIDs)) { new in editDay { $0.exerciseIDs.append(new.id) } }
            }
            .sheet(item: $swapping) { old in
                ExercisePicker(title: "Swap \(old.name)", excluded: Set(day.exerciseIDs), replacing: old) { new in
                    editDay { day in
                        if let i = day.exerciseIDs.firstIndex(of: old.id) { day.exerciseIDs[i] = new.id }
                    }
                }
            }
            .sheet(item: $shown) { ExerciseSheet(exercise: $0) }
            .confirmationDialog("Delete \(day.name)?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete day", role: .destructive) {
                    dismiss()
                    store.edit { data in data.editPlan(planID) { $0.days.removeAll { $0.id == dayID } } }
                }
            } message: { Text("Workouts you already logged are kept.") }
        }
    }
}

/// Saves a name as it's typed, but never an empty one.
private struct NameField: View {
    let name: String
    let save: (String) -> Void
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        TextField("Name", text: $text)
            .focused($typing)
            .submitLabel(.done)
            .onAppear { text = name }
            .onChange(of: text) {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, trimmed != name { save(trimmed) }
            }
            .onChange(of: typing) { if !typing { text = name } }
    }
}

/// Builds a plan from the days and equipment the lifter picks, and shows it before anything changes.
struct SuggestionView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var days: Int?
    @State private var plan: TrainingPlan?
    @State private var shown: Exercise?

    var body: some View {
        if let data = store.data {
            let equipment = Binding(get: { data.profile.equipment }, set: { new in store.edit { $0.profile.equipment = new } })
            List {
                Section("Days a week") {
                    Picker("Days a week", selection: Binding(get: { days ?? min(6, max(2, data.plan.days.count)) }, set: { days = $0 })) {
                        ForEach(2...6, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Equipment") { EquipmentToggles(selection: equipment) }
                if let plan {
                    let sets = store.sets(for: plan.days)
                    ForEach(plan.days) { day in
                        Section {
                            ForEach(day.exerciseIDs.compactMap { ExerciseLibrary[$0] }) { exercise in
                                Button { shown = exercise } label: {
                                    HStack {
                                        Text(exercise.name).foregroundStyle(Color.ink)
                                        Spacer()
                                        Text(setCount(Double(sets[day.id]?[exercise.id] ?? 0))).foregroundStyle(Color.steel)
                                    }
                                }
                                .accessibilityHint("Shows how to do it")
                            }
                        } header: { Text(day.name) }
                    }
                    WeeklySets(days: plan.days)
                    Section {
                        Button("Save for later") { store.edit { $0.addPlan(plan) }; dismiss() }
                    } footer: { Text("You can change every day and exercise afterwards.") }
                }
            }
            .planListStyle()
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Text("Your current plan stays in My plans.").font(.footnote).foregroundStyle(Color.steel)
                    Button("Use this plan") {
                        if let plan { store.edit { $0.addPlan(plan); $0.follow(plan.id) } }
                        dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .padding(.horizontal, 20).padding(.vertical, 12).background(.bar)
            }
            .navigationTitle("Suggested plan")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $shown) { ExerciseSheet(exercise: $0) }
            .onAppear { if plan == nil { suggest() } }
            .onChange(of: days) { suggest() }
            .onChange(of: data.profile.equipment) { suggest() }
        }
    }

    private func suggest() {
        guard let data = store.data else { return }
        plan = PlanSuggester.suggest(daysPerWeek: days ?? min(6, max(2, data.plan.days.count)), equipment: data.profile.equipment)
    }
}

struct EquipmentToggles: View {
    @Binding var selection: Set<Equipment>

    var body: some View {
        ForEach(Equipment.optional) { item in
            Toggle(item.name, isOn: Binding(get: { selection.contains(item) }, set: { if $0 { selection.insert(item) } else { selection.remove(item) } }))
        }
    }
}

/// The same choice as a row of buttons, for the first screen.
struct EquipmentChips: View {
    @Binding var selection: Set<Equipment>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 6)], spacing: 6) {
            ForEach(Equipment.optional) { item in
                let isOn = selection.contains(item)
                Button { if isOn { selection.remove(item) } else { selection.insert(item) } } label: {
                    Label(item.name, systemImage: isOn ? "checkmark" : "plus")
                        .font(.subheadline.weight(isOn ? .semibold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isOn ? Color.onBlue : .ink)
                        .background(isOn ? Color.plateBlue : .surface, in: .rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

extension View {
    func planListStyle() -> some View {
        scrollContentBackground(.hidden).background(Color.chalk)
    }
}
