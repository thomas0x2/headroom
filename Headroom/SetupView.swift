import HeadroomKit
import SwiftUI

struct SetupView: View {
    @Environment(Store.self) private var store
    @State private var level: ExperienceLevel? = .intermediate
    @State private var days: Int? = 4
    @State private var equipment = Set(Equipment.allCases)
    @State private var unit: WeightUnit = .kg
    @State private var bodyweight: Double?
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Grow on sets you can recover from").font(.screenTitle)
                    SleeveBar(done: 11, planned: 4, limit: 18)
                        .accessibilityHidden(true)
                    Text("Headroom raises your weights as you get stronger, and adds sets only when a muscle stalls and has room to recover from more.")
                        .foregroundStyle(Color.steel)
                }
                question("How long have you lifted regularly?") {
                    ChoiceRow(options: [(.beginner, "Under a year"), (.intermediate, "1 to 4 years"), (.advanced, "Longer")], selection: $level)
                }
                question("How many days a week will you train?") {
                    ChoiceRow(options: (2...6).map { ($0, "\($0)") }, selection: $days)
                }
                question("What can you train with?") {
                    EquipmentChips(selection: $equipment)
                    Text("Bodyweight exercises are always included.").font(.footnote).foregroundStyle(Color.steel)
                }
                question("Your bodyweight") {
                    HStack {
                        TextField("75", value: $bodyweight, format: .number)
                            .keyboardType(.decimalPad).focused($typing).font(.figure)
                            .padding(.horizontal, 14).frame(height: 48)
                            .background(Color.surface, in: .rect(cornerRadius: 8))
                        Picker("Unit", selection: $unit) {
                            ForEach(WeightUnit.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented).frame(width: 120)
                    }
                    Text("Used for bodyweight lifts such as pull-ups, and for your protein goal.").font(.footnote).foregroundStyle(Color.steel)
                }
                Button("Build my plan") {
                    let kg = bodyweight.map(unit.toKg) ?? 75
                    var profile = Profile(level: level ?? .intermediate, unit: unit, bodyweightKg: min(300, max(30, kg)))
                    profile.equipment = equipment
                    store.setUp(profile: profile, daysPerWeek: days ?? 4)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(level == nil || days == nil)
            }
            .padding(20)
        }
        .foregroundStyle(Color.ink)
        .background(Color.chalk)
        .scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { typing = false } } }
    }

    private func question(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }
}
