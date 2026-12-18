import Foundation
import Observation

/// Finds the owner's strap, keeps it connected and hands out its heart rate.
///
/// Screens read `state` and `prompt`, call `findStrap()`, `choose(_:)` and
/// `forgetStrap()`, and take readings from `heartRateSamples()`.
@MainActor
@Observable
public final class StrapConnection {
    private enum Phase {
        case idle(StrapPrompt?)
        case searching([Strap])
        case choosing([Strap])
        /// First connection to a strap, with a time limit.
        case connecting(Strap)
        case connected(Strap)
        /// Waiting for the remembered strap, for as long as it takes.
        /// `noHeartRate` means it is linked but has no heart rate to offer.
        case reconnecting(Strap, noHeartRate: Bool)

        /// The strap being dealt with, once there is only one.
        var strap: Strap? {
            switch self {
            case .idle, .searching, .choosing: nil
            case .connecting(let strap), .connected(let strap), .reconnecting(let strap, _): strap
            }
        }
    }

    /// The strap the app reconnects to by itself, including after a relaunch.
    public private(set) var rememberedStrap: Strap?

    private var phase = Phase.idle(nil)
    /// What the linked strap last reported. Dropped with the link, because
    /// the strap may be charged or drained while it is away.
    private var lastBattery: StrapBattery?
    private var radio = BluetoothRadio.unknown

    @ObservationIgnored private var cancelDelay: Cancel?
    @ObservationIgnored private var cancelChargingLimit: Cancel?
    @ObservationIgnored private var subscribers: [UUID: AsyncStream<HeartRateSample>.Continuation] = [:]

    private let central: any BluetoothCentral
    private let defaults: UserDefaults
    private let after: After
    private let now: () -> Date

    private static let storageKey = "rememberedStrap"

    /// How long a rise in the level counts as charging. A charging strap
    /// gains a percent every minute or two, so ten quiet minutes mean it has
    /// come off the charger or is full.
    private static let chargingLimit = Duration.seconds(10 * 60)

    /// The connection to a real strap. Create one, when the app launches, and
    /// keep it. iOS relaunches the app in the background when the strap has
    /// news, and only hands the link back if this exists by then.
    public static func live() -> StrapConnection {
        StrapConnection(
            central: CoreBluetoothCentral(),
            defaults: .standard,
            after: realAfter,
            now: { Date() }
        )
    }

    /// A made-up strap for the Simulator, which has no Bluetooth. It runs the
    /// same logic as a real one and starts with no strap remembered, so begin
    /// with `findStrap()`. It never touches the strap `live()` remembers.
    public static func simulated(_ scenario: SimulatedStrapScenario = .steady) -> StrapConnection {
        let suiteName = "simulatedStrap"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return StrapConnection(
            central: SimulatedStrap(scenario, after: realAfter),
            defaults: defaults,
            after: realAfter,
            now: { Date() }
        )
    }

    init(
        central: any BluetoothCentral,
        defaults: UserDefaults,
        after: @escaping After,
        now: @escaping () -> Date
    ) {
        self.central = central
        self.defaults = defaults
        self.after = after
        self.now = now
        rememberedStrap = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode(Strap.self, from: $0) }

