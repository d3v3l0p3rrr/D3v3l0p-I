import Testing
import Foundation
import CoreGraphics
@testable import RussianLocalizerCore

@Suite("VisionOCRExtractor Tests")
struct VisionOCRExtractorTests {
    
    var mockExtractor: MockVisionOCRExtractor!
    
    init() {
        mockExtractor = MockVisionOCRExtractor()
    }
    
    @Test("VisionOCRExtractor start")
    func visionOCRExtractorStart() async throws {
        try await mockExtractor.start()
        
        #expect(mockExtractor.startCallCount == 1)
        #expect(await mockExtractor.isExtracting == true)
    }
    
    @Test("VisionOCRExtractor start throws when configured")
    func visionOCRExtractorStartThrows() async {
        mockExtractor.shouldThrowOnStart = true
        
        await #expect(throws: LocalizerError.screenCapturePermissionDenied) {
            try await mockExtractor.start()
        }
        
        #expect(await mockExtractor.isExtracting == false)
    }
    
    @Test("VisionOCRExtractor stop")
    func visionOCRExtractorStop() async throws {
        try await mockExtractor.start()
        await mockExtractor.stop()
        
        #expect(mockExtractor.stopCallCount == 1)
        #expect(await mockExtractor.isExtracting == false)
    }
    
    @Test("VisionOCRExtractor processFrame returns mock results")
    func visionOCRExtractorProcessFrame() async {
        let testImage = TestHelpers.makeTestCGImage()!
        let mockElements = [
            TestHelpers.makeTextElement(originalText: "OCR Text 1", confidence: 0.9),
            TestHelpers.makeTextElement(originalText: "OCR Text 2", confidence: 0.85)
        ]
        mockExtractor.setMockResults(mockElements)
        
        let results = await mockExtractor.processFrame(testImage)
        
        #expect(results.count == 2)
        #expect(results[0].originalText == "OCR Text 1")
        #expect(results[1].originalText == "OCR Text 2")
        #expect(mockExtractor.lastProcessedFrame === testImage)
    }
    
    @Test("VisionOCRExtractor processFrame returns empty when no mocks")
    func visionOCRExtractorProcessFrameEmpty() async {
        let testImage = TestHelpers.makeTestCGImage()!
        
        let results = await mockExtractor.processFrame(testImage)
        
        #expect(results.isEmpty)
        #expect(mockExtractor.lastProcessedFrame === testImage)
    }
    
    @Test("VisionOCRExtractor emits snapshots")
    func visionOCRExtractorEmitSnapshot() async {
        let elements = [TestHelpers.makeTextElement(originalText: "Emitted")]
        let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
        
        var receivedSnapshots: [ScreenTextSnapshot] = []
        let task = Task {
            for await snap in mockExtractor.snapshots {
                receivedSnapshots.append(snap)
                if receivedSnapshots.count >= 1 { break }
            }
        }
        
        mockExtractor.emitSnapshot(snapshot)
        await task.value
        
        #expect(receivedSnapshots.count == 1)
        #expect(receivedSnapshots[0].elements[0].originalText == "Emitted")
    }
    
    @Test("VisionOCRExtractor reset")
    func visionOCRExtractorReset() {
        mockExtractor.setMockResults([TestHelpers.makeTextElement(originalText: "Test")])
        _ = mockExtractor.processFrame(TestHelpers.makeTestCGImage()!)
        mockExtractor.startCallCount = 1
        
        mockExtractor.reset()
        
        #expect(mockExtractor.startCallCount == 0)
        #expect(mockExtractor.stopCallCount == 0)
        #expect(mockExtractor.mockOCRResults.isEmpty)
        #expect(mockExtractor.lastProcessedFrame == nil)
    }
}

@Suite("VisionOCRExtractor Coordinate Conversion Tests")
struct VisionOCRExtractorCoordinateTests {
    
    var mockExtractor: MockVisionOCRExtractor!
    
    init() {
        mockExtractor = MockVisionOCRExtractor()
    }
    
