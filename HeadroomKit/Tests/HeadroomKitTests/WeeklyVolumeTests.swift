import Foundation
import Testing
@testable import HeadroomKit

private let calendar = Training.calendar
private let monday = calendar.date(from: DateComponents(year: 2026, month: 3, day: 2))!
private func on(_ n: Int, hour: Int = 18) -> Date {
    calendar.date(bySettingHour: hour, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: n, to: monday)!)!
}

private func bench(_ date: Date, sets: Int, rir: Int = 2) -> WorkoutSession {
    WorkoutSession(date: date, name: "Push", exercises: [
        ExerciseLog(exerciseID: "bench", sets: (0..<sets).map { _ in SetLog(weightKg: 60, reps: 8, rir: rir, isDone: true) }),
    ])
}

private func volume(_ sessions: [WorkoutSession]) -> WeeklyVolume {
    WeeklyVolume(sessions: sessions, anchor: monday, limits: [.chest: 14])
}

@Test func countsEachHardSetOnceInTheTotalAndByShareForMuscles() {
    let week = volume([bench(on(0), sets: 4), bench(on(3), sets: 3), bench(on(4), sets: 2, rir: 5)]).recent(1, now: on(5))[0]
    #expect(week.total == 7)
    #expect(week.muscles[.chest] == 7)
    #expect(week.muscles[.triceps] == 3.5)
}

@Test func matchesTheWeeklySetsInTheProgressTab() {
    let sessions = [bench(on(-9), sets: 5), bench(on(-1), sets: 4), bench(on(0, hour: 0), sets: 3), bench(on(6, hour: 23), sets: 2)]
    let trend = Trends.weeklySets(for: .chest, sessions: sessions, anchor: monday, now: on(6))
    let recent = volume(sessions).recent(trend.count, now: on(6))
    #expect(recent.map(\.start) == trend.map(\.date))
    #expect(recent.map { $0.muscles[.chest] ?? 0 } == trend.map(\.value))
}

@Test func startsANewWeekWithoutTheAppBeingOpened() {
    let saved = volume([bench(on(1), sets: 6)])
    #expect(saved.recent(3, now: on(6, hour: 23)).map(\.total) == [0, 0, 6])
    #expect(saved.nextWeek(after: on(6, hour: 23)) == on(7, hour: 0))
    #expect(saved.recent(3, now: on(7, hour: 0)).map(\.total) == [0, 6, 0])
    #expect(saved.recent(3, now: on(29)).map(\.total) == [0, 0, 0])
}

@Test func isTheSameAfterSavingAndReading() throws {
    let saved = volume([bench(on(1), sets: 6), bench(on(9), sets: 3)])
    #expect(try JSONDecoder().decode(WeeklyVolume.self, from: JSONEncoder().encode(saved)) == saved)
}

@Test func tellsTheWidgetOnlyAboutChanges() {
    let url = URL.temporaryDirectory.appending(path: "\(UUID()).json")
    let first = volume([bench(on(1), sets: 6)])
    #expect(SharedVolume.read(url) == nil)
    #expect(!SharedVolume.write(nil, to: url))
    #expect(SharedVolume.write(first, to: url))
    #expect(SharedVolume.read(url) == first)
    #expect(!SharedVolume.write(first, to: url))
    #expect(SharedVolume.write(volume([bench(on(1), sets: 7)]), to: url))
    #expect(SharedVolume.write(nil, to: url))
    #expect(SharedVolume.read(url) == nil)
}
