import Charts
import HeadroomKit
import SwiftUI

/// Today's protein with one-tap logging, for the Today tab.
struct ProteinCard: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var today = Date.now

    var body: some View {
        if let data = store.data {
            VStack(alignment: .leading, spacing: 14) {
                NavigationLink { ProteinView(day: store.now) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Protein").font(.sectionTitle)
                            Spacer()
                            Text("\(data.protein(on: today)) of \(data.proteinGoal) g").font(.figure)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.steel)
                        }
                        ProteinBar(grams: data.protein(on: today), goal: data.proteinGoal)
                    }
                    .contentShape(.rect)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Protein: \(data.protein(on: today)) of \(data.proteinGoal) grams today")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows what you logged and your goal")
                ProteinButtons(day: today)
            }
            .onAppear { today = store.now }
            .onChange(of: scenePhase) { today = store.now }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in today = store.now }
        }
    }
}

private struct ProteinBar: View {
    let grams: Int
    let goal: Int

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.shaft)
                Capsule().fill(Color.plateBlue).frame(width: space.size.width * min(1, Double(grams) / Double(goal)))
            }
        }
        .frame(height: 10)
        .animation(.snappy, value: grams)
        .accessibilityHidden(true)
    }
}

/// Buttons for the lifter's usual amounts and any other one, with a way back from a wrong tap.
private struct ProteinButtons: View {
    @Environment(Store.self) private var store
    let day: Date
    @State private var typing = false
    @State private var typed: Int?
    @State private var last: ProteinEntry?

    var body: some View {
        if let data = store.data {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    ForEach(data.quickProtein(now: store.now), id: \.self) { grams in
                        Button { add(grams) } label: { label("+\(grams) g") }.accessibilityLabel("Add \(grams) grams")
                    }
                    Button { typed = nil; typing = true } label: { label("Other") }.accessibilityLabel("Add another amount")
                }
                .buttonStyle(.plain)
                if let last, data.proteinEntries(on: day).contains(last) {
                    HStack {
                        Text("Added \(last.grams) g").foregroundStyle(Color.steel)
                        Spacer()
                        Button("Undo") { store.edit(refreshing: false) { $0.removeProtein(last.id) } }
                            .frame(minWidth: 44, minHeight: 44).foregroundStyle(Color.plateBlue)
                    }
                    .font(.subheadline)
                }
            }
            .sensoryFeedback(.success, trigger: last) { _, new in new != nil }
            .alert("Add protein", isPresented: $typing) {
                TextField("Grams", value: $typed, format: .number).keyboardType(.numberPad)
                Button("Add") { if let typed { add(typed) } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("In grams, up to \(Protein.entryGrams.upperBound).") }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).monospacedDigit()
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.surface, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
    }

    private func add(_ grams: Int) {
        let calendar = Training.calendar, now = store.now
        // An earlier day gets the current time of day.
        let time = calendar.dateComponents([.hour, .minute, .second], from: now)
        let date = calendar.isDate(day, inSameDayAs: now) ? now
            : calendar.date(bySettingHour: time.hour!, minute: time.minute!, second: time.second!, of: day) ?? day
        store.edit(refreshing: false) { data in
            guard let id = data.logProtein(grams, at: date) else { return }
            last = data.proteinEntries(on: date).first { $0.id == id }
        }
    }
}

/// One day's entries, the past two weeks and the goal.
struct ProteinView: View {
    @Environment(Store.self) private var store
    @State var day: Date

