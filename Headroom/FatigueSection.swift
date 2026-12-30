import HeadroomKit
import SwiftUI

/// A bar for each muscle with the fatigue it still carries. Words instead of numbers, because it is only an estimate.
struct FatigueSection: View {
    let fatigue: [Muscle: Double]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fatigue now").font(.sectionTitle)
                Text("An estimate of what's left from your recent workouts.").font(.footnote).foregroundStyle(Color.steel)
            }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(Muscle.allCases) { muscle in
                    let value = fatigue[muscle] ?? 0
                    let level = Fatigue.Level(value).name
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(muscle.name).font(.body.weight(.medium))
                            Text(level).font(.subheadline).foregroundStyle(Color.steel)
                            FatigueBar(value: value)
                        }
                        .accessibilityElement(children: .ignore).accessibilityLabel(muscle.name).accessibilityValue(level)
                    } else {
                        GridRow {
                            // Read as one row, because a modifier on a GridRow applies to each cell.
                            Text(muscle.name).font(.body.weight(.medium)).fixedSize().accessibilityValue(level)
                            FatigueBar(value: value)
                            Text(level).font(.subheadline).foregroundStyle(Color.steel).fixedSize().accessibilityHidden(true)
                        }
                    }
                }
            }
            Text("It counts your hard sets and how close to failure they were, then fades over a few days. How sore and how strong you were at your last workouts corrects it. It doesn't change your plan.")
                .font(.footnote).foregroundStyle(Color.steel)
        }
    }
}

private struct FatigueBar: View {
    let value: Double

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.shaft).frame(height: 4)
                if Fatigue.Level(value) != .fresh {
                    UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                        .fill(Color.plateBlue).frame(width: space.size.width * value, height: 16)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}

private extension Fatigue.Level {
    var name: String {
        switch self {
        case .fresh: "Fresh"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }
}
