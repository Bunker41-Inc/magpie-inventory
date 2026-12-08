@preconcurrency import CoreBluetooth
import Foundation
import OSLog

/// A Phomemo M110 (or M120, M220) over Bluetooth LE (ADR-063). Finds the printer the first time (the person picks it
/// from the ones nearby), remembers it, reconnects to it for each label, and delivers bytes to its write
/// characteristic with the flow control Bluetooth asks for. It knows nothing about labels: the page builds the bytes.
@MainActor
final class BluetoothLabelPrinter: NSObject, PrinterLink {
    static let shared = BluetoothLabelPrinter()

    nonisolated static let service = CBUUID(string: "FF00")
    nonisolated static let writeCharacteristic = CBUUID(string: "FF02")
    private static let savedKey = "labelPrinter.peripheral"
    private static let log = Logger(subsystem: "com.simpleworks.beans", category: "label-printer")

    struct Candidate: Equatable { let id: UUID; let name: String }

    /// Asks the person which printer to use (`LabelPrinterComponent` shows the choices); nil when they cancel.
    var choose: (([Candidate]) async -> UUID?)?

    private let defaults: UserDefaults
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var characteristic: CBCharacteristic?
    private var discovered: [UUID: (peripheral: CBPeripheral, name: String, advertisesService: Bool)] = [:]

    private var stateWaiters: [CheckedContinuation<Void, Never>] = []
    private var connecting: CheckedContinuation<Void, Error>?
    private var discovering: CheckedContinuation<CBCharacteristic, Error>?
    private var writing: CheckedContinuation<Void, Error>?
    private var readyForMore: CheckedContinuation<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
    }

    // MARK: Printing

    /// Prints one label's writes, connecting (and choosing a printer) first when needed.
    func print(_ writes: [PrinterWrite]) async throws {
        try await connect()
        do {
            try await LabelPrintJob.run(writes, on: self)
        } catch {
            if case LabelPrinterError.lostConnection = error { characteristic = nil }
            throw error
        }
    }

    /// Chooses again next time.
    func forget() {
        defaults.removeObject(forKey: Self.savedKey)
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        characteristic = nil
    }

    var maximumWriteLength: Int {
        guard let peripheral else { return 20 }
        let type: CBCharacteristicWriteType = withoutResponse ? .withoutResponse : .withResponse
        return peripheral.maximumWriteValueLength(for: type)
    }

    func write(_ data: Data) async throws {
        guard let peripheral, peripheral.state == .connected, let characteristic else { throw LabelPrinterError.lostConnection }
        if withoutResponse {
            while !peripheral.canSendWriteWithoutResponse {
                await withCheckedContinuation { readyForMore = $0 }
                guard peripheral.state == .connected else { throw LabelPrinterError.lostConnection }
            }
            peripheral.writeValue(data, for: characteristic, type: .withoutResponse)
        } else {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                writing = continuation
                peripheral.writeValue(data, for: characteristic, type: .withResponse)
            }
        }
    }

    private var withoutResponse: Bool { characteristic?.properties.contains(.writeWithoutResponse) ?? false }

    // MARK: Connecting

    private func connect() async throws {
        try await poweredOn()
        if let peripheral, peripheral.state == .connected, characteristic != nil { return }
        let target: CBPeripheral
        if let saved = savedPeripheral() { target = saved } else { target = try await chosenPeripheral() }
        peripheral = target
        target.delegate = self
        try await withTimeout(.seconds(10), error: .couldNotConnect) { [weak self] in
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                self?.connecting = continuation
                self?.central?.connect(target)
            }
        }
        characteristic = try await withTimeout(.seconds(10), error: .notALabelPrinter) { [weak self] in
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CBCharacteristic, Error>) in
                self?.discovering = continuation
                target.discoverServices([Self.service])
            }
        }
        defaults.set(target.identifier.uuidString, forKey: Self.savedKey)
    }

    private func poweredOn() async throws {
        if central == nil { central = CBCentralManager(delegate: self, queue: nil) }
        while let state = central?.state, state == .unknown || state == .resetting {
            await withCheckedContinuation { stateWaiters.append($0) }
        }
        switch central?.state {
        case .poweredOn: return
        case .unauthorized: throw LabelPrinterError.bluetoothDenied
        case .unsupported: throw LabelPrinterError.bluetoothUnsupported
        default: throw LabelPrinterError.bluetoothOff
        }
    }

    private func savedPeripheral() -> CBPeripheral? {
        guard let id = defaults.string(forKey: Self.savedKey).flatMap(UUID.init(uuidString:)) else { return nil }
        return central?.retrievePeripherals(withIdentifiers: [id]).first
    }

    /// Looks around for a few seconds and asks which printer to use: Phomemo printers first, then anything else
    /// with a name (some don't say what they are until connected).
    private func chosenPeripheral() async throws -> CBPeripheral {
        discovered = [:]
        central?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        try await Task.sleep(for: .seconds(4))
        central?.stopScan()
        let candidates = discovered.values
            .sorted { lhs, rhs in
                let l = (Self.looksLikePrinter(lhs.name) || lhs.advertisesService, lhs.name), r = (Self.looksLikePrinter(rhs.name) || rhs.advertisesService, rhs.name)
                return l.0 != r.0 ? l.0 : l.1 < r.1
            }
            .map { Candidate(id: $0.peripheral.identifier, name: $0.name) }
        guard !candidates.isEmpty else { throw LabelPrinterError.noPrinterFound }
        guard let chosen = await choose?(candidates), let entry = discovered[chosen] else { throw LabelPrinterError.cancelled }
        return entry.peripheral
    }

    static func looksLikePrinter(_ name: String) -> Bool {
        let upper = name.uppercased()
        return [ "M110", "M120", "M220", "M221", "PHOMEMO" ].contains { upper.contains($0) }
    }

    private func withTimeout<T: Sendable>(_ limit: Duration, error: LabelPrinterError, _ work: @escaping @MainActor () async throws -> T) async throws -> T {
        let timer = Task { [weak self] in
            try await Task.sleep(for: limit)
            self?.fail(error)
        }
        defer { timer.cancel() }
        return try await work()
    }

    /// Ends whatever is waiting with an error: a timeout, or the printer going away.
    private func fail(_ error: LabelPrinterError) {
        connecting?.resume(throwing: error); connecting = nil
        discovering?.resume(throwing: error); discovering = nil
        writing?.resume(throwing: error); writing = nil
        readyForMore?.resume(); readyForMore = nil
        if error == .couldNotConnect || error == .notALabelPrinter, let peripheral { central?.cancelPeripheralConnection(peripheral) }
    }
}

