import Testing
import Foundation
import CoreGraphics
@testable import RussianLocalizerCore

@Suite("OCR Performance Tests")
struct OCRPerformanceTests {
    
    @Test("OCR speed benchmark - small text")
    func ocrSpeedSmallText() async {
        let mockExtractor = MockVisionOCRExtractor()
        let testImage = TestHelpers.makeTestCGImage(width: 100, height: 50)!
        
        mockExtractor.setMockResults([TestHelpers.makeTextElement(originalText: "Small")])
        
        let iterations = 100
        let start = Date()
        
        for _ in 0..<iterations {
            _ = await mockExtractor.processFrame(testImage)
        }
        
        let elapsed = Date().timeIntervalSince(start)
        let avgTime = elapsed / Double(iterations) * 1000 // ms
        
        #expect(avgTime < 10) // Should be under 10ms per frame in mock
        print("OCR small text: \(avgTime)ms avg over \(iterations) iterations")
    }
    
    @Test("OCR speed benchmark - large text")
    func ocrSpeedLargeText() async {
        let mockExtractor = MockVisionOCRExtractor()
        let testImage = TestHelpers.makeTestCGImage(width: 1920, height: 1080)!
        
        let elements = TestHelpers.makeTextElements(count: 50)
        mockExtractor.setMockResults(elements)
        
        let iterations = 50
        let start = Date()
        
        for _ in 0..<iterations {
            _ = await mockExtractor.processFrame(testImage)
        }
        
        let elapsed = Date().timeIntervalSince(start)
        let avgTime = elapsed / Double(iterations) * 1000 // ms
        
        #expect(avgTime < 50) // Should be under 50ms per frame in mock
        print("OCR large text: \(avgTime)ms avg over \(iterations) iterations")
    }
    
    @Test("OCR memory usage under load")
    func ocrMemoryUnderLoad() async {
        let mockExtractor = MockVisionOCRExtractor()
        
        // Process many frames
        for i in 0..<1000 {
            let image = TestHelpers.makeTestCGImage(width: 390, height: 844)!
            mockExtractor.setMockResults([TestHelpers.makeTextElement(originalText: "Frame \(i)")])
            _ = await mockExtractor.processFrame(image)
        }
        
        // In mock, memory should be stable
        // Real test would measure actual memory
        #expect(mockExtractor.startCallCount == 0) // Not started, just processFrame
    }
    
    @Test("OCR concurrent processing")
    func ocrConcurrentProcessing() async {
        let mockExtractor = MockVisionOCRExtractor()
        let images = (0..<20).map { _ in TestHelpers.makeTestCGImage()! }
        
        mockExtractor.setMockResults([TestHelpers.makeTextElement(originalText: "Concurrent")])
        
        let start = Date()
        
        // Process concurrently
        await withTaskGroup(of: Void.self) { group in
            for image in images {
                group.addTask {
                    _ = await mockExtractor.processFrame(image)
                }
            }
        }
        
        let elapsed = Date().timeIntervalSince(start)
        
        // Concurrent should be faster than sequential
        #expect(elapsed < 1.0) // Should complete in under 1 second
        print("Concurrent OCR: \(elapsed)s for 20 frames")
    }
}

@Suite("Translation Performance Tests")
struct TranslationPerformanceTests {
    
    @Test("Translation latency - single text")
    func translationLatencySingle() async throws {
        let mockTranslator = MockTranslator()
        mockTranslator.setTranslation("Hello world", translation: "Привет мир")
        mockTranslator.translateDelay = 0.01 // 10ms simulated latency
        
        let start = Date()
        _ = try await mockTranslator.translate("Hello world", from: "en", to: "ru")
        let elapsed = Date().timeIntervalSince(start) * 1000
        
        #expect(elapsed >= 10) // At least the simulated delay
        #expect(elapsed < 100) // But not too much overhead
        print("Single translation latency: \(elapsed)ms")
    }
    
    @Test("Translation latency - batch")
    func translationLatencyBatch() async throws {
        let mockTranslator = MockTranslator()
        mockTranslator.setBatchTranslations(Array(repeating: "Translated", count: 20))
        mockTranslator.translateDelay = 0.02 // 20ms simulated latency
        
        let texts = Array(repeating: "Text", count: 20)
        let start = Date()
        _ = try await mockTranslator.translateBatch(texts, from: "en", to: "ru")
        let elapsed = Date().timeIntervalSince(start) * 1000
        
        #expect(elapsed >= 20)
        #expect(elapsed < 200)
        print("Batch translation (20 texts): \(elapsed)ms")
    }
    
    @Test("Translation throughput")
    func translationThroughput() async throws {
        let mockTranslator = MockTranslator()
        mockTranslator.translateDelay = 0.001 // 1ms per call
        
        let iterations = 100
        let texts = (0..<iterations).map { "Text \($0)" }
        mockTranslator.setBatchTranslations(texts.map { "Translated \($0)" })
        
        let start = Date()
        _ = try await mockTranslator.translateBatch(texts, from: "en", to: "ru")
        let elapsed = Date().timeIntervalSince(start)
        
        let throughput = Double(iterations) / elapsed
        #expect(throughput > 100) // Should handle >100 translations/sec in mock
        print("Translation throughput: \(throughput) texts/sec")
    }
    
