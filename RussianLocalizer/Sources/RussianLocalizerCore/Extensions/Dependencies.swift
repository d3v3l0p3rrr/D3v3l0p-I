import Foundation
import Dependencies
import DependenciesMacros

// MARK: - Dependency Keys

extension DependencyValues {
    /// Text extractor for accessing on-screen text
    @DependencyClient
    public struct TextExtractorClient: Sendable {
        public var snapshots: @Sendable () -> AsyncStream<ScreenTextSnapshot>
        public var isExtracting: @Sendable () async -> Bool
        public var start: @Sendable () async throws -> Void
        public var stop: @Sendable () async -> Void
    }

    /// Translator for converting text between languages
    @DependencyClient
    public struct TranslatorClient: Sendable {
        public var translate: @Sendable (String, String?, String) async throws -> String
        public var translateBatch: @Sendable ([String], String?, String) async throws -> [String]
    }

    /// Overlay controller for displaying translations
    @DependencyClient
    public struct OverlayControllerClient: Sendable {
        public var showTranslations: @Sendable ([TextElement], CGRect) -> Void
        public var hideAll: @Sendable () -> Void
        public var setStyle: @Sendable (OverlayStyle) -> Void
    }

    /// Configuration store for persisting settings
    @DependencyClient
    public struct ConfigurationStoreClient: Sendable {
        public var configuration: @Sendable () async -> LocalizerConfiguration
        public var configurationPublisher: @Sendable () -> AnyPublisher<LocalizerConfiguration, Never>
        public var update: @Sendable (@escaping @Sendable (inout LocalizerConfiguration) -> Void) async -> Void
        public var reset: @Sendable () async -> Void
    }

    /// Permission manager for system permissions
    @DependencyClient
    public struct PermissionManagerClient: Sendable {
        public var accessibilityStatus: @Sendable () async -> PermissionStatus
        public var screenCaptureStatus: @Sendable () async -> PermissionStatus
        public var requestAccessibilityPermission: @Sendable () async -> Bool
        public var requestScreenCapturePermission: @Sendable () async -> Bool
        public var openAccessibilitySettings: @Sendable () -> Void
        public var openScreenCaptureSettings: @Sendable () -> Void
    }

    /// Main orchestrator coordinating all components
    @DependencyClient
    public struct LocalizerOrchestratorClient: Sendable {
        public var state: @Sendable () async -> LocalizerState
        public var statePublisher: @Sendable () -> AnyPublisher<LocalizerState, Never>
        public var start: @Sendable () async throws -> Void
        public var stop: @Sendable () async -> Void
        public var toggle: @Sendable () async -> Void
        public var translateSelection: @Sendable (CGPoint) async -> String?
    }
}

// MARK: - Dependency Keys Registration

extension DependencyValues {
    public var textExtractor: TextExtractorClient {
        get { self[TextExtractorClient.self] }
        set { self[TextExtractorClient.self] = newValue }
    }

    public var translator: TranslatorClient {
        get { self[TranslatorClient.self] }
        set { self[TranslatorClient.self] = newValue }
    }

    public var overlayController: OverlayControllerClient {
        get { self[OverlayControllerClient.self] }
        set { self[OverlayControllerClient.self] = newValue }
    }

    public var configurationStore: ConfigurationStoreClient {
        get { self[ConfigurationStoreClient.self] }
        set { self[ConfigurationStoreClient.self] = newValue }
    }

    public var permissionManager: PermissionManagerClient {
        get { self[PermissionManagerClient.self] }
        set { self[PermissionManagerClient.self] = newValue }
    }

    public var localizerOrchestrator: LocalizerOrchestratorClient {
        get { self[LocalizerOrchestratorClient.self] }
        set { self[LocalizerOrchestratorClient.self] = newValue }
    }
}

// MARK: - Live Implementations

extension DependencyValues.TextExtractorClient: DependencyKey {
    public static var liveValue: Self {
        let extractor = AccessibilityTextExtractor(
            configurationStore: ConfigurationStoreImpl(),
            permissionManager: PermissionManagerImpl()
        )
        return Self(
            snapshots: { extractor.snapshots },
            isExtracting: { await extractor.isExtracting },
            start: { try await extractor.start() },
            stop: { await extractor.stop() }
        )
    }

    public static var previewValue: Self {
        Self(
            snapshots: { AsyncStream { _ in } },
            isExtracting: { false },
            start: { },
            stop: { }
        )
    }

    public static var testValue: Self {
        Self(
            snapshots: { AsyncStream { _ in } },
            isExtracting: { false },
            start: { },
            stop: { }
        )
    }
}

extension DependencyValues.TranslatorClient: DependencyKey {
    public static var liveValue: Self {
        let translator = OnDeviceTranslator()
        return Self(
            translate: { text, from, to in try await translator.translate(text, from: from, to: to) },
            translateBatch: { texts, from, to in try await translator.translateBatch(texts, from: from, to: to) }
        )
    }

