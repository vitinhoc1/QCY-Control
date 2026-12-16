import SwiftUI

enum Page: String, CaseIterable {
    case home = "Início", audio = "Áudio", gestures = "Gestos", settings = "Ajustes"
    var symbol: String {
        switch self {
        case .home: "headphones"
        case .audio: "waveform"
        case .gestures: "hand.tap"
        case .settings: "gearshape"
        }
    }
}

struct Dock: View {
    @Binding var tab: Page
    let haptics: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var type
    @Namespace private var focus

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Page.allCases, id: \.self) { item in
                Button {
                    withAnimation(reduce ? nil : .snappy) { tab = item }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol).font(.title3.weight(.medium))
                        if type < .xxLarge { Text(item.rawValue).font(.caption2.bold()) }
                    }
                    .foregroundStyle(item == tab ? Color.emerald : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background {
                        if tab == item {
                            Capsule().fill(Color.emerald.opacity(0.14)).matchedGeometryEffect(id: "tab", in: focus)
                        }
                    }.contentShape(Rectangle())
                }
                .accessibilityLabel(item.rawValue)
                .accessibilityAddTraits(item == tab ? .isSelected : [])
            }
        }
        .padding(6).frame(maxWidth: 460).panel(36)
        .shadow(color: .black.opacity(0.13), radius: 16, y: 6)
        .sensoryFeedback(.selection, trigger: tab) { _, _ in haptics }
    }
}

struct Feature: View {
    let title: String
    let icon: String
    let detail: String
    var active = false
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).font(.title3).foregroundStyle(active ? Color.emerald : .secondary)
            Text(title).font(.subheadline.bold())
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(15).panel(22)
    }
}

struct Notice: View {
    let title: String
    let text: String
    init(_ title: String, _ text: String) { self.title = title; self.text = text }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(18).panel(22)
    }
}

struct GesturePage: View {
    let send: (NoiseMode) -> Void
    let busy: Bool
    @AppStorage("leftTap") private var left = NoiseMode.anc
    @AppStorage("rightTap") private var right = NoiseMode.transparency
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var tapped: String?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Text("Toque na imagem de cada fone para enviar o comando escolhido.").frame(maxWidth: .infinity, alignment: .leading)
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
        layout {
            side("Esquerdo", mode: $left, leading: true)
            side("Direito", mode: $right, leading: false)
        }
        Notice("Gestos na tela", "Esses atalhos funcionam nesta tela. O app ainda não consegue reprogramar os sensores dos fones nem os movimentos da cabeça.")
    }

    private func side(_ title: String, mode: Binding<NoiseMode>, leading: Bool) -> some View {
        VStack {
            Text(title).font(.headline)
            Button {
                tapped = title
                send(mode.wrappedValue)
            } label: {
                BudsArtwork().frame(height: 132)
                    .frame(width: 99, alignment: leading ? .leading : .trailing).clipped()
                    .overlay {
                        Image(systemName: "hand.tap.fill").padding(8).background(.ultraThinMaterial, in: Circle())
                            .offset(y: 44).symbolEffect(.bounce, value: reduce ? false : tapped == title)
                    }
            }.disabled(busy).accessibilityLabel("Enviar " + mode.wrappedValue.title)
            Picker("Toque", selection: mode) {
                ForEach(NoiseMode.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.menu)
        }.frame(maxWidth: .infinity).padding(.vertical, 16).panel(22)
    }
}

extension Color {
    static let emerald = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.24, green: 0.94, blue: 0.68, alpha: 1)
            : UIColor(red: 0, green: 0.42, blue: 0.29, alpha: 1)
    })
}

struct BudsArtwork: View {
    private static let image: UIImage? = {
        guard let file = Bundle.main.url(forResource: "MeloBuds", withExtension: "png") else { return nil }
        return UIImage(contentsOfFile: file.path)
    }()
    var body: some View {
        if let image = Self.image {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "headphones").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }
}
