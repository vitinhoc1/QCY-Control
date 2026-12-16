import SwiftUI
import WidgetKit
import AppIntents
@main struct QCYControlBundle: WidgetBundle {
    var body: some Widget { TransparencyControl(); ANCControl(); NormalControl() }
}
struct TransparencyControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.vitinhoc1.qcycontrol.transparency") { ControlWidgetButton(action: TransparencyIntent()) { Label("Transparência", systemImage: "ear") } }.displayName("QCY Transparência")
    }
}
struct ANCControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.vitinhoc1.qcycontrol.anc") { ControlWidgetButton(action: ANCIntent()) { Label("ANC", systemImage: "waveform.circle.fill") } }.displayName("QCY ANC")
    }
}
struct NormalControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.vitinhoc1.qcycontrol.normal") { ControlWidgetButton(action: NormalIntent()) { Label("Normal", systemImage: "headphones") } }.displayName("QCY Normal")
    }
}
