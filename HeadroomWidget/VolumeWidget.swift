import HeadroomKit
import SwiftUI
import WidgetKit

@main
struct HeadroomWidgets: WidgetBundle {
    var body: some Widget { VolumeWidget() }
}

struct VolumeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeeklyVolume", provider: VolumeProvider()) { entry in
            VolumeWidgetView(entry: entry)
                .containerBackground(Color.surface, for: .widget)
                .widgetURL(URL(string: "headroom:progress"))
        }
        .configurationDisplayName("Weekly volume")
        .description("Your hard sets each week.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct VolumeEntry: TimelineEntry {
    var date: Date
    /// Nil until the app has been opened once.
    var volume: WeeklyVolume?
}

struct VolumeProvider: TimelineProvider {
    func placeholder(in context: Context) -> VolumeEntry { VolumeEntry(date: .now, volume: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (VolumeEntry) -> Void) {
        let saved = SharedVolume.read()
        completion(VolumeEntry(date: .now, volume: context.isPreview && saved?.isEmpty != false ? .sample : saved))
    }

    /// The app asks for a new timeline when the sets change. The second entry starts the next week on time without it.
    func getTimeline(in context: Context, completion: @escaping (Timeline<VolumeEntry>) -> Void) {
        let volume = SharedVolume.read()
        var entries = [VolumeEntry(date: .now, volume: volume)]
        if let volume { entries.append(VolumeEntry(date: volume.nextWeek(after: .now), volume: volume)) }
        completion(Timeline(entries: entries, policy: volume == nil ? .never : .atEnd))
    }
}

extension WeeklyVolume {
    /// Made-up weeks for the widget gallery.
    static var sample: WeeklyVolume {
        let exercises = ["bench", "cable-row", "squat", "leg-curl", "lateral-raise", "db-curl"]
        var sessions: [WorkoutSession] = []
        for (weeksAgo, sets) in [3, 4, 4, 3, 2, 3, 2, 2].enumerated() {
            let logs = exercises.map { id in
                ExerciseLog(exerciseID: id, sets: (0..<sets).map { _ in SetLog(weightKg: 50, reps: 8, rir: 2, isDone: true) })
            }
            for day in 0..<(weeksAgo == 0 ? 2 : 3) {
                sessions.append(WorkoutSession(date: .now.addingTimeInterval(-86_400 * Double(weeksAgo * 7 + day)), name: "", exercises: logs))
            }
        }
        let limits = Dictionary(uniqueKeysWithValues: Muscle.allCases.map { ($0, 16) })
        return WeeklyVolume(sessions: sessions, anchor: .now.addingTimeInterval(-86_400 * 3), limits: limits)
    }
}

struct VolumeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: VolumeEntry

    var body: some View {
        Group {
            if let volume = entry.volume {
                let weeks = volume.recent(family == .systemSmall ? 6 : 8, now: entry.date)
                switch family {
                case .systemSmall:
                    VStack(alignment: .leading, spacing: 10) {
                        ThisWeek(weeks: weeks)
                        WeekBars(weeks: weeks, isLabelled: false)
                    }
                case .systemLarge:
                    VStack(spacing: 16) {
                        overview(weeks).frame(height: 116)
                        MuscleGrid(week: weeks.last!, limits: volume.limits)
                    }
                default: overview(weeks)
                }
            } else {
                Text("Open Headroom to see your weekly sets")
                    .font(.subheadline).foregroundStyle(Color.steel).multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(Color.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func overview(_ weeks: [WeeklyVolume.Week]) -> some View {
        HStack(spacing: 20) {
            ThisWeek(weeks: weeks, showsLastWeek: true).frame(maxHeight: .infinity, alignment: .top)
            WeekBars(weeks: weeks, isLabelled: true)
        }
    }
}

private struct ThisWeek: View {
    let weeks: [WeeklyVolume.Week]
    var showsLastWeek = false

    var body: some View {
        let total = weeks.last?.total ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Text("This week").font(.caption.weight(.semibold)).foregroundStyle(Color.steel)
            Text(total, format: .number).font(.system(.largeTitle).width(.expanded).bold()).widgetAccentable()
            Text(total == 1 ? "hard set" : "hard sets").font(.caption)
            if showsLastWeek, weeks.count > 1 {
                Spacer(minLength: 4)
                Text("Last week \(weeks[weeks.count - 2].total)").font(.caption).foregroundStyle(Color.steel).monospacedDigit()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// Hard sets in each week, oldest first. The week under way is lighter, as in the app.
private struct WeekBars: View {
    let weeks: [WeeklyVolume.Week]
    let isLabelled: Bool

    var body: some View {
        let top = Double(max(1, weeks.map(\.total).max() ?? 0))
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: isLabelled ? 6 : 5) {
                ForEach(weeks) { week in
                    VStack(spacing: 2) {
                        if isLabelled {
                            Text(week.total, format: .number).font(.caption2.weight(.medium)).monospacedDigit()
                                .foregroundStyle(Color.steel).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        GeometryReader { space in
                            let height = max(3, space.size.height * Double(week.total) / top)
                            UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                                .fill(week.total == 0 ? Color.shaft : .plateBlue.opacity(week.id == weeks.last?.id ? 0.45 : 1))
                                .frame(height: height)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                                .widgetAccentable()
                        }
                    }
                }
            }
            if isLabelled, let first = weeks.first {
                HStack {
                    Text(first.start, format: .dateTime.day().month(.abbreviated))
                    Spacer()
                    Text("Now")
                }
                .font(.caption2).foregroundStyle(Color.steel).lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hard sets in the last \(weeks.count) weeks, oldest first")
        .accessibilityValue(weeks.map { "\($0.total)" }.joined(separator: ", "))
    }
}

/// This week's sets for each muscle against the most it should get.
private struct MuscleGrid: View {
    let week: WeeklyVolume.Week
    let limits: [Muscle: Int]

    var body: some View {
        LazyVGrid(columns: [GridItem(spacing: 20), GridItem()], spacing: 11) {
            ForEach(Muscle.allCases) { muscle in
                let sets = week.muscles[muscle] ?? 0
                let limit = limits[muscle] ?? 0
                let isOver = sets > Double(limit)
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Text(muscle.name).font(.caption.weight(.medium))
                        Spacer(minLength: 0)
                        Text("\(sets.formatted(.number.precision(.fractionLength(0...1)))) of \(limit)")
                            .font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(isOver ? Color.plateRed : .steel)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    GeometryReader { space in
                        Capsule().fill(Color.shaft)
                        if sets > 0 {
                            Capsule().fill(isOver ? Color.plateRed : .plateBlue)
                                .frame(width: max(5, space.size.width * min(1, sets / Double(max(1, limit)))))
                                .widgetAccentable()
                        }
                    }
                    .frame(height: 5)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(muscle.name): \(setCount(sets)) this week, limit \(limit)")
            }
        }
    }
}

#Preview("Small", as: .systemSmall) { VolumeWidget() } timeline: { VolumeEntry(date: .now, volume: .sample) }
#Preview("Medium", as: .systemMedium) { VolumeWidget() } timeline: { VolumeEntry(date: .now, volume: .sample) }
#Preview("Large", as: .systemLarge) { VolumeWidget() } timeline: { VolumeEntry(date: .now, volume: .sample) }
