import Foundation
import CoreGraphics

/// Source of the extracted text element
public enum TextSource: Hashable, Sendable {
    case accessibility(AXUIElementWrapper)
    case vision(VNRecognizedTextObservationWrapper)
    case clipboard
    case keyboardExtension
    case manual

    public func hash(into hasher: inout Hasher) {
        switch self {
        case .accessibility(let wrapper): hasher.combine(wrapper)
        case .vision(let wrapper): hasher.combine(wrapper)
        case .clipboard: hasher.combine("clipboard")
        case .keyboardExtension: hasher.combine("keyboardExtension")
        case .manual: hasher.combine("manual")
        }
    }

    public static func == (lhs: TextSource, rhs: TextSource) -> Bool {
        switch (lhs, rhs) {
        case (.accessibility(let l), .accessibility(let r)): return l == r
        case (.vision(let l), .vision(let r)): return l == r
        case (.clipboard, .clipboard): return true
        case (.keyboardExtension, .keyboardExtension): return true
        case (.manual, .manual): return true
        default: return false
        }
    }
}

/// Wrapper for AXUIElement (cross-platform)
public struct AXUIElementWrapper: Hashable, Sendable {
    #if os(macOS)
    public let element: AXUIElement?
    public init(_ element: AXUIElement? = nil) { self.element = element }
    #else
    private let id: ObjectIdentifier?
    public init() { self.id = nil }
    public init(view: UIView) { self.id = ObjectIdentifier(view) }
    public init(_ element: Any?) { self.id = element.map(ObjectIdentifier.init) }
    #endif

    public func hash(into hasher: inout Hasher) {
        #if os(macOS)
        if let element = element {
            var ptr: UnsafeMutableRawPointer?
            AXUIElementGetTypeID()
            // Use pointer address for hashing
            withUnsafePointer(to: element) { hasher.combine($0) }
        } else {
            hasher.combine("nil")
        }
        #else
        hasher.combine(id?.hashValue ?? 0)
        #endif
    }

    public static func == (lhs: AXUIElementWrapper, rhs: AXUIElementWrapper) -> Bool {
        #if os(macOS)
        guard let l = lhs.element, let r = rhs.element else { return lhs.element == nil && rhs.element == nil }
        return CFEqual(l, r)
        #else
        return lhs.id == rhs.id
        #endif
    }
}

/// Wrapper for VNRecognizedTextObservation
public struct VNRecognizedTextObservationWrapper: Hashable, Sendable {
    public let boundingBox: CGRect
    public let confidence: Float

    public init(boundingBox: CGRect, confidence: Float) {
        self.boundingBox = boundingBox
        self.confidence = confidence
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(boundingBox)
        hasher.combine(confidence)
    }

    public static func == (lhs: VNRecognizedTextObservationWrapper, rhs: VNRecognizedTextObservationWrapper) -> Bool {
        lhs.boundingBox == rhs.boundingBox && lhs.confidence == rhs.confidence
    }
}

/// A single text element extracted from the screen
public struct TextElement: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let boundingBox: CGRect
    public let originalText: String
    public var translatedText: String?
    public let confidence: Float
    public let source: TextSource
    public let timestamp: Date

    public init(
        id: UUID = UUID(),
        boundingBox: CGRect,
        originalText: String,
        translatedText: String? = nil,
        confidence: Float = 1.0,
        source: TextSource = .manual,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.boundingBox = boundingBox
        self.originalText = originalText
        self.translatedText = translatedText
        self.confidence = confidence
        self.source = source
        self.timestamp = timestamp
    }

    /// Text to display (translated if available, otherwise original)
    public var displayText: String {
        translatedText ?? originalText
    }

    /// Whether this element has a translation
    public var isTranslated: Bool {
        translatedText != nil
    }

    /// Whether this element needs translation (has text, no translation, sufficient confidence)
    public var needsTranslation: Bool {
        !originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        translatedText == nil &&
        confidence >= 0.5
    }
}

/// Snapshot of screen text at a point in time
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

    /// Elements that need translation (non-empty, not translated, sufficient confidence)
    public var translatableElements: [TextElement] {
        elements.filter { $0.needsTranslation }
    }

    /// Elements that have translations
    public var translatedElements: [TextElement] {
        elements.filter { $0.isTranslated }
    }

    /// All text content combined
    public var allText: String {
        elements.map { $0.originalText }.joined(separator: "\n")
    }

    /// All translated text combined
    public var allTranslatedText: String {
        elements.compactMap { $0.translatedText }.joined(separator: "\n")
    }
}
