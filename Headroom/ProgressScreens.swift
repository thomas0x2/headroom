import Charts
import HeadroomKit
import SwiftUI

enum ProgressRange: String, CaseIterable {
    case quarter, year, all
    var name: String {
        switch self {
        case .quarter: "3 months"
        case .year: "1 year"
        case .all: "All time"
        }
    }
    func start(from now: Date) -> Date {
        switch self {
        case .quarter: Training.calendar.date(byAdding: .day, value: -91, to: now)!
        case .year: Training.calendar.date(byAdding: .day, value: -365, to: now)!
        case .all: .distantPast
        }
    }
}

struct RangePicker: View {
    @AppStorage("progressRange") private var range = ProgressRange.quarter
    var body: some View {
        ChoiceRow(options: ProgressRange.allCases.map { ($0, $0.name) },
                  selection: Binding(get: { range }, set: { if let new = $0 { range = new } }))
    }
}

/// The strength trend within a range, restarted from the first week shown.
private func strengthTrend(_ muscle: Muscle, _ data: AppData, since start: Date) -> [TrendPoint] {
    let points = Trends.strength(for: muscle, sessions: data.sessions, anchor: data.plan.weekStart).filter { $0.date >= start }
    guard let first = points.first?.value else { return [] }
    return points.map { TrendPoint(date: $0.date, value: $0.value / first - 1) }
}

private func percentText(_ value: Double) -> String {
    let rounded = (value * 1000).rounded() / 1000
    return rounded == 0 ? "0%" : rounded.formatted(.percent.precision(.fractionLength(0...1)).sign(strategy: .always()))
}

private func numberText(_ kg: Double, _ unit: WeightUnit) -> String {
    unit.fromKg(kg).formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
}

private func dayText(_ date: Date) -> String { date.formatted(.dateTime.day().month().year()) }

extension PersonalRecord {
    func text(_ exercise: Exercise, _ unit: WeightUnit) -> String {
        let weight = weightText(weightKg, exercise: exercise, unit: unit)
        switch kind {
        case .weight: return "Heaviest yet: \(exercise.usesBodyweight ? weight.lowercasedFirst : weight) × \(reps)"
        case .reps: return "Most reps at \(weight.lowercasedFirst): \(reps), up from \(Int(previous))"
        }
    }
}

private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

/// Shows up under an exercise in a workout as soon as a ticked set beats the lifter's log.
struct RecordNotice: View {
    @Environment(Store.self) private var store
    let log: ExerciseLog
    let exercise: Exercise

    var body: some View {
        if let data = store.data, var session = data.active, log.sets.contains(where: \.isDone) {
            let _ = session.exercises = [log]
            if let record = Records.new(in: session, after: data.sessions).first {
                Label(record.text(exercise, store.unit), systemImage: "trophy.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Color.plateBlue)
            }
        }
    }
}

// MARK: Overview

struct ProgressTabView: View {
    @Environment(Store.self) private var store
    @AppStorage("progressRange") private var range = ProgressRange.quarter

