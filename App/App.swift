import SwiftUI
import AppIntents
@main struct QCYControlApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}
struct ContentView: View {
    @State private var status = "Selecione um modo"
    @State private var busy = false
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "headphones").font(.system(size: 56)).foregroundStyle(.cyan)
            Text("QCY Control").font(.largeTitle.bold())
            Text("MeloBuds N65").foregroundStyle(.secondary)
            ForEach(NoiseMode.allCases) { mode in
                Button { busy = true; status = "Enviando…"; Task { @MainActor in
                    defer { busy = false }
                    do { try await Bluetooth.shared.send(mode); status = "Comando enviado: \(mode.title). Confirme no fone." }
                    catch { status = error.localizedDescription }
                } } label: { Text(mode.title).frame(maxWidth: .infinity).padding(10) }.buttonStyle(.borderedProminent).disabled(busy)
            }
            Text(status).font(.footnote).multilineTextAlignment(.center)
            Text("ANC e Normal ainda não validados no aparelho.").font(.caption).foregroundStyle(.secondary)
        }.padding(28)
    }
}
struct QCYShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TransparencyIntent(), phrases: ["Ativar transparência no \(.applicationName)"], shortTitle: "Transparência", systemImageName: "ear")
        AppShortcut(intent: ANCIntent(), phrases: ["Ativar ANC no \(.applicationName)"], shortTitle: "ANC", systemImageName: "headphones")
        AppShortcut(intent: NormalIntent(), phrases: ["Ativar modo normal no \(.applicationName)"], shortTitle: "Normal", systemImageName: "waveform")
    }
}
