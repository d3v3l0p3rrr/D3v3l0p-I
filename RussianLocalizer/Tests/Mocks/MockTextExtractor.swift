import Foundation
@testable import RussianLocalizerCore

/// Mock TextExtractor for testing
public final class MockTextExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation

    public var startCallCount = 0
    public var stopCallCount = 0
    public var shouldThrowOnStart = false
    public var isExtractingValue = false
    public private(set) var lastSnapshot: ScreenTextSnapshot?

    public var isExtracting: Bool {
        get async { isExtractingValue }
    }

    public init() {
        (self.snapshots, self.continuation) = AsyncStream.makeStream()
    }

    public func start() async throws {
        startCallCount += 1
        isExtractingValue = true

        if shouldThrowOnStart {
            isExtractingValue = false
            throw LocalizerError.accessibilityPermissionDenied
        }
    }

    public func stop() async {
        stopCallCount += 1
        isExtractingValue = false
        continuation.finish()
    }

    // Test helpers
    public func emitSnapshot(_ snapshot: ScreenTextSnapshot) {
        lastSnapshot = snapshot
        continuation.yield(snapshot)
    }

    public func emitSnapshots(_ snapshots: [ScreenTextSnapshot]) {
        for snapshot in snapshots {
            emitSnapshot(snapshot)
        }
    }

    public func finish() {
        continuation.finish()
    }

    public func reset() {
        startCallCount = 0
        stopCallCount = 0
        shouldThrowOnStart = false
        isExtractingValue = false
        lastSnapshot = nil
    }
}

/// Mock VisionOCRExtractor for testing (conforms to TextExtractor protocol)
public final class MockVisionOCRExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation

    public var startCallCount = 0
    public var stopCallCount = 0
    public var shouldThrowOnStart = false
    public var isExtractingValue = false
    public var lastProcessedFrame: CGImage?
    public var mockOCRResults: [TextElement] = []

    public var isExtracting: Bool {
        get async { isExtractingValue }
    }

    public init() {
        (self.snapshots, self.continuation) = AsyncStream.makeStream()
    }

    public func start() async throws {
        startCallCount += 1
        isExtractingValue = true

        if shouldThrowOnStart {
            isExtractingValue = false
            throw LocalizerError.screenCapturePermissionDenied
        }
    }

    public func stop() async {
        stopCallCount += 1
        isExtractingValue = false
        continuation.finish()
    }

    // Note: VisionOCRExtractor has processFrame method but TextExtractor protocol doesn't
    // This is a test-only method for the mock
    public func processFrame(_ image: CGImage) async -> [TextElement] {
        lastProcessedFrame = image
        return mockOCRResults
    }

    // Test helpers
    public func emitSnapshot(_ snapshot: ScreenTextSnapshot) {
        continuation.yield(snapshot)
    }

    public func setMockResults(_ elements: [TextElement]) {
        mockOCRResults = elements
    }

    public func reset() {
        startCallCount = 0
        stopCallCount = 0
        shouldThrowOnStart = false
        isExtractingValue = false
        lastProcessedFrame = nil
        mockOCRResults = []
    }
}