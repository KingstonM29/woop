import Foundation
import Testing
@testable import WoopCore

/// The time limit only matters when a test is failing: waiting for a reading
/// that never comes would otherwise hang.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct StrapConnectionTests {
    let central = FakeCentral()
    let clock = ManualClock()
    let defaults = MemoryDefaults()

    let whoop = Strap(id: UUID(), name: "WHOOP TEST 1")
    let otherWhoop = Strap(id: UUID(), name: "WHOOP TEST 2")
    let chestBelt = Strap(id: UUID(), name: "Chest belt")

    /// Starts the app on this test's storage. Call it again with a new central
    /// to relaunch.
    func launch(on central: FakeCentral? = nil) -> StrapConnection {
        let clock = clock
        return StrapConnection(
            central: central ?? self.central,
            defaults: defaults,
            after: clock.after,
            now: { clock.date }
        )
    }

    /// Launches and goes through a first connection to `whoop`.
    func launchAndConnect() -> StrapConnection {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        central.send(.heartRateReady(whoop.id))
        return connection
    }

    func sendHeartRate(_ beatsPerMinute: UInt8, from strap: Strap? = nil) {
        central.send(.heartRateData((strap ?? whoop).id, Data([0x00, beatsPerMinute])))
    }

    // MARK: Launch

    @Test func leavesBluetoothAloneUntilAskedToFindAStrap() {
        let connection = launch()
        #expect(connection.state == .idle)
        #expect(connection.prompt == nil)
        #expect(connection.rememberedStrap == nil)
        #expect(!central.isActivated)

        connection.findStrap()
        #expect(central.isActivated)
    }

    @Test func reconnectsToTheRememberedStrapAtLaunch() {
        _ = launchAndConnect()

        let relaunched = FakeCentral()
        let connection = launch(on: relaunched)
        #expect(connection.rememberedStrap == whoop)
        #expect(connection.state == .reconnecting)
        #expect(relaunched.isActivated)

        relaunched.send(.radio(.on))
        #expect(relaunched.connectRequests == [whoop.id])
        #expect(!relaunched.isScanning)

        relaunched.send(.heartRateReady(whoop.id))
        #expect(connection.state == .connected)
    }

    @Test func picksUpLinksRestoredByIOS() async {
        _ = launchAndConnect()

        let relaunched = FakeCentral(restoredLinks: [whoop.id, chestBelt.id])
        let connection = launch(on: relaunched)
        let samples = connection.heartRateSamples()
        relaunched.send(.radio(.on))
        #expect(relaunched.links == [whoop.id])

        relaunched.send(.heartRateReady(whoop.id))
        relaunched.send(.heartRateData(whoop.id, Data([0x00, 61])))
        #expect(await samples.first(1).map(\.beatsPerMinute) == [61])
    }

    @Test func tellsScreensWhenTheStateChanges() async {
        let connection = launch()
        await confirmation { changed in
            withObservationTracking {
                _ = connection.state
            } onChange: {
                changed()
            }
            connection.findStrap()
        }
    }

    // MARK: Searching

    @Test func scansOnlyOnceTheRadioIsOn() {
        let connection = launch()
        connection.findStrap()
        #expect(connection.state == .searching)
        #expect(!central.isScanning)

        central.send(.radio(.on))
        #expect(connection.state == .searching)
        #expect(central.isScanning)
    }

    @Test func givesUpFifteenSecondsAfterTheRadioCameOn() {
        let connection = launch()
        connection.findStrap()
        clock.advance(by: .seconds(60))
        #expect(connection.state == .searching)

        central.send(.radio(.on))
        clock.advance(by: .seconds(14))
        #expect(connection.state == .searching)
        #expect(connection.prompt == nil)

        clock.advance(by: .seconds(1))
        #expect(connection.state == .idle)
        #expect(connection.prompt == .notFound)
        #expect(!central.isScanning)
    }

    @Test func tryingAgainSearchesForAnotherFifteenSeconds() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        clock.advance(by: .seconds(15))

        connection.findStrap()
        #expect(connection.state == .searching)
        #expect(connection.prompt == nil)
        #expect(central.isScanning)

        clock.advance(by: .seconds(14))
        #expect(connection.state == .searching)
        clock.advance(by: .seconds(1))
        #expect(connection.prompt == .notFound)
    }

    @Test func connectsToTheOnlyStrapAfterWaitingForOthers() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        // Late enough that the search would end before the wait does.
        clock.advance(by: .seconds(14))
        central.send(.found(chestBelt))
        clock.advance(by: .seconds(1))
        #expect(connection.state == .searching)
        #expect(central.connectRequests.isEmpty)

        clock.advance(by: .seconds(1))
        #expect(connection.state == .connecting)
        #expect(central.connectRequests == [chestBelt.id])
        #expect(!central.isScanning)
    }

    @Test func findsAStrapTheWhoopAppIsUsing() {
        let connection = launch()
        central.strapsInUse = [whoop]
        connection.findStrap()
        central.send(.radio(.on))
        #expect(connection.state == .searching)

        clock.advance(by: .seconds(2))
        #expect(connection.state == .connecting)
        #expect(central.connectRequests == [whoop.id])
    }

    @Test(arguments: ["WHOOP TEST", "whoop test"])
    func prefersAWhoop(name: String) {
        let connection = launch()
        let strap = Strap(id: UUID(), name: name)
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(chestBelt))
        central.send(.found(strap))
        clock.advance(by: .seconds(2))
        #expect(connection.state == .connecting)
        #expect(central.connectRequests == [strap.id])
    }

    @Test func usesTheLatestNameOfAStrap() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(Strap(id: whoop.id, name: "Unnamed")))
        central.send(.found(chestBelt))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        central.send(.heartRateReady(whoop.id))
        #expect(connection.rememberedStrap == whoop)
    }

    @Test func asksWhichWhoopWhenThereAreSeveral() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        central.send(.found(chestBelt))
        central.send(.found(otherWhoop))
        clock.advance(by: .seconds(2))
        #expect(connection.state == .searching)
        #expect(connection.prompt == .choose([whoop, otherWhoop]))
        #expect(!central.isScanning)
        #expect(central.connectRequests.isEmpty)

        connection.choose(chestBelt)
        #expect(connection.prompt == .choose([whoop, otherWhoop]))

        connection.choose(otherWhoop)
        #expect(connection.state == .connecting)
        #expect(connection.prompt == nil)
        #expect(central.connectRequests == [otherWhoop.id])
    }

    @Test func asksWhichStrapWhenNoneIsAWhoop() {
        let connection = launch()
        let armband = Strap(id: UUID(), name: "Armband")
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(chestBelt))
        central.send(.found(armband))
        clock.advance(by: .seconds(2))
        #expect(connection.prompt == .choose([chestBelt, armband]))
    }

    // MARK: First connection

    @Test func remembersAStrapOnlyOnceItSendsHeartRate() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        #expect(connection.state == .connecting)
        #expect(connection.rememberedStrap == nil)
        #expect(launch(on: FakeCentral()).rememberedStrap == nil)

        central.send(.heartRateReady(whoop.id))
        #expect(connection.state == .connected)
        #expect(connection.prompt == nil)
        #expect(connection.rememberedStrap == whoop)
        #expect(launch(on: FakeCentral()).rememberedStrap == whoop)

        clock.advance(by: .seconds(3600))
        #expect(connection.state == .connected)
    }

    @Test func saysSoWhenTheFirstConnectionFails() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        central.send(.disconnected(whoop.id))
        #expect(connection.state == .idle)
        #expect(connection.prompt == .couldNotConnect)
        #expect(connection.rememberedStrap == nil)
    }

    @Test func givesUpOnAFirstConnectionAfterFifteenSeconds() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2 + 14))
        #expect(connection.state == .connecting)
        #expect(central.links == [whoop.id])

        clock.advance(by: .seconds(1))
        #expect(connection.state == .idle)
        #expect(connection.prompt == .couldNotConnect)
        #expect(central.links.isEmpty)
    }

    @Test func saysSoWhenIOSLosesTrackOfAStrapItJustFound() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        central.unknownStraps = [whoop.id]
        clock.advance(by: .seconds(2))
        #expect(connection.prompt == .couldNotConnect)
    }

    @Test func saysSoWhenTheStrapOffersNoHeartRate() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        central.send(.heartRateUnavailable(whoop.id))
        #expect(connection.state == .idle)
        #expect(connection.prompt == .noHeartRate)
        #expect(connection.rememberedStrap == nil)
        #expect(central.links.isEmpty)
    }

    @Test func anotherStrapDoesNotCompleteAFirstConnection() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        central.send(.heartRateReady(chestBelt.id))
        #expect(connection.state == .connecting)
        #expect(connection.rememberedStrap == nil)
    }

    @Test func keepsTheOldStrapUntilANewOneConnects() {
        _ = launchAndConnect()
        let relaunched = FakeCentral()
        let connection = launch(on: relaunched)
        relaunched.send(.radio(.on))

        connection.findStrap()
        #expect(relaunched.links.isEmpty)
        relaunched.send(.found(otherWhoop))
        clock.advance(by: .seconds(2))
        #expect(connection.state == .connecting)
        #expect(connection.rememberedStrap == whoop)

        relaunched.send(.heartRateReady(otherWhoop.id))
        #expect(connection.rememberedStrap == otherWhoop)
        #expect(launch(on: FakeCentral()).rememberedStrap == otherWhoop)
    }

    // MARK: Staying connected

    @Test func findingAStrapDoesNothingWhileConnected() {
        let connection = launchAndConnect()
        connection.findStrap()
        #expect(connection.state == .connected)
        #expect(central.links == [whoop.id])
        #expect(!central.isScanning)
    }

    @Test func asksForTheStrapBackTheMomentItDrops() {
        let connection = launchAndConnect()
        #expect(central.connectRequests.count == 1)

        central.send(.disconnected(whoop.id))
        #expect(connection.state == .reconnecting)
        #expect(connection.prompt == nil)
        #expect(central.connectRequests.count == 2)

        clock.advance(by: .seconds(24 * 3600))
        #expect(connection.state == .reconnecting)
        #expect(central.links == [whoop.id])
        #expect(central.connectRequests.count == 2)

        central.send(.heartRateReady(whoop.id))
        #expect(connection.state == .connected)
    }

    @Test func waitsTwoSecondsBetweenFailedReconnections() {
        let connection = launchAndConnect()
        central.send(.disconnected(whoop.id))
        central.send(.disconnected(whoop.id))
        clock.advance(by: .seconds(1))
        #expect(central.connectRequests.count == 2)

        clock.advance(by: .seconds(1))
        #expect(central.connectRequests.count == 3)
        #expect(connection.state == .reconnecting)
    }

    @Test func retriesEveryThirtySecondsWhileTheStrapOffersNoHeartRate() {
        let connection = launchAndConnect()
        central.send(.heartRateUnavailable(whoop.id))
        for attempt in 1...2 {
            #expect(connection.state == .reconnecting)
            #expect(connection.prompt == .noHeartRate)
            #expect(central.links == [whoop.id])

            clock.advance(by: .seconds(29))
            #expect(central.connectRequests.count == attempt)
            clock.advance(by: .seconds(1))
            #expect(central.connectRequests.count == attempt + 1)
            central.send(.heartRateUnavailable(whoop.id))
        }

        central.send(.heartRateReady(whoop.id))
        #expect(connection.state == .connected)
        #expect(connection.prompt == nil)
    }

    @Test func dropsTheNoHeartRatePromptWhenTheLinkDrops() {
        let connection = launchAndConnect()
        central.send(.heartRateUnavailable(whoop.id))
        central.send(.disconnected(whoop.id))
        #expect(connection.state == .reconnecting)
        #expect(connection.prompt == nil)

        clock.advance(by: .seconds(2))
        #expect(central.connectRequests.count == 2)
    }

    @Test func searchesAgainWhenIOSNoLongerKnowsTheStrap() {
        _ = launchAndConnect()
        let relaunched = FakeCentral()
        relaunched.unknownStraps = [whoop.id]
        let connection = launch(on: relaunched)
        relaunched.send(.radio(.on))
        #expect(connection.state == .searching)
        #expect(relaunched.isScanning)
        #expect(connection.rememberedStrap == whoop)
    }

    @Test func ignoresOtherStraps() async {
        let connection = launchAndConnect()
        let samples = connection.heartRateSamples()
        central.send(.disconnected(chestBelt.id))
        central.send(.heartRateUnavailable(chestBelt.id))
        central.send(.heartRateReady(chestBelt.id))
        sendHeartRate(150, from: chestBelt)
        #expect(connection.state == .connected)
        #expect(connection.prompt == nil)
        #expect(connection.rememberedStrap == whoop)

        sendHeartRate(62)
        #expect(await samples.first(1).map(\.beatsPerMinute) == [62])
    }

    // MARK: Bluetooth going away

    @Test(arguments: [
        (BluetoothRadio.off, StrapState.bluetoothOff),
        (.denied, .permissionDenied),
        (.unknown, .reconnecting),
    ])
    func reconnectsAfterTheRadioWentAway(radio: BluetoothRadio, state: StrapState) {
        let connection = launchAndConnect()
        central.send(.radio(radio))
        #expect(connection.state == state)

        central.send(.radio(.on))
        #expect(connection.state == .reconnecting)
        #expect(central.connectRequests == [whoop.id, whoop.id])
    }

    @Test func staysIdleWhateverTheRadioDoes() {
        let connection = launch()
        connection.findStrap()
        connection.forgetStrap()
        for radio in [BluetoothRadio.on, .off, .denied, .unknown, .on] {
            central.send(.radio(radio))
            #expect(connection.state == .idle)
            #expect(!central.isScanning)
        }
    }

    @Test func searchesAfreshWhenTheRadioReturns() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        central.send(.radio(.off))
        #expect(connection.state == .bluetoothOff)
        clock.advance(by: .seconds(60))
        #expect(connection.state == .bluetoothOff)

        central.send(.radio(.on))
        #expect(central.isScanning)
        clock.advance(by: .seconds(14))
        #expect(connection.state == .searching)
        clock.advance(by: .seconds(1))
        #expect(connection.prompt == .notFound)
    }

    @Test func withdrawsTheChoiceWhenTheRadioGoesAway() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        central.send(.found(otherWhoop))
        clock.advance(by: .seconds(2))
        #expect(connection.prompt == .choose([whoop, otherWhoop]))

        central.send(.radio(.off))
        #expect(connection.prompt == nil)
        central.send(.radio(.on))
        #expect(connection.state == .searching)
        #expect(central.isScanning)
    }

    @Test func resumesAFirstConnectionWhenTheRadioReturns() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        central.send(.radio(.off))
        central.send(.disconnected(whoop.id))
        clock.advance(by: .seconds(60))
        #expect(connection.state == .bluetoothOff)
        #expect(connection.prompt == nil)

        central.send(.radio(.on))
        #expect(connection.state == .connecting)
        #expect(central.connectRequests == [whoop.id, whoop.id])
        clock.advance(by: .seconds(15))
        #expect(connection.prompt == .couldNotConnect)
    }

    // MARK: Forgetting

    @Test func forgettingDisconnectsAndStaysAway() {
        let connection = launchAndConnect()
        connection.forgetStrap()
        #expect(connection.state == .idle)
        #expect(connection.prompt == nil)
        #expect(connection.rememberedStrap == nil)
        #expect(central.links.isEmpty)

        central.send(.disconnected(whoop.id))
        central.send(.heartRateReady(whoop.id))
        clock.advance(by: .seconds(60))
        #expect(connection.state == .idle)
        #expect(central.links.isEmpty)

        let relaunched = FakeCentral()
        #expect(launch(on: relaunched).state == .idle)
        #expect(!relaunched.isActivated)
    }

    @Test func forgettingCancelsAReconnection() {
        let connection = launchAndConnect()
        central.send(.disconnected(whoop.id))
        central.send(.disconnected(whoop.id))
        connection.forgetStrap()
        clock.advance(by: .seconds(60))
        #expect(connection.state == .idle)
        #expect(central.links.isEmpty)
    }

    // MARK: Heart rate

    @Test func stampsEachReadingWithItsArrivalTime() async {
        let connection = launchAndConnect()
        let samples = connection.heartRateSamples()
        sendHeartRate(64)
        let firstArrival = clock.date
        clock.advance(by: .seconds(1))
        sendHeartRate(65)
        #expect(await samples.first(2) == [
            HeartRateSample(time: firstArrival, beatsPerMinute: 64),
            HeartRateSample(time: firstArrival.addingTimeInterval(1), beatsPerMinute: 65),
        ])
    }

    @Test func dropsReadingsThatAreNotAHeartRate() async {
        let connection = launchAndConnect()
        let samples = connection.heartRateSamples()
        sendHeartRate(0)
        central.send(.heartRateData(whoop.id, Data()))
        central.send(.heartRateData(whoop.id, Data([0x01, 70])))
        sendHeartRate(66)
        #expect(await samples.first(1).map(\.beatsPerMinute) == [66])
    }

    @Test func countsReadingsOnlyWhileConnected() async {
        let connection = launchAndConnect()
        let samples = connection.heartRateSamples()
        sendHeartRate(60)
        central.send(.disconnected(whoop.id))
        sendHeartRate(61)
        central.send(.heartRateReady(whoop.id))
        sendHeartRate(62)
        #expect(await samples.first(2).map(\.beatsPerMinute) == [60, 62])
    }

    @Test func givesEverySubscriberEveryReading() async {
        let connection = launchAndConnect()
        let early = connection.heartRateSamples()
        sendHeartRate(70)
        let late = connection.heartRateSamples()
        sendHeartRate(71)
        #expect(await early.first(2).map(\.beatsPerMinute) == [70, 71])
        #expect(await late.first(1).map(\.beatsPerMinute) == [71])
    }

    @Test func aCancelledSubscriberDoesNotAffectOthers() async {
        let connection = launchAndConnect()
        let kept = connection.heartRateSamples()
        let cancelled = Task {
            for await _ in connection.heartRateSamples() {}
        }
        cancelled.cancel()
        await cancelled.value

        sendHeartRate(72)
        #expect(await kept.first(1).map(\.beatsPerMinute) == [72])
    }

    // MARK: Battery

    func sendBattery(_ percent: UInt8, from strap: Strap? = nil) {
        central.send(.batteryData((strap ?? whoop).id, Data([percent])))
    }

    @Test func showsTheBatteryOfTheConnectedStrap() {
        let connection = launchAndConnect()
        #expect(connection.battery == nil)

        sendBattery(72)
        #expect(connection.battery?.percent == 72)

        sendBattery(71)
        #expect(connection.battery?.percent == 71)
    }

    @Test func keepsABatteryLevelThatArrivesBeforeHeartRate() {
        let connection = launch()
        connection.findStrap()
        central.send(.radio(.on))
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        #expect(connection.state == .connecting)

        sendBattery(64)
        #expect(connection.battery == nil)

        central.send(.heartRateReady(whoop.id))
        #expect(connection.battery?.percent == 64)
    }

    @Test func hidesTheBatteryWhenTheStrapDropsOut() {
        let connection = launchAndConnect()
        sendBattery(72)

        central.send(.disconnected(whoop.id))
        #expect(connection.battery == nil)

        // The old level is not shown again: the strap may have been charged
        // or drained while it was away.
        central.send(.heartRateReady(whoop.id))
        #expect(connection.state == .connected)
        #expect(connection.battery == nil)

        sendBattery(90)
        #expect(connection.battery?.percent == 90)
    }

    @Test func hidesTheBatteryWhenBluetoothGoesOff() {
        let connection = launchAndConnect()
        sendBattery(72)

        central.send(.radio(.off))
        #expect(connection.battery == nil)

        central.send(.radio(.on))
        central.send(.heartRateReady(whoop.id))
        #expect(connection.battery == nil)
    }

    @Test func forgettingTheStrapForgetsItsBattery() {
        let connection = launchAndConnect()
        sendBattery(72)

        connection.forgetStrap()
        #expect(connection.battery == nil)

        connection.findStrap()
        central.send(.found(whoop))
        clock.advance(by: .seconds(2))
        central.send(.heartRateReady(whoop.id))
        #expect(connection.battery == nil)
    }

    @Test func ignoresTheBatteryOfAnotherStrap() {
        let connection = launchAndConnect()
        sendBattery(72)
        sendBattery(5, from: otherWhoop)
        #expect(connection.battery?.percent == 72)
    }

    @Test func ignoresABatteryLevelThatIsNotAPercentage() {
        let connection = launchAndConnect()
        sendBattery(72)
        sendBattery(200)
        central.send(.batteryData(whoop.id, Data()))
        #expect(connection.battery?.percent == 72)
    }

    // MARK: Charging

    /// The strap does not say when it is charging, so a rising level stands
    /// in for it.

    @Test func showsChargingOnceTheLevelRises() {
        let connection = launchAndConnect()
        sendBattery(72)
        #expect(connection.battery?.isCharging == false)

        sendBattery(73)
        #expect(connection.battery?.isCharging == true)

        // The strap repeating itself changes nothing.
        sendBattery(73)
        #expect(connection.battery?.isCharging == true)
    }

    @Test func stopsShowingChargingWhenTheLevelDrops() {
        let connection = launchAndConnect()
        sendBattery(72)
        sendBattery(73)
        sendBattery(72)
        #expect(connection.battery?.isCharging == false)
        #expect(connection.battery?.percent == 72)
    }

    @Test func stopsShowingChargingTenMinutesAfterTheLastRise() {
        let connection = launchAndConnect()
        sendBattery(72)
        sendBattery(73)
        clock.advance(by: .seconds(9 * 60))
        #expect(connection.battery?.isCharging == true)

        sendBattery(74)
        clock.advance(by: .seconds(9 * 60))
        #expect(connection.battery?.isCharging == true)

        clock.advance(by: .seconds(60))
        #expect(connection.battery?.isCharging == false)
        #expect(connection.battery?.percent == 74)
    }

    @Test func doesNotCarryChargingAcrossADropOut() {
        let connection = launchAndConnect()
        sendBattery(72)
        sendBattery(73)

        central.send(.disconnected(whoop.id))
        central.send(.heartRateReady(whoop.id))
        // Higher than before the gap, but nothing in this link to compare
        // it with.
        sendBattery(80)
        #expect(connection.battery?.percent == 80)
        #expect(connection.battery?.isCharging == false)

        // The old ten-minute limit went with the old link.
        sendBattery(81)
        clock.advance(by: .seconds(9 * 60))
        #expect(connection.battery?.isCharging == true)
    }
}
