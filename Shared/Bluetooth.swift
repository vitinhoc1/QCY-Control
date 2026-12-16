import Foundation
import CoreBluetooth
import OSLog
#if !QCY_WIDGET
import UIKit
#endif

enum NoiseMode: String, CaseIterable, Identifiable {
    case transparency, anc, normal
    var id: String { rawValue }
    var title: String { switch self { case .transparency: return "Transparência"; case .anc: return "ANC"; case .normal: return "Normal" } }
    var packet: Data {
        let bytes: [UInt8]
        switch self {
        case .transparency: bytes = [0xFE,0xDC,0xBA,0xC0,0xFF,0,6,0x30,0x17,3,3,1,4,0xEF]
        case .anc: bytes = [0xFE,0xDC,0xBA,0xC0,0xFF,0,6,0x31,0x17,3,1,5,0,0xEF]
        case .normal: bytes = [0xFE,0xDC,0xBA,0xC0,0xFF,0,6,0x32,0x17,3,2,0,0,0xEF]
        }
        return Data(bytes)
    }
}
struct BLEError: LocalizedError { let message: String; var errorDescription: String? { message } }

@MainActor final class Bluetooth: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = Bluetooth()
    private let log = Logger(subsystem: "com.vitinhoc1.qcycontrol", category: "BLE")
    private let service = CBUUID(string: "A002")
    private let characteristic = CBUUID(string: "0001")
    private let deviceKey = "N65.peripheral"
    private var savedID: UUID? {
        UserDefaults.standard.string(forKey: deviceKey).flatMap { UUID(uuidString: $0) }
    }

    private enum Phase { case idle, starting, scanning, connecting, services, characteristics, ready, writing }
    private var phase = Phase.idle
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var target: CBCharacteristic?
    private var packet = Data()
    private var pending: CheckedContinuation<Void, Error>?
    private var timeout: Task<Void, Never>?
    private var reconnectDeadline: Task<Void, Never>?
    private var requestID: UUID?

    func prepare() {
        guard central == nil else { return }
        var options: [String: Any] = [CBCentralManagerOptionShowPowerAlertKey: false]
        #if !QCY_WIDGET
        options[CBCentralManagerOptionRestoreIdentifierKey] = "com.vitinhoc1.qcycontrol.central"
        #endif
        central = CBCentralManager(delegate: self, queue: .main, options: options)
    }

    func send(_ mode: NoiseMode) async throws {
        guard pending == nil else { throw BLEError(message: "Outro comando em andamento.") }
        try Task.checkCancellation()
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                requestID = id
                pending = continuation
                packet = mode.packet
                phase = .starting
                timeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(9)) } catch { return }
                    guard self?.requestID == id else { return }
                    self?.finish(BLEError(message: "Tempo esgotado. Verifique a conexão do N65."))
                }
                prepare()
                if let central { centralManagerDidUpdateState(central) }
            }
        } onCancel: {
            Task { @MainActor in
                if self.requestID == id { self.finish(CancellationError()) }
            }
        }
    }

    private func finish(_ error: Error? = nil) {
        guard let continuation = pending else { return }
        pending = nil
        requestID = nil
        phase = .idle
        timeout?.cancel()
        reconnectDeadline?.cancel()
        reconnectDeadline = nil
        if central?.isScanning == true { central?.stopScan() }
        if let error {
            log.error("Falha BLE: \(error.localizedDescription, privacy: .public)")
            if let p = peripheral, central?.state == .poweredOn {
                central?.cancelPeripheralConnection(p)
            }
            peripheral = nil
            target = nil
            continuation.resume(throwing: error)
        } else {
            continuation.resume()
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let devices = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        peripheral = devices.first { $0.identifier == savedID } ?? devices.first
        peripheral?.delegate = self
        // A restauração recupera a conexão, nunca repete o último comando.
        log.info("Restauração BLE: \(devices.count) periférico(s)")
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        log.debug("Estado da central: \(central.state.rawValue)")
        switch central.state {
        case .poweredOn:
            if phase == .idle, central.isScanning { central.stopScan() }
            guard phase == .starting else { return }
            if let p = peripheral, p.state == .connected {
                discover(p)
                return
            }
            let connected = central.retrieveConnectedPeripherals(withServices: [service])
            if let p = connected.first(where: { $0.identifier == savedID }) ??
                connected.first(where: { $0.name?.lowercased().contains("n65") == true }) {
                connect(p, central)
            } else if let id = savedID, let p = central.retrievePeripherals(withIdentifiers: [id]).first {
                connect(p, central)
                // Um UUID antigo não deve consumir todo o prazo do intent.
                reconnectDeadline = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                    guard let self, self.phase == .connecting, self.peripheral === p else { return }
                    self.peripheral = nil
                    self.reconnectDeadline = nil
                    central.cancelPeripheralConnection(p)
                    self.scan(central)
                }
            } else {
                scan(central)
            }
        case .unknown, .resetting:
            if phase != .starting { finish(BLEError(message: "Bluetooth reiniciando.")) }
        default:
            peripheral = nil
            target = nil
            finish(BLEError(message: "Bluetooth indisponível ou sem permissão."))
        }
    }

    private func scan(_ central: CBCentralManager) {
        phase = .scanning
        var services: [CBUUID]? = [service]
        #if !QCY_WIDGET
        // Alguns N65 anunciam apenas o nome. A busca ampla exige primeiro plano.
        if UIApplication.shared.applicationState == .active { services = nil }
        #endif
        central.scanForPeripherals(withServices: services)
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard phase == .scanning else { return }
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? p.name ?? ""
        if p.identifier == savedID || name.lowercased().contains("n65-app") {
            connect(p, central)
        }
    }

    private func connect(_ p: CBPeripheral, _ central: CBCentralManager) {
        if central.isScanning { central.stopScan() }
        phase = .connecting
        target = nil
        peripheral = p
        p.delegate = self
        central.connect(p)
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        guard peripheral === p, phase == .connecting else { return }
        reconnectDeadline?.cancel()
        reconnectDeadline = nil
        discover(p)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard peripheral === p, phase == .connecting else { return }
        log.error("Conexão falhou: \(error?.localizedDescription ?? "N65", privacy: .public)")
        if reconnectDeadline != nil {
            reconnectDeadline?.cancel()
            reconnectDeadline = nil
            peripheral = nil
            scan(central)
        } else {
            finish(error ?? BLEError(message: "Falha na conexão."))
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        guard peripheral === p else { return }
        log.info("Desconexão: \(error?.localizedDescription ?? "N65", privacy: .public)")
        peripheral = nil
        target = nil
        finish(error ?? BLEError(message: "O fone desconectou. Reconecte e tente novamente."))
    }

    private func discover(_ p: CBPeripheral) {
        if let target {
            write(target, to: p)
        } else if let s = p.services?.first(where: { $0.uuid == service }) {
            discoverCharacteristic(s, on: p)
        } else {
            phase = .services
            p.discoverServices([service])
        }
    }

    func peripheral(_ p: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard peripheral === p, invalidatedServices.contains(where: { $0.uuid == service }) else { return }
        target = nil
        finish(BLEError(message: "Serviço A002 alterado. Tente novamente."))
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === p, phase == .services else { return }
        if let error { finish(error); return }
        guard let s = p.services?.first(where: { $0.uuid == service }) else {
            finish(BLEError(message: "Serviço A002 ausente.")); return
        }
        discoverCharacteristic(s, on: p)
    }

    private func discoverCharacteristic(_ s: CBService, on p: CBPeripheral) {
        if let c = s.characteristics?.first(where: { $0.uuid == characteristic }) {
            write(c, to: p)
        } else {
            phase = .characteristics
            p.discoverCharacteristics([characteristic], for: s)
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard peripheral === p, phase == .characteristics, s.uuid == service else { return }
        if let error { finish(error); return }
        guard let c = s.characteristics?.first(where: { $0.uuid == characteristic }) else {
            finish(BLEError(message: "Característica 0001 ausente.")); return
        }
        write(c, to: p)
    }

    private func write(_ c: CBCharacteristic, to p: CBPeripheral) {
        target = c
        UserDefaults.standard.set(p.identifier.uuidString, forKey: deviceKey)
        if !c.isNotifying && !c.properties.intersection([.notify, .indicate]).isEmpty {
            p.setNotifyValue(true, for: c)
        }
        if c.properties.contains(.write) {
            phase = .writing
            p.writeValue(packet, for: c, type: .withResponse)
        } else if c.properties.contains(.writeWithoutResponse) {
            phase = .ready
            peripheralIsReady(toSendWriteWithoutResponse: p)
        } else {
            finish(BLEError(message: "Escrita indisponível."))
        }
    }

    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) {
        guard peripheral === p, phase == .ready, let target, p.canSendWriteWithoutResponse else { return }
        p.writeValue(packet, for: target, type: .withoutResponse)
        log.info("Escrita local sem confirmação GATT")
        finish()
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard peripheral === p, phase == .writing, c === target else { return }
        if error == nil { log.info("Escrita confirmada por GATT") }
        finish(error)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        if let error { log.error("Assinatura BLE: \(error.localizedDescription, privacy: .public)") }
        else { log.debug("Notificações ativas: \(c.isNotifying)") }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        if let error { log.error("Notificação BLE: \(error.localizedDescription, privacy: .public)") }
        else { log.debug("Notificação \(c.uuid.uuidString, privacy: .public): \(c.value?.count ?? 0) bytes") }
    }
}

#if !QCY_WIDGET
// Somente leitura para a interface. Não inicia buscas nem troca o delegate.
extension Bluetooth {
    var dashboard: LinkSnapshot {
        guard let central else { return LinkSnapshot() }
        var result = LinkSnapshot()
        result.radio = central.state
        result.scanning = central.isScanning
        result.savedID = savedID
        guard central.state == .poweredOn else { return result }
        let local = peripheral?.state == .connected
        let device = local ? peripheral : central.retrieveConnectedPeripherals(withServices: [service])
            .first { $0.identifier == savedID || $0.name?.lowercased().contains("n65") == true }
        result.connected = device != nil
        result.connecting = peripheral?.state == .connecting
        result.local = local
        result.name = device?.name
        result.deviceID = device?.identifier
        result.notifying = local ? target?.isNotifying : nil
        return result
    }
}
#endif
