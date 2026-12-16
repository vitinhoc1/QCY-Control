import AppIntents
struct TransparencyIntent: AppIntent {
    static var title: LocalizedStringResource = "QCY Transparência"
    static var openAppWhenRun: Bool { false }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }
    #endif

    #if compiler(>=6.4)
    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    #endif

    @MainActor func perform() async throws -> some IntentResult { try await Bluetooth.shared.send(.transparency); return .result() }
}

struct ANCIntent: AppIntent {
    static var title: LocalizedStringResource = "QCY ANC"
    static var openAppWhenRun: Bool { false }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }
    #endif

    #if compiler(>=6.4)
    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    #endif

    @MainActor func perform() async throws -> some IntentResult { try await Bluetooth.shared.send(.anc); return .result() }
}

struct NormalIntent: AppIntent {
    static var title: LocalizedStringResource = "QCY Normal"
    static var openAppWhenRun: Bool { false }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }
    #endif

    #if compiler(>=6.4)
    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    #endif

    @MainActor func perform() async throws -> some IntentResult { try await Bluetooth.shared.send(.normal); return .result() }
}
