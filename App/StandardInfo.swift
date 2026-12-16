import CoreBluetooth
import SwiftUI

enum Part: String, CaseIterable {
    case left = "Esquerdo", right = "Direito", box = "Estojo"

    init?(description: String) {
        switch description.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "left", "left earbud", "left earbud battery": self = .left
        case "right", "right earbud", "right earbud battery": self = .right
        case "case", "charging case", "charging case battery": self = .box
        default: return nil
        }
    }
}

// Consulta opcional dos serviços SIG. Nunca usa a sessão A002 nem escreve no fone.
@MainActor final class StandardInfo: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    @Published private(set) var device: UUID?
    @Published private(set) var firmware: String?
    @Published private(set) var levels: [Part: Int] = [:]
    @Published private(set) var charging: Set<Part> = []
    @Published private(set) var reading = false
    @Published private(set) var date: Date?
    private var manager: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var deadline: Task<Void, Never>?
    private let battery = CBUUID(string: "180F")
    private let information = CBUUID(string: "180A")
    private let level = CBUUID(string: "2A19")
    private let power = CBUUID(string: "2A1A")
    private let revision = CBUUID(string: "2A26")
    private let descriptionID = CBUUID(string: "2901")
    private var parts: [ObjectIdentifier: Part] = [:]

    func reset() {
        finish()
        device = nil
        date = nil
        firmware = nil
        levels = [:]
        charging = []
        parts = [:]
    }

    func read(_ id: UUID) {
        reset()
        device = id
        reading = true
        manager = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(6)) } catch { return }
            self?.finish()
        }
    }

    private func finish() {
        deadline?.cancel()
        if let peripheral {
            peripheral.delegate = nil
            manager?.cancelPeripheralConnection(peripheral)
        }
        manager?.delegate = nil
        peripheral = nil
        manager = nil
        reading = false
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard manager === central else { return }
        if central.state == .unknown || central.state == .resetting { return }
        guard central.state == .poweredOn, let device,
              let p = central.retrievePeripherals(withIdentifiers: [device]).first else { finish(); return }
        peripheral = p
        p.delegate = self
        central.connect(p)
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        guard central === manager, peripheral === p else { return }
        p.discoverServices([battery, information])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        if manager === central { finish() }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard p === peripheral, error == nil else { return }
        for s in p.services ?? [] {
            if s.uuid == battery { p.discoverCharacteristics([level, power], for: s) }
            if s.uuid == information { p.discoverCharacteristics([revision], for: s) }
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard p === peripheral, error == nil else { return }
        for c in s.characteristics ?? [] where c.properties.contains(.read) {
            if c.uuid == revision { p.readValue(for: c) }
            if c.uuid == level { p.discoverDescriptors(for: c) }
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverDescriptorsFor c: CBCharacteristic, error: Error?) {
        guard p === peripheral, error == nil,
              let d = c.descriptors?.first(where: { $0.uuid == descriptionID }) else { return }
        p.readValue(for: d)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor d: CBDescriptor, error: Error?) {
        guard p === peripheral, error == nil, let text = d.value as? String,
              let part = Part(description: text), let c = d.characteristic, let service = c.service else { return }
        parts[ObjectIdentifier(c)] = part
        p.readValue(for: c)
        if let state = service.characteristics?.first(where: { $0.uuid == power && $0.properties.contains(.read) }) {
            parts[ObjectIdentifier(state)] = part
            p.readValue(for: state)
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard p === peripheral, error == nil, let data = c.value else { return }
        if c.uuid == revision {
            firmware = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            return
        }
        guard let part = parts[ObjectIdentifier(c)], data.count == 1, let byte = data.first else { return }
        if c.uuid == level && byte <= 100 {
            levels[part] = Int(byte)
            date = Date()
        }
        // Battery Power State, bits 4–5 = 11 (charging).
        if c.uuid == power && (byte & 0x30) == 0x30 { charging.insert(part) }
    }
}

struct BatteryPanel: View {
    @ObservedObject var info: StandardInfo
    let device: UUID?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        VStack(spacing: 10) {
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout())
            layout {
                ForEach(Part.allCases, id: \.self) { part in
                    let value = info.levels[part]
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(.secondary.opacity(0.18), lineWidth: 4)
                            if let value {
                                Circle().trim(from: 0, to: CGFloat(value) / 100)
                                    .stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                            }
                            Text(value.map { "\($0)%" } ?? "—").font(.caption.bold().monospacedDigit())
                            if info.charging.contains(part) {
                                Image(systemName: "bolt.fill").foregroundStyle(.tint)
                                    .symbolEffect(.pulse, isActive: !reduce && info.reading).offset(y: -27)
                                    .accessibilityLabel("Carregando na última leitura")
                            }
                        }.frame(width: type.isAccessibilitySize ? 116 : 58, height: type.isAccessibilitySize ? 116 : 58)
                        Text(part.rawValue).font(.caption)
                    }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }
            if let date = info.date { Text("Leitura às \(date, style: .time)").font(.caption) }
            if device != nil {
                Button {
                    if let device { info.read(device) }
                } label: {
                    Label(info.reading ? "Consultando…" : "Consultar bateria", systemImage: "arrow.clockwise")
                        .font(.footnote.bold()).frame(minHeight: 44)
                }.disabled(info.reading)
            }
            if info.device != nil && !info.reading && info.levels.isEmpty {
                Text("Sem leitura individual de bateria.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
