import Foundation
import Combine

// MARK: - Translator Protocol

/// Protocol for translation services
public protocol Translator: Sendable {
    /// Translate a single text string
    func translate(_ text: String, from sourceLanguage: String?, to targetLanguage: String) async throws -> String

    /// Translate multiple texts in batch
    func translateBatch(_ texts: [String], from sourceLanguage: String?, to targetLanguage: String) async throws -> [String]

    /// Check if a language pair is supported
    func isLanguagePairSupported(from: String?, to: String) async -> Bool

    /// Prepare translation models for a language pair (download if needed)
    func prepareTranslation(from: String?, to: String) async throws

    /// Get available languages for translation
    func availableLanguages() async -> [String]
}

// MARK: - TextExtractor Protocol

/// Protocol for text extraction from screen
public protocol TextExtractor: Sendable {
    /// Stream of screen text snapshots
    var snapshots: AsyncStream<ScreenTextSnapshot> { get }

    /// Whether extraction is currently running
    var isExtracting: Bool { get async }

    /// Start text extraction
    func start() async throws

    /// Stop text extraction
    func stop() async
}

// MARK: - ConfigurationStore Protocol

/// Protocol for configuration persistence
public protocol ConfigurationStore: Sendable {
    /// Current configuration
    var configuration: LocalizerConfiguration { get async }

    /// Publisher for configuration changes
    var configurationPublisher: AnyPublisher<LocalizerConfiguration, Never> { get }

    /// Update configuration with a block
    func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async

    /// Reset configuration to defaults
    func reset() async
}

// MARK: - PermissionManager Protocol

/// Protocol for permission management
public protocol PermissionManager: Sendable {
    /// Current accessibility permission status
    var accessibilityStatus: PermissionStatus { get async }

    /// Current screen capture permission status
    var screenCaptureStatus: PermissionStatus { get async }

    /// Request accessibility permission
    func requestAccessibilityPermission() async -> Bool

    /// Request screen capture permission
    func requestScreenCapturePermission() async -> Bool

    /// Open accessibility settings
    func openAccessibilitySettings()

    /// Open screen capture settings
    func openScreenCaptureSettings()
}

// MARK: - LocalizerOrchestrator Protocol

/// Protocol for the main orchestrator
public protocol LocalizerOrchestrator: Sendable {
    /// Current state
    var state: LocalizerState { get async }

    /// Publisher for state changes
    var statePublisher: AnyPublisher<LocalizerState, Never> { get }

    /// Start the localizer
    func start() async throws

    /// Stop the localizer
    func stop() async

    /// Toggle enabled state
    func toggle() async

    /// Translate selection at point (on-demand mode)
    func translateSelection(at point: CGPoint) async -> String?
}

/// State of the localizer
public struct LocalizerState: Sendable, Equatable {
    public var isScanning: Bool = false
    public var currentSnapshot: ScreenTextSnapshot?
    public var currentApp: String?
    public var translatedCount: Int = 0
    public var lastError: LocalizerError?

    public init() {}
}

// MARK: - OverlayController Protocol

/// Protocol for translation overlay display
public protocol OverlayController: Sendable {
    /// Show translations on screen
    func showTranslations(_ elements: [TextElement], in bounds: CGRect)

    /// Update existing translations
    func updateTranslations(_ elements: [TextElement])

    /// Hide all overlays
    func hideAll()

    /// Set overlay style
    func setStyle(_ style: OverlayStyle)
}
