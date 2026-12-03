import Foundation
import Combine
import CoreGraphics

/// Protocol for text extraction from screen
public protocol TextExtractor: Sendable {
    /// Start continuous text extraction
    func start() async throws
    
    /// Stop text extraction
    func stop() async
    
    /// Publisher of text snapshots
    var snapshots: AsyncStream<ScreenTextSnapshot> { get }
    
    /// Current extraction status
    var isExtracting: Bool { get async }
}

/// Protocol for text translation
public protocol Translator: Sendable {
    /// Translate a single string
    func translate(_ text: String, from sourceLanguage: String?, to targetLanguage: String) async throws -> String
    
    /// Translate multiple strings in batch
    func translateBatch(_ texts: [String], from sourceLanguage: String?, to targetLanguage: String) async throws -> [String]
    
    /// Check if translation is available for language pair
    func isTranslationAvailable(from: String?, to: String) async -> Bool
    
    /// Supported languages
    var supportedLanguages: [String] { get async }
}

/// Protocol for overlay display
public protocol OverlayController: Sendable {
    /// Show translation overlay for elements
    func showTranslations(_ elements: [TextElement], in bounds: CGRect)
    
    /// Update existing translations
    func updateTranslations(_ elements: [TextElement])
    
    /// Hide all overlays
    func hideAll()
    
    /// Set overlay style
    func setStyle(_ style: LocalizerConfiguration.OverlayStyle)
}

/// Protocol for configuration management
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

public enum PermissionStatus: Equatable, Sendable {
    case notDetermined
    case granted
    case denied
    case restricted
}

/// Main orchestrator protocol
public protocol LocalizerOrchestrator: Sendable {
    var state: LocalizerState { get async }
    var statePublisher: AnyPublisher<LocalizerState, Never> { get }
    
    func start() async throws
    func stop() async
    func toggle() async
    func translateSelection(at point: CGPoint) async -> String?
}