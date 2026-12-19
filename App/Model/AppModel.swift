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

    /// The Bluetooth connection. One is made when the app launches and kept
    /// for as long as the app runs, so the strap can come back by itself.
    let strap: StrapConnection
    /// True when `strap` is the made-up one, as in the Simulator.
    let showsSampleStrap: Bool
    private(set) var heartRate = RecentHeartRate()

    // MARK: Heart rate zones

    /// The owner's maximum heart rate, from Settings. Zones stay hidden
    /// until it is there.
    var maxHeartRate: Int? = UserDefaults.standard.object(forKey: maxHeartRateKey) as? Int {
        didSet { UserDefaults.standard.set(maxHeartRate, forKey: Self.maxHeartRateKey) }
    }

    /// The owner's own resting heart rate, used while WHOOP has none.
    var restingHeartRateSetting: Int? = UserDefaults.standard.object(forKey: restingHeartRateKey) as? Int {
        didSet { UserDefaults.standard.set(restingHeartRateSetting, forKey: Self.restingHeartRateKey) }
    }

    private static let maxHeartRateKey = "zones.maxHeartRate"
    private static let restingHeartRateKey = "zones.restingHeartRate"
    /// Used when neither WHOOP nor the owner has given one.
    static let usualRestingHeartRate = 60

    /// Finished minutes of heart rate from today, oldest first. Kept here as
    /// well as in the store, so made-up readings can be shown without being
    /// saved.
    private var recentMinutes: [HeartRateMinute] = []

    /// How long saved heart rate is kept.
    static let heartRateRetention: TimeInterval = 30 * 24 * 60 * 60

    private var whoop: any WhoopSource
    /// Nil means nothing is saved between launches.
    private var store: WoopStore?
    private var minuteAccumulator = HeartRateMinuteAccumulator()
    private var hasStarted = false
    private let log = Logger(subsystem: "Woop", category: "AppModel")

    init(whoop: any WhoopSource, strap: StrapConnection, strapIsSample: Bool, store: WoopStore?) {
        self.whoop = whoop
        self.strap = strap
        self.showsSampleStrap = strapIsSample
        self.store = store

        // Readings are taken for as long as the app runs, not only while the
        // Live tab is showing, so leaving the tab changes nothing.
        let samples = strap.heartRateSamples()
        Task { [weak self] in
            for await sample in samples {
                await self?.received(sample)
            }
        }
    }

    /// The app as it really runs: the WHOOP API if a key was built in,
    /// otherwise a "key missing" state that offers sample data.
    static func live(bundle: Bundle = .main) -> AppModel {
        // The Simulator has no Bluetooth, so it gets a made-up strap. Its
        // readings are never saved next to real data.
        #if targetEnvironment(simulator)
        let strap = StrapConnection.simulated(simulatedStrapScenario)
        let strapIsSample = true
        #else
        let strap = StrapConnection.live()
        let strapIsSample = false
        #endif

        guard let configuration = WhoopConfiguration(infoDictionary: bundle.infoDictionary ?? [:]) else {
            // No key. Carry on in sample mode if that was chosen before.
            let sampleChosen = UserDefaults.standard.bool(forKey: sampleModeKey)
            return AppModel(
                whoop: sampleChosen ? SampleWhoopSource() : UnconfiguredWhoopSource(),
                strap: strap,
                strapIsSample: strapIsSample,
                store: sampleChosen ? store(named: "Sample") : nil
            )
        }
        return AppModel(
            whoop: LiveWhoopSource(configuration: configuration),
            strap: strap,
            strapIsSample: strapIsSample,
            store: Self.store(named: "Data")
        )
    }

    /// A model running entirely on made-up data. It saves to its own folder,
    /// so sample numbers can never mix with real ones.
    static func sample() -> AppModel {
        AppModel(
            whoop: SampleWhoopSource(),
            strap: .simulated(),
            strapIsSample: true,
            store: store(named: "Sample")
        )
    }

    /// Which made-up strap the Simulator shows. To see another, launch with
    /// `-simulatedStrap notFound`, or any other `SimulatedStrapScenario`.
    private static var simulatedStrapScenario: SimulatedStrapScenario {
        UserDefaults.standard.string(forKey: "simulatedStrap")
            .flatMap(SimulatedStrapScenario.init(rawValue:)) ?? .steady
    }

    /// Remembers that sample data was chosen while no WHOOP key was built
    /// in. Ignored as soon as a key is.
    private static let sampleModeKey = "sample.mode.chosen"

    private static func store(named name: String) -> WoopStore? {
        (try? WoopStore.defaultDirectory(named: name)).map { WoopStore(directory: $0) }
    }

    /// The most recent WHOOP cycle.
    var today: DaySummary? { days.first }

    /// The newest resting heart rate WHOOP has measured.
    var whoopRestingHeartRate: Int? {
        days.lazy.compactMap(\.restingHeartRate).first
    }

    /// Nil until a maximum heart rate that makes sense is set.
    var heartRateZones: HeartRateZones? {
        guard let maxHeartRate else { return nil }
        let resting = whoopRestingHeartRate ?? restingHeartRateSetting ?? Self.usualRestingHeartRate
        return HeartRateZones(resting: resting, maximum: maxHeartRate)
    }

    /// Today's heart rate so far, counting only time the strap was connected.
    var heartRateToday: HeartRateSummary? {
        let dayStart = Calendar.current.startOfDay(for: .now)
        var minutes = recentMinutes.filter { $0.start >= dayStart }
        if let current = minuteAccumulator.current, current.start >= dayStart {
            minutes.append(current)
        }
        return HeartRateSummary(minutes: minutes, zones: heartRateZones)
    }

    var showsSampleDays: Bool { whoop.isSample }

    // MARK: Starting up

    /// Works out whether the owner is signed in, shows what was saved last
    /// time, then fetches. Call once when the app opens.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        await loadTodaysHeartRate()
        await restore()
    }

    /// Swaps a missing WHOOP key for the pretend account, so the app can be
    /// looked at before a key exists.
    func useSampleData() async {
        guard whoopLink == .keyMissing else { return }
        UserDefaults.standard.set(true, forKey: Self.sampleModeKey)
        whoop = SampleWhoopSource()
        store = Self.store(named: "Sample")
        recentMinutes = []
        await loadTodaysHeartRate()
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

    /// What the Live screen shows about the connection.
    var strapState: StrapState { strap.state }
    /// What the owner can do about it, if anything.
    var strapPrompt: StrapPrompt? { strap.prompt }
    /// How charged the strap is, while it is connected and has said.
    var strapBattery: StrapBattery? { strap.battery }

    /// "Find my strap" and "Try again".
    func findStrap() {
        strap.findStrap()
    }

    /// Picks one of the straps offered when several are nearby.
    func chooseStrap(_ choice: Strap) {
        strap.choose(choice)
    }

    /// "Disconnect" and "Forget strap". The app stays away from the strap
    /// until the owner searches again.
    func forgetStrap() {
        strap.forgetStrap()
        heartRate.removeAll()

        // Keep the part-finished minute rather than losing up to a minute.
        if let minute = minuteAccumulator.finish() {
            keep(minute)
            Task { await saveHeartRate(minute) }
        }
    }

    private func received(_ sample: HeartRateSample) async {
        heartRate.append(sample)
        if let minute = minuteAccumulator.add(sample) {
            keep(minute)
            await saveHeartRate(minute)
        }
    }

    /// Made-up heart rate is never written next to real WHOOP data, or read
    /// back from beside it.
    private var usesStoredHeartRate: Bool { !showsSampleStrap || whoop.isSample }

    private func saveHeartRate(_ minute: HeartRateMinute) async {
        guard usesStoredHeartRate else { return }
        await save("saving heart rate") { try await $0.save(minute: minute) }
    }

    /// Adds a finished minute to today's, replacing one with the same start
    /// the way the store does, and lets go of yesterday's.
    private func keep(_ minute: HeartRateMinute) {
        let dayStart = Calendar.current.startOfDay(for: .now)
        recentMinutes.removeAll { $0.start == minute.start || $0.start < dayStart }
        recentMinutes.append(minute)
    }

    /// Brings back what was recorded earlier today, before this launch.
    private func loadTodaysHeartRate() async {
        guard let store, usesStoredHeartRate else { return }
        let now = Date.now
        let saved = await store.heartRateMinutes(in: Calendar.current.startOfDay(for: now)...now)
        let arrivedSince = Set(recentMinutes.map(\.start))
        recentMinutes = (saved.filter { !arrivedSince.contains($0.start) } + recentMinutes)
            .sorted { $0.start < $1.start }
    }

    // MARK: Data

    /// Clears everything saved on the phone. Sign-in is kept.
    func deleteAllData() async {
        days = []
        lastUpdated = nil
        refreshProblem = nil
        heartRate.removeAll()
        _ = minuteAccumulator.finish()
        recentMinutes = []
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
