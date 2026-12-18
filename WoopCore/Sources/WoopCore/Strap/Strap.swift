import Foundation

/// A strap the phone has seen over Bluetooth.
public struct Strap: Identifiable, Equatable, Codable, Sendable {
    /// The identifier iOS gives the strap. It is only meaningful on this phone.
    public var id: UUID
    /// The name the strap advertises, for example "WHOOP 4A0000000".
    public var name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

/// Something the owner can help with, shown alongside `StrapState`.
public enum StrapPrompt: Equatable, Sendable {
    /// No strap turned up. The screen explains how to switch on Broadcast
    /// Heart Rate in the WHOOP app.
    case notFound
    /// More than one strap is nearby. The owner picks one, and the screen
    /// passes it to `StrapConnection.choose(_:)`.
    case choose([Strap])
    /// The strap was found, but the first connection to it failed.
    case couldNotConnect
    /// The strap is linked but offers no heart rate, most likely because
    /// Broadcast Heart Rate is off.
    case noHeartRate
}