    public static var previewValue: Self {
        Self(
            translate: { text, _, _ in "Translated: \(text)" },
            translateBatch: { texts, _, _ in texts.map { "Translated: \($0)" } }
        )
    }

    public static var testValue: Self {
        Self(
            translate: { _, _, _ in "" },
            translateBatch: { _, _, _ in [] }
        )
    }
}

extension DependencyValues.OverlayControllerClient: DependencyKey {
    public static var liveValue: Self {
        let controller = OverlayControllerImpl()
        return Self(
            showTranslations: { elements, bounds in controller.showTranslations(elements, in: bounds) },
            hideAll: { controller.hideAll() },
            setStyle: { style in controller.setStyle(style) }
        )
    }

    public static var previewValue: Self {
        Self(
            showTranslations: { _, _ in },
            hideAll: { },
            setStyle: { _ in }
        )
    }

    public static var testValue: Self {
        Self(
            showTranslations: { _, _ in },
            hideAll: { },
            setStyle: { _ in }
        )
    }
}

extension DependencyValues.ConfigurationStoreClient: DependencyKey {
    public static var liveValue: Self {
        let store = ConfigurationStoreImpl()
        return Self(
            configuration: { await store.configuration },
            configurationPublisher: { store.configurationPublisher },
            update: { block in await store.update(block) },
            reset: { await store.reset() }
        )
    }

    public static var previewValue: Self {
        let config = LocalizerConfiguration()
        return Self(
            configuration: { config },
            configurationPublisher: { Just(config).eraseToAnyPublisher() },
            update: { _ in },
            reset: { }
        )
    }

    public static var testValue: Self {
        let config = LocalizerConfiguration()
        return Self(
            configuration: { config },
            configurationPublisher: { Just(config).eraseToAnyPublisher() },
            update: { _ in },
            reset: { }
        )
    }
}

extension DependencyValues.PermissionManagerClient: DependencyKey {
    public static var liveValue: Self {
        let manager = PermissionManagerImpl()
        return Self(
            accessibilityStatus: { await manager.accessibilityStatus },
            screenCaptureStatus: { await manager.screenCaptureStatus },
            requestAccessibilityPermission: { await manager.requestAccessibilityPermission() },
            requestScreenCapturePermission: { await manager.requestScreenCapturePermission() },
            openAccessibilitySettings: { manager.openAccessibilitySettings() },
            openScreenCaptureSettings: { manager.openScreenCaptureSettings() }
        )
    }

    public static var previewValue: Self {
        Self(
            accessibilityStatus: { .granted },
            screenCaptureStatus: { .granted },
            requestAccessibilityPermission: { true },
            requestScreenCapturePermission: { true },
            openAccessibilitySettings: { },
            openScreenCaptureSettings: { }
        )
    }

    public static var testValue: Self {
        Self(
            accessibilityStatus: { .denied },
            screenCaptureStatus: { .denied },
            requestAccessibilityPermission: { false },
            requestScreenCapturePermission: { false },
            openAccessibilitySettings: { },
            openScreenCaptureSettings: { }
        )
    }
}

extension DependencyValues.LocalizerOrchestratorClient: DependencyKey {
    public static var liveValue: Self {
        let configStore = ConfigurationStoreImpl()
        let permissionManager = PermissionManagerImpl()
        let accessibilityExtractor = AccessibilityTextExtractor(
            configurationStore: configStore,
            permissionManager: permissionManager
        )
        let visionExtractor = VisionOCRExtractor(
            configurationStore: configStore,
            permissionManager: permissionManager
        )
        let translator = OnDeviceTranslator()
        let overlayController = OverlayControllerImpl()

        let orchestrator = LocalizerOrchestratorImpl(
            configurationStore: configStore,
            permissionManager: permissionManager,
            accessibilityExtractor: accessibilityExtractor,
            visionExtractor: visionExtractor,
            translator: translator,
            overlayController: overlayController
        )

        return Self(
            state: { await orchestrator.state },
            statePublisher: { orchestrator.statePublisher },
            start: { try await orchestrator.start() },
            stop: { await orchestrator.stop() },
            toggle: { await orchestrator.toggle() },
            translateSelection: { point in await orchestrator.translateSelection(at: point) }
        )
    }

    public static var previewValue: Self {
        let state = LocalizerState()
        return Self(
            state: { state },
            statePublisher: { Just(state).eraseToAnyPublisher() },
            start: { },
            stop: { },
            toggle: { },
            translateSelection: { _ in nil }
        )
    }

    public static var testValue: Self {
        let state = LocalizerState()
        return Self(
            state: { state },
            statePublisher: { Just(state).eraseToAnyPublisher() },
            start: { },
            stop: { },
            toggle: { },
            translateSelection: { _ in nil }
        )
    }
}