    var body: some View {
        NavigationStack {
            Group {
                if let data = store.data, !data.sessions.isEmpty {
                    ScrollView { content(data).foregroundStyle(Color.ink).padding(20) }
                } else {
                    ContentUnavailableView("No progress yet", systemImage: "chart.line.uptrend.xyaxis",
                                           description: Text("Finish a workout to start your records. Graphs begin with the second one."))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.chalk)
            .navigationTitle("Progress")
            .navigationDestination(for: Muscle.self) { MuscleProgressView(muscle: $0) }
            .navigationDestination(for: Exercise.self) { ExerciseProgressView(exercise: $0) }
        }
    }

    private func content(_ data: AppData) -> some View {
        let start = range.start(from: store.now)
        let records = Array(Records.all(in: data.sessions).reversed())
        let done = Set(data.sessions.flatMap(\.exercises).map(\.exerciseID))
        return VStack(alignment: .leading, spacing: 28) {
            FatigueSection(fatigue: store.fatigue)
            RangePicker()
            VStack(alignment: .leading, spacing: 0) {
                Text("Strength by muscle").font(.sectionTitle)
                Text("Change in your estimated max on the exercises that train each muscle directly.")
                    .font(.footnote).foregroundStyle(Color.steel).padding(.top, 4).padding(.bottom, 6)
                ForEach(Muscle.allCases) { m in
                    NavigationLink(value: m) { MuscleTrendRow(muscle: m, points: strengthTrend(m, data, since: start)) }.buttonStyle(.plain)
                    if m != Muscle.allCases.last { Divider() }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Latest records").font(.sectionTitle).padding(.bottom, 6)
                if records.isEmpty {
                    Text("None yet. Lift more weight or do more reps than last time, and it shows up here.").foregroundStyle(Color.steel)
                }
                ForEach(records.prefix(5)) { record in
                    if let exercise = ExerciseLibrary[record.exerciseID] {
                        NavigationLink(value: exercise) { RecordRow(record: record, exercise: exercise, unit: store.unit) }.buttonStyle(.plain)
                        if record.id != records.prefix(5).last?.id { Divider() }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Your best lifts").font(.sectionTitle).padding(.bottom, 6)
                ForEach(ExerciseLibrary.all.filter { done.contains($0.id) }) { exercise in
                    if let bests = Records.bests(for: exercise, sessions: data.sessions) {
                        NavigationLink(value: exercise) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(exercise.name).font(.body.weight(.medium))
                                Spacer()
                                Text("\(weightText(bests.heaviest.weightKg, exercise: exercise, unit: store.unit)) × \(bests.heaviest.reps)")
                                    .font(.figure).multilineTextAlignment(.trailing)
                                Chevron()
                            }
                            .padding(.vertical, 12).contentShape(.rect)
                            .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
            }
        }
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.steel).accessibilityHidden(true)
    }
}

/// Drawn by hand because ten small charts at once make the tab slow to open.
private struct Sparkline: Shape {
    let points: [TrendPoint]

    func path(in rect: CGRect) -> Path {
        guard let first = points.first, let last = points.last, first.date < last.date else { return Path() }
        let low = points.map(\.value).min()!, height = max(points.map(\.value).max()! - low, 1e-9)
        let width = last.date.timeIntervalSince(first.date)
        return Path { path in
            path.addLines(points.map {
                CGPoint(x: rect.minX + rect.width * $0.date.timeIntervalSince(first.date) / width,
                        y: rect.maxY - rect.height * ($0.value - low) / height)
            })
        }
    }
}

private struct MuscleTrendRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let muscle: Muscle
    let points: [TrendPoint]

    var body: some View {
        HStack(spacing: 12) {
            Text(muscle.name).font(.body.weight(.medium))
            Spacer()
            if points.count > 1, let last = points.last {
                if !typeSize.isAccessibilitySize {
                    Sparkline(points: points).stroke(Color.plateBlue, style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 84, height: 28)
                        .accessibilityHidden(true)
                }
                Text(percentText(last.value)).font(.figure).frame(minWidth: 62, alignment: .trailing)
            } else {
                Text("Not enough yet").font(.subheadline).foregroundStyle(Color.steel)
            }
            Chevron()
        }
        .padding(.vertical, 10).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct RecordRow: View {
    let record: PersonalRecord
    let exercise: Exercise
    let unit: WeightUnit

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name).font(.body.weight(.medium))
                Text(record.text(exercise, unit)).font(.subheadline).foregroundStyle(Color.steel)
            }
            Spacer()
            Text(record.date, format: .dateTime.day().month()).font(.footnote).foregroundStyle(Color.steel)
        }
        .padding(.vertical, 11).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Charts

/// A line over time. Dragging across it shows the value at that point above the chart.
private struct TrendChart: View {
    let points: [TrendPoint]
    /// Describes the last value while nothing is selected.
    let caption: String
    let format: (Double) -> String
    var axisFormat: (Double) -> String
    @State private var selected: Date?

    private var shown: TrendPoint? {
        guard let selected else { return points.last }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    var body: some View {
        let low = points.map(\.value).min() ?? 0, high = points.map(\.value).max() ?? 1
        let margin = max((high - low) * 0.15, abs(high) * 0.02, 0.005)
        VStack(alignment: .leading, spacing: 12) {
            if let shown {
                Readout(value: format(shown.value), caption: selected == nil ? caption : dayText(shown.date))
            }
            Chart {
                ForEach(points) { point in
                    LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                        .lineStyle(.init(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .accessibilityLabel(dayText(point.date))
                        .accessibilityValue(format(point.value))
                    if points.count <= 30 {
                        PointMark(x: .value("Date", point.date), y: .value("Value", point.value)).symbolSize(24)
                            .accessibilityHidden(true)
                    }
                }
                if selected != nil, let shown {
                    RuleMark(x: .value("Date", shown.date)).foregroundStyle(Color.steel).lineStyle(.init(lineWidth: 1))
                    PointMark(x: .value("Date", shown.date), y: .value("Value", shown.value)).symbolSize(90)
                }
            }
            .foregroundStyle(Color.plateBlue)
            .chartYScale(domain: (low - margin)...(high + margin))
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Color.shaft)
                AxisValueLabel { if let v = value.as(Double.self) { Text(axisFormat(v)).foregroundStyle(Color.steel) } }
            } }
            .modifier(DateAxis(points: points))
            .chartXSelection(value: $selected)
            .frame(height: 200)
        }
        .padding(16)
        .background(Color.surface, in: .rect(cornerRadius: 14))
    }
}

private struct Readout: View {
    let value: String
    let caption: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title2.weight(.semibold).monospacedDigit())
            Text(caption).font(.footnote).foregroundStyle(Color.steel)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct DateAxis: ViewModifier {
    let points: [TrendPoint]
    func body(content: Content) -> some View {
        let first = points.first?.date ?? .now, length = (points.last?.date ?? .now).timeIntervalSince(first)
        // Kept away from the edges, where labels get cut off.
        let dates = [0.12, 0.5, 0.86].map { Training.calendar.startOfDay(for: first.addingTimeInterval(length * $0)) }
        let format: Date.FormatStyle = length > 300 * 86_400 ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.day().month(.abbreviated)
        content.chartXScale(range: .plotDimension(padding: 6)).chartXAxis { AxisMarks(values: length > 7 * 86_400 ? dates : [first]) { _ in
            AxisValueLabel(format: format, anchor: .top).foregroundStyle(Color.steel)
        } }
    }
}

/// Hard sets in each week, with the muscle's limit as a line. The week under way is lighter.
private struct WeeklySetsChart: View {
    let weeks: [TrendPoint]
    let ceiling: Int
    @State private var selected: Date?

    private static let week: TimeInterval = 7 * 86_400
    private var shown: TrendPoint? {
        guard let selected else { return weeks.last }
        return weeks.last { $0.date <= selected } ?? weeks.first
    }

    var body: some View {
        let top = max(Double(ceiling), weeks.map(\.value).max() ?? 0) * 1.12
        VStack(alignment: .leading, spacing: 12) {
            if let shown {
                Readout(value: setCount(shown.value), caption: shown.id == weeks.last?.id ? "This week so far" : "Week from \(dayText(shown.date))")
            }
            Chart {
                ForEach(weeks) { week in
                    RectangleMark(xStart: .value("Start", week.date.addingTimeInterval(Self.week * 0.08)),
                                  xEnd: .value("End", week.date.addingTimeInterval(Self.week * 0.92)),
                                  yStart: .value("None", 0.0), yEnd: .value("Sets", week.value))
                        .clipShape(.rect(topLeadingRadius: 3, topTrailingRadius: 3))
                        .foregroundStyle(Color.plateBlue.opacity(week.id == weeks.last?.id ? 0.45 : selected != nil && week.id != shown?.id ? 0.6 : 1))
                        .accessibilityLabel("Week from \(dayText(week.date))")
                        .accessibilityValue(setCount(week.value))
                }
                RuleMark(y: .value("Limit", Double(ceiling)))
                    .foregroundStyle(Color.ink).lineStyle(.init(lineWidth: 2))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text("Limit now: \(ceiling)").font(.caption.weight(.semibold)).foregroundStyle(Color.ink)
                    }
            }
            .chartYScale(domain: 0...top)
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Color.shaft)
                AxisValueLabel().foregroundStyle(Color.steel)
            } }
            .modifier(DateAxis(points: weeks))
            .chartXSelection(value: $selected)
            .frame(height: 200)
        }
        .padding(16)
        .background(Color.surface, in: .rect(cornerRadius: 14))
    }
}

