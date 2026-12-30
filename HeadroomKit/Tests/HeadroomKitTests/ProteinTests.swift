import Foundation
import Testing
@testable import HeadroomKit

private func log(_ grams: [(day: Int, grams: Int)]) -> AppData {
    var data = newData()
    for entry in grams { data.logProtein(entry.grams, at: day(entry.day)) }
    return data
}

@Suite struct ProteinTests {
    @Test func suggestedGoalFollowsBodyweight() {
        var data = newData(profile: Profile(bodyweightKg: 75))
        #expect(data.proteinGoal == 120)
        data.profile.bodyweightKg = 82
        #expect(data.proteinGoal == 135)  // 131.2, rounded up to a multiple of 5
        #expect(data.proteinRange == 135...180)
    }

    @Test func chosenGoalStaysUntilItIsCleared() {
        var data = newData(profile: Profile(bodyweightKg: 75))
        data.chooseProteinGoal(150)
        data.profile.bodyweightKg = 90
        #expect(data.proteinGoal == 150)
        data.chooseProteinGoal(nil)
        #expect(data.proteinGoal == 145)
    }

    @Test func daysAreCountedSeparately() {
        let data = log([(0, 30), (0, 45), (1, 20)])
        #expect(data.protein(on: day(0)) == 75)
        #expect(data.protein(on: day(1)) == 20)
        #expect(data.protein(on: day(2)) == 0)
    }

    @Test func dayStartsAtMidnight() {
        var data = newData()
        let midnight = Training.calendar.startOfDay(for: day(1))
        data.logProtein(30, at: midnight.addingTimeInterval(-1))
        data.logProtein(40, at: midnight)
        #expect(data.protein(on: day(0)) == 30)
        #expect(data.protein(on: day(1)) == 40)
    }

    @Test func entriesCanBeRemoved() throws {
        var data = log([(0, 30), (0, 45)])
        let first = try #require(data.proteinEntries(on: day(0)).first)
        data.removeProtein(first.id)
        #expect(data.protein(on: day(0)) == 45)
    }

    @Test func amountsThatMakeNoSenseAreIgnored() {
        #expect(log([(0, 0), (0, -20), (0, 1000)]).protein(on: day(0)) == 0)
    }

    @Test func quickAmountsStartWithCommonOnes() {
        #expect(newData().quickProtein(now: day(0)) == [20, 30, 40])
    }

    @Test func quickAmountsBecomeTheOnesLoggedMostOften() {
        let data = log([(0, 25), (0, 45), (1, 25), (1, 45), (2, 25), (2, 60)])
        #expect(data.quickProtein(now: day(3)) == [25, 30, 45])
    }

    @Test func quickAmountsStayPutDuringTheDay() {
        #expect(log([(3, 25), (3, 25), (3, 25)]).quickProtein(now: day(3)) == [20, 30, 40])
    }

    @Test func quickAmountsForgetOldHabits() {
        #expect(log([(0, 55), (0, 55)]).quickProtein(now: day(60)) == [20, 30, 40])
    }

    @Test func dailyTotalsIncludeDaysWithNothingLogged() {
        let days = log([(0, 100), (2, 50)]).proteinDays(14, endingAt: day(2))
        #expect(days.count == 14)
        #expect(days.suffix(3).map(\.value) == [100, 0, 50])
    }

    @Test func averageLeavesOutTodayAndDaysWithNothingLogged() {
        let data = log([(0, 100), (2, 140), (3, 10)])
        #expect(data.averageProtein(14, before: day(3)) == 120)
        #expect(newData().averageProtein(14, before: day(3)) == nil)
    }

    @Test func opensLogsSavedBeforeProteinExisted() throws {
        var json = try JSONSerialization.jsonObject(with: Storage.encode(log([(0, 30)]))) as! [String: Any]
        #expect(json.removeValue(forKey: "proteinLog") != nil)
        let old = try Storage.decode(JSONSerialization.data(withJSONObject: json))
        #expect(old.protein(on: day(0)) == 0)
    }

    @Test func savesAndLoads() throws {
        var data = log([(0, 30)])
        data.chooseProteinGoal(150)
        #expect(try Storage.decode(Storage.encode(data)) == data)
    }
}