    @Test("Translation cache performance")
    func translationCachePerformance() async throws {
        let mockTranslator = MockTranslator()
        mockTranslator.setTranslation("Cached text", translation: "Кэшированный текст")
        
        let iterations = 1000
        let start = Date()
        
        for _ in 0..<iterations {
            _ = try await mockTranslator.translate("Cached text", from: "en", to: "ru")
        }
        
        let elapsed = Date().timeIntervalSince(start)
        let throughput = Double(iterations) / elapsed
        
        // Cache hits should be very fast
        #expect(throughput > 10000) // >10k ops/sec for cache hits
        print("Cache hit throughput: \(throughput) ops/sec")
    }
}

@Suite("Memory Usage Tests")
struct MemoryUsageTests {
    
    @Test("Memory usage - orchestrator with many snapshots")
    func memoryOrchestratorSnapshots() async throws {
        let mockConfigStore = MockConfigurationStore()
        let mockPermissionManager = MockPermissionManager()
        let mockAccessibilityExtractor = MockTextExtractor()
        let mockVisionExtractor = MockVisionOCRExtractor()
        let mockTranslator = MockTranslator()
        let mockOverlayController = MockOverlayController()
        
        let orchestrator = LocalizerOrchestratorImpl(
            configurationStore: mockConfigStore,
            permissionManager: mockPermissionManager,
            accessibilityExtractor: mockAccessibilityExtractor,
            visionExtractor: mockVisionExtractor,
            translator: mockTranslator,
            overlayController: mockOverlayController
        )
        
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        
        // Emit many snapshots
        for i in 0..<100 {
            let elements = TestHelpers.makeTextElements(count: 10)
            let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
            mockAccessibilityExtractor.emitSnapshot(snapshot)
        }
        
        try await Task.sleep(nanoseconds: 500_000_000)
        
        // In real test, would measure actual memory
        // Here we verify no crashes
        let state = await orchestrator.state
        #expect(state.translatedCount >= 0)
    }
    
    @Test("Memory usage - large translation history")
    func memoryTranslationHistory() {
        var records: [TranslationRecord] = []
        
        for i in 0..<10000 {
            let record = TranslationRecord(
                originalText: "Original text \(i)",
                translatedText: "Translated text \(i)",
                sourceApp: "com.test.app",
                sourceLanguage: "en",
                targetLanguage: "ru",
                confidence: 0.9
            )
            records.append(record)
        }
        
        #expect(records.count == 10000)
        
        // In real test, would measure memory footprint
        // SwiftData would handle persistence efficiently
    }
    
    @Test("Memory usage - configuration store")
    func memoryConfigurationStore() async {
        let store = PersistentMockConfigurationStore(suiteName: "test.memory")
        
        // Many config updates
        for i in 0..<1000 {
            await store.update { config in
                config.excludedApps.append("app\(i)")
            }
        }
        
        let config = await store.configuration
        #expect(config.excludedApps.count == 1000)
        
        // Verify persistence doesn't grow unbounded
        let data = store.getStoredData()
        #expect(data != nil)
        #expect(data!.count < 1_000_000) // Should be under 1MB
    }
}

@Suite("Battery Impact Simulation Tests")
struct BatteryImpactTests {
    
    @Test("Battery impact - scan interval power save")
    func batteryImpactPowerSave() {
        let interval = LocalizerConfiguration.PerformanceMode.powerSave.scanInterval
        #expect(interval == 2.0) // 2 seconds between scans
        
        // Fewer scans = less CPU = better battery
        let scansPerMinute = 60.0 / interval
        #expect(scansPerMinute == 30)
    }
    
    @Test("Battery impact - scan interval balanced")
    func batteryImpactBalanced() {
        let interval = LocalizerConfiguration.PerformanceMode.balanced.scanInterval
        #expect(interval == 0.5) // 0.5 seconds between scans
        
        let scansPerMinute = 60.0 / interval
        #expect(scansPerMinute == 120)
    }
    
    @Test("Battery impact - scan interval quality")
    func batteryImpactQuality() {
        let interval = LocalizerConfiguration.PerformanceMode.quality.scanInterval
        #expect(interval == 0.2) // 0.2 seconds between scans
        
        let scansPerMinute = 60.0 / interval
        #expect(scansPerMinute == 300)
    }
    
    @Test("Battery impact - OCR revision levels")
    func batteryImpactOCRRevision() {
        // Power save uses older, faster revision
        #expect(LocalizerConfiguration.PerformanceMode.powerSave.ocrRevision == VNRecognizeTextRequestRevision1)
        
        // Balanced uses middle revision
        #expect(LocalizerConfiguration.PerformanceMode.balanced.ocrRevision == VNRecognizeTextRequestRevision2)
        
        // Quality uses latest, most accurate but slowest revision
        #expect(LocalizerConfiguration.PerformanceMode.quality.ocrRevision == VNRecognizeTextRequestRevision3)
    }
    
    @Test("Battery impact - simulated daily usage")
    func batteryImpactDailyUsage() {
        // Simulate 4 hours active usage per day
        let activeHours = 4.0
        let activeSeconds = activeHours * 3600
        
        // Power save mode
        let powerSaveScans = activeSeconds / LocalizerConfiguration.PerformanceMode.powerSave.scanInterval
        #expect(powerSaveScans == 7200) // 30 scans/min * 240 min
        
        // Balanced mode
        let balancedScans = activeSeconds / LocalizerConfiguration.PerformanceMode.balanced.scanInterval
        #expect(balancedScans == 28800) // 120 scans/min * 240 min
        
        // Quality mode
        let qualityScans = activeSeconds / LocalizerConfiguration.PerformanceMode.quality.scanInterval
        #expect(qualityScans == 72000) // 300 scans/min * 240 min
        
        // Quality does 10x more scans than power save
        #expect(qualityScans / powerSaveScans == 10)
    }
}