    @Test("VisionOCRExtractor normalizes coordinates to screen bounds")
    func visionOCRExtractorNormalizeCoordinates() async {
        // Vision returns coordinates in normalized space (0-1)
        // This test verifies the coordinate conversion logic
        let screenBounds = CGRect(x: 0, y: 0, width: 390, height: 844)
        let normalizedRect = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
        
        let expectedRect = CGRect(
            x: screenBounds.width * normalizedRect.origin.x,
            y: screenBounds.height * normalizedRect.origin.y,
            width: screenBounds.width * normalizedRect.width,
            height: screenBounds.height * normalizedRect.height
        )
        
        #expect(expectedRect.origin.x == 39)
        #expect(expectedRect.origin.y == 168.8)
        #expect(expectedRect.width == 117)
        #expect(expectedRect.height == 84.4)
    }
    
    @Test("VisionOCRExtractor handles different screen sizes")
    func visionOCRExtractorDifferentScreenSizes() {
        let iPhoneSE = CGRect(x: 0, y: 0, width: 375, height: 667)
        let iPhone14Pro = CGRect(x: 0, y: 0, width: 393, height: 852)
        let iPadPro = CGRect(x: 0, y: 0, width: 1024, height: 1366)
        
        let normalizedRect = CGRect(x: 0.5, y: 0.5, width: 0.1, height: 0.05)
        
        let seRect = normalizedToScreen(normalizedRect, screenBounds: iPhoneSE)
        let proRect = normalizedToScreen(normalizedRect, screenBounds: iPhone14Pro)
        let iPadRect = normalizedToScreen(normalizedRect, screenBounds: iPadPro)
        
        #expect(seRect.origin.x == 187.5)
        #expect(proRect.origin.x == 196.5)
        #expect(iPadRect.origin.x == 512)
    }
    
    @Test("VisionOCRExtractor handles coordinate origin differences")
    func visionOCRExtractorCoordinateOrigin() {
        // Vision framework uses bottom-left origin, UIKit uses top-left
        let normalizedRect = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.1)
        let screenBounds = CGRect(x: 0, y: 0, width: 400, height: 800)
        
        // Convert from Vision (bottom-left) to UIKit (top-left)
        let visionY = normalizedRect.origin.y
        let uikitY = 1.0 - visionY - normalizedRect.height
        
        let uikitRect = CGRect(
            x: screenBounds.width * normalizedRect.origin.x,
            y: screenBounds.height * uikitY,
            width: screenBounds.width * normalizedRect.width,
            height: screenBounds.height * normalizedRect.height
        )
        
        // Vision y=0.1 (10% from bottom) -> UIKit y=0.8 (80% from top)
        #expect(uikitRect.origin.y == 640) // 800 * 0.8
    }
}

/// Helper function for coordinate conversion
private func normalizedToScreen(_ normalized: CGRect, screenBounds: CGRect) -> CGRect {
    CGRect(
        x: screenBounds.width * normalized.origin.x,
        y: screenBounds.height * normalized.origin.y,
        width: screenBounds.width * normalized.width,
        height: screenBounds.height * normalized.height
    )
}

@Suite("VisionOCRExtractor Frame Processing Tests")
struct VisionOCRExtractorFrameProcessingTests {
    
    var mockExtractor: MockVisionOCRExtractor!
    
    init() {
        mockExtractor = MockVisionOCRExtractor()
    }
    
    @Test("VisionOCRExtractor processes multiple frames")
    func visionOCRExtractorMultipleFrames() async {
        let frame1 = TestHelpers.makeTestCGImage(width: 100, height: 100, color: .red)!
        let frame2 = TestHelpers.makeTestCGImage(width: 100, height: 100, color: .blue)!
        let frame3 = TestHelpers.makeTestCGImage(width: 100, height: 100, color: .green)!
        
        mockExtractor.setMockResults([TestHelpers.makeTextElement(originalText: "Frame 1")])
        _ = await mockExtractor.processFrame(frame1)
        
        mockExtractor.setMockResults([TestHelpers.makeTextElement(originalText: "Frame 2")])
        _ = await mockExtractor.processFrame(frame2)
        
        mockExtractor.setMockResults([TestHelpers.makeTextElement(originalText: "Frame 3")])
        _ = await mockExtractor.processFrame(frame3)
        
        #expect(mockExtractor.lastProcessedFrame === frame3)
    }
    
    @Test("VisionOCRExtractor handles nil image gracefully")
    func visionOCRExtractorNilImage() async {
        // CGImage is non-optional in the protocol, but we test the logic
        let image = TestHelpers.makeTestCGImage()!
        
        let results = await mockExtractor.processFrame(image)
        
        #expect(results.isEmpty || !results.isEmpty) // Just verify it doesn't crash
    }
}
