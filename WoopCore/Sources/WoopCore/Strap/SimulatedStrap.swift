import Foundation

/// What a simulated strap does, so that every state and prompt can be seen in
/// the Simulator, which has no Bluetooth.
public enum SimulatedStrapScenario: String, CaseIterable, Sendable {
    /// Found, connected, and stays connected.
    case steady
    /// Like `steady`, on its charger: the battery level keeps going up.
    case charging
    /// Nothing nearby.
    case notFound
    /// Two straps nearby, so the owner has to pick.
    case severalStraps
    /// Connects, then keeps going out of range and coming back.
    case dropsOut
    /// Found, but every connection fails.
    case couldNotConnect
    /// Connects but offers no heart rate, as with Broadcast Heart Rate off.
    case noHeartRate
    case bluetoothOff
    case permissionDenied
}

/// Stands in for the phone's Bluetooth with made-up straps and readings.
@MainActor
final class SimulatedStrap: BluetoothCentral {
    var onEvent: ((BluetoothEvent) -> Void)?

    private let scenario: SimulatedStrapScenario
    private let after: After
    private let straps: [Strap]

    private var isActivated = false
    /// The strap that is linked, or being linked to.
    private var target: UUID?
    private var isOutOfRange = false
    private var readingCount = 0

    private var cancelScan: Cancel?
    /// The next thing the link will do: come up, or send a reading.
    private var cancelLink: Cancel?

    init(_ scenario: SimulatedStrapScenario, after: @escaping After) {
        self.scenario = scenario
        self.after = after
        straps = switch scenario {
        case .notFound: []
        case .severalStraps: [Strap(id: UUID(), name: "WHOOP SIM 1"), Strap(id: UUID(), name: "WHOOP SIM 2")]
        default: [Strap(id: UUID(), name: "WHOOP SIM 1")]
        }
    }

    func activate() {
        guard !isActivated else { return }
        isActivated = true
        let radio: BluetoothRadio = switch scenario {
        case .bluetoothOff: .off
        case .permissionDenied: .denied
        default: .on
        }
        _ = after(.zero) { [weak self] in self?.onEvent?(.radio(radio)) }
    }

    func startScan() {
        cancelScan?()
        cancelScan = after(.seconds(1)) { [weak self] in
            guard let self else { return }
            for strap in straps { onEvent?(.found(strap)) }
        }
    }

    func stopScan() {
        cancelScan?()
        cancelScan = nil
    }

    func connect(to id: UUID) -> Bool {
        guard straps.contains(where: { $0.id == id }) else { return false }
        target = id
        scheduleLink(isOutOfRange ? .seconds(5) : .seconds(1)) { $0.link(to: id) }
        return true
    }

    func disconnectAll(except id: UUID?) {
        guard target != id else { return }
        target = nil
        cancelLink?()
        cancelLink = nil
    }

    private func link(to id: UUID) {
        isOutOfRange = false
        switch scenario {
        case .couldNotConnect:
            onEvent?(.disconnected(id))
        case .noHeartRate:
            onEvent?(.heartRateUnavailable(id))
        default:
            scheduleLink(.seconds(1)) { $0.sendReading(from: id) }
            onEvent?(.batteryData(id, Data([78])))
            onEvent?(.heartRateReady(id))
        }
    }

    private func sendReading(from id: UUID) {
        readingCount += 1
        if scenario == .dropsOut, readingCount.isMultiple(of: 20) {
            isOutOfRange = true
            onEvent?(.disconnected(id))
            return
        }
        scheduleLink(.seconds(1)) { $0.sendReading(from: id) }
        if scenario == .charging, readingCount.isMultiple(of: 5) {
            onEvent?(.batteryData(id, Data([UInt8(min(100, 78 + readingCount / 5))])))
        }
        onEvent?(.heartRateData(id, Self.reading(readingCount)))
    }

    private func scheduleLink(_ delay: Duration, _ action: @escaping @MainActor (SimulatedStrap) -> Void) {
        cancelLink?()
        cancelLink = after(delay) { [weak self] in
            if let self { action(self) }
        }
    }

    /// A Heart Rate Measurement that drifts between 60 and 76 bpm.
    private static func reading(_ count: Int) -> Data {
        let beatsPerMinute = 68 + 8 * sin(Double(count) / 10)
        return Data([0x00, UInt8(beatsPerMinute.rounded())])
    }
}
