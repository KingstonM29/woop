import Foundation
import Testing
@testable import WoopCore

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SimulatedStrapTests {
    let clock = ManualClock()

    func launch(_ scenario: SimulatedStrapScenario) -> StrapConnection {
        let clock = clock
        return StrapConnection(
            central: SimulatedStrap(scenario, after: clock.after),
            defaults: MemoryDefaults(),
            after: clock.after,
            now: { clock.date }
        )
    }

    /// The states a screen would show one after the other, looking once a
    /// second.
    func states(of connection: StrapConnection, forSeconds seconds: Int) -> [StrapState] {
        var states = [connection.state]
        for _ in 0..<seconds {
            clock.advance(by: .seconds(1))
            if connection.state != states.last { states.append(connection.state) }
        }
        return states
    }

    @Test(arguments: [
        (SimulatedStrapScenario.steady, [StrapState.searching, .connecting, .connected], nil),
        (.notFound, [.searching, .idle], StrapPrompt.notFound),
        (.couldNotConnect, [.searching, .connecting, .idle], .couldNotConnect),
        (.noHeartRate, [.searching, .connecting, .idle], .noHeartRate),
        (.bluetoothOff, [.searching, .bluetoothOff], nil),
        (.permissionDenied, [.searching, .permissionDenied], nil),
        (.dropsOut, [.searching, .connecting, .connected, .reconnecting, .connected, .reconnecting, .connected], nil),
    ])
    func showsItsStates(scenario: SimulatedStrapScenario, expected: [StrapState], prompt: StrapPrompt?) {
        let connection = launch(scenario)
        #expect(connection.state == .idle)
        connection.findStrap()
        #expect(states(of: connection, forSeconds: 60) == expected)
        #expect(connection.prompt == prompt)
    }

    @Test func severalStrapsAsksWhichOne() throws {
        let connection = launch(.severalStraps)
        connection.findStrap()
        clock.advance(by: .seconds(5))
        guard case .choose(let straps) = connection.prompt else {
            Issue.record("Expected a choice, got \(String(describing: connection.prompt))")
            return
        }
        #expect(straps.count == 2)

        let second = try #require(straps.last)
        connection.choose(second)
        clock.advance(by: .seconds(5))
        #expect(connection.state == .connected)
        #expect(connection.rememberedStrap == second)
    }

    @Test func sendsOnePlausibleReadingASecond() async {
        let connection = launch(.steady)
        connection.findStrap()
        let samples = connection.heartRateSamples()
        clock.advance(by: .seconds(120))

        let readings = await samples.first(100)
        for (earlier, later) in zip(readings, readings.dropFirst()) {
            #expect(later.time.timeIntervalSince(earlier.time) == 1)
            #expect(abs(later.beatsPerMinute - earlier.beatsPerMinute) <= 2)
        }
        #expect(readings.allSatisfy { (50...100).contains($0.beatsPerMinute) })
        #expect(Set(readings.map(\.beatsPerMinute)).count > 5)
    }

    @Test func readingsResumeAfterADropOut() async {
        let connection = launch(.dropsOut)
        connection.findStrap()
        let samples = connection.heartRateSamples()
        clock.advance(by: .seconds(60))

        let times = await samples.first(30).map(\.time)
        let gaps = zip(times, times.dropFirst()).map { $1.timeIntervalSince($0) }
        #expect(gaps.filter { $0 > 1 }.count == 1)
    }

    @Test func canBeFoundAgainAfterForgetting() {
        let connection = launch(.steady)
        connection.findStrap()
        clock.advance(by: .seconds(10))
        connection.forgetStrap()
        clock.advance(by: .seconds(60))
        #expect(connection.state == .idle)

        connection.findStrap()
        clock.advance(by: .seconds(10))
        #expect(connection.state == .connected)
    }

    @Test func reportsABatteryLevelOnceConnected() {
        let connection = launch(.steady)
        connection.findStrap()
        #expect(connection.battery == nil)
        clock.advance(by: .seconds(10))
        #expect(connection.state == .connected)
        #expect(connection.battery != nil)
    }

    @Test func theChargingStrapShowsCharging() {
        let connection = launch(.charging)
        connection.findStrap()
        clock.advance(by: .seconds(30))
        #expect(connection.state == .connected)
        #expect(connection.battery?.isCharging == true)
    }

    @Test func theSteadyStrapIsNotCharging() {
        let connection = launch(.steady)
        connection.findStrap()
        clock.advance(by: .seconds(30))
        #expect(connection.battery?.isCharging == false)
    }
}
