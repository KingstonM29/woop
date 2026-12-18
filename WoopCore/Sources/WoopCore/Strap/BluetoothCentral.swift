import Foundation

/// The phone's Bluetooth, reduced to what the strap connection needs: heart
/// rate and battery level. There is no way to write to a strap or to name
/// another service, so everything built on this is read-only.
@MainActor
protocol BluetoothCentral: AnyObject {
    var onEvent: ((BluetoothEvent) -> Void)? { get set }

    /// Switches Bluetooth on for this app. The first call may show the
    /// permission dialog; later calls do nothing.
    func activate()

    /// Looks for straps offering heart rate. Calling it again starts afresh,
    /// so straps already reported are reported again.
    func startScan()
    func stopScan()

    /// Links to the strap, subscribes to its heart rate and reads its battery
    /// level if it offers one. The request never times out, and repeating it
    /// is safe: on a strap that is already linked it redoes both. Returns
    /// false if iOS no longer knows the strap.
    func connect(to id: UUID) -> Bool

    /// Drops every link and pending request except one, including links iOS
    /// restored from an earlier run of the app.
    func disconnectAll(except id: UUID?)
}

enum BluetoothRadio {
    case unknown
    case off
    case denied
    case on
}

enum BluetoothEvent {
    case radio(BluetoothRadio)
    case found(Strap)
    case heartRateReady(UUID)
    case heartRateUnavailable(UUID)
    case heartRateData(UUID, Data)
    /// A Battery Level value, read once the strap links and again whenever
    /// the strap reports a change.
    case batteryData(UUID, Data)
    /// The link dropped, or could not be made.
    case disconnected(UUID)
}

/// Runs an action later unless cancelled first. Tests pass a manual clock.
typealias After = @MainActor (Duration, @escaping @MainActor () -> Void) -> Cancel
typealias Cancel = @MainActor () -> Void

let realAfter: After = { delay, action in
    let task = Task {
        try? await Task.sleep(for: delay)
        if !Task.isCancelled { action() }
    }
    return { task.cancel() }
}
