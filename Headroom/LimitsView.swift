import HeadroomKit
import SwiftUI

struct LimitsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                if let data = store.data {
                    let planned = Planner.volumes(store.setPlan, days: data.plan.days)
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Each bar is this week's plan. The collar is the most sets you should do in seven days.")
                            .foregroundStyle(Color.steel)
                        ForEach(Muscle.allCases) { m in
                            let limit = store.limits[m]!
                            let done = doneThisWeek(m, data)
                            NavigationLink(value: m) {
                                MuscleBar(muscle: m, done: done, planned: max(0, (planned[m] ?? 0) - done), limit: limit, caption: limit.confidence.caption)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .foregroundStyle(Color.ink)
                    .padding(20)
                }
            }
            .background(Color.chalk)
            .navigationTitle("Weekly limits")
            .navigationDestination(for: Muscle.self) { MuscleDetailView(muscle: $0) }
        }
    }

    private func doneThisWeek(_ m: Muscle, _ data: AppData) -> Double {
        data.sessions.filter { $0.date >= data.plan.weekStart }.reduce(0) { $0 + Training.sets(for: m, in: $1) }
    }
}

extension RecoveryLimit.Confidence {
    var caption: String {
        switch self {
        case .guess: "Starting guess"
        case .learning: "Still learning"
        case .solid: "Based on your training"
        }
    }

    var explanation: String {
        switch self {
        case .guess: "This is a typical value for your experience. It moves toward your own limit as you log workouts."
        case .learning: "Your log has started to shift this, but it could still be off by several sets."
        case .solid: "Your log gives a consistent picture. It will keep adjusting as you change."
        }
    }
}

struct MuscleDetailView: View {
    @Environment(Store.self) private var store
    let muscle: Muscle

    var body: some View {
        if let data = store.data, let limit = store.limits[muscle] {
            let evidence = Array(Evidence.observations(for: muscle, sessions: data.sessions).suffix(12).reversed())
            let target = Planner.volumes(store.setPlan, days: data.plan.days)[muscle] ?? 0
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Up to \(limit.ceiling) sets a week").font(.sectionTitle)
                        SleeveBar(done: 0, planned: target, limit: Double(limit.ceiling))
                        Text(limit.confidence.explanation).foregroundStyle(Color.steel)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("This week: \(setCount(target))").font(.headline)
                        Text(data.plan.phase == .deload ? "Easy week with about half your usual sets" : (data.plan.changes[muscle] ?? .hold).explanation)
                            .foregroundStyle(Color.steel)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Goal").font(.headline)
                        ChoiceRow(options: [(.grow, "Grow"), (.maintain, "Maintain")], selection: Binding(
                            get: { data.profile.priority(muscle) },
                            set: { new in
                                guard let new else { return }
                                store.edit { Planner.setPriority(new, for: muscle, data: &$0, limits: store.limits) }
                            }))
                        Text("Maintain keeps this muscle at \(Planner.maintenanceTarget) sets a week and leaves more recovery for the rest.")
                            .font(.footnote).foregroundStyle(Color.steel)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("What your log shows").font(.headline).padding(.bottom, 6)
                        if evidence.isEmpty {
                            Text("Nothing yet. After two workouts for this muscle, you'll see how you recovered from each week's sets.")
                                .foregroundStyle(Color.steel)
                        }
                        ForEach(evidence) { EvidenceRow(observation: $0); Divider() }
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

struct EvidenceRow: View {
    let observation: RecoveryRecord

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("After \(setCount(observation.sets)) in 7 days").font(.body.weight(.medium))
                Text(reasons).font(.footnote).foregroundStyle(Color.steel)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(observation.recovered ? "Recovered" : observation.strained ? "Not recovered" : "Partly recovered")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(observation.strained ? Color.plateRed : .ink)
                Text(observation.date, format: .dateTime.day().month()).font(.footnote).foregroundStyle(Color.steel)
            }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    private var reasons: String {
        var parts: [String] = []
        if let change = observation.performanceChange {
            let percent = (abs(change) * 100).formatted(.number.precision(.fractionLength(0...1)))
            parts.append(abs(change) < 0.0005 ? "Strength matched your recent best" : "Strength \(percent)% \(change > 0 ? "above" : "below") your recent best")
        }
        switch observation.soreness {
        case .slightlySore: parts.append("a bit sore")
        case .stillSore: parts.append("still sore")
        case .recovered: parts.append("no soreness")
        case nil: break
        }
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
