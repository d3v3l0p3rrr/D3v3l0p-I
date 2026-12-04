import Testing
import Foundation
import CoreGraphics
@testable import RussianLocalizerCore

@Suite("TextElement Tests")
struct TextElementTests {
    
    @Test("TextElement creation with all properties")
    func textElementCreation() {
        let id = UUID()
        let boundingBox = CGRect(x: 10, y: 20, width: 100, height: 30)
        let originalText = "Hello World"
        let translatedText = "Привет Мир"
        let confidence: Float = 0.95
        let source = TextElement.Source.accessibility(AXUIElementWrapper())
        let timestamp = Date()
        
        let element = TextElement(
            id: id,
            boundingBox: boundingBox,
            originalText: originalText,
            translatedText: translatedText,
            confidence: confidence,
            source: source,
            timestamp: timestamp
        )
        
        #expect(element.id == id)
        #expect(element.boundingBox == boundingBox)
        #expect(element.originalText == originalText)
        #expect(element.translatedText == translatedText)
        #expect(element.confidence == confidence)
        #expect(element.timestamp == timestamp)
    }
    
    @Test("TextElement creation with minimal properties")
    func textElementMinimalCreation() {
        let element = TextElement(
            boundingBox: .zero,
            originalText: "Minimal",
            confidence: 0.8
        )
        
        #expect(element.originalText == "Minimal")
        #expect(element.translatedText == nil)
        #expect(element.confidence == 0.8)
        #expect(element.boundingBox == .zero)
        #expect(element.id != UUID()) // Should have generated ID
    }
    
    @Test("TextElement displayText returns translated when available")
    func textElementDisplayTextTranslated() {
        let element = TextElement(
            boundingBox: .zero,
            originalText: "Hello",
            translatedText: "Привет",
            confidence: 0.9
        )
        
        #expect(element.displayText == "Привет")
        #expect(element.isTranslated == true)
    }
    
    @Test("TextElement displayText returns original when not translated")
    func textElementDisplayTextOriginal() {
        let element = TextElement(
            boundingBox: .zero,
            originalText: "Untranslated",
            confidence: 0.8
        )
        
        #expect(element.displayText == "Untranslated")
        #expect(element.isTranslated == false)
    }
    
    @Test("TextElement displayText returns original when translated is empty")
    func textElementDisplayTextEmptyTranslation() {
        let element = TextElement(
            boundingBox: .zero,
            originalText: "Original",
            translatedText: "",
            confidence: 0.9
        )
        
        #expect(element.displayText == "Original")
        #expect(element.isTranslated == false)
    }
    
    @Test("TextElement equality")
    func textElementEquality() {
        let id = UUID()
        let element1 = TextElement(
            id: id,
            boundingBox: CGRect(x: 0, y: 0, width: 100, height: 30),
            originalText: "Test",
            translatedText: "Тест",
            confidence: 0.9,
            source: .accessibility(AXUIElementWrapper()),
            timestamp: Date(timeIntervalSince1970: 1000)
        )
        
        let element2 = TextElement(
            id: id,
            boundingBox: CGRect(x: 0, y: 0, width: 100, height: 30),
            originalText: "Test",
            translatedText: "Тест",
            confidence: 0.9,
            source: .accessibility(AXUIElementWrapper()),
            timestamp: Date(timeIntervalSince1970: 1000)
        )
        
        let element3 = TextElement(
            id: UUID(),
            boundingBox: CGRect(x: 0, y: 0, width: 100, height: 30),
            originalText: "Test",
            translatedText: "Тест",
            confidence: 0.9,
            source: .accessibility(AXUIElementWrapper()),
            timestamp: Date(timeIntervalSince1970: 1000)
        )
        
        #expect(element1 == element2)
        #expect(element1 != element3)
    }
    
    @Test("TextElement hashing")
    func textElementHashing() {
        let id = UUID()
        let element1 = TextElement(
            id: id,
            boundingBox: .zero,
            originalText: "Test",
            confidence: 0.9
        )
        
        let element2 = TextElement(
            id: id,
            boundingBox: .zero,
            originalText: "Test",
            confidence: 0.9
        )
        
        let element3 = TextElement(
            id: UUID(),
            boundingBox: .zero,
            originalText: "Test",
            confidence: 0.9
        )
        
        var hasher1 = Hasher()
        var hasher2 = Hasher()
        var hasher3 = Hasher()
        
        element1.hash(into: &hasher1)
        element2.hash(into: &hasher2)
        element3.hash(into: &hasher3)
        
        #expect(hasher1.finalize() == hasher2.finalize())
        #expect(hasher1.finalize() != hasher3.finalize())
    }
    
    @Test("TextElement Source enum cases")
    func textElementSourceCases() {
        let accessibilitySource = TextElement.Source.accessibility(AXUIElementWrapper())
        let visionSource = TextElement.Source.vision(CGRect(x: 0, y: 0, width: 100, height: 50))
        let keyboardSource = TextElement.Source.keyboardExtension
        let clipboardSource = TextElement.Source.clipboard
        
        // Test they can be created and compared
        #expect(accessibilitySource == TextElement.Source.accessibility(AXUIElementWrapper()))
        #expect(visionSource == TextElement.Source.vision(CGRect(x: 0, y: 0, width: 100, height: 50)))
        #expect(keyboardSource == TextElement.Source.keyboardExtension)
        #expect(clipboardSource == TextElement.Source.clipboard)
        
        #expect(accessibilitySource != visionSource)
        #expect(keyboardSource != clipboardSource)
    }
    