    var body: some View {
        if let data = store.data {
            let entries = data.proteinEntries(on: day)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 14) {
                        dayPicker
                        Text("\(data.protein(on: day)) of \(data.proteinGoal) g").font(.title2.weight(.semibold).monospacedDigit())
                        ProteinBar(grams: data.protein(on: day), goal: data.proteinGoal)
                        ProteinButtons(day: day).id(day)
                        VStack(spacing: 0) {
                            ForEach(entries) { entry in
                                HStack {
                                    Text("\(entry.grams) g").font(.figure)
                                    Spacer()
                                    Text(entry.date, format: .dateTime.hour().minute()).foregroundStyle(Color.steel)
                                    Button { store.edit(refreshing: false) { $0.removeProtein(entry.id) } } label: {
                                        Image(systemName: "trash").frame(width: 44, height: 44).contentShape(.rect)
                                    }
                                    .foregroundStyle(Color.steel).accessibilityLabel("Delete \(entry.grams) grams")
                                }
                                if entry.id != entries.last?.id { Divider() }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Past two weeks").font(.sectionTitle)
                        ProteinChart(days: data.proteinDays(14, endingAt: store.now), goal: data.proteinGoal,
                                     average: data.averageProtein(13, before: store.now))
                    }
                    goal(data)
                }
                .foregroundStyle(Color.ink)
                .padding(20)
            }
            .background(Color.chalk)
            .navigationTitle("Protein")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
        }
    }

    private var dayPicker: some View {
        let isToday = Training.calendar.isDate(day, inSameDayAs: store.now)
        let isYesterday = Training.calendar.date(byAdding: .day, value: -1, to: store.now).map { Training.calendar.isDate(day, inSameDayAs: $0) } ?? false
        return HStack {
            Text(isToday ? "Today" : isYesterday ? "Yesterday" : day.formatted(.dateTime.weekday(.wide).day().month())).font(.sectionTitle)
            Spacer()
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Day before")
                .foregroundStyle(Color.plateBlue)
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Day after")
                .disabled(isToday).foregroundStyle(isToday ? Color.shaft : .plateBlue)
        }
    }

    private func move(_ days: Int) {
        day = min(store.now, Training.calendar.date(byAdding: .day, value: days, to: day)!)
    }

    private func goal(_ data: AppData) -> some View {
        let range = data.proteinRange
        let weight = "\(store.unit.format(data.profile.bodyweightKg)) \(store.unit.rawValue)"
        return VStack(alignment: .leading, spacing: 10) {
            Text("Daily goal").font(.sectionTitle)
            Stepper(value: Binding(get: { data.proteinGoal }, set: { new in store.edit(refreshing: false) { $0.chooseProteinGoal(new) } }),
                    in: Protein.goalGrams, step: 5) {
                Text("\(data.proteinGoal) g").font(.figure)
            }
            if data.hasChosenProteinGoal {
                Button("Use the suggested \(range.lowerBound) g") { store.edit(refreshing: false) { $0.chooseProteinGoal(nil) } }
                    .foregroundStyle(Color.plateBlue).frame(minHeight: 44)
            }
            Text("At \(weight), muscle gains level off at around \(range.lowerBound) g a day on average. Some people may gain from up to \(range.upperBound) g. That's 1.6 to 2.2 g per kg of bodyweight, and it's a guide, so you don't have to hit it exactly. You can change your bodyweight in Settings.")
                .font(.footnote).foregroundStyle(Color.steel)
        }
    }
}

/// Protein on each day, with the goal as a line. Today is lighter because it isn't over.
private struct ProteinChart: View {
    let days: [TrendPoint]
    let goal: Int
    let average: Int?
    @State private var selected: Date?

    private var shown: TrendPoint? {
        selected.flatMap { date in days.last { $0.date <= date } ?? days.first }
    }

    var body: some View {
        let top = max(Double(goal), days.map(\.value).max() ?? 0) * 1.15
        VStack(alignment: .leading, spacing: 12) {
            if let shown {
                Readout(value: shown.value > 0 ? "\(Int(shown.value)) g" : "Nothing logged", caption: shown.date.formatted(.dateTime.weekday(.wide).day().month()))
            } else {
                Readout(value: average.map { "\($0) g" } ?? "No full days yet", caption: average == nil ? "Your average starts tomorrow" : "Average on days you logged, without today")
            }
            Chart {
                ForEach(days) { day in
                    BarMark(x: .value("Day", day.date, unit: .day, calendar: Training.calendar), y: .value("Protein", day.value), width: .ratio(0.7))
                        .clipShape(.rect(topLeadingRadius: 3, topTrailingRadius: 3))
                        .foregroundStyle(Color.plateBlue.opacity(day.id == days.last?.id ? 0.45 : shown != nil && day.id != shown?.id ? 0.6 : 1))
                        .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide).day().month()))
                        .accessibilityValue("\(Int(day.value)) grams")
                }
                RuleMark(y: .value("Goal", Double(goal)))
                    .foregroundStyle(Color.ink).lineStyle(.init(lineWidth: 2))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Goal now: \(goal) g").font(.caption.weight(.semibold)).foregroundStyle(Color.ink)
                    }
            }
            .chartYScale(domain: 0...top)
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Color.shaft)
                AxisValueLabel().foregroundStyle(Color.steel)
            } }
            .chartXAxis { AxisMarks(values: [1, 6, 11].compactMap { days.indices.contains($0) ? days[$0].date.addingTimeInterval(43_200) : nil }) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated), anchor: .top).foregroundStyle(Color.steel)
            } }
            .chartXSelection(value: $selected)
            .frame(height: 200)
        }
        .padding(16)
        .background(Color.surface, in: .rect(cornerRadius: 14))
    }
}
