import CoreBluetooth
import Foundation

/// The phone's real Bluetooth. It passes requests and reports along and leaves
/// every decision to `StrapConnection`.
@MainActor
final class CoreBluetoothCentral: NSObject, BluetoothCentral {
    var onEvent: ((BluetoothEvent) -> Void)?

    private var manager: CBCentralManager?

    /// Every strap seen so far. iOS cancels a pending connection once nobody
    /// holds on to its peripheral.
    private var peripherals: [UUID: CBPeripheral] = [:]

    private let heartRateService = CBUUID(string: StrapUUIDs.heartRateService)
    private let heartRateMeasurement = CBUUID(string: StrapUUIDs.heartRateMeasurement)
    private let batteryService = CBUUID(string: StrapUUIDs.batteryService)
    private let batteryLevel = CBUUID(string: StrapUUIDs.batteryLevel)

    /// The only services the app looks at.
    private var services: [CBUUID] { [heartRateService, batteryService] }

    func activate() {
        guard manager == nil else { return }
        // The identifier lets iOS relaunch the app in the background for
        // strap events and hand its links back.
        manager = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionRestoreIdentifierKey: "strap"]
        )
    }

    func startScan() {
        guard let manager else { return }
        // iOS reports each strap once per scan, so a fresh look needs a new one.
        manager.stopScan()
        manager.scanForPeripherals(withServices: [heartRateService])
        // A strap already linked by the WHOOP app may not be advertising.
        for peripheral in manager.retrieveConnectedPeripherals(withServices: [heartRateService]) {
            found(peripheral, name: peripheral.name)
        }
    }

    func stopScan() {
        manager?.stopScan()
    }

    func connect(to id: UUID) -> Bool {
        guard let manager,
              let peripheral = peripherals[id] ?? manager.retrievePeripherals(withIdentifiers: [id]).first
        else { return false }
        hold(peripheral)
        if peripheral.state == .connected {
            peripheral.discoverServices(services)
        } else {
            manager.connect(peripheral)
        }
        return true
    }

    func disconnectAll(except id: UUID?) {
        for peripheral in peripherals.values where peripheral.identifier != id && peripheral.state != .disconnected {
            manager?.cancelPeripheralConnection(peripheral)
        }
    }

    private func hold(_ peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripherals[peripheral.identifier] = peripheral
    }

    private func found(_ peripheral: CBPeripheral, name: String?) {
        hold(peripheral)
        onEvent?(.found(Strap(id: peripheral.identifier, name: name ?? "Unnamed strap")))
    }
}

extension CoreBluetoothCentral: @preconcurrency CBCentralManagerDelegate {
    /// Arrives before the radio is reported on, when iOS does not accept
    /// commands yet, so this only holds on to what iOS hands back.
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        restored.forEach(hold)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let radio: BluetoothRadio = switch central.state {
        case .poweredOn: .on
        case .poweredOff, .unsupported: .off
        case .unauthorized: .denied
        case .resetting, .unknown: .unknown
        @unknown default: .unknown
        }
        // iOS invalidates peripherals when Bluetooth resets. `connect(to:)`
        // asks for them again.
        if radio != .on { peripherals = [:] }
        onEvent?(.radio(radio))
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        found(peripheral, name: advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices(services)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
        onEvent?(.disconnected(peripheral.identifier))
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?) {
        onEvent?(.disconnected(peripheral.identifier))
    }
}

extension CoreBluetoothCentral: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == heartRateService }) else {
            onEvent?(.heartRateUnavailable(peripheral.identifier))
            return
        }
        peripheral.discoverCharacteristics([heartRateMeasurement], for: service)
        // The battery is a nicety: a strap without one still gives heart rate.
        if let battery = peripheral.services?.first(where: { $0.uuid == batteryService }) {
            peripheral.discoverCharacteristics([batteryLevel], for: battery)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        if service.uuid == batteryService {
            guard error == nil,
                  let level = service.characteristics?.first(where: { $0.uuid == batteryLevel })
            else { return }
            peripheral.readValue(for: level)
            if level.properties.contains(.notify) { peripheral.setNotifyValue(true, for: level) }
            return
        }
        guard error == nil,
              let characteristic = service.characteristics?.first(where: { $0.uuid == heartRateMeasurement })
        else {
            onEvent?(.heartRateUnavailable(peripheral.identifier))
            return
        }
        // A restored link can arrive already subscribed, and then iOS has no
        // change to report.
        if characteristic.isNotifying {
            onEvent?(.heartRateReady(peripheral.identifier))
        } else {
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: (any Error)?
    ) {
        guard characteristic.uuid == heartRateMeasurement else { return }
        let isReady = error == nil && characteristic.isNotifying
        onEvent?(isReady ? .heartRateReady(peripheral.identifier) : .heartRateUnavailable(peripheral.identifier))
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
        guard error == nil, let value = characteristic.value else { return }
        switch characteristic.uuid {
        case heartRateMeasurement: onEvent?(.heartRateData(peripheral.identifier, value))
        case batteryLevel: onEvent?(.batteryData(peripheral.identifier, value))
        default: break
        }
    }

    /// The strap withdrew or replaced its heart rate service. Looking again
    /// reports which.
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard invalidatedServices.contains(where: { $0.uuid == heartRateService }) else { return }
        peripheral.discoverServices(services)
    }
}