// CoreBluetooth calls back on the main queue (the manager was made with `queue: nil`).
extension BluetoothLabelPrinter: CBCentralManagerDelegate, CBPeripheralDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            let waiters = stateWaiters
            stateWaiters = []
            waiters.forEach { $0.resume() }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let advertisesService = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).contains(Self.service)
        MainActor.assumeIsolated {
            guard let name, !name.isEmpty else { return }
            discovered[peripheral.identifier] = (peripheral, name, advertisesService)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated { connecting?.resume(); connecting = nil }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated { connecting?.resume(throwing: LabelPrinterError.couldNotConnect); connecting = nil }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            characteristic = nil
            fail(.lostConnection)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
                discovering?.resume(throwing: LabelPrinterError.notALabelPrinter); discovering = nil
                return
            }
            peripheral.discoverCharacteristics([Self.writeCharacteristic], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            if let found = service.characteristics?.first(where: { $0.uuid == Self.writeCharacteristic }) {
                discovering?.resume(returning: found)
            } else {
                discovering?.resume(throwing: LabelPrinterError.notALabelPrinter)
            }
            discovering = nil
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            if let error { Self.log.error("Label printer write failed: \(error.localizedDescription)") }
            if error != nil { writing?.resume(throwing: LabelPrinterError.lostConnection) } else { writing?.resume() }
            writing = nil
        }
    }

    nonisolated func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        MainActor.assumeIsolated { readyForMore?.resume(); readyForMore = nil }
    }
}
