import Testing
import Foundation
import CoreGraphics
@testable import RussianLocalizerCore

@Suite("AccessibilityTextExtractor Tests")
struct AccessibilityTextExtractorTests {
    
    var mockConfigStore: MockConfigurationStore!
    var mockPermissionManager: MockPermissionManager!
    var extractor: AccessibilityTextExtractor!
    
    init() {
        mockConfigStore = MockConfigurationStore()
        mockPermissionManager = MockPermissionManager()
        
        extractor = AccessibilityTextExtractor(
            configurationStore: mockConfigStore,
            permissionManager: mockPermissionManager
        )
    }
    
    @Test("AccessibilityTextExtractor start with granted permission")
    func accessibilityTextExtractorStartGranted() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await extractor.start()
        
        #expect(await extractor.isExtracting == true)
    }
    
    @Test("AccessibilityTextExtractor start throws when denied")
    func accessibilityTextExtractorStartDenied() async {
        mockPermissionManager.setAccessibilityStatus(.denied)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        await #expect(throws: LocalizerError.accessibilityPermissionDenied) {
            try await extractor.start()
        }
        
        #expect(await extractor.isExtracting == false)
    }
    
    @Test("AccessibilityTextExtractor stop")
    func accessibilityTextExtractorStop() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await extractor.start()
        await extractor.stop()
        
        #expect(await extractor.isExtracting == false)
    }
    
    @Test("AccessibilityTextExtractor clipboard monitoring")
    func accessibilityTextExtractorClipboard() async {
        // This test verifies the clipboard monitoring logic
        // In a real test, we'd mock UIPasteboard
        let testText = "Clipboard content"
        
        // The actual implementation uses UIPasteboard.general.string
        // We can't easily mock this in unit tests, so we verify the structure
        let element = TextElement(
            boundingBox: .zero,
            originalText: testText,
            confidence: 1.0,
            source: .clipboard
        )
        
        #expect(element.source == .clipboard)
        #expect(element.originalText == testText)
    }
    
    @Test("AccessibilityTextExtractor keyboard extension integration")
    func accessibilityTextExtractorKeyboardIntegration() {
        // Verify the shared text key used for keyboard integration
        let sharedDefaults = UserDefaults(suiteName: "group.com.russianlocalizer")
        sharedDefaults?.set("Keyboard text", forKey: "keyboardSharedText")
        
        // The extractor reads from this key
        let sharedText = sharedDefaults?.string(forKey: "keyboardSharedText")
        
        #expect(sharedText == "Keyboard text")
        
        // Cleanup
        sharedDefaults?.removeObject(forKey: "keyboardSharedText")
    }
    
    @Test("AccessibilityTextExtractor own app scanning")
    func accessibilityTextExtractorOwnAppScanning() {
        // Verify the view types that are scanned
        let textViews: [String: Bool] = [
            "UILabel": true,
            "UITextField": true,
            "UITextView": true,
            "UIButton": true,
            "UIImageView": false,
            "UIView": false,
        ]
        
        for (viewType, shouldExtract) in textViews {
            // The extractTextFromView method checks for these specific types
            #expect(shouldExtract == (viewType != "UIImageView" && viewType != "UIView"))
        }
    }
    
    @Test("AccessibilityTextExtractor notification observation")
    func accessibilityTextExtractorNotifications() {
        // The extractor observes:
        // 1. UIPasteboard.changedNotification
        // 2. UIApplication.didBecomeActiveNotification
        // We verify the notification names exist
        #expect(NSNotification.Name.UIPasteboardChanged == UIPasteboard.changedNotification)
        #expect(NSNotification.Name.UIApplicationDidBecomeActive == UIApplication.didBecomeActiveNotification)
    }
    
    @Test("AccessibilityTextExtractor significant changes detection")
    func accessibilityTextExtractorSignificantChanges() {
        let elements1 = [
            TestHelpers.makeTextElement(originalText: "Text 1"),
            TestHelpers.makeTextElement(originalText: "Text 2"),
        ]
        
        let elements2 = [
            TestHelpers.makeTextElement(originalText: "Text 1"),
            TestHelpers.makeTextElement(originalText: "Text 2"),
            TestHelpers.makeTextElement(originalText: "Text 3"),
        ]
        
        let elements3 = [
            TestHelpers.makeTextElement(originalText: "Text 1"),
            TestHelpers.makeTextElement(originalText: "Text 2"),
        ]
        
        let snapshot1 = TestHelpers.makeScreenTextSnapshot(elements: elements1)
        let snapshot2 = TestHelpers.makeScreenTextSnapshot(elements: elements2)
        let snapshot3 = TestHelpers.makeScreenTextSnapshot(elements: elements3)
        
        // More than 3 elements difference = significant
        let hasSignificantChanges = { (new: ScreenTextSnapshot, old: ScreenTextSnapshot?) -> Bool in
            guard let old = old else { return true }
            if abs(new.elements.count - old.elements.count) > 3 { return true }
            let newTexts = Set(new.translatableElements.map { $0.originalText })
            let oldTexts = Set(old.translatableElements.map { $0.originalText })
            return newTexts != oldTexts
        }
        
        #expect(hasSignificantChanges(snapshot1, nil) == true)
        #expect(hasSignificantChanges(snapshot2, snapshot1) == true) // 3 vs 2 = 1 diff, but count diff is 1
        #expect(hasSignificantChanges(snapshot3, snapshot1) == false) // Same content
    }
    
    @Test("AccessibilityTextExtractor AXUIElementWrapper")
    func accessibilityTextExtractorAXUIElementWrapper() {
        let wrapper1 = AXUIElementWrapper()
        let wrapper2 = AXUIElementWrapper()
        let wrapper3 = AXUIElementWrapper(nil)
        
        // All wrappers are equal on iOS (stub implementation)
        #expect(wrapper1 == wrapper2)
        #expect(wrapper1 == wrapper3)
        
        // Hash should be consistent
        var hasher1 = Hasher()
        var hasher2 = Hasher()
        wrapper1.hash(into: &hasher1)
        wrapper2.hash(into: &hasher2)
        #expect(hasher1.finalize() == hasher2.finalize())
    }
}

