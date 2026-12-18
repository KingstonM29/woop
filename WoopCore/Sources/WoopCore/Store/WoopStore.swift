import Foundation

/// What is saved about the owner's WHOOP days.
public struct SavedDays: Equatable, Sendable {
    /// Newest first.
    public var days: [DaySummary]
    /// When the days were last fetched from WHOOP.
    public var lastUpdated: Date?

    public init(days: [DaySummary] = [], lastUpdated: Date? = nil) {
        self.days = days
        self.lastUpdated = lastUpdated
    }
}

/// Everything the app keeps on the phone, as plain files in one folder:
///
///     days.json                    every WHOOP day fetched so far
///     heart-rate/2026-12-18.json   one file of minutes per UTC day
///
/// The data is small (a row per day, a row per minute of heart rate) and can
/// always be fetched from WHOOP again, so a file that cannot be read is
/// treated as empty rather than as an error: the next save replaces it.
public actor WoopStore {
    /// Bumped if the file layout changes in a way old files cannot be read
    /// as. Files with another version are treated as empty. A new optional
    /// field (such as a day's wake time) needs no bump: files written
    /// without it still load, with the field empty.
    static let fileVersion = 1

    private let directory: URL
    private let fileManager = FileManager.default

    public init(directory: URL) {
        self.directory = directory
    }

    /// `Application Support/Woop/<name>`. Survives the app being reinstalled
    /// over the top; removed only when the app is deleted.
    public static func defaultDirectory(named name: String) throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Woop", isDirectory: true)
            .appendingPathComponent(name, isDirectory: true)
    }

    // MARK: Days

    public func loadDays() -> SavedDays {
        guard let file: DaysFile = read(daysURL) else { return SavedDays() }
        return SavedDays(days: file.days.sorted { $0.start > $1.start }, lastUpdated: file.lastUpdated)
    }

    /// Adds the given days, replacing any saved day with the same id. Days
    /// not mentioned are kept, so history builds up beyond what one fetch
    /// returns.
    public func save(days: [DaySummary], updatedAt: Date) throws {
        var byID: [Int: DaySummary] = [:]
        for day in loadDays().days { byID[day.id] = day }
        for day in days { byID[day.id] = day }
        let merged = byID.values.sorted { $0.start > $1.start }
        try write(DaysFile(lastUpdated: updatedAt, days: merged), to: daysURL)
    }

    public func deleteDays() throws {
        try remove(daysURL)
    }

    // MARK: Heart rate

    /// Saves one minute, replacing any saved minute with the same start.
    public func save(minute: HeartRateMinute) throws {
        let url = heartRateURL(forDayContaining: minute.start)
        var minutes = (read(url) as MinutesFile?)?.minutes ?? []
        minutes.removeAll { $0.start == minute.start }
        minutes.append(minute)
        minutes.sort { $0.start < $1.start }
        try write(MinutesFile(minutes: minutes), to: url)
    }

    /// Saved minutes whose start falls in the range, oldest first.
    public func heartRateMinutes(in range: ClosedRange<Date>) -> [HeartRateMinute] {
        var result: [HeartRateMinute] = []
        var day = Self.utc.startOfDay(for: range.lowerBound)
        while day <= range.upperBound {
            if let file: MinutesFile = read(heartRateURL(forDayContaining: day)) {
                result += file.minutes.filter { range.contains($0.start) }
            }
            guard let next = Self.utc.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return result.sorted { $0.start < $1.start }
    }

    /// Removes heart rate from days that ended at or before the cutoff. Works
    /// a whole day at a time, so up to a day more than the cutoff is kept.
    public func pruneHeartRate(olderThan cutoff: Date) throws {
        guard let files = try? fileManager.contentsOfDirectory(at: heartRateDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for file in files where file.pathExtension == "json" {
            let name = file.deletingPathExtension().lastPathComponent
            guard let dayStart = Self.dayFormatter.date(from: name),
                  let dayEnd = Self.utc.date(byAdding: .day, value: 1, to: dayStart),
                  dayEnd <= cutoff else { continue }
            try remove(file)
        }
    }

    public func deleteHeartRate() throws {
        try remove(heartRateDirectory)
    }

    // MARK: Everything

    public func deleteAll() throws {
        try deleteDays()
        try deleteHeartRate()
    }

    // MARK: Files

    private struct DaysFile: Codable {
        var version = WoopStore.fileVersion
        var lastUpdated: Date?
        var days: [DaySummary]
    }

    private struct MinutesFile: Codable {
        var version = WoopStore.fileVersion
        var minutes: [HeartRateMinute]
    }

    private struct VersionOnly: Decodable {
        var version: Int
    }

    private var daysURL: URL {
        directory.appendingPathComponent("days.json")
    }

    private var heartRateDirectory: URL {
        directory.appendingPathComponent("heart-rate", isDirectory: true)
    }

    private func heartRateURL(forDayContaining time: Date) -> URL {
        heartRateDirectory.appendingPathComponent(Self.dayFormatter.string(from: time) + ".json")
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = utc
        formatter.timeZone = .gmt
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// Nil when the file is missing, unreadable, or from another version.
    private func read<File: Decodable>(_ url: URL) -> File? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(VersionOnly.self, from: data),
              header.version == Self.fileVersion else { return nil }
        return try? decoder.decode(File.self, from: data)
    }

    private func write<File: Encodable>(_ file: File, to url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(file)
        try data.write(to: url, options: Self.writeOptions)
    }

    private func remove(_ url: URL) throws {
        guard fileManager.fileExists(atPath: url.path) else { return }
        try fileManager.removeItem(at: url)
    }

    /// Written in one step so a crash cannot leave half a file. On iOS the
    /// files are encrypted while the phone is locked, but stay writable after
    /// the first unlock so heart rate can be saved in the background.
    private static var writeOptions: Data.WritingOptions {
        #if os(iOS)
        [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
        [.atomic]
        #endif
    }
}
