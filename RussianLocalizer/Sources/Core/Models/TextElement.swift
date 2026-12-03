import Foundation
import CoreGraphics
import Vision

/// Represents a text element found on screen with its location and content
public struct TextElement: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public let boundingBox: CGRect
    public let originalText: String
    public let translatedText: String?
    public let confidence: Float
    public let source: Source
    public let timestamp: Date
    
    public enum Source: Hashable, Sendable {
        case accessibility(AXUIElementWrapper)
        case vision(VNRecognizedTextObservation)
        case hybrid
    }
    
    public var isTranslated: Bool { translatedText != nil }
    public var displayText: String { translatedText ?? originalText }
    
    public init(
        boundingBox: CGRect,
        originalText: String,
        translatedText: String? = nil,
        confidence: Float = 1.0,
        source: Source = .accessibility(AXUIElementWrapper()),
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

/// Wrapper for AXUIElement to make it Sendable and Hashable
public struct AXUIElementWrapper: Hashable, Sendable {
    private let identifier: String
    
    public init(_ element: AXUIElement? = nil) {
        if let element = element {
            var pid: pid_t = 0
            AXUIElementGetPid(element, &pid)
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
            var title: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &title)
            self.identifier = "\(pid)-\(role as? String ?? "unknown")-\(title as? String ?? "untitled")"
        } else {
            self.identifier = "empty"
        }
    }
    
    public func hash(into hasher: inout Hasher) {
        hasher.combine(identifier)
    }
    
    public static func == (lhs: AXUIElementWrapper, rhs: AXUIElementWrapper) -> Bool {
        lhs.identifier == rhs.identifier
    }
}

/// Collection of text elements forming a screen snapshot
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