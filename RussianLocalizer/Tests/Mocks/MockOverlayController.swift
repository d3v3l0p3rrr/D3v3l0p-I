import Foundation
import UIKit
@testable import RussianLocalizerCore

/// Mock OverlayController for testing
public final class MockOverlayController: OverlayController, @unchecked Sendable {
    public var showCallCount = 0
    public var updateCallCount = 0
    public var hideCallCount = 0
    public var setStyleCallCount = 0
    public var lastShownElements: [TextElement] = []
    public var lastShownBounds: CGRect = .zero
    public var lastUpdatedElements: [TextElement] = []
    public var lastStyle: LocalizerConfiguration.OverlayStyle = .inline
    public var shouldThrowOnShow = false
    public var isVisible = false
    
    public init() {}
    
    public func showTranslations(_ elements: [TextElement], in bounds: CGRect) {
        showCallCount += 1
        lastShownElements = elements
        lastShownBounds = bounds
        isVisible = true
        
        if shouldThrowOnShow {
            // In real implementation, this might throw, but protocol doesn't declare throws
        }
    }
    
    public func updateTranslations(_ elements: [TextElement]) {
        updateCallCount += 1
        lastUpdatedElements = elements
    }
    
    public func hideAll() {
        hideCallCount += 1
        isVisible = false
        lastShownElements = []
        lastUpdatedElements = []
    }
    
    public func setStyle(_ style: LocalizerConfiguration.OverlayStyle) {
        setStyleCallCount += 1
        lastStyle = style
    }
    
    // Test helpers
    public func reset() {
        showCallCount = 0
        updateCallCount = 0
        hideCallCount = 0
        setStyleCallCount = 0
        lastShownElements = []
        lastShownBounds = .zero
        lastUpdatedElements = []
        lastStyle = .inline
        shouldThrowOnShow = false
        isVisible = false
    }
    
    public var currentElements: [TextElement] {
        isVisible ? lastShownElements : []
    }
}
