import Foundation
import UIKit
import CoreGraphics
@testable import RussianLocalizerCore

/// Test utilities and helper functions
public enum TestHelpers {
    
    /// Creates a TextElement with default values for testing
    public static func makeTextElement(
        id: UUID = UUID(),
        boundingBox: CGRect = CGRect(x: 0, y: 0, width: 100, height: 30),
        originalText: String = "Test text",
        translatedText: String? = "Переведенный текст",
        confidence: Float = 0.95,
        source: TextElement.Source = .accessibility(AXUIElementWrapper()),
        timestamp: Date = Date()
    ) -> TextElement {
        TextElement(
            id: id,
            boundingBox: boundingBox,
            originalText: originalText,
            translatedText: translatedText,
            confidence: confidence,
            source: source,
            timestamp: timestamp
        )
    }
    
    /// Creates a ScreenTextSnapshot with test elements
    public static func makeScreenTextSnapshot(
        elements: [TextElement] = [],
        screenBounds: CGRect = CGRect(x: 0, y: 0, width: 390, height: 844),
        timestamp: Date = Date(),
        sourceApp: String? = "com.test.app"
    ) -> ScreenTextSnapshot {
        ScreenTextSnapshot(
            elements: elements,
            screenBounds: screenBounds,
            timestamp: timestamp,
            sourceApp: sourceApp
        )
    }
    
    /// Creates a LocalizerConfiguration with test values
    public static func makeConfiguration(
        isEnabled: Bool = true,
        targetLanguage: LocalizerConfiguration.TargetLanguage = .russian,
        translationMode: LocalizerConfiguration.TranslationMode = .automatic,
        overlayStyle: LocalizerConfiguration.OverlayStyle = .inline,
        performanceMode: LocalizerConfiguration.PerformanceMode = .balanced,
        excludedApps: [String] = [],
        minConfidence: Float = 0.7,
        translationDelay: TimeInterval = 0.3
    ) -> LocalizerConfiguration {
        var config = LocalizerConfiguration()
        config.isEnabled = isEnabled
        config.targetLanguage = targetLanguage
        config.translationMode = translationMode
        config.overlayStyle = overlayStyle
        config.performanceMode = performanceMode
        config.excludedApps = excludedApps
        config.minConfidence = minConfidence
        config.translationDelay = translationDelay
        return config
    }
    
    /// Creates a LocalizerState with test values
    public static func makeLocalizerState(
        isScanning: Bool = false,
        currentSnapshot: ScreenTextSnapshot? = nil,
        translatedCount: Int = 0,
        currentApp: String? = nil,
        lastError: LocalizerError? = nil
    ) -> LocalizerState {
        var state = LocalizerState()
        state.isScanning = isScanning
        state.currentSnapshot = currentSnapshot
        state.translatedCount = translatedCount
        state.currentApp = currentApp
        state.lastError = lastError
        return state
    }
    
    /// Creates a CGRect with random but valid values
    public static func randomRect(
        maxX: CGFloat = 390,
        maxY: CGFloat = 844,
        maxWidth: CGFloat = 200,
        maxHeight: CGFloat = 100
    ) -> CGRect {
        CGRect(
            x: CGFloat.random(in: 0..<maxX),
            y: CGFloat.random(in: 0..<maxY),
            width: CGFloat.random(in: 10..<maxWidth),
            height: CGFloat.random(in: 10..<maxHeight)
        )
    }
    
    /// Creates multiple TextElements for batch testing
    public static func makeTextElements(count: Int, translated: Bool = true) -> [TextElement] {
        (0..<count).map { index in
            makeTextElement(
                id: UUID(),
                boundingBox: CGRect(x: CGFloat(index * 50), y: CGFloat(index * 50), width: 100, height: 30),
                originalText: "Text element \(index)",
                translatedText: translated ? "Переведен \(index)" : nil,
                confidence: Float.random(in: 0.7...1.0)
            )
        }
    }
    
    /// Waits for an async condition with timeout
    public static func waitFor(
        timeout: TimeInterval = 5.0,
        interval: TimeInterval = 0.05,
        condition: @escaping () async -> Bool
    ) async throws {
        let startTime = Date()
        while Date().timeIntervalSince(startTime) < timeout {
            if await condition() { return }
            try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
        throw TestError.timeout("Condition not met within \(timeout) seconds")
    }
    
    /// Asserts that an async operation completes within a time limit
    public static func assertCompletesWithin<T>(
        _ timeout: TimeInterval = 5.0,
        operation: @escaping () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw TestError.timeout("Operation timed out after \(timeout) seconds")
            }
            
            guard let result = try await group.next() else {
                throw TestError.unexpected("No result from task group")
            }
            group.cancelAll()
            return result
        }
    }
}

/// Test errors
public enum TestError: Error, LocalizedError {
    case timeout(String)
    case unexpected(String)
    case setupFailed(String)
    
    public var errorDescription: String? {
        switch self {
        case .timeout(let msg): return "Timeout: \(msg)"
        case .unexpected(let msg): return "Unexpected: \(msg)"
        case .setupFailed(let msg): return "Setup failed: \(msg)"
        }
    }
}

/// Async sequence helpers for testing
public extension AsyncSequence {
    /// Collects all elements from an async sequence into an array
    func collect() async rethrows -> [Element] {
        var result: [Element] = []
        for try await element in self {
            result.append(element)
        }
        return result
    }
    
    /// Takes the first n elements
    func take(_ count: Int) async rethrows -> [Element] {
        var result: [Element] = []
        var taken = 0
        for try await element in self {
            result.append(element)
            taken += 1
            if taken >= count { break }
        }
        return result
    }
}

/// Publisher helpers for testing
public extension Publisher where Failure == Never {
    /// Collects values from a publisher into an array
    func collectValues() async -> [Output] {
        var values: [Output] = []
        for await value in self.values {
            values.append(value)
        }
        return values
    }
    
    /// Takes the first n values
    func takeValues(_ count: Int) async -> [Output] {
        var values: [Output] = []
        for await value in self.values {
            values.append(value)
            if values.count >= count { break }
        }
        return values
    }
}

/// CGImage helper for testing
public extension TestHelpers {
    /// Creates a simple test CGImage
    static func makeTestCGImage(
        width: Int = 100,
        height: Int = 100,
        color: UIColor = .white
    ) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let image = renderer.image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return image.cgImage
    }
    
    /// Creates a test CGImage with text-like pattern
    static func makeTextPatternCGImage(width: Int = 200, height: Int = 100) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let image = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            
            // Draw some dark rectangles to simulate text
            UIColor.black.setFill()
            for i in 0..<5 {
                let y = CGFloat(i * 20 + 10)
                context.fill(CGRect(x: 10, y: y, width: 150, height: 12))
            }
        }
        return image.cgImage
    }
}