// MARK: One muscle

struct MuscleProgressView: View {
    @Environment(Store.self) private var store
    @AppStorage("progressRange") private var range = ProgressRange.quarter
    let muscle: Muscle

    var body: some View {
        if let data = store.data {
            let start = range.start(from: store.now)
            let strength = strengthTrend(muscle, data, since: start)
            let weeks = Trends.weeklySets(for: muscle, sessions: data.sessions, anchor: data.plan.weekStart, now: store.now).filter { $0.date >= start }
            let done = Set(data.sessions.flatMap(\.exercises).map(\.exerciseID))
            let exercises = ExerciseLibrary.all.filter { $0.primary.contains(muscle) && done.contains($0.id) }
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    RangePicker()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Strength").font(.sectionTitle)
                        if strength.count > 1 {
                            TrendChart(points: strength, caption: "Since \(dayText(strength[0].date))", format: percentText,
                                       axisFormat: percentText)
                            Text("Average change in your estimated max on the exercises below. Easy weeks are left out.")
                                .font(.footnote).foregroundStyle(Color.steel)
                        } else {
                            Text("This graph needs two weeks with an exercise that trains your \(muscle.rawValue) directly.").foregroundStyle(Color.steel)
                        }
                    }
                    if !weeks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Hard sets each week").font(.sectionTitle)
                            WeeklySetsChart(weeks: weeks, ceiling: store.limits[muscle]?.ceiling ?? 0)
                            Text("The limit is the most you should do and not a target. Exercises that only assist count half.")
                                .font(.footnote).foregroundStyle(Color.steel)
                        }
                    }
                    if !exercises.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Exercises").font(.sectionTitle).padding(.bottom, 6)
                            ForEach(exercises) { exercise in
                                NavigationLink(value: exercise) {
                                    HStack { Text(exercise.name).font(.body.weight(.medium)); Spacer(); Chevron() }
                                        .padding(.vertical, 12).contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                if exercise.id != exercises.last?.id { Divider() }
                            }
                        }
                    }
                }
                .foregroundStyle(Color.ink)
                .padding(20)
            }
            .background(Color.chalk)
            .navigationTitle(muscle.name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: One exercise

struct ExerciseProgressView: View {
    private enum Measure { case max, weight, reps }

    @Environment(Store.self) private var store
    @AppStorage("progressRange") private var range = ProgressRange.quarter
    @State private var measure = Measure.max
    let exercise: Exercise

    var body: some View {
        if let data = store.data, let bests = Records.bests(for: exercise, sessions: data.sessions) {
            let unit = store.unit
            let all = Trends.exercise(exercise, sessions: data.sessions)
            let shown = all.filter { $0.date >= range.start(from: store.now) }
            // Without added weight, only the reps of a bodyweight exercise change.
            let second: Measure = exercise.usesBodyweight && bests.heaviest.weightKg == 0 ? .reps : .weight
            let points = shown.filter { !$0.isDeload }.compactMap { point in
                value(point, measure).map { TrendPoint(date: point.date, value: $0) }
            }
            let records = Dictionary(Records.all(in: data.sessions).filter { $0.exerciseID == exercise.id }.map { ($0.sessionID, $0) }) { a, _ in a }
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Your best").font(.sectionTitle).padding(.bottom, 6)
                        BestRow(name: "Heaviest set", value: "\(weightText(bests.heaviest.weightKg, exercise: exercise, unit: unit)) × \(bests.heaviest.reps)", date: bests.heaviest.date)
                        Divider()
                        if let best = bests.estimatedMax {
                            BestRow(name: "Estimated max", value: "\(numberText(best.kg, unit)) \(unit.rawValue)", date: best.date)
                            Divider()
                        }
                        BestRow(name: "Most reps", value: "\(bests.mostReps.reps) at \(weightText(bests.mostReps.weightKg, exercise: exercise, unit: unit))", date: bests.mostReps.date)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Over time").font(.sectionTitle)
                        RangePicker()
                        ChoiceRow(options: [(.max, "Estimated max"), (second, second == .reps ? "Most reps" : "Heaviest weight")],
                                  selection: Binding(get: { measure }, set: { if let new = $0 { measure = new } }))
                        if points.count > 1 {
                            TrendChart(points: points, caption: "Latest, \(dayText(points.last!.date))", format: { text($0, unit) },
                                       axisFormat: { measure == .reps ? $0.formatted(.number.precision(.fractionLength(0))) : numberText($0, unit) })
                        } else {
                            Text(shown.count > 1 ? "There isn't enough here for this graph. Sets with very high reps don't give a fair estimate." : "The graph starts with your second workout in this period.")
                                .foregroundStyle(Color.steel)
                        }
                        Text(measure == .max ? "The most you could probably lift once, worked out from weight, reps and reps left\(exercise.usesBodyweight ? ", with your bodyweight included" : ""). Easy weeks are left out." : "Your best set in each workout. Easy weeks are left out.")
                            .font(.footnote).foregroundStyle(Color.steel)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Workouts").font(.sectionTitle).padding(.bottom, 6)
                        ForEach(shown.reversed()) { point in
                            WorkoutPointRow(point: point, record: records[point.id], exercise: exercise, unit: unit)
                            Divider()
                        }
                    }
                }
                .foregroundStyle(Color.ink)
                .padding(20)
            }
            .background(Color.chalk)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func value(_ point: ExercisePoint, _ measure: Measure) -> Double? {
        switch measure {
        case .max: point.estimatedMaxKg
        case .weight: point.weightKg
        case .reps: Double(point.reps)
        }
    }

    private func text(_ value: Double, _ unit: WeightUnit) -> String {
        switch measure {
        case .max: "\(numberText(value, unit)) \(unit.rawValue)"
        case .weight: weightText(value, exercise: exercise, unit: unit)
        case .reps: value == 1 ? "1 rep" : "\(Int(value)) reps"
        }
    }
}

private struct BestRow: View {
    let name: String
    let value: String
    let date: Date
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.body.weight(.medium))
                Text(dayText(date)).font(.footnote).foregroundStyle(Color.steel)
            }
            Spacer()
            Text(value).font(.figure).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

private struct WorkoutPointRow: View {
    let point: ExercisePoint
    let record: PersonalRecord?
    let exercise: Exercise
    let unit: WeightUnit
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(point.date, format: .dateTime.day().month()).font(.body.weight(.medium))
                if point.isDeload { Text("Easy week").font(.footnote).foregroundStyle(Color.steel) }
                Spacer()
                Text("\(weightText(point.weightKg, exercise: exercise, unit: unit)) × \(point.reps)").font(.figure)
            }
            if let record {
                Label(record.text(exercise, unit), systemImage: "trophy.fill").font(.footnote).foregroundStyle(Color.plateBlue)
            }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}
