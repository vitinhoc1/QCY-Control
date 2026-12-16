import Foundation
import CoreBluetooth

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
    private let service = CBUUID(string: "A002")
    private let characteristic = CBUUID(string: "0001")
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var pending: CheckedContinuation<Void, Error>?
    private var waitingForWrite: CBCharacteristic?
    private var packet = Data()
    private var timeout: Task<Void, Never>?
    func send(_ mode: NoiseMode) async throws {
        guard pending == nil else { throw BLEError(message: "Outro comando em andamento.") }
        try await withCheckedThrowingContinuation { continuation in
            pending = continuation; packet = mode.packet
            timeout = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled else { return }
                self?.finish(BLEError(message: "Não foi possível enviar o comando em 15 segundos. Tente novamente."))
            }
            if let central { centralManagerDidUpdateState(central) }
            else { central = CBCentralManager(delegate: self, queue: .main) }
        }
    }
    private func finish(_ error: Error? = nil) {
        guard let continuation = pending else { return }
        waitingForWrite = nil
        pending = nil; timeout?.cancel(); central?.stopScan()
        if let error { if let peripheral { central?.cancelPeripheralConnection(peripheral) }; self.peripheral = nil; continuation.resume(throwing: error) }
        else { continuation.resume() }
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard pending != nil else { return }
        switch central.state {
        case .poweredOn:
            if let p = peripheral, p.state == .connected { p.discoverServices([service]); return }
            peripheral = nil
            if let p = central.retrieveConnectedPeripherals(withServices: [service]).first(where: { $0.name?.lowercased().contains("n65") == true }) { connect(p, central); return }
            central.scanForPeripherals(withServices: nil)
        case .unknown, .resetting: break
        default: finish(BLEError(message: "Bluetooth indisponível ou sem permissão."))
        }
    }
    private func connect(_ p: CBPeripheral, _ c: CBCentralManager) { c.stopScan(); peripheral = p; p.delegate = self; if p.state == .connected { p.discoverServices([service]) } else { c.connect(p) } }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard pending != nil, self.peripheral == nil else { return }
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? "").lowercased()
        if name.contains("n65-app") { connect(peripheral, central) }
    }
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard pending != nil, peripheral === self.peripheral else { return }
        peripheral.discoverServices([service])
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        finish(error ?? BLEError(message: "Falha na conexão."))
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral else { return }
        self.peripheral = nil
        finish(error ?? BLEError(message: "O fone desconectou. Reconecte e tente novamente."))
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard pending != nil, peripheral === self.peripheral else { return }
        if let error { finish(error); return }
        guard let s = peripheral.services?.first(where: { $0.uuid == service }) else { finish(BLEError(message: "Serviço A002 ausente.")); return }
        peripheral.discoverCharacteristics([characteristic], for: s)
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard pending != nil, peripheral === self.peripheral else { return }
        if let error { finish(error); return }
        guard let c = service.characteristics?.first(where: { $0.uuid == characteristic }) else { finish(BLEError(message: "Característica 0001 ausente.")); return }
        if c.properties.contains(.writeWithoutResponse),
           peripheral.canSendWriteWithoutResponse || !c.properties.contains(.write) {
            waitingForWrite = c
            sendWhenReady(peripheral)
        } else if c.properties.contains(.write) {
            peripheral.writeValue(packet, for: c, type: .withResponse)
        } else {
            finish(BLEError(message: "Escrita indisponível."))
        }
    }
    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        sendWhenReady(peripheral)
    }
    private func sendWhenReady(_ peripheral: CBPeripheral) {
        guard pending != nil, peripheral === self.peripheral,
              let target = waitingForWrite, peripheral.canSendWriteWithoutResponse else { return }
        waitingForWrite = nil
        peripheral.writeValue(packet, for: target, type: .withoutResponse)
        finish()
    }
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === self.peripheral, characteristic.uuid == self.characteristic else { return }
        finish(error)
    }
}
