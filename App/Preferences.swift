import SwiftUI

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

struct Preferences: View {
    @Binding var appearance: Appearance
    @Binding var haptics: Bool
    let link: LinkSnapshot
    @ObservedObject var info: StandardInfo
    @Binding var diagnostics: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            LabeledContent("Fone", value: link.name ?? "QCY MeloBuds N65")
            LabeledContent("Conexão", value: link.label)
            LabeledContent("Firmware", value: info.firmware ?? "Sem leitura")
            if let id = link.deviceID {
                Button(info.reading ? "Consultando…" : "Consultar firmware e bateria") { info.read(id) }
                    .disabled(info.reading)
            }
            Button("Diagnóstico Bluetooth", systemImage: "waveform.path.ecg") { diagnostics = true }
        }.padding(18).panel(24)
        VStack(alignment: .leading, spacing: 14) {
            Picker("Aparência", selection: $appearance) {
                ForEach(Appearance.allCases, id: \.rawValue) { Text($0.rawValue).tag($0) }
            }
            Toggle("Resposta tátil", isOn: $haptics)
            LabeledContent("QCY Control", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
        }.padding(18).panel(24)
        Notice("Central de Controle", "Mantenha o dedo em uma área vazia da Central, toque em Adicionar um Controle e procure QCY. Adicione cada modo e arraste a alça para mudar o tamanho quando disponível.")
        VStack(alignment: .leading, spacing: 12) {
            Text("Atalhos e Siri").font(.headline)
            Text("Crie um atalho, procure QCY Control nas ações e escolha o modo de ruído. Para usar a Siri, diga “Ativar ANC no QCY Control”.")
            Link("Abrir Atalhos", destination: URL(string: "shortcuts://")!)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(18).panel(24)
        Notice("Recursos sem integração", "Localização dos fones, teste de encaixe, multiponto, modo gamer e áudio espacial dependem de suporte específico do N65. O app ainda não controla esses recursos.")
    }
}
