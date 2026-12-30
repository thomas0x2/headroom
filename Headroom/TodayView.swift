import HeadroomKit
import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @State private var checkingIn: TrainingDay?
    @State private var shown: Exercise?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let data = store.data, let day = data.plan.nextDay {
                    content(data: data, day: day)
                } else {
                    VStack(spacing: 26) {
                        ContentUnavailableView("No training days", systemImage: "calendar", description: Text("Add a day in the Plan tab to get a workout here."))
                        ProteinCard()
                    }
                    .foregroundStyle(Color.ink)
                    .padding(20)
                }
            }
            .background(Color.chalk)
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $checkingIn) { CheckInView(day: $0) }
        .sheet(item: $shown) { ExerciseSheet(exercise: $0) }
    }

    private func content(data: AppData, day: TrainingDay) -> some View {
        let items = store.prescriptions(for: day)
        let muscles = Muscle.allCases.filter { m in items.contains { $0.exercise.primary.contains(m) } }
        let trainedToday = data.sessions.last.map { Training.calendar.isDate($0.date, inSameDayAs: store.now) } ?? false
        return VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 6) {
                Text(day.name).font(.screenTitle)
                Text(status(data.plan, trainedToday: trainedToday)).foregroundStyle(Color.steel)
            }
            if items.isEmpty {
                Text("Every muscle on this day is already at its weekly limit. Rest today, and the workout opens up again as older sessions drop out of the past seven days.")
                ProteinCard()
            } else {
                Button("Start workout") { checkingIn = day }.buttonStyle(PrimaryButtonStyle())
                ProteinCard()
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Headroom after this workout").font(.sectionTitle)
                        Text("Filled plates are sets you did in the past week. Open plates are this workout's.")
                            .font(.footnote).foregroundStyle(Color.steel)
                    }
                    ForEach(muscles) { m in
                        MuscleBar(muscle: m,
                                  done: Training.sets(for: m, inLastDays: 7, now: store.now, sessions: data.sessions),
                                  planned: items.reduce(0) { $0 + $1.exercise.share(of: m) * Double($1.sets) },
                                  limit: store.limits[m]!)
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Exercises").font(.sectionTitle).padding(.bottom, 8)
                    ForEach(items) { item in
                        Button { shown = item.exercise } label: { PrescriptionRow(item: item, unit: data.profile.unit).contentShape(.rect) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Shows how to do it")
                        if item.id != items.last?.id { Divider() }
                    }
                }
            }
        }
        .foregroundStyle(Color.ink)
        .padding(20)
    }

    private func status(_ plan: PlanState, trainedToday: Bool) -> String {
        let week = plan.phase == .deload ? "Easy week, so you can recover fully" : "Week \(plan.week) of this block"
        return trainedToday ? "You've trained today. This one is next." : week
    }
}

struct PrescriptionRow: View {
    let item: Prescription
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.exercise.name).font(.body.weight(.medium))
                Spacer()
                Text("\(item.sets) × \(item.exercise.repRange)").font(.figure)
                    .accessibilityLabel("\(item.sets) sets of \(item.exercise.repLow) to \(item.exercise.repHigh) reps")
            }
            Text(weightText(item.weightKg, exercise: item.exercise, unit: unit)).font(.subheadline).foregroundStyle(Color.steel)
            if let note = item.note { Text(note).font(.footnote).foregroundStyle(Color.plateBlue) }
            if item.isTest { Text("Last set to failure, to test how you judge reps left").font(.footnote).foregroundStyle(Color.plateBlue) }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

struct CheckInView: View {
    @Environment(Store.self) private var store
    @Environment(Whoop.self) private var whoop
    @Environment(\.dismiss) private var dismiss
    let day: TrainingDay
    /// Nil until the lifter picks one, which then wins over WHOOP.
    @State private var chosenEnergy: Energy?
    @State var soreness: [Muscle: Soreness] = [:]

    private var energy: Energy { chosenEnergy ?? whoop.today?.energy ?? .normal }
    private var checkIn: CheckIn { CheckIn(energy: energy, soreness: soreness, whoopScore: whoop.today?.score) }

    var body: some View {
        let planned = store.prescriptions(for: day)
        let adjusted = store.prescriptions(for: day, checkIn: checkIn)
        let muscles = Muscle.allCases.filter { m in day.exerciseIDs.contains { ExerciseLibrary[$0]?.primary.contains(m) == true } }
        let before = planned.reduce(0) { $0 + $1.sets }, after = adjusted.reduce(0) { $0 + $1.sets }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Energy").font(.headline)
                        ChoiceRow(options: [(.low, "Low"), (.normal, "Normal"), (.high, "High")], selection: Binding(get: { energy }, set: { chosenEnergy = $0 }))
                        if let recovery = whoop.today {
                            Text("WHOOP recovery is \(recovery.score)% today.").font(.footnote).foregroundStyle(Color.steel)
                        } else if let problem = whoop.problem {
                            Text(problem).font(.footnote).foregroundStyle(Color.steel)
                        }
                    }
                    ForEach(muscles) { m in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(m.name).font(.headline)
                            ChoiceRow(options: [(.recovered, "Recovered"), (.slightlySore, "A bit sore"), (.stillSore, "Still sore")],
                                      selection: Binding(get: { soreness[m] }, set: { soreness[m] = $0 }))
                        }
                    }
                }
                .padding(20)
            }
            .foregroundStyle(Color.ink)
            .background(Color.chalk)
            .task { await whoop.refresh() }
            .navigationTitle("How do you feel?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Text(after < before ? "\(after) sets today, down from \(before)" : "\(after) sets today")
                        .font(.subheadline).foregroundStyle(Color.steel)
                    Button("Start workout") {
                        dismiss()
                        store.start(day, checkIn: checkIn)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                .padding(20).background(.bar)
            }
        }
    }
}
