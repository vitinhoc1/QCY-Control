import SwiftUI
import AppIntents
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        if options?[.bluetoothCentrals] != nil {
            Bluetooth.shared.prepare()
        }
        return true
    }
}

@main struct QCYControlApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene { WindowGroup { ContentView() } }
}

struct QCYShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TransparencyIntent(), phrases: ["Ativar transparência no \(.applicationName)"], shortTitle: "Transparência", systemImageName: "ear")
        AppShortcut(intent: ANCIntent(), phrases: ["Ativar ANC no \(.applicationName)"], shortTitle: "ANC", systemImageName: "headphones")
        AppShortcut(intent: NormalIntent(), phrases: ["Ativar modo normal no \(.applicationName)"], shortTitle: "Normal", systemImageName: "waveform")
    }
}
