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
    var deviceID: UUID?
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
    @Environment(\.dynamicTypeSize) private var type
    @State private var tab = Page.home
    @StateObject private var info = StandardInfo()
    @StateObject private var sound = SoundPlayer()
    @State private var diagnostics = false
    private var accent: Color { .emerald }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        Text(tab == .home ? "MeloBuds N65" : tab.rawValue)
                            .font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button { diagnostics = true } label: {
                            Image(systemName: "waveform.path.ecg").frame(width: 44, height: 44).panel(22)
                        }.accessibilityLabel("Diagnóstico Bluetooth")
                    }
                    switch tab {
                    case .home: home
                    case .audio:
                        AudioPage(player: sound)
                        noisePanel
                        Notice("Intensidade de ANC e transparência", "O controle contínuo depende de comandos ainda não validados para o N65.")
                    case .gestures:
                        GesturePage(send: send, busy: busy)
                        status
                    case .settings:
                        Preferences(appearance: $appearance, haptics: $haptics,
                                    link: link, info: info, diagnostics: $diagnostics)
                    }
                }
                .frame(maxWidth: 540).padding(.horizontal, 18).padding(.vertical, 14)
                .frame(maxWidth: .infinity)
            }
            .id(tab)
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom) {
                Dock(tab: $tab, haptics: haptics).padding(.horizontal, 14).padding(.vertical, 6)
            }
            .background {
                ZStack {
                    Color(uiColor: .systemGroupedBackground)
                    RadialGradient(colors: [accent.opacity(dark ? 0.22 : 0.15), .clear],
                                   center: UnitPoint(x: 0.5, y: 0.24), startRadius: 0, endRadius: 320)
                }.ignoresSafeArea()
            }
            .navigationDestination(isPresented: $diagnostics) {
                Diagnostics(link: link, request: request, failure: failure, busy: busy)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(accent)
        .preferredColorScheme(appearance.scheme)
        .task(id: scene) {
            guard scene == .active else {
                info.reset()
                if scene == .background { sound.stop() }
                return
            }
            Bluetooth.shared.prepare()
            while !Task.isCancelled {
                link = Bluetooth.shared.dashboard
                if info.device != nil && info.device != link.deviceID { info.reset() }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .sensoryFeedback(.selection, trigger: taps)
    }

    private var home: some View {
        Group {
            HStack(spacing: 7) {
                Circle().fill(link.connected ? accent : Color.secondary).frame(width: 8, height: 8)
                Text(link.label).font(.subheadline.weight(.medium))
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Bluetooth LE, \(link.label)")
            artwork
            BatteryPanel(info: info, device: link.deviceID)
            noisePanel
            LazyVGrid(columns: [GridItem(.adaptive(minimum: type.isAccessibilitySize ? 260 : 134), spacing: 12)], spacing: 12) {
                Feature(title: "Áudio espacial", icon: "headphones.circle", detail: "Sem integração")
                Button { tab = .audio } label: {
                    Feature(title: "Equalizador", icon: "slider.vertical.3", detail: "Player local", active: true)
                }.buttonStyle(.plain)
                Feature(title: "Modo gamer", icon: "gamecontroller", detail: "Sem integração")
                Feature(title: "Multiponto", icon: "link", detail: "Sem integração")
            }
        }
    }

    private var noisePanel: some View {
        VStack(spacing: 10) {
            Text("Controle de ruído").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            selector
            status
        }
    }

    private var artwork: some View {
        ZStack {
            ForEach(0..<3) { index in
                Ellipse().stroke(accent.opacity(0.21 - Double(index) * 0.05), lineWidth: 1)
                    .scaleEffect(0.81 + CGFloat(index) * 0.16)
                    .rotationEffect(.degrees(-13))
            }
            BudsArtwork().frame(maxWidth: 218, maxHeight: 145)
                .shadow(color: .black.opacity(dark ? 0.48 : 0.2), radius: 18, y: 14)
                .scaleEffect(busy && !reduceMotion ? 0.94 : 1)
                .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: busy)
        }
        .aspectRatio(1.55, contentMode: .fit).frame(maxWidth: 238)
        .padding(.vertical, 6).accessibilityHidden(true)
    }

    @ViewBuilder
    private var selector: some View {
        if type.isAccessibilitySize || type >= .xxLarge {
            ScrollView(.horizontal) { choices.fixedSize(horizontal: true, vertical: false) }
        } else {
            choices
        }
    }

    private var choices: some View {
        HStack(spacing: 4) {
            ForEach([NoiseMode.anc, .normal, .transparency]) { mode in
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
                            .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                    }
                    .frame(minWidth: type.isAccessibilitySize ? 200 : 64, maxWidth: .infinity).padding(.vertical, 16)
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