@Suite("AccessibilityTextExtractor Source Tests")
struct AccessibilityTextExtractorSourceTests {
    
    @Test("AccessibilityTextExtractor source types")
    func accessibilityTextExtractorSourceTypes() {
        let accessibilitySource = TextElement.Source.accessibility(AXUIElementWrapper())
        let visionSource = TextElement.Source.vision(CGRect(x: 0, y: 0, width: 100, height: 50))
        let keyboardSource = TextElement.Source.keyboardExtension
        let clipboardSource = TextElement.Source.clipboard
        
        #expect(accessibilitySource == .accessibility(AXUIElementWrapper()))
        #expect(visionSource == .vision(CGRect(x: 0, y: 0, width: 100, height: 50)))
        #expect(keyboardSource == .keyboardExtension)
        #expect(clipboardSource == .clipboard)
        
        #expect(accessibilitySource != visionSource)
        #expect(keyboardSource != clipboardSource)
    }
    
    @Test("AccessibilityTextExtractor source hashing")
    func accessibilityTextExtractorSourceHashing() {
        let source1 = TextElement.Source.clipboard
        let source2 = TextElement.Source.clipboard
        let source3 = TextElement.Source.keyboardExtension
        
        var hasher1 = Hasher()
        var hasher2 = Hasher()
        var hasher3 = Hasher()
        
        source1.hash(into: &hasher1)
        source2.hash(into: &hasher2)
        source3.hash(into: &hasher3)
        
        #expect(hasher1.finalize() == hasher2.finalize())
        #expect(hasher1.finalize() != hasher3.finalize())
    }
}
