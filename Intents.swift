import AppIntents
struct TransparencyIntent: AppIntent {
    static var title: LocalizedStringResource = "QCY Transparência"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { try await Bluetooth.shared.send(.transparency); return .result() }
}
struct ANCIntent: AppIntent {
    static var title: LocalizedStringResource = "QCY ANC"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { try await Bluetooth.shared.send(.anc); return .result() }
}
struct NormalIntent: AppIntent {
    static var title: LocalizedStringResource = "QCY Normal"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { try await Bluetooth.shared.send(.normal); return .result() }
}
