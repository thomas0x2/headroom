import HeadroomKit
import SwiftUI

/// Colours come from the gym floor: competition plates, chalk and steel.
extension Color {
    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }

    static let chalk = adaptive(0xEBEFF1, 0x10171C)
    static let surface = adaptive(0xFFFFFF, 0x1B252C)
    static let ink = adaptive(0x17222B, 0xEFF3F5)
    static let steel = adaptive(0x56646E, 0x9FADB7)
    static let shaft = adaptive(0xC3CCD2, 0x3A4853)
    static let plateBlue = adaptive(0x1D4FC4, 0x6E9BFF)
    static let onBlue = adaptive(0xFFFFFF, 0x0B1626)
    static let plateRed = adaptive(0xC1272D, 0xFF6B6B)
    static let bodyBase = adaptive(0xCBD3D8, 0x1D272E)
    static let fatigueFresh = adaptive(0xFFFFFF, 0x36434D)
    static let fatigueLow = adaptive(0xB4C8F5, 0x38528F)
    static let fatigueMedium = adaptive(0x6C92E6, 0x4E74CC)
}

extension Font {
    static let screenTitle = Font.system(.largeTitle, weight: .bold).width(.expanded)
    static let sectionTitle = Font.system(.title3, weight: .semibold).width(.expanded)
    static let figure = Font.system(.body, weight: .semibold).monospacedDigit()
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(Color.onBlue)
            .background(Color.plateBlue.opacity(configuration.isPressed ? 0.8 : 1), in: .rect(cornerRadius: 12))
    }
}

/// A row of choices that starts with nothing selected.
struct ChoiceRow<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.0) { value, label in
                let isSelected = selection == value
                Button { selection = isSelected ? nil : value } label: {
                    Text(label)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isSelected ? Color.onBlue : .ink)
                        .background(isSelected ? Color.plateBlue : .surface, in: .rect(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

func setCount(_ value: Double) -> String {
    let number = value.formatted(.number.precision(.fractionLength(0...1)))
    return value == 1 ? "1 set" : "\(number) sets"
}

func weightText(_ kg: Double?, exercise: Exercise, unit: WeightUnit) -> String {
    guard let kg else { return "Choose a weight" }
    if exercise.usesBodyweight { return kg > 0 ? "Bodyweight + \(unit.format(kg)) \(unit.rawValue)" : "Bodyweight" }
    return "\(unit.format(kg)) \(unit.rawValue)"
}
