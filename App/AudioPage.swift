import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class SoundPlayer: ObservableObject {
    static let bands: [Float] = [80, 250, 1000, 4000, 12000]
    static let presets: [String: [Float]] = [
        "Neutro": [0, 0, 0, 0, 0], "Graves": [6, 3, 0, 0, 0], "Voz": [-3, -1, 3, 3, 0]
    ]
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let eq = AVAudioUnitEQ(numberOfBands: 5)
    private var session: UUID?
    private var file: AVAudioFile?
    @Published var playing: String?
    @Published var problem: String?
    @Published var profiles: [String: [Float]] = [:]
    @Published var levels = Array(repeating: Float.zero, count: 5) {
        didSet {
            for index in levels.indices { eq.bands[index].gain = levels[index] }
            eq.globalGain = -max(0, levels.max() ?? 0)
        }
    }

    init() {
        engine.attach(player)
        engine.attach(eq)
        for (i, frequency) in Self.bands.enumerated() {
            let band = eq.bands[i]
            band.filterType = .parametric
            band.frequency = frequency
            band.bandwidth = 1.25
            band.bypass = false
        }
        if let data = UserDefaults.standard.data(forKey: "profiles"),
           let saved = try? JSONDecoder().decode([String: [Float]].self, from: data) {
            profiles = saved.filter { $0.value.count == Self.bands.count }
        }
    }

    func save(_ name: String) {
        profiles[name] = levels
        UserDefaults.standard.set(try? JSONEncoder().encode(profiles), forKey: "profiles")
    }

    func play(_ url: URL) {
        stop()
        problem = nil
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let source = try AVAudioFile(forReading: url)
            let format = source.processingFormat
            guard (1...2).contains(format.channelCount), format.sampleRate >= 32000, source.length > 0 else {
                problem = "Escolha um arquivo mono ou estéreo de pelo menos 32 kHz."
                return
            }
            let id = UUID()
            session = id
            file = source
            engine.connect(player, to: eq, format: format)
            engine.connect(eq, to: engine.mainMixerNode, format: format)
            try engine.start()
            player.scheduleFile(source, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
                Task { @MainActor in
                    if self?.session == id { self?.stop() }
                }
            }
            player.play()
            playing = url.lastPathComponent
        } catch {
            stop()
            problem = error.localizedDescription
        }
    }

    func stop() {
        guard session != nil else { return }
        session = nil
        player.stop()
        engine.stop()
        file = nil
        playing = nil
    }
}

struct AudioPage: View {
    @ObservedObject var player: SoundPlayer
    @State private var importing = false
    @State private var name = ""
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var type
    private var profile: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Equalizador").font(.title2.bold())
            Text("Ajusta somente o arquivo reproduzido aqui. O som de outros apps e os ajustes internos do N65 permanecem iguais.")
                .font(.footnote).foregroundStyle(.secondary)
            if let title = player.playing {
                Text(title).font(.subheadline).lineLimit(2)
                Button("Parar", systemImage: "stop.fill") { player.stop() }
            } else {
                Button("Abrir áudio", systemImage: "play.fill") { importing = true }
            }
            if let error = player.problem { Text(error).font(.footnote).foregroundStyle(.red) }
            GeometryReader { proxy in
                let points = player.levels.indices.map { i in
                    CGPoint(x: proxy.size.width * CGFloat(i) / 4,
                            y: proxy.size.height * (0.5 - CGFloat(player.levels[i]) / 28))
                }
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(.secondary.opacity(0.25)).frame(height: 1).offset(y: proxy.size.height / 2)
                    Path { path in
                        path.move(to: points[0])
                        for i in 1..<points.count {
                            let a = points[i-1], b = points[i], x = (a.x + b.x) / 2
                            path.addCurve(to: b, control1: CGPoint(x: x, y: a.y), control2: CGPoint(x: x, y: b.y))
                        }
                    }.stroke(.tint, lineWidth: 3)
                    ForEach(points.indices, id: \.self) { i in
                        Circle().fill(.tint).frame(width: 12, height: 12).position(points[i])
                    }
                }
                .animation(reduce ? nil : .smooth(duration: 0.18), value: player.levels)
            }.frame(height: 100).padding(.horizontal, 8).accessibilityHidden(true)
            ForEach(SoundPlayer.bands.indices, id: \.self) { i in
                let band = Int(SoundPlayer.bands[i])
                let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                layout {
                    Text("\(band) Hz").frame(minWidth: 72, alignment: .leading)
                    Slider(value: $player.levels[i], in: -12...12, step: 1)
                        .accessibilityLabel("\(band) hertz").accessibilityValue("\(Int(player.levels[i])) decibéis")
                    Text("\(Int(player.levels[i])) dB").frame(minWidth: 50, alignment: .trailing)
                }.font(.caption.monospacedDigit())
            }
            Menu("Aplicar perfil", systemImage: "slider.horizontal.3") {
                ForEach(SoundPlayer.presets.keys.sorted(), id: \.self) { key in
                    Button(key) { if let values = SoundPlayer.presets[key] { player.levels = values } }
                }
                Section("Meus perfis") {
                    ForEach(player.profiles.keys.sorted(), id: \.self) { key in
                        Button(key) { if let values = player.profiles[key] { player.levels = values } }
                    }
                }
            }
            TextField("Nome do perfil", text: $name).textFieldStyle(.roundedBorder)
            Button("Salvar perfil") { player.save(profile); name = "" }.disabled(profile.isEmpty)
        }
        .padding(18).panel(26)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url): player.play(url)
            case .failure(let error): player.problem = error.localizedDescription
            }
        }
    }
}
