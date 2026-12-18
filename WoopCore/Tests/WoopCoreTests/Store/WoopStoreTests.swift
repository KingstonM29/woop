import Foundation
import Testing
@testable import WoopCore

/// A fresh empty folder for one test, removed afterwards.
private final class TemporaryFolder {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("WoopStoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

@Suite struct WoopStoreDaysTests {
    private let folder = TemporaryFolder()
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func day(_ id: Int, daysAfterBase: Int, steps: Int? = nil, wakeTime: Date? = nil) -> DaySummary {
        DaySummary(
            id: id,
            start: base.addingTimeInterval(Double(daysAfterBase) * 86_400),
            timezoneOffset: 3600,
            recoveryState: .scored,
            recoveryPercent: 60 + id,
            restingHeartRate: 55,
            hrvMilliseconds: 61.5,
            sleepState: .scored,
            sleep: SleepStages(rem: 6000, deep: 5100, light: 13_800, awake: 1020),
            steps: steps,
            wakeTime: wakeTime
        )
    }

    @Test func aNewStoreHasNothing() async {
        let store = WoopStore(directory: folder.url)
        #expect(await store.loadDays() == SavedDays())
    }

    @Test func savedDaysComeBackNewestFirstWithTheUpdateTime() async throws {
        let store = WoopStore(directory: folder.url)
        let updated = base.addingTimeInterval(500)
        try await store.save(days: [day(1, daysAfterBase: 0), day(3, daysAfterBase: 2), day(2, daysAfterBase: 1)], updatedAt: updated)

        let saved = await store.loadDays()
        #expect(saved.days.map(\.id) == [3, 2, 1])
        #expect(saved.lastUpdated == updated)
    }

    @Test func everyFieldSurvivesSavingAndLoading() async throws {
        let store = WoopStore(directory: folder.url)
        let original = day(7, daysAfterBase: 0, steps: 8412, wakeTime: base.addingTimeInterval(27_300.5))
        try await store.save(days: [original], updatedAt: base)
        #expect(await store.loadDays().days == [original])
    }

    @Test func theWakeTimeSurvivesSavingAndLoading() async throws {
        let wake = base.addingTimeInterval(27_300.5)
        try await WoopStore(directory: folder.url).save(
            days: [day(1, daysAfterBase: 0, wakeTime: wake), day(2, daysAfterBase: 1)], updatedAt: base
        )
        let reopened = WoopStore(directory: folder.url)
        #expect(await reopened.loadDays().days.map(\.wakeTime) == [nil, wake])
    }

    /// days.json in the shape the app wrote before days had a wake time.
    /// Times are seconds since 2001, as `JSONEncoder` writes a `Date`.
    private static let fileFromBeforeWakeTimes = """
        {"version":1,"lastUpdated":821692800,"days":[\
        {"id":42,"start":821664000.5,"timezoneOffset":3600,"recoveryState":"SCORED",\
        "recoveryPercent":64,"restingHeartRate":55,"hrvMilliseconds":61.5,"sleepState":"SCORED",\
        "sleep":{"rem":6000,"deep":5100,"light":13800,"awake":1020},"steps":8412},\
        {"id":41,"start":821577600,"timezoneOffset":3600,"sleepState":"PENDING_SCORE"}]}
        """

    @Test func daysSavedBeforeWakeTimesStillLoad() async throws {
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try Data(Self.fileFromBeforeWakeTimes.utf8).write(to: folder.url.appendingPathComponent("days.json"))

        let saved = await WoopStore(directory: folder.url).loadDays()
        #expect(saved.lastUpdated == Date(timeIntervalSinceReferenceDate: 821_692_800))
        #expect(saved.days == [
            DaySummary(
                id: 42,
                start: Date(timeIntervalSinceReferenceDate: 821_664_000.5),
                timezoneOffset: 3600,
                recoveryState: .scored,
                recoveryPercent: 64,
                restingHeartRate: 55,
                hrvMilliseconds: 61.5,
                sleepState: .scored,
                sleep: SleepStages(rem: 6000, deep: 5100, light: 13_800, awake: 1020),
                steps: 8412
            ),
            DaySummary(
                id: 41,
                start: Date(timeIntervalSinceReferenceDate: 821_577_600),
                timezoneOffset: 3600,
                sleepState: .pending
            ),
        ])
    }

    @Test func aFreshFetchGivesAnOldSavedDayItsWakeTime() async throws {
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try Data(Self.fileFromBeforeWakeTimes.utf8).write(to: folder.url.appendingPathComponent("days.json"))
        let store = WoopStore(directory: folder.url)

        var refetched = try #require(await store.loadDays().days.first)
        let wake = refetched.start.addingTimeInterval(27_000)
        refetched.wakeTime = wake
        try await store.save(days: [refetched], updatedAt: base)

        let saved = await store.loadDays().days
        #expect(saved.map(\.id) == [42, 41])
        #expect(saved.map(\.wakeTime) == [wake, nil])
    }

    @Test func dataIsStillThereForANewStoreOnTheSameFolder() async throws {
        try await WoopStore(directory: folder.url).save(days: [day(1, daysAfterBase: 0)], updatedAt: base)
        let reopened = WoopStore(directory: folder.url)
        #expect(await reopened.loadDays().days.map(\.id) == [1])
    }

