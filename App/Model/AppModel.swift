import Foundation
import Observation
import WoopCore

/// Whether the app is signed in to the owner's WHOOP account.
enum WhoopLink: Equatable {
    case notConnected
    case connected
    /// Signed in before, but WHOOP no longer accepts the saved sign-in.
    case needsReconnect
}

/// Where the screens get WHOOP days from. The real one will be backed by the
/// API client and the store; until those exist the app uses `SampleDaySource`.
protocol DaySource: Sendable {
    /// True when the numbers are made up, so the screens can say so.
    var isSample: Bool { get }
    func loadDays() async throws -> [DaySummary]
}

/// Something the strap connection reports while it is running.
enum StrapEvent: Sendable {
    case state(StrapState)
    case sample(HeartRateSample)
}

/// Where the Live screen gets the strap from. The real one will be backed by
/// the Bluetooth connection; until that exists the app uses
/// `SampleStrapSource`.
protocol StrapSource: Sendable {
    var isSample: Bool { get }
    /// Starts looking for the strap and reports what happens. Ending the
    /// stream (by cancelling whoever is reading it) disconnects.
    func events() -> AsyncStream<StrapEvent>
}

/// Everything the screens read, in one place. Screens never talk to the
/// network or to Bluetooth themselves.
@MainActor
@Observable
final class AppModel {
    // MARK: WHOOP days

    private(set) var whoopLink: WhoopLink = .notConnected
    /// Newest first.
    private(set) var days: [DaySummary] = []
    private(set) var lastUpdated: Date?
    private(set) var isRefreshing = false
    /// Set when the last refresh failed. Saved numbers stay on screen.
    private(set) var refreshProblem: String?

    // MARK: Strap

    private(set) var strapState: StrapState = .idle
    private(set) var heartRate = RecentHeartRate()
    /// True after a search gave up without finding a strap, until the next
    /// search starts.
    private(set) var strapSearchTimedOut = false

    /// How long to search before giving up and explaining what to check.
    static let strapSearchLimit: Duration = .seconds(15)

    private let daySource: any DaySource
    private let strapSource: any StrapSource
    private var strapTask: Task<Void, Never>?
    private var searchTimeoutTask: Task<Void, Never>?

    init(daySource: any DaySource, strapSource: any StrapSource) {
        self.daySource = daySource
        self.strapSource = strapSource
    }

    /// A model running entirely on made-up data.
    static func sample() -> AppModel {
        AppModel(daySource: SampleDaySource(), strapSource: SampleStrapSource())
    }

    /// The most recent WHOOP cycle.
    var today: DaySummary? { days.first }

    var showsSampleDays: Bool { daySource.isSample }
    var showsSampleStrap: Bool { strapSource.isSample }

    // MARK: WHOOP actions

    func connectWhoop() async {
        // Real sign-in arrives with the API client. With sample data there is
        // nothing to sign in to.
        whoopLink = .connected
        await refresh()
    }

    func disconnectWhoop() {
        whoopLink = .notConnected
        days = []
        lastUpdated = nil
        refreshProblem = nil
    }

    func refresh() async {
        guard whoopLink == .connected, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            days = try await daySource.loadDays().sorted { $0.start > $1.start }
            lastUpdated = .now
            refreshProblem = nil
        } catch {
            refreshProblem = "Couldn't reach WHOOP. Showing your last saved numbers."
        }
    }

    // MARK: Strap actions

    func findStrap() {
        guard strapTask == nil else { return }
        strapSearchTimedOut = false
        strapState = .searching

        let events = strapSource.events()
        strapTask = Task { [weak self] in
            for await event in events {
                guard let self else { return }
                switch event {
                case .state(let state):
                    self.strapState = state
                    if state != .searching { self.searchTimeoutTask?.cancel() }
                case .sample(let sample):
                    self.heartRate.append(sample)
                }
            }
        }

        searchTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.strapSearchLimit)
            guard !Task.isCancelled, let self, self.strapState == .searching else { return }
            self.stopStrap()
            self.strapSearchTimedOut = true
        }
    }

    /// Disconnects and forgets the strap until the owner searches again.
    func forgetStrap() {
        stopStrap()
        strapSearchTimedOut = false
    }

    private func stopStrap() {
        strapTask?.cancel()
        strapTask = nil
        searchTimeoutTask?.cancel()
        searchTimeoutTask = nil
        strapState = .idle
        heartRate.removeAll()
    }

    // MARK: Data

    /// Clears everything saved on the phone. Sign-in is kept.
    func deleteAllData() {
        days = []
        lastUpdated = nil
        refreshProblem = nil
        heartRate.removeAll()
    }
}
