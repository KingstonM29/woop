import Foundation
import Testing
@testable import WoopCore

/// A phone's Bluetooth that does nothing by itself. Tests send events and look
/// at what the radio has been asked to do.
@MainActor
final class FakeCentral: BluetoothCentral {
    var onEvent: ((BluetoothEvent) -> Void)?

    private(set) var isActivated = false
    private(set) var isScanning = false
    /// Every request to connect, oldest first.
    private(set) var connectRequests: [UUID] = []
    /// Straps with a link or a pending request.
    private(set) var links: Set<UUID>
    /// Straps iOS no longer knows.
    var unknownStraps: Set<UUID> = []
    /// Straps another app is connected to. iOS reports these before
    /// `startScan()` returns.
    var strapsInUse: [Strap] = []

    private var radio = BluetoothRadio.unknown

    /// `restoredLinks` are links iOS kept from an earlier run of the app.
    init(restoredLinks: Set<UUID> = []) {
        links = restoredLinks
    }

    func send(_ event: BluetoothEvent) {
        switch event {
        case .radio(let newRadio):
            radio = newRadio
            if newRadio != .on {
                isScanning = false
                links = []
            }
        case .disconnected(let id):
            links.remove(id)
        default:
            break
        }
        onEvent?(event)
    }

    func activate() {
        isActivated = true
    }

    func startScan() {
        expectRadioOn()
        isScanning = true
        for strap in strapsInUse { send(.found(strap)) }
    }

    func stopScan() {
        expectRadioOn()
        isScanning = false
    }

    func connect(to id: UUID) -> Bool {
        expectRadioOn()
        guard !unknownStraps.contains(id) else { return false }
        connectRequests.append(id)
        links.insert(id)
        return true
    }

    func disconnectAll(except id: UUID?) {
        expectRadioOn()
        links = links.filter { $0 == id }
    }

    private func expectRadioOn() {
        #expect(radio == .on, "CoreBluetooth rejects commands unless the radio is on")
    }
}

/// Time that moves only when a test says so.
@MainActor
final class ManualClock {
    private var elapsed = Duration.zero
    private var pending: [Int: (due: Duration, action: @MainActor () -> Void)] = [:]
    private var nextKey = 0

    var date: Date { Date(timeIntervalSinceReferenceDate: elapsed / .seconds(1)) }

    func after(_ delay: Duration, _ action: @escaping @MainActor () -> Void) -> Cancel {
        let key = nextKey
        nextKey += 1
        pending[key] = (elapsed + delay, action)
        return { self.pending[key] = nil }
    }

    /// Runs everything that falls due, in order, including delays set along
    /// the way.
    func advance(by duration: Duration) {
        let end = elapsed + duration
        while let (key, next) = pending.filter({ $0.value.due <= end })
            .min(by: { ($0.value.due, $0.key) < ($1.value.due, $1.key) })
        {
            pending[key] = nil
            elapsed = next.due
            next.action()
        }
        elapsed = end
    }
}

/// App storage for one test. It outlives a `StrapConnection`, so a test can
/// relaunch the app on it. Kept in memory because every real suite leaves a
/// file behind in the Mac's preferences folder, even once emptied.
final class MemoryDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]

    init() {
        super.init(suiteName: nil)!
    }

    override func object(forKey key: String) -> Any? { values[key] }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values[key] = nil }
}

extension AsyncStream where Element: Sendable {
    func first(_ count: Int) async -> [Element] {
        var elements: [Element] = []
        for await element in prefix(count) { elements.append(element) }
        return elements
    }
}
