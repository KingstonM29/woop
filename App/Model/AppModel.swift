import Foundation
import Observation
import os
import WoopCore

/// Where the app stands with the owner's WHOOP account.
enum WhoopLink: Equatable {
    /// No WHOOP developer key was built into the app.
    case keyMissing
    case notConnected
    case connected
    /// Signed in before, but WHOOP no longer accepts the saved sign-in.
    case needsReconnect
}

/// Something the strap connection reports while it is running.
enum StrapEvent: Sendable {
    case state(StrapState)
    case sample(HeartRateSample)
}

/// Where the Live screen gets the strap from. The real one will be backed by
/// the Bluetooth connection; until that is merged in the app uses
/// `SampleStrapSource`.
protocol StrapSource: Sendable {
    var isSample: Bool { get }
    /// Starts looking for the strap and reports what happens. Ending the
    /// stream (by cancelling whoever is reading it) disconnects.
    func events() -> AsyncStream<StrapEvent>
}

/// Opens WHOOP's sign-in page and returns the URL it comes back on. The
/// screens supply this, because only a screen can present the sign-in sheet.
typealias SignInPresenter = (_ page: URL, _ callbackScheme: String) async throws -> URL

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
    private(set) var isSigningIn = false
    /// Set when the last sign-in failed, until the next attempt.
    private(set) var signInProblem: String?

    // MARK: Strap

    private(set) var strapState: StrapState = .idle
    private(set) var heartRate = RecentHeartRate()
    /// True after a search gave up without finding a strap, until the next
    /// search starts.
    private(set) var strapSearchTimedOut = false

    /// How long to search before giving up and explaining what to check.
    static let strapSearchLimit: Duration = .seconds(15)

    /// How long saved heart rate is kept.
    static let heartRateRetention: TimeInterval = 30 * 24 * 60 * 60

    private var whoop: any WhoopSource
    private let strapSource: any StrapSource
    /// Nil means nothing is saved between launches.
    private var store: WoopStore?
    private var strapTask: Task<Void, Never>?
    private var searchTimeoutTask: Task<Void, Never>?
    private var minuteAccumulator = HeartRateMinuteAccumulator()
    private var hasStarted = false
    private let log = Logger(subsystem: "Woop", category: "AppModel")

    init(whoop: any WhoopSource, strapSource: any StrapSource, store: WoopStore?) {
        self.whoop = whoop
        self.strapSource = strapSource
        self.store = store
    }

    /// The app as it really runs: the WHOOP API if a key was built in,
    /// otherwise a "key missing" state that offers sample data.
    static func live(bundle: Bundle = .main) -> AppModel {
        // The strap is still the pretend one until the Bluetooth connection
        // is merged in. Its readings are never saved next to real data.
        let strap = SampleStrapSource()

        guard let configuration = WhoopConfiguration(infoDictionary: bundle.infoDictionary ?? [:]) else {
            // No key. Carry on in sample mode if that was chosen before.
            if UserDefaults.standard.bool(forKey: sampleModeKey) { return sample() }
            return AppModel(whoop: UnconfiguredWhoopSource(), strapSource: strap, store: nil)
        }
        return AppModel(
            whoop: LiveWhoopSource(configuration: configuration),
            strapSource: strap,
            store: Self.store(named: "Data")
        )
    }

    /// A model running entirely on made-up data. It saves to its own folder,
    /// so sample numbers can never mix with real ones.
    static func sample() -> AppModel {
        AppModel(whoop: SampleWhoopSource(), strapSource: SampleStrapSource(), store: store(named: "Sample"))
    }

    /// Remembers that sample data was chosen while no WHOOP key was built
    /// in. Ignored as soon as a key is.
    private static let sampleModeKey = "sample.mode.chosen"

    private static func store(named name: String) -> WoopStore? {
        (try? WoopStore.defaultDirectory(named: name)).map { WoopStore(directory: $0) }
    }

    /// The most recent WHOOP cycle.
    var today: DaySummary? { days.first }

    var showsSampleDays: Bool { whoop.isSample }
    var showsSampleStrap: Bool { strapSource.isSample }

    // MARK: Starting up

    /// Works out whether the owner is signed in, shows what was saved last
    /// time, then fetches. Call once when the app opens.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        await restore()
    }

    /// Swaps a missing WHOOP key for the pretend account, so the app can be
    /// looked at before a key exists.
    func useSampleData() async {
        guard whoopLink == .keyMissing else { return }
        UserDefaults.standard.set(true, forKey: Self.sampleModeKey)
        whoop = SampleWhoopSource()
        store = Self.store(named: "Sample")
        await restore()
    }

    private func restore() async {
        guard whoop.isConfigured else {
            whoopLink = .keyMissing
            return
        }
        guard await whoop.isSignedIn() else {
            whoopLink = .notConnected
            return
        }
        whoopLink = .connected

        if let store {
            let saved = await store.loadDays()
            days = saved.days
            lastUpdated = saved.lastUpdated
            await save("clearing old heart rate") {
                try await $0.pruneHeartRate(olderThan: Date.now.addingTimeInterval(-Self.heartRateRetention))
            }
        }
        await refresh()
    }

    // MARK: WHOOP actions

    /// Signs in to WHOOP, then fetches. `present` shows WHOOP's own sign-in
    /// page; the app never sees the password.
    func connectWhoop(present: SignInPresenter) async {
        guard whoop.isConfigured, !isSigningIn else { return }
        isSigningIn = true
        signInProblem = nil
        defer { isSigningIn = false }

        do {
            let request = whoop.makeSignInRequest()
            var callback: URL?
            if let request {
                callback = try await present(request.authorizationURL, request.callbackScheme)
            }
            try await whoop.completeSignIn(request, callback: callback)
        } catch {
            if case .message(let message) = WhoopProblem.whenSigningIn(error) {
                signInProblem = message
            }
            return
        }

        whoopLink = .connected
        await refresh()
    }

    func disconnectWhoop() async {
        do {
            try await whoop.signOut()
        } catch {
            // The phone has forgotten the sign-in either way. WHOOP may still
            // list the app as connected until its own page is used.
            log.error("Sign-out did not finish cleanly: \(error.localizedDescription)")
        }
        whoopLink = .notConnected
        days = []
        lastUpdated = nil
        refreshProblem = nil
        signInProblem = nil
        await save("removing saved days") { try await $0.deleteDays() }
    }

    func refresh() async {
        guard whoopLink == .connected, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            let fetched = try await whoop.loadDays().sorted { $0.start > $1.start }
            let now = Date.now
            refreshProblem = nil
            lastUpdated = now
            await save("saving days") { try await $0.save(days: fetched, updatedAt: now) }
            // Show everything saved, not only this fetch, so days older than
            // WHOOP's window stay in History.
            days = await store?.loadDays().days ?? fetched
        } catch {
            switch WhoopProblem.whenRefreshing(error) {
            case .none:
                break
            case .reconnectRequired:
                whoopLink = .needsReconnect
                refreshProblem = nil
            case .signedOut:
                whoopLink = .notConnected
                refreshProblem = nil
            case .message(let message):
                refreshProblem = message
            }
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
                    if let minute = self.minuteAccumulator.add(sample) {
                        await self.saveHeartRate(minute)
                    }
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

        // Keep the part-finished minute rather than losing up to a minute.
        if let minute = minuteAccumulator.finish() {
            Task { await saveHeartRate(minute) }
        }
    }

    private func saveHeartRate(_ minute: HeartRateMinute) async {
        // Pretend heart rate is never written next to real WHOOP data.
        guard !strapSource.isSample || whoop.isSample else { return }
        await save("saving heart rate") { try await $0.save(minute: minute) }
    }

    // MARK: Data

    /// Clears everything saved on the phone. Sign-in is kept.
    func deleteAllData() async {
        days = []
        lastUpdated = nil
        refreshProblem = nil
        heartRate.removeAll()
        _ = minuteAccumulator.finish()
        await save("deleting saved data") { try await $0.deleteAll() }
    }

    /// Runs a storage step. A failure is logged, not shown: what is on screen
    /// is still right, it just may not be there next launch.
    private func save(_ what: String, _ work: (WoopStore) async throws -> Void) async {
        guard let store else { return }
        do {
            try await work(store)
        } catch {
            log.error("Storage failed while \(what): \(error.localizedDescription)")
        }
    }
}
