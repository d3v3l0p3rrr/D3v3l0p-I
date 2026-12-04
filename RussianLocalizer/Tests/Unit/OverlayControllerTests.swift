import Testing
import Foundation
import CoreGraphics
@testable import RussianLocalizerCore

@Suite("OverlayController Tests")
struct OverlayControllerTests {
    
    var mockOverlay: MockOverlayController!
    
    init() {
        mockOverlay = MockOverlayController()
    }
    
    @Test("OverlayController showTranslations")
    func overlayControllerShowTranslations() {
        let elements = [
            TestHelpers.makeTextElement(originalText: "Element 1"),
            TestHelpers.makeTextElement(originalText: "Element 2"),
        ]
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        
        mockOverlay.showTranslations(elements, in: bounds)
        
        #expect(mockOverlay.showCallCount == 1)
        #expect(mockOverlay.lastShownElements.count == 2)
        #expect(mockOverlay.lastShownElements[0].originalText == "Element 1")
        #expect(mockOverlay.lastShownBounds == bounds)
        #expect(mockOverlay.isVisible == true)
    }
    
    @Test("OverlayController updateTranslations")
    func overlayControllerUpdateTranslations() {
        let elements = [
            TestHelpers.makeTextElement(originalText: "Updated 1"),
            TestHelpers.makeTextElement(originalText: "Updated 2"),
        ]
        
        mockOverlay.updateTranslations(elements)
        
        #expect(mockOverlay.updateCallCount == 1)
        #expect(mockOverlay.lastUpdatedElements.count == 2)
        #expect(mockOverlay.lastUpdatedElements[0].originalText == "Updated 1")
    }
    
    @Test("OverlayController hideAll")
    func overlayControllerHideAll() {
        let elements = [TestHelpers.makeTextElement(originalText: "Test")]
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        
        mockOverlay.showTranslations(elements, in: bounds)
        #expect(mockOverlay.isVisible == true)
        
        mockOverlay.hideAll()
        
        #expect(mockOverlay.hideCallCount == 1)
        #expect(mockOverlay.isVisible == false)
        #expect(mockOverlay.lastShownElements.isEmpty)
    }
    
    @Test("OverlayController setStyle")
    func overlayControllerSetStyle() {
        mockOverlay.setStyle(.tooltip)
        
        #expect(mockOverlay.setStyleCallCount == 1)
        #expect(mockOverlay.lastStyle == .tooltip)
        
        mockOverlay.setStyle(.panel)
        
        #expect(mockOverlay.setStyleCallCount == 2)
        #expect(mockOverlay.lastStyle == .panel)
    }
    
    @Test("OverlayController show with empty elements")
    func overlayControllerShowEmpty() {
        mockOverlay.showTranslations([], in: .zero)
        
        #expect(mockOverlay.showCallCount == 1)
        #expect(mockOverlay.lastShownElements.isEmpty)
        #expect(mockOverlay.isVisible == true)
    }
    
    @Test("OverlayController multiple show calls")
    func overlayControllerMultipleShow() {
        let elements1 = [TestHelpers.makeTextElement(originalText: "First")]
        let elements2 = [TestHelpers.makeTextElement(originalText: "Second")]
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        
        mockOverlay.showTranslations(elements1, in: bounds)
        mockOverlay.showTranslations(elements2, in: bounds)
        
        #expect(mockOverlay.showCallCount == 2)
        #expect(mockOverlay.lastShownElements[0].originalText == "Second")
    }
    
    @Test("OverlayController reset")
    func overlayControllerReset() {
        mockOverlay.showTranslations([TestHelpers.makeTextElement()], in: .zero)
        mockOverlay.updateTranslations([TestHelpers.makeTextElement()])
        mockOverlay.hideAll()
        mockOverlay.setStyle(.tooltip)
        
        mockOverlay.reset()
        
        #expect(mockOverlay.showCallCount == 0)
        #expect(mockOverlay.updateCallCount == 0)
        #expect(mockOverlay.hideCallCount == 0)
        #expect(mockOverlay.setStyleCallCount == 0)
        #expect(mockOverlay.isVisible == false)
        #expect(mockOverlay.lastStyle == .inline)
    }
    
    @Test("OverlayController currentElements reflects visibility")
    func overlayControllerCurrentElements() {
        let elements = [TestHelpers.makeTextElement(originalText: "Visible")]
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        
        #expect(mockOverlay.currentElements.isEmpty)
        
        mockOverlay.showTranslations(elements, in: bounds)
        #expect(mockOverlay.currentElements.count == 1)
        #expect(mockOverlay.currentElements[0].originalText == "Visible")
        
        mockOverlay.hideAll()
        #expect(mockOverlay.currentElements.isEmpty)
    }
    
    @Test("OverlayController style enum values")
    func overlayControllerStyleEnum() {
        let styles: [LocalizerConfiguration.OverlayStyle] = [.inline, .tooltip, .panel, .minimal]
        
        for style in styles {
            mockOverlay.setStyle(style)
            #expect(mockOverlay.lastStyle == style)
        }
    }
}

@Suite("OverlayController Integration Tests")
struct OverlayControllerIntegrationTests {
    
    var mockOverlay: MockOverlayController!
    var mockConfigStore: MockConfigurationStore!
    
    init() {
        mockOverlay = MockOverlayController()
        mockConfigStore = MockConfigurationStore()
    }
    
    @Test("OverlayController responds to config style changes")
    func overlayControllerConfigStyleChanges() async {
        let config = TestHelpers.makeConfiguration(overlayStyle: .inline)
        mockConfigStore.setConfiguration(config)
        
        var lastStyle: LocalizerConfiguration.OverlayStyle = .inline
        
        // Simulate watching config changes
        let task = Task {
            for await newConfig in await mockConfigStore.configurationPublisher.values {
                lastStyle = newConfig.overlayStyle
                mockOverlay.setStyle(newConfig.overlayStyle)
                break // Just test first change
            }
        }
        
        try? await Task.sleep(nanoseconds: 50_000_000)
        
        await mockConfigStore.update { $0.overlayStyle = .tooltip }
        
        await task.value
        
        #expect(lastStyle == .tooltip)
        #expect(mockOverlay.lastStyle == .tooltip)
    }
}
