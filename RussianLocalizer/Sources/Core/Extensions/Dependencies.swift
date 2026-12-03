import Foundation
import Dependencies
import DependenciesMacros

// MARK: - Dependency Keys

@DependencyClient
public struct TextExtractorClient: Sendable {
    public var start: @Sendable () async throws -> Void
    public var stop: @Sendable () async -> Void
    public var snapshots: @Sendable () -> AsyncStream<ScreenTextSnapshot>
    public var isExtracting: @Sendable () async -> Bool
}

@DependencyClient
public struct TranslatorClient: Sendable {
    public var translate: @Sendable (String, String?, String) async throws -> String
    public var translateBatch: @Sendable ([String], String?, String) async throws -> [String]
    public var isTranslationAvailable: @Sendable (String?, String) async -> Bool
    public var supportedLanguages: @Sendable () async -> [String]
}

@DependencyClient
public struct OverlayControllerClient: Sendable {
    public var showTranslations: @Sendable ([TextElement], CGRect) -> Void
    public var updateTranslations: @Sendable ([TextElement]) -> Void
    public var hideAll: @Sendable () -> Void
    public var setStyle: @Sendable (LocalizerConfiguration.OverlayStyle) -> Void
}

@DependencyClient
public struct ConfigurationStoreClient: Sendable {
    public var configuration: @Sendable () async -> LocalizerConfiguration
    public var configurationPublisher: @Sendable () -> AnyPublisher<LocalizerConfiguration, Never>
    public var update: @Sendable (@escaping @Sendable (inout LocalizerConfiguration) -> Void) async -> Void
    public var reset: @Sendable () async -> Void
}

@DependencyClient
public struct PermissionManagerClient: Sendable {
    public var accessibilityStatus: @Sendable () async -> PermissionStatus
    public var screenCaptureStatus: @Sendable () async -> PermissionStatus
    public var requestAccessibilityPermission: @Sendable () async -> Bool
    public var requestScreenCapturePermission: @Sendable () async -> Bool
    public var openAccessibilitySettings: @Sendable () -> Void
    public var openScreenCaptureSettings: @Sendable () -> Void
}

@DependencyClient
public struct LocalizerOrchestratorClient: Sendable {
    public var state: @Sendable () async -> LocalizerState
    public var statePublisher: @Sendable () -> AnyPublisher<LocalizerState, Never>
    public var start: @Sendable () async throws -> Void
    public var stop: @Sendable () async -> Void
    public var toggle: @Sendable () async -> Void
    public var translateSelection: @Sendable (CGPoint) async -> String?
}

// MARK: - Live Implementations

extension TextExtractorClient: DependencyKey {
    public static let liveValue = Self(
        start: { /* Implemented via orchestrator */ },
        stop: { /* Implemented via orchestrator */ },
        snapshots: { AsyncStream { _ in } },
        isExtracting: { false }
    )
}

extension TranslatorClient: DependencyKey {
    public static let liveValue = Self(
        translate: { text, from, to in
            let translator = OnDeviceTranslator()
            return try await translator.translate(text, from: from, to: to)
        },
        translateBatch: { texts, from, to in
            let translator = OnDeviceTranslator()
            return try await translator.translateBatch(texts, from: from, to: to)
        },
        isTranslationAvailable: { from, to in
            let translator = OnDeviceTranslator()
            return await translator.isTranslationAvailable(from: from, to: to)
        },
        supportedLanguages: {
            let translator = OnDeviceTranslator()
            return await translator.supportedLanguages
        }
    )
}

extension OverlayControllerClient: DependencyKey {
    public static let liveValue = Self(
        showTranslations: { elements, bounds in
            let controller = OverlayControllerImpl()
            controller.showTranslations(elements, in: bounds)
        },
        updateTranslations: { elements in
            let controller = OverlayControllerImpl()
            controller.updateTranslations(elements)
        },
        hideAll: {
            let controller = OverlayControllerImpl()
            controller.hideAll()
        },
        setStyle: { style in
            let controller = OverlayControllerImpl()
            controller.setStyle(style)
        }
    )
}

extension ConfigurationStoreClient: DependencyKey {
    public static let liveValue = Self(
        configuration: {
            let store = ConfigurationStoreImpl()
            return await store.configuration
        },
        configurationPublisher: {
            let store = ConfigurationStoreImpl()
            return store.configurationPublisher
        },
        update: { block in
            let store = ConfigurationStoreImpl()
            await store.update(block)
        },
        reset: {
            let store = ConfigurationStoreImpl()
            await store.reset()
        }
    )
}

extension PermissionManagerClient: DependencyKey {
    public static let liveValue = Self(
        accessibilityStatus: {
            let manager = PermissionManagerImpl()
            return await manager.accessibilityStatus
        },
        screenCaptureStatus: {
            let manager = PermissionManagerImpl()
            return await manager.screenCaptureStatus
        },
        requestAccessibilityPermission: {
            let manager = PermissionManagerImpl()
            return await manager.requestAccessibilityPermission()
        },
        requestScreenCapturePermission: {
            let manager = PermissionManagerImpl()
            return await manager.requestScreenCapturePermission()
        },
        openAccessibilitySettings: {
            let manager = PermissionManagerImpl()
            manager.openAccessibilitySettings()
        },
        openScreenCaptureSettings: {
            let manager = PermissionManagerImpl()
            manager.openScreenCaptureSettings()
        }
    )
}

extension LocalizerOrchestratorClient: DependencyKey {
    public static let liveValue = Self(
        state: {
            // Would be provided by the actual orchestrator instance
            LocalizerState()
        },
        statePublisher: {
            CurrentValueSubject(LocalizerState()).eraseToAnyPublisher()
        },
        start: { /* Implemented by orchestrator */ },
        stop: { /* Implemented by orchestrator */ },
        toggle: { /* Implemented by orchestrator */ },
        translateSelection: { _ in nil }
    )
}

// MARK: - Dependency Values

public extension DependencyValues {
    var textExtractor: TextExtractorClient {
        get { self[TextExtractorClient.self] }
        set { self[TextExtractorClient.self] = newValue }
    }
    
    var translator: TranslatorClient {
        get { self[TranslatorClient.self] }
        set { self[TranslatorClient.self] = newValue }
    }
    
    var overlayController: OverlayControllerClient {
        get { self[OverlayControllerClient.self] }
        set { self[OverlayControllerClient.self] = newValue }
    }
    
    var configurationStore: ConfigurationStoreClient {
        get { self[ConfigurationStoreClient.self] }
        set { self[ConfigurationStoreClient.self] = newValue }
    }
    
    var permissionManager: PermissionManagerClient {
        get { self[PermissionManagerClient.self] }
        set { self[PermissionManagerClient.self] = newValue }
    }
    
    var localizerOrchestrator: LocalizerOrchestratorClient {
        get { self[LocalizerOrchestratorClient.self] }
        set { self[LocalizerOrchestratorClient.self] = newValue }
    }
}