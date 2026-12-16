import CoreBluetooth
import SwiftUI

struct LinkSnapshot {
    var radio: CBManagerState = .unknown
    var connected = false
    var connecting = false
    var local = false
    var scanning = false
    var notifying: Bool?
    var name: String?
    var savedID: UUID?

    var label: String {
        switch radio {
        case .unauthorized: return "Sem permissão"
        case .poweredOff: return "Bluetooth desligado"
        case .unsupported: return "Bluetooth indisponível"
        case .poweredOn:
            if connected { return "Conectado" }
            if connecting { return "Conectando…" }
            if scanning { return "Buscando N65…" }
            return "Sem conexão BLE"
        default: return "Verificando…"
        }
    }
}

enum Appearance: String, CaseIterable {
    case system = "Sistema", light = "Claro", dark = "Escuro"
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension View {
    @ViewBuilder
    func panel(_ radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.thinMaterial, in: shape)
                .overlay(shape.stroke(.primary.opacity(0.09)))
        }
        #else
        background(.thinMaterial, in: shape)
            .overlay(shape.stroke(.primary.opacity(0.09)))
        #endif
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scene
    @Environment(\.colorScheme) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("appearance") private var appearance = Appearance.system
    @AppStorage("haptics") private var haptics = true
    @State private var link = LinkSnapshot()
    @State private var request: NoiseMode?
    @State private var busy = false
    @State private var failure: String?
    @State private var taps = 0
    @Namespace private var selection

    private var dark: Bool { colors == .dark }
    private var accent: Color { dark ? Color(red: 0.54, green: 0.83, blue: 1) : Color(red: 0.04, green: 0.33, blue: 0.72) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    artwork
                    VStack(spacing: 12) {
                        Text("Controle de ruído").font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        selector
                        status
                    }
                    NavigationLink {
                        Diagnostics(link: link, request: request, failure: failure, busy: busy)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "waveform.path.ecg").foregroundStyle(accent)
                            Text("Diagnóstico Bluetooth").font(.subheadline.weight(.medium))
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                        }
                        .padding(18).panel(22)
                    }.buttonStyle(.plain)
                }
                .frame(maxWidth: 520)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background {
                ZStack {
                    Color(uiColor: .systemGroupedBackground)
                    RadialGradient(colors: [accent.opacity(dark ? 0.34 : 0.18), .clear],
                                   center: UnitPoint(x: 0.5, y: 0.34), startRadius: 0, endRadius: 340)
                }.ignoresSafeArea()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("QCY Control").font(.headline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        Preferences(appearance: $appearance, haptics: $haptics)
                    } label: {
                        Label("Configurações", systemImage: "gearshape")
                    }
                }
            }
        }
        .preferredColorScheme(appearance.scheme)
        .task(id: scene) {
            guard scene == .active else { return }
            Bluetooth.shared.prepare()
            while !Task.isCancelled {
                link = Bluetooth.shared.dashboard
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
    }

    private var header: some View {
        VStack(spacing: 10) {
            Text("MeloBuds N65").font(.largeTitle.bold()).multilineTextAlignment(.center)
            HStack(spacing: 7) {
                Circle().fill(link.connected ? Color.green : Color.secondary).frame(width: 8, height: 8)
                Text(link.label).font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14).padding(.vertical, 7).panel(24)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Bluetooth LE, \(link.label)")
        }
    }

    private var artwork: some View {
        ZStack {
            ForEach(0..<3) { index in
                Ellipse().stroke(accent.opacity(0.21 - Double(index) * 0.05), lineWidth: 1)
                    .scaleEffect(0.81 + CGFloat(index) * 0.16)
                    .rotationEffect(.degrees(-13))
            }
            Image("MeloBuds").resizable().scaledToFit()
                .shadow(color: .black.opacity(dark ? 0.48 : 0.2), radius: 18, y: 14)
                .scaleEffect(busy && !reduceMotion ? 0.94 : 1)
                .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: busy)
        }
        .aspectRatio(1.55, contentMode: .fit).frame(maxWidth: 324)
        .padding(.vertical, 14).accessibilityHidden(true)
    }

    private var selector: some View {
        HStack(spacing: 4) {
            ForEach(NoiseMode.allCases) { mode in
                let selected = request == mode && failure == nil
                Button {
                    send(mode)
                } label: {
                    VStack(spacing: 10) {
                        if busy && selected {
                            ProgressView().frame(height: 28)
                        } else {
                            Image(systemName: mode.symbol).font(.system(size: 24, weight: .medium)).frame(height: 28)
                        }
                        Text(mode.title).font(.footnote.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.68)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .foregroundStyle(selected ? accent : Color.primary)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 21, style: .continuous)
                                .fill(accent.opacity(0.18))
                                .overlay(RoundedRectangle(cornerRadius: 21).stroke(accent.opacity(0.48)))
                                .matchedGeometryEffect(id: "request", in: selection)
                        }
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.title)
                .accessibilityValue(selected ? "Solicitado" : "")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .disabled(busy).padding(6).panel(27)
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: request)
    }

    private var status: some View {
        VStack(spacing: 7) {
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            } else if let request {
                Label(busy ? "Enviando \(request.title)…" : "Solicitado neste app · \(request.title)",
                      systemImage: "paperplane.fill").foregroundStyle(accent)
            } else {
                Text("Escolha um modo de áudio.")
            }
            Text("Modo no fone · Sem confirmação").foregroundStyle(.secondary)
        }
        .font(.footnote).multilineTextAlignment(.center)
        .frame(minHeight: 48).accessibilityElement(children: .combine)
    }

    private func send(_ mode: NoiseMode) {
        guard !busy else { return }
        busy = true
        request = mode
        failure = nil
        if haptics { taps += 1 }
        Task { @MainActor in
            defer {
                busy = false
                link = Bluetooth.shared.dashboard
            }
            do { try await Bluetooth.shared.send(mode) }
            catch { failure = error.localizedDescription }
        }
    }
}

private extension NoiseMode {
    var symbol: String {
        switch self {
        case .transparency: return "ear"
        case .anc: return "waveform.circle.fill"
        case .normal: return "headphones"
        }
    }
}
