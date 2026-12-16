import SwiftUI

struct Preferences: View {
    @Binding var appearance: Appearance
    @Binding var haptics: Bool

    var body: some View {
        Form {
            Section("Interface") {
                Picker("Aparência", selection: $appearance) {
                    ForEach(Appearance.allCases, id: \.rawValue) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $haptics) {
                    Label("Resposta tátil", systemImage: "hand.tap")
                }
            }
            Section("Sobre") {
                LabeledContent("Fone", value: "QCY MeloBuds N65")
                LabeledContent("Versão", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
            }
        }.navigationTitle("Configurações")
    }
}

struct Diagnostics: View {
    let link: LinkSnapshot
    let request: NoiseMode?
    let failure: String?
    let busy: Bool

    var body: some View {
        List {
            Section {
                LabeledContent("Bluetooth LE", value: link.label)
                LabeledContent("Dispositivo", value: link.name ?? "—")
                LabeledContent("Sessão do app", value: link.local ? "Conectada" : "Inativa")
                LabeledContent("Busca", value: link.scanning ? "Em andamento" : "Inativa")
                LabeledContent("Notificações", value: link.notifying.map { $0 ? "Ativas" : "Inativas" } ?? "—")
                if let id = link.savedID {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("UUID salvo")
                        Text(id.uuidString).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            } header: {
                Text("Conexão")
            } footer: {
                Text("A conexão BLE de controle é independente da saída de áudio do iPhone.")
            }
            Section {
                LabeledContent("Modo solicitado", value: request?.title ?? "—")
                if let failure {
                    Text(failure).foregroundStyle(.red)
                } else if request != nil {
                    LabeledContent("Envio", value: busy ? "Em andamento" : "Concluído")
                }
                LabeledContent("Modo no fone", value: "Sem confirmação")
            } header: {
                Text("Último comando nesta tela")
            } footer: {
                Text("O destaque indica o último pedido nesta tela. O envio Bluetooth não confirma a mudança de modo. Ações da Central de Controle e da Siri podem alterar o áudio sem atualizar este registro.")
            }
        }
        .navigationTitle("Diagnóstico Bluetooth")
        .navigationBarTitleDisplayMode(.inline)
    }
}
