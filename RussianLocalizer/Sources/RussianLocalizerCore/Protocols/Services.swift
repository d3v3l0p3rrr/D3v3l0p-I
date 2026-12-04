import Foundation
import Combine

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
}

/// Protocol for managing overlay display
public protocol OverlayController: Sendable {
    func showTranslations(_ elements: [TextElement], in bounds: CGRect)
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
    func toggle() async
    func translateSelection(at point: CGPoint) async -> String?
}

// MARK: - Supporting Types

/// Permission status
public enum PermissionStatus: Sendable {
    case notDetermined
    case granted
    case denied
    case restricted
}

/// Screen text snapshot containing extracted text elements
public struct ScreenTextSnapshot: Sendable {
    public let elements: [TextElement]
    public let screenBounds: CGRect
    public let timestamp: Date
    public let sourceApp: String?

    public init(
        elements: [TextElement],
        screenBounds: CGRect,
        timestamp: Date = Date(),
        sourceApp: String? = nil
    ) {
        self.elements = elements
        self.screenBounds = screenBounds
        self.timestamp = timestamp
        self.sourceApp = sourceApp
    }

    public var translatableElements: [TextElement] {
        elements.filter { !$0.originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

/// Individual text element with translation
public struct TextElement: Sendable, Identifiable, Hashable {
    public let id = UUID()
    public let boundingBox: CGRect
    public let originalText: String
    public var translatedText: String?
    public let confidence: Float
    public let source: TextSource
    public let timestamp: Date

    public init(
        boundingBox: CGRect,
        originalText: String,
        translatedText: String? = nil,
        confidence: Float = 1.0,
        source: TextSource,
        timestamp: Date = Date()
    ) {
        self.boundingBox = boundingBox
        self.originalText = originalText
        self.translatedText = translatedText
        self.confidence = confidence
        self.source = source
        self.timestamp = timestamp
    }
}

/// Source of extracted text
public enum TextSource: Sendable, Hashable {
    case accessibility(AXUIElementWrapper)
    case vision
    case clipboard
    case keyboard
    case manual
}

/// Wrapper for AXUIElement (platform-specific)
public struct AXUIElementWrapper: Sendable, Hashable {
    #if os(macOS)
    public let element: AXUIElement?
    public init(_ element: AXUIElement?) { self.element = element }
    #else
    public init() {}
    public init(_ element: Any?) {}
    #endif

    public func hash(into hasher: inout Hasher) {
        #if os(macOS)
        hasher.combine(element)
        #else
        hasher.combine("ios-stub")
        #endif
    }

    public static func == (lhs: AXUIElementWrapper, rhs: AXUIElementWrapper) -> Bool {
        #if os(macOS)
        lhs.element == rhs.element
        #else
        true
        #endif
    }
}

/// Overlay display style
public enum OverlayStyle: Sendable, CaseIterable, Codable {
    case inline
    case bubble
    case tooltip
    case banner
}

/// Localizer configuration
public struct LocalizerConfiguration: Sendable, Codable, Equatable {
    public var isEnabled: Bool = false
    public var targetLanguage: TargetLanguage = .russian
    public var sourceLanguage: SourceLanguage = .auto
    public var overlayStyle: OverlayStyle = .inline
    public var performanceMode: PerformanceMode = .balanced
    public var minConfidence: Float = 0.7
    public var excludedApps: Set<String> = []
    public var autoTranslateClipboard: Bool = true
    public var showTranslationHistory: Bool = true
    public var hapticFeedbackEnabled: Bool = true
    public var keyboardLayout: KeyboardLayout = .systemDefault

    public init() {}

    public enum TargetLanguage: String, Sendable, CaseIterable, Codable {
        case russian = "ru"
        case english = "en"
        case spanish = "es"
        case french = "fr"
        case german = "de"
        case chinese = "zh"
        case japanese = "ja"
        case korean = "ko"
    }

    public enum SourceLanguage: String, Sendable, CaseIterable, Codable {
        case auto = "auto"
        case english = "en"
        case spanish = "es"
        case french = "fr"
        case german = "de"
        case chinese = "zh"
        case japanese = "ja"
        case korean = "ko"
        case russian = "ru"
    }

    public enum PerformanceMode: String, Sendable, CaseIterable, Codable {
        case powerSave = "powerSave"
        case balanced = "balanced"
        case performance = "performance"

        var scanInterval: TimeInterval {
            switch self {
            case .powerSave: return 5.0
            case .balanced: return 2.0
            case .performance: return 0.5
            }
        }
    }

    public enum KeyboardLayout: String, Sendable, CaseIterable, Codable {
        case systemDefault = "systemDefault"
        case qwerty = "qwerty"
        case qwertz = "qwertz"
        case azerty = "azerty"
    }
}

/// Localizer runtime state
public struct LocalizerState: Sendable, Equatable {
    public var isScanning: Bool = false
    public var currentSnapshot: ScreenTextSnapshot?
    public var currentApp: String?
    public var translatedCount: Int = 0
    public var lastError: LocalizerError?

    public init() {}
}

/// Localizer errors
public enum LocalizerError: Error, Sendable, Equatable, LocalizedError {
    case accessibilityPermissionDenied
    case screenCapturePermissionDenied
    case translationUnavailable
    case configurationError(String)
    case extractionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .accessibilityPermissionDenied:
            return "Accessibility permission is required for text extraction"
        case .screenCapturePermissionDenied:
            return "Screen capture permission is required for OCR fallback"
        case .translationUnavailable:
            return "Translation service is currently unavailable"
        case .configurationError(let message):
            return "Configuration error: \(message)"
        case .extractionFailed(let message):
            return "Text extraction failed: \(message)"
        }
    }
}