    @Test func savingAgainReplacesTheSameDayAndKeepsTheOthers() async throws {
        let store = WoopStore(directory: folder.url)
        try await store.save(days: [day(1, daysAfterBase: 0, steps: 100), day(2, daysAfterBase: 1, steps: 200)], updatedAt: base)
        try await store.save(days: [day(2, daysAfterBase: 1, steps: 999), day(3, daysAfterBase: 2, steps: 300)], updatedAt: base)

        let saved = await store.loadDays().days
        #expect(saved.map(\.id) == [3, 2, 1])
        #expect(saved.map(\.steps) == [300, 999, 100])
    }

    @Test func aDamagedFileReadsAsEmptyAndTheNextSaveRepairsIt() async throws {
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try Data("not json at all".utf8).write(to: folder.url.appendingPathComponent("days.json"))

        let store = WoopStore(directory: folder.url)
        #expect(await store.loadDays() == SavedDays())

        try await store.save(days: [day(1, daysAfterBase: 0)], updatedAt: base)
        #expect(await store.loadDays().days.map(\.id) == [1])
    }

    @Test func aFileFromAnotherVersionReadsAsEmpty() async throws {
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try Data(#"{"version": 99, "days": []}"#.utf8).write(to: folder.url.appendingPathComponent("days.json"))
        #expect(await WoopStore(directory: folder.url).loadDays() == SavedDays())
    }

    @Test func deletingDaysLeavesHeartRateAlone() async throws {
        let store = WoopStore(directory: folder.url)
        let minute = HeartRateMinute(start: base, minimum: 60, maximum: 70, average: 65, sampleCount: 58)
        try await store.save(days: [day(1, daysAfterBase: 0)], updatedAt: base)
        try await store.save(minute: minute)

        try await store.deleteDays()

        #expect(await store.loadDays() == SavedDays())
        #expect(await store.heartRateMinutes(in: base...base) == [minute])
    }

    @Test func deletingFromAnEmptyStoreIsNotAnError() async throws {
        try await WoopStore(directory: folder.url).deleteAll()
    }
}

@Suite struct WoopStoreHeartRateTests {
    private let folder = TemporaryFolder()

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// A time on the given day of December 2026, UTC.
    private func time(day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func minute(_ start: Date, average: Double = 65) -> HeartRateMinute {
        HeartRateMinute(start: start, minimum: 60, maximum: 70, average: average, sampleCount: 60)
    }

    @Test func savedMinutesComeBackOldestFirst() async throws {
        let store = WoopStore(directory: folder.url)
        let first = minute(time(day: 10, minute: 0))
        let second = minute(time(day: 10, minute: 1))
        try await store.save(minute: second)
        try await store.save(minute: first)

        #expect(await store.heartRateMinutes(in: time(day: 10, hour: 0)...time(day: 10, hour: 23)) == [first, second])
    }

    @Test func savingTheSameMinuteAgainReplacesIt() async throws {
        let store = WoopStore(directory: folder.url)
        let start = time(day: 10)
        try await store.save(minute: minute(start, average: 65))
        try await store.save(minute: minute(start, average: 80))

        #expect(await store.heartRateMinutes(in: start...start).map(\.average) == [80])
    }

    @Test func aRangeOnlyReturnsMinutesInsideIt() async throws {
        let store = WoopStore(directory: folder.url)
        for m in [0, 1, 2, 3] {
            try await store.save(minute: minute(time(day: 10, minute: m)))
        }
        let inside = await store.heartRateMinutes(in: time(day: 10, minute: 1)...time(day: 10, minute: 2))
        #expect(inside.map(\.start) == [time(day: 10, minute: 1), time(day: 10, minute: 2)])
    }

    @Test func aRangeCanSpanMidnight() async throws {
        let store = WoopStore(directory: folder.url)
        let lateNight = minute(time(day: 10, hour: 23, minute: 59))
        let earlyMorning = minute(time(day: 11, hour: 0, minute: 0))
        try await store.save(minute: lateNight)
        try await store.save(minute: earlyMorning)

        #expect(await store.heartRateMinutes(in: time(day: 10, hour: 23)...time(day: 11, hour: 1)) == [lateNight, earlyMorning])
    }

    @Test func minutesAreStillThereForANewStoreOnTheSameFolder() async throws {
        let saved = minute(time(day: 10))
        try await WoopStore(directory: folder.url).save(minute: saved)
        let reopened = WoopStore(directory: folder.url)
        #expect(await reopened.heartRateMinutes(in: saved.start...saved.start) == [saved])
    }

    @Test func pruningRemovesWholeDaysThatEndedBeforeTheCutoff() async throws {
        let store = WoopStore(directory: folder.url)
        let old = minute(time(day: 1))
        let boundary = minute(time(day: 9))
        let recent = minute(time(day: 10))
        for m in [old, boundary, recent] { try await store.save(minute: m) }

        // Cutoff in the middle of the 10th: the 9th ended before it and
        // goes; the 10th has not ended and stays.
        try await store.pruneHeartRate(olderThan: time(day: 10, hour: 6))

        #expect(await store.heartRateMinutes(in: time(day: 1, hour: 0)...time(day: 31)) == [recent])
    }

    @Test func pruningAnEmptyStoreIsNotAnError() async throws {
        try await WoopStore(directory: folder.url).pruneHeartRate(olderThan: time(day: 10))
    }

    @Test func deleteAllRemovesDaysAndHeartRate() async throws {
        let store = WoopStore(directory: folder.url)
        let start = time(day: 10)
        try await store.save(days: [DaySummary(id: 1, start: start, timezoneOffset: 0)], updatedAt: start)
        try await store.save(minute: minute(start))

        try await store.deleteAll()

        #expect(await store.loadDays() == SavedDays())
        #expect(await store.heartRateMinutes(in: time(day: 1)...time(day: 31)).isEmpty)
    }
}
