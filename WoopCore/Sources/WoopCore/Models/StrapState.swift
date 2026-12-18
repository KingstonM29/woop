import Foundation

/// What the Live screen shows about the Bluetooth connection. The strap
/// connection publishes this; screens never talk to CoreBluetooth directly.
public enum StrapState: Equatable, Sendable {
    /// No strap has been chosen yet, or it was forgotten.
    case idle
    case bluetoothOff
    case permissionDenied
    case searching
    case connecting
    case connected
    /// The remembered strap dropped out and the app is waiting for it.
    case reconnecting
}

/// One heart rate reading with the time it arrived.
public struct HeartRateSample: Equatable, Sendable {
    public var time: Date
    public var beatsPerMinute: Int

    public init(time: Date, beatsPerMinute: Int) {
        self.time = time
        self.beatsPerMinute = beatsPerMinute
    }
}