        central.onEvent = { [weak self] in self?.handle($0) }
        // Without a remembered strap Bluetooth stays untouched, so that the
        // permission dialog waits until the owner taps "Find my strap".
        if let rememberedStrap {
            phase = .reconnecting(rememberedStrap, noHeartRate: false)
            central.activate()
        }
    }

    // MARK: What screens read

    /// What the Live screen shows about the connection.
    public var state: StrapState {
        switch (phase, radio) {
        case (.idle, _): .idle
        case (_, .off): .bluetoothOff
        case (_, .denied): .permissionDenied
        case (.searching, _), (.choosing, _): .searching
        case (.connecting, _): .connecting
        case (.connected, _): .connected
        case (.reconnecting, _): .reconnecting
        }
    }

    /// What the owner can do about it, if anything.
    public var prompt: StrapPrompt? {
        switch phase {
        case .idle(let prompt): prompt
        case .choosing(let straps): .choose(straps)
        case .reconnecting(_, noHeartRate: true): .noHeartRate
        case .searching, .connecting, .connected, .reconnecting: nil
        }
    }

    /// How charged the strap is. Nil unless it is connected and has said.
    public var battery: StrapBattery? {
        if case .connected = phase { lastBattery } else { nil }
    }

    /// Readings from now on, about one a second while connected. Each call
    /// returns an independent stream. It stays open while the strap is away
    /// and carries on when the strap returns.
    public func heartRateSamples() -> AsyncStream<HeartRateSample> {
        let (stream, continuation) = AsyncStream.makeStream(of: HeartRateSample.self)
        let id = UUID()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.subscribers[id] = nil }
        }
        return stream
    }

    // MARK: What screens ask for

    /// "Find my strap" and "Try again". The first call may bring up the
    /// Bluetooth permission dialog. Does nothing while connected.
    public func findStrap() {
        if case .connected = phase { return }
        central.activate()
        move(to: .searching([]))
    }

    /// Connects to one of the straps offered by `StrapPrompt.choose`.
    public func choose(_ strap: Strap) {
        guard case .choosing(let straps) = phase, straps.contains(where: { $0.id == strap.id }) else { return }
        move(to: .connecting(strap))
    }

    /// "Disconnect" and "Forget strap". The app stays away from the strap
    /// until the next `findStrap()`.
    public func forgetStrap() {
        rememberedStrap = nil
        defaults.removeObject(forKey: Self.storageKey)
        move(to: .idle(nil))
    }

    // MARK: Moving between phases

    private func move(to newPhase: Phase) {
        cancelDelay?()
        cancelDelay = nil
        if newPhase.strap?.id != phase.strap?.id { forgetBattery() }
        phase = newPhase
        reconcile()
    }

    /// Makes Bluetooth match the phase. Safe to repeat.
    ///
    /// Each case gives its Bluetooth command last, because the answer can
    /// arrive before the command returns and move to another phase.
    private func reconcile() {
        guard radio == .on else { return }
        central.disconnectAll(except: phase.strap?.id)
        if case .searching = phase {} else { central.stopScan() }

        switch phase {
        case .idle, .choosing, .connected:
            break
        case .searching(let straps):
            if straps.isEmpty {
                schedule(.seconds(15)) { $0.move(to: .idle(.notFound)) }
            } else {
                // Leaves time to notice a second strap nearby.
                schedule(.seconds(2)) { $0.pickStrap() }
            }
            central.startScan()
        case .connecting(let strap):
            schedule(.seconds(15)) { $0.move(to: .idle(.couldNotConnect)) }
            if !central.connect(to: strap.id) { move(to: .idle(.couldNotConnect)) }
        case .reconnecting(let strap, noHeartRate: false):
            reconnect(to: strap)
        case .reconnecting(let strap, noHeartRate: true):
            schedule(.seconds(30)) { $0.reconnect(to: strap) }
        }
    }

    private func reconnect(to strap: Strap) {
        if !central.connect(to: strap.id) { move(to: .searching([])) }
    }

    private func pickStrap() {
        guard case .searching(let straps) = phase else { return }
        let whoops = straps.filter { $0.name.lowercased().hasPrefix("whoop") }
        let candidates = whoops.isEmpty ? straps : whoops
        move(to: candidates.count == 1 ? .connecting(candidates[0]) : .choosing(candidates))
    }

    private func schedule(_ delay: Duration, _ action: @escaping @MainActor (StrapConnection) -> Void) {
        cancelDelay?()
        cancelDelay = after(delay) { [weak self] in
            if let self { action(self) }
        }
    }

    // MARK: What Bluetooth reports

    private func handle(_ event: BluetoothEvent) {
        switch event {
        case .radio(let radio):
            radioChanged(to: radio)
        case _ where radio != .on:
            // Every link went with the radio, so late reports say nothing new.
            break
        case .found(let strap):
            found(strap)
        case .heartRateReady(let id):
            guard let strap = phase.strap, strap.id == id else { return }
            remember(strap)
            move(to: .connected(strap))
        case .heartRateUnavailable(let id):
            guard let strap = phase.strap, strap.id == id else { return }
            if case .connecting = phase {
                move(to: .idle(.noHeartRate))
            } else {
                move(to: .reconnecting(strap, noHeartRate: true))
            }
        case .disconnected(let id):
            guard let strap = phase.strap, strap.id == id else { return }
            disconnected(from: strap)
        case .heartRateData(let id, let data):
            guard case .connected(let strap) = phase, strap.id == id else { return }
            received(data)
        case .batteryData(let id, let data):
            guard phase.strap?.id == id, let battery = StrapBattery(data: data) else { return }
            batteryReported(battery)
        }
    }

    private func radioChanged(to newRadio: BluetoothRadio) {
        radio = newRadio
        guard newRadio != .on else { return reconcile() }
        forgetBattery()
        // iOS drops every link with the radio, without necessarily saying so.
        switch phase {
        case .idle, .connecting: move(to: phase)
        case .searching, .choosing: move(to: .searching([]))
        case .connected(let strap), .reconnecting(let strap, _): move(to: .reconnecting(strap, noHeartRate: false))
        }
    }

    private func found(_ strap: Strap) {
        guard case .searching(var straps) = phase else { return }
        if straps.isEmpty {
            move(to: .searching([strap]))
        } else if let index = straps.firstIndex(where: { $0.id == strap.id }) {
            straps[index] = strap
            phase = .searching(straps)
        } else {
            phase = .searching(straps + [strap])
        }
    }

    private func disconnected(from strap: Strap) {
        forgetBattery()
        switch phase {
        case .idle, .searching, .choosing:
            break
        case .connecting:
            move(to: .idle(.couldNotConnect))
        case .connected:
            // Asks for the strap back at once: in the background there may be
            // no later chance before iOS suspends the app.
            move(to: .reconnecting(strap, noHeartRate: false))
        case .reconnecting:
            // Waits first, or a link that fails instantly would spin.
            phase = .reconnecting(strap, noHeartRate: false)
            schedule(.seconds(2)) { $0.reconcile() }
        }
    }

    private func received(_ data: Data) {
        // Zero is not a heart rate and would drag averages down.
        guard let reading = HeartRateMeasurement(data: data), reading.beatsPerMinute > 0 else { return }
        let sample = HeartRateSample(time: now(), beatsPerMinute: reading.beatsPerMinute)
        for subscriber in subscribers.values { subscriber.yield(sample) }
    }

    /// Takes a new level and works out whether the strap is charging: yes
    /// once the level rises, no once it falls or stops rising for a while.
    private func batteryReported(_ reported: StrapBattery) {
        var battery = reported
        if let previous = lastBattery {
            if battery.percent > previous.percent {
                battery.isCharging = true
                cancelChargingLimit?()
                cancelChargingLimit = after(Self.chargingLimit) { [weak self] in
                    self?.lastBattery?.isCharging = false
                }
            } else if battery.percent < previous.percent {
                cancelChargingLimit?()
                cancelChargingLimit = nil
            } else {
                battery.isCharging = previous.isCharging
            }
        }
        lastBattery = battery
    }

    private func forgetBattery() {
        cancelChargingLimit?()
        cancelChargingLimit = nil
        lastBattery = nil
    }

    private func remember(_ strap: Strap) {
        rememberedStrap = strap
        defaults.set(try? JSONEncoder().encode(strap), forKey: Self.storageKey)
    }
}