    @Test("TextElement confidence bounds")
    func textElementConfidenceBounds() {
        let highConfidence = TextElement(boundingBox: .zero, originalText: "Test", confidence: 1.0)
        let lowConfidence = TextElement(boundingBox: .zero, originalText: "Test", confidence: 0.0)
        let midConfidence = TextElement(boundingBox: .zero, originalText: "Test", confidence: 0.5)
        
        #expect(highConfidence.confidence == 1.0)
        #expect(lowConfidence.confidence == 0.0)
        #expect(midConfidence.confidence == 0.5)
    }
    
    @Test("TextElement with different sources")
    func textElementDifferentSources() {
        let accessibilityElement = TextElement(
            boundingBox: .zero,
            originalText: "Accessibility",
            source: .accessibility(AXUIElementWrapper())
        )
        
        let visionElement = TextElement(
            boundingBox: CGRect(x: 10, y: 10, width: 100, height: 30),
            originalText: "Vision",
            source: .vision(CGRect(x: 10, y: 10, width: 100, height: 30))
        )
        
        let keyboardElement = TextElement(
            boundingBox: .zero,
            originalText: "Keyboard",
            source: .keyboardExtension
        )
        
        let clipboardElement = TextElement(
            boundingBox: .zero,
            originalText: "Clipboard",
            source: .clipboard
        )
        
        #expect(accessibilityElement.source == .accessibility(AXUIElementWrapper()))
        #expect(visionElement.source == .vision(CGRect(x: 10, y: 10, width: 100, height: 30)))
        #expect(keyboardElement.source == .keyboardExtension)
        #expect(clipboardElement.source == .clipboard)
    }
}

@Suite("ScreenTextSnapshot Tests")
struct ScreenTextSnapshotTests {
    
    @Test("ScreenTextSnapshot creation")
    func screenTextSnapshotCreation() {
        let elements = [
            TestHelpers.makeTextElement(originalText: "Element 1"),
            TestHelpers.makeTextElement(originalText: "Element 2"),
        ]
        let screenBounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        let timestamp = Date()
        let sourceApp = "com.test.app"
        
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: screenBounds,
            timestamp: timestamp,
            sourceApp: sourceApp
        )
        
        #expect(snapshot.elements.count == 2)
        #expect(snapshot.screenBounds == screenBounds)
        #expect(snapshot.timestamp == timestamp)
        #expect(snapshot.sourceApp == sourceApp)
    }
    
    @Test("ScreenTextSnapshot translatableElements filters correctly")
    func screenTextSnapshotTranslatableElements() {
        let elements = [
            TextElement(boundingBox: .zero, originalText: "Text 1", translatedText: "Текст 1"),
            TextElement(boundingBox: .zero, originalText: "", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "   ", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "Text 2", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "Text 3", translatedText: "Текст 3"),
        ]
        
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: .zero
        )
        
        let translatable = snapshot.translatableElements
        #expect(translatable.count == 2)
        #expect(translatable[0].originalText == "Text 2")
        #expect(translatable[1].originalText == "Text 3")
    }
    
    @Test("ScreenTextSnapshot empty elements")
    func screenTextSnapshotEmpty() {
        let snapshot = ScreenTextSnapshot(
            elements: [],
            screenBounds: .zero
        )
        
        #expect(snapshot.elements.isEmpty)
        #expect(snapshot.translatableElements.isEmpty)
    }
    
    @Test("ScreenTextSnapshot only whitespace elements")
    func screenTextSnapshotOnlyWhitespace() {
        let elements = [
            TextElement(boundingBox: .zero, originalText: " ", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "\n\t", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "", translatedText: nil),
        ]
        
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: .zero
        )
        
        #expect(snapshot.translatableElements.isEmpty)
    }
    
    @Test("ScreenTextSnapshot mixed translated and untranslated")
    func screenTextSnapshotMixed() {
        let elements = [
            TextElement(boundingBox: .zero, originalText: "Already translated", translatedText: "Уже переведено"),
            TextElement(boundingBox: .zero, originalText: "Needs translation", translatedText: nil),
            TextElement(boundingBox: .zero, originalText: "Also needs", translatedText: nil),
        ]
        
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: .zero
        )
        
        let translatable = snapshot.translatableElements
        #expect(translatable.count == 2)
        #expect(translatable.allSatisfy { $0.translatedText == nil })
    }
    
    @Test("ScreenTextSnapshot equality")
    func screenTextSnapshotEquality() {
        let elements = [TestHelpers.makeTextElement(originalText: "Test")]
        let timestamp = Date(timeIntervalSince1970: 1000)
        
        let snapshot1 = ScreenTextSnapshot(
            elements: elements,
            screenBounds: .zero,
            timestamp: timestamp,
            sourceApp: "com.test"
        )
        
        let snapshot2 = ScreenTextSnapshot(
            elements: elements,
            screenBounds: .zero,
            timestamp: timestamp,
            sourceApp: "com.test"
        )
        
        let snapshot3 = ScreenTextSnapshot(
            elements: [TestHelpers.makeTextElement(originalText: "Different")],
            screenBounds: .zero,
            timestamp: timestamp,
            sourceApp: "com.test"
        )
        
        #expect(snapshot1 == snapshot2)
        #expect(snapshot1 != snapshot3)
    }
}
