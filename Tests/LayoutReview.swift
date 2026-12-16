import SwiftUI

// Injected only into the temporary simulator build by CI.
@MainActor
struct LayoutReview: View {
    @State private var page = 0
    private let cases: [(String, CGFloat, CGFloat, ColorScheme, DynamicTypeSize)] = [
        ("mini", 375, 812, .dark, .large),
        ("standard", 393, 852, .light, .large),
        ("max", 440, 956, .dark, .accessibility2)
    ]
    var body: some View {
        let sample = cases[page]
        ZStack {
            ContentView()
            .id(page)
            .frame(width: sample.1, height: sample.2)
            .environment(\.dynamicTypeSize, sample.4)
            .environment(\.colorScheme, sample.3)
            .preferredColorScheme(sample.3)
            .ignoresSafeArea()
        }
        .task {
                guard let path = Bundle.main.path(forResource: "MeloBuds", ofType: "png"), let image = UIImage(contentsOfFile: path), image.size.width > 0 else {
                    fatalError("Missing N65 illustration")
                }
                for i in cases.indices {
                    page = i
                    try? await Task.sleep(for: .seconds(3))
                    guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first?.keyWindow else { return }
                    let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
                    let capture = renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
                    let url = URL.documentsDirectory.appending(path: cases[i].0 + ".png")
                    try? capture.pngData()?.write(to: url, options: .atomic)
                }
            }
    }
}
