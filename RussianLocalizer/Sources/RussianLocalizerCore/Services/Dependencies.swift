import Foundation
import Dependencies
import DependenciesMacros

// MARK: - Dependency Keys

extension DependencyValues {
    /// Text extractor for screen text extraction
    @Entry public var textExtractor: any TextExtractor = TextExtractorPreview()

    /// Translator for text translation
    @Entry public var translator: any Translator = TranslatorPreview()

    /// Overlay controller for displaying translations
    @Entry public var overlayController: any OverlayController = OverlayControllerPreview()

    /// Configuration store for persisting settings
    @Entry public var configurationStore: any ConfigurationStore = ConfigurationStorePreview()

    /// Permission manager for system permissions
    @Entry public var permissionManager: any PermissionManager = PermissionManagerPreview()

    /// Localizer orchestrator for coordinating components
    @Entry public var localizerOrchestrator: any LocalizerOrchestrator = LocalizerOrchestratorPreview()
}

// MARK: - Preview/Mock Implementations

/// Preview text extractor for testing and SwiftUI previews
private final class TextExtractorPreview: TextExtractor, @unchecked Sendable {
    let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation

    init() {
        (self.snapshots, self.continuation) = AsyncStream.makeStream()
    }

    var isExtracting: Bool { false }

    func start() async throws {
        // Yield a sample snapshot for previews
        let elements = [
            TextElement(boundingBox: CGRect(x: 100, y: 100, width: 200, height: 40), originalText: "Hello World", translatedText: "Привет Мир"),
            TextElement(boundingBox: CGRect(x: 100, y: 160, width: 150, height: 30), originalText: "Settings", translatedText: "Настройки"),
        ]
        continuation.yield(ScreenTextSnapshot(elements: elements, screenBounds: CGRect(x: 0, y: 0, width: 390, height: 844)))
    }

    func stop() async {
        continuation.finish()
    }
}

/// Preview translator for testing and SwiftUI previews
private final class TranslatorPreview: Translator, @unchecked Sendable {
    func translate(_ text: String, from sourceLanguage: String?, to targetLanguage: String) async throws -> String {
        // Simple mock translations for common phrases
        let mockTranslations: [String: String] = [
            "Hello World": "Привет Мир",
            "Settings": "Настройки",
            "Translate": "Перевести",
            "Cancel": "Отмена",
            "Save": "Сохранить",
            "Delete": "Удалить",
            "Edit": "Редактировать",
            "Back": "Назад",
            "Next": "Далее",
            "Done": "Готово",
        ]
        return mockTranslations[text] ?? "[\(targetLanguage)] \(text)"
    }

    func translateBatch(_ texts: [String], from sourceLanguage: String?, to targetLanguage: String) async throws -> [String] {
        try await withThrowingTaskGroup(of: (Int, String).self) { group in
            for (index, text) in texts.enumerated() {
                group.addTask {
                    let translated = try await self.translate(text, from: sourceLanguage, to: targetLanguage)
                    return (index, translated)
                }
            }

            var results = Array(repeating: "", count: texts.count)
            for try await (index, translated) in group {
                results[index] = translated
            }
            return results
        }
    }

    func isLanguagePairSupported(from: String?, to: String) async -> Bool {
        return true
    }

    func prepareTranslation(from: String?, to: String) async throws {
        // No-op for preview
    }

    func availableLanguages() async -> [String] {
        ["ru", "en", "es", "fr", "de", "it", "pt", "zh", "ja", "ko"]
    }
}

/// Preview overlay controller for testing and SwiftUI previews
private final class OverlayControllerPreview: OverlayController, @unchecked Sendable {
    func showTranslations(_ elements: [TextElement], in bounds: CGRect) {
        // No-op for preview
    }

    func updateTranslations(_ elements: [TextElement]) {
        // No-op for preview
    }

    func hideAll() {
        // No-op for preview
    }

    func setStyle(_ style: OverlayStyle) {
        // No-op for preview
    }
}

/// Preview configuration store for testing and SwiftUI previews
private final class ConfigurationStorePreview: ConfigurationStore, @unchecked Sendable {
    private let subject = CurrentValueSubject<LocalizerConfiguration, Never>(LocalizerConfiguration())

    var configuration: LocalizerConfiguration { get async { subject.value } }

    var configurationPublisher: AnyPublisher<LocalizerConfiguration, Never> {
        subject.eraseToAnyPublisher()
    }

    func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async {
        var config = subject.value
        block(&config)
        subject.send(config)
    }

    func reset() async {
        subject.send(LocalizerConfiguration())
    }
}

/// Preview permission manager for testing and SwiftUI previews
private final class PermissionManagerPreview: PermissionManager, @unchecked Sendable {
    var accessibilityStatus: PermissionStatus { get async { .granted } }
    var screenCaptureStatus: PermissionStatus { get async { .granted } }

    func requestAccessibilityPermission() async -> Bool { true }
    func requestScreenCapturePermission() async -> Bool { true }
    func openAccessibilitySettings() {}
    func openScreenCaptureSettings() {}
}

/// Preview localizer orchestrator for testing and SwiftUI previews
private final class LocalizerOrchestratorPreview: LocalizerOrchestrator, @unchecked Sendable {
    private let subject = CurrentValueSubject<LocalizerState, Never>(LocalizerState())

    var state: LocalizerState { get async { subject.value } }
    var statePublisher: AnyPublisher<LocalizerState, Never> { subject.eraseToAnyPublisher() }

    func start() async throws {
        subject.value.isScanning = true
    }

    func stop() async {
        subject.value.isScanning = false
    }

    func toggle() async {
        subject.value.isScanning.toggle()
    }

    func translateSelection(at point: CGPoint) async -> String? {
        return "Translated text"
    }
}
