import Foundation

public struct ProteinEntry: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var date: Date
    public var grams: Int
}

public enum Protein {
    /// Gains in fat-free mass levelled off at about 1.62 g per kg of bodyweight a day, with a 95% interval up to 2.20
    /// (Morton et al. 2018, PMC5867436). That is a guide and not an exact need, so the goal uses the round number.
    public static let gramsPerKg = 1.6, mostGramsPerKg = 2.2
    /// Amounts one entry can have.
    public static let entryGrams = 1...300
    public static let goalGrams = 40...400
    /// Buttons to start with. The lifter's own amounts replace them, the last one first.
    static let commonAmounts = [30, 20, 40]

    /// The suggested goal, up to the most that is likely to help, in steps of 5 g.
    static func range(bodyweightKg: Double) -> ClosedRange<Int> {
        // The small margin keeps a rounding error from adding a whole step.
        let low = Int((bodyweightKg * gramsPerKg / 5 - 1e-6).rounded(.up)) * 5
        let high = Int((bodyweightKg * mostGramsPerKg / 5 + 1e-6).rounded(.down)) * 5
        return low...max(low, high)
    }
}

extension AppData {
    // MARK: Goal

    public var proteinRange: ClosedRange<Int> { Protein.range(bodyweightKg: profile.bodyweightKg) }
    public var hasChosenProteinGoal: Bool { profile.proteinGoalChoice != nil }
    /// The lifter's own goal in grams a day, or the suggestion for their bodyweight.
    public var proteinGoal: Int { profile.proteinGoalChoice ?? proteinRange.lowerBound }

    /// Nil goes back to the suggestion.
    public mutating func chooseProteinGoal(_ grams: Int?) {
        profile.proteinGoalChoice = grams.map { min(Protein.goalGrams.upperBound, max(Protein.goalGrams.lowerBound, $0)) }
    }

    // MARK: Log

    /// Returns the new entry's ID, or nil when the amount can't be right.
    @discardableResult
    public mutating func logProtein(_ grams: Int, at date: Date) -> UUID? {
        guard Protein.entryGrams.contains(grams) else { return nil }
        let entry = ProteinEntry(date: date, grams: grams)
        proteinLog = (proteinLog ?? []) + [entry]
        return entry.id
    }

    public mutating func removeProtein(_ id: UUID) { proteinLog?.removeAll { $0.id == id } }

    public func proteinEntries(on day: Date) -> [ProteinEntry] {
        (proteinLog ?? []).filter { Training.calendar.isDate($0.date, inSameDayAs: day) }.sorted { $0.date < $1.date }
    }

    public func protein(on day: Date) -> Int { proteinEntries(on: day).reduce(0) { $0 + $1.grams } }

    // MARK: Summaries

    /// Three amounts for one-tap logging: those logged at least twice in the past 30 days, then common ones.
    /// Today is left out so that the buttons don't move while the lifter is using them.
    public func quickProtein(now: Date) -> [Int] {
        let today = Training.calendar.startOfDay(for: now)
        let from = Training.calendar.date(byAdding: .day, value: -30, to: today)!
        let recent = (proteinLog ?? []).filter { $0.date >= from && $0.date < today }
        let habits = Dictionary(grouping: recent, by: \.grams).mapValues(\.count).filter { $0.value > 1 }
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
        return (habits + Protein.commonAmounts.filter { !habits.contains($0) }).prefix(3).sorted()
    }

    /// Grams on each of the last days, oldest first, with 0 where nothing was logged.
    public func proteinDays(_ count: Int, endingAt day: Date) -> [TrendPoint] {
        let calendar = Training.calendar
        let totals = Dictionary(grouping: proteinLog ?? []) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.reduce(0) { $0 + $1.grams } }
        return (0..<count).reversed().map { back in
            let date = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: day))!
            return TrendPoint(date: date, value: Double(totals[date] ?? 0))
        }
    }

    /// Average of the days with something logged. The day itself is left out because it isn't over.
    public func averageProtein(_ count: Int, before day: Date) -> Int? {
        let logged = proteinDays(count + 1, endingAt: day).dropLast().map(\.value).filter { $0 > 0 }
        return logged.isEmpty ? nil : Int((logged.reduce(0, +) / Double(logged.count)).rounded())
    }
}
