import HeadroomKit
import SwiftUI

/// A body with each muscle coloured by the fatigue it still carries. Words instead of numbers, because it is only an estimate.
struct FatigueSection: View {
    let fatigue: [Muscle: Double]
    @State private var selected: Muscle?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fatigue now").font(.sectionTitle)
                Text("An estimate of what's left from your recent workouts.").font(.footnote).foregroundStyle(Color.steel)
            }
            HStack(spacing: 12) {
                ForEach(BodySide.allCases, id: \.self) { side in
                    VStack(spacing: 6) {
                        BodyFigure(side: side, fatigue: fatigue, selected: $selected)
                        Text(side.name).font(.footnote).foregroundStyle(Color.steel)
                    }
                    .frame(maxWidth: 190)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Estimated fatigue by muscle")
            .accessibilityValue(Muscle.allCases.map { "\($0.name): \(level($0).name)" }.joined(separator: ", "))
            Group {
                if let selected {
                    Text("\(selected.name): ").fontWeight(.semibold) + Text(level(selected).name)
                } else {
                    Text("Tap a muscle to see its name.").foregroundStyle(Color.steel)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
            legend
            Text("It counts your hard sets and how close to failure they were, then fades over a few days. How sore and how strong you were at your last workouts corrects it. It doesn't change your plan.")
                .font(.footnote).foregroundStyle(Color.steel)
        }
    }

    private func level(_ muscle: Muscle) -> Fatigue.Level { Fatigue.Level(fatigue[muscle] ?? 0) }

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) { legendItems }
            VStack(alignment: .leading, spacing: 6) { legendItems }
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var legendItems: some View {
        ForEach([Fatigue.Level.fresh, .low, .medium, .high], id: \.self) { level in
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3).fill(level.color)
                    .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Color.shaft) }
                    .frame(width: 14, height: 14)
                Text(level.name).font(.footnote).foregroundStyle(Color.steel).fixedSize()
            }
        }
    }
}

extension Fatigue.Level {
    var name: String {
        switch self {
        case .fresh: "Fresh"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }

    /// One hue that gets stronger with fatigue. Red is kept for going over a limit.
    var color: Color {
        switch self {
        case .fresh: .fatigueFresh
        case .low: .fatigueLow
        case .medium: .fatigueMedium
        case .high: .plateBlue
        }
    }
}
