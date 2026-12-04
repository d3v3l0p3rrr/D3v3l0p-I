import Foundation
import Combine
import CoreGraphics

// MARK: - Core Protocols

/// Protocol for text extraction from various sources
public protocol TextExtractor: Sendable {
    var snapshots: AsyncStream<ScreenTextSnapshot> { get }
    var isExtracting: Bool { get async }
    func start() async throws
    func stop() async
}

/// Protocol for translating text
public protocol Translator: Sendable {
    func translate(_ text: String, from sourceLanguage: String?, to targetLanguage: String) async throws -> String
    func translateBatch(_ texts: [String], from sourceLanguage: String?, to targetLanguage: String) async throws -> [String]
    func isLanguagePairSupported(from: String?, to: String) async -> Bool
    func prepareTranslation(from: String?, to: String) async throws
    func availableLanguages() async -> [String]
    func progressStream(for targetLanguage: String, from sourceLanguage: String?) -> AsyncStream<TranslationProgress>
    func clearCache() async
    func cacheStatistics() async -> CacheStatistics
    func invalidateSession(from: String?, to: String) async
    func invalidateAllSessions() async
}

/// Translation progress for model downloads
public struct TranslationProgress: Sendable, Equatable {
    public let fraction: Double
    public let phase: Phase
    public let languagePair: String

    public enum Phase: String, Sendable {
        case idle, downloading, preparing, ready, failed
    }

    public static func ready(_ pair: String) -> TranslationProgress {
        .init(fraction: 1.0, phase: .ready, languagePair: pair)
    }
}

/// Cache statistics
public struct CacheStatistics: Sendable {
    public let count: Int
    public let maxSize: Int
    public let hitRate: Double
}

/// Protocol for managing overlay display
public protocol OverlayController: Sendable {
    func showTranslations(_ elements: [TextElement], in bounds: CGRect)
    func updateTranslations(_ elements: [TextElement])
    func hideAll()
    func setStyle(_ style: OverlayStyle)
}

/// Protocol for configuration persistence
public protocol ConfigurationStore: Sendable {
    var configuration: LocalizerConfiguration { get async }
    var configurationPublisher: AnyPublisher<LocalizerConfiguration, Never> { get }
    func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async
    func reset() async
}

/// Protocol for permission management
public protocol PermissionManager: Sendable {
    var accessibilityStatus: PermissionStatus { get async }
    var screenCaptureStatus: PermissionStatus { get async }
    func requestAccessibilityPermission() async -> Bool
    func requestScreenCapturePermission() async -> Bool
    func openAccessibilitySettings()
    func openScreenCaptureSettings()
}

/// Protocol for the main orchestrator
public protocol LocalizerOrchestrator: Sendable {
    var state: LocalizerState { get async }
    var statePublisher: AnyPublisher<LocalizerState, Never> { get }
    func start() async throws
    func stop() async
    func pause() async
    func resume() async
    func toggle() async
    func translateSelection(at point: CGPoint) async -> String?
}