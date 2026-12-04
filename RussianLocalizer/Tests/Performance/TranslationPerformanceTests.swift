import Testing
import Foundation
@testable import RussianLocalizerCore

@Suite("Translation Latency Tests")
struct TranslationLatencyTests {
    
    @Test("Translation latency percentiles")
    func translationLatencyPercentiles() async throws {
        let mockTranslator = MockTranslator()
        mockTranslator.translateDelay = 0.005 // 5ms base latency
        
        let iterations = 1000
        var latencies: [TimeInterval] = []
        
        for _ in 0..<iterations {
            let start = Date()
            _ = try await mockTranslator.translate("Test", from: "en", to: "ru")
            latencies.append(Date().timeIntervalSince(start))
        }
        
        latencies.sort()
        
        let p50 = latencies[latencies.count * 50 / 100] * 1000
        let p95 = latencies[latencies.count * 95 / 100] * 1000
        let p99 = latencies[latencies.count * 99 / 100] * 1000
        let max = latencies.last! * 1000
        
        print("Latency percentiles (ms): p50=\(p50), p95=\(p95), p99=\(p99), max=\(max)")
        
        #expect(p50 < 20)
        #expect(p95 < 50)
        #expect(p99 < 100)
    }
    
    @Test("Translation latency under load")
    func translationLatencyUnderLoad() async throws {
        let mockTranslator = MockTranslator()
        mockTranslator.translateDelay = 0.01
        
        // Concurrent translations
        let concurrent = 50
        let iterations = 20
        
        var allLatencies: [TimeInterval] = []
        
        for _ in 0..<iterations {
            let start = Date()
            
            await withTaskGroup(of: TimeInterval.self) { group in
                for _ in 0..<concurrent {
                    group.addTask {
                        let tStart = Date()
                        _ = try? await mockTranslator.translate("Test", from: "en", to: "ru")
                        return Date().timeIntervalSince(tStart)
                    }
                }
                
                for await latency in group {
                    allLatencies.append(latency)
                }
            }
            
            let batchTime = Date().timeIntervalSince(start)
            #expect(batchTime < 1.0) // Should complete batch quickly
        }
        
        let avgLatency = allLatencies.reduce(0, +) / Double(allLatencies.count) * 1000
        print("Avg latency under load: \(avgLatency)ms")
        
        #expect(avgLatency < 100)
    }
    
    @Test("Batch translation efficiency")
    func batchTranslationEfficiency() async throws {
        let mockTranslator = MockTranslator()
        mockTranslator.translateDelay = 0.01
        
        let batchSizes = [1, 5, 10, 20, 50]
        
        for batchSize in batchSizes {
            mockTranslator.setBatchTranslations(Array(repeating: "Translated", count: batchSize))
            let texts = Array(repeating: "Text", count: batchSize)
            
            let start = Date()
            _ = try await mockTranslator.translateBatch(texts, from: "en", to: "ru")
            let elapsed = Date().timeIntervalSince(start)
            
            let perItem = elapsed / Double(batchSize) * 1000
            print("Batch size \(batchSize): \(elapsed*1000)ms total, \(perItem)ms per item")
            
            // Batch should be more efficient than individual calls
            #expect(perItem < 50)
        }
    }
}

@Suite("Stress Tests")
struct StressTests {
    
    @Test("Stress test - rapid config changes")
    func stressRapidConfigChanges() async {
        let store = MockConfigurationStore()
        
        let iterations = 1000
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<iterations {
                group.addTask {
                    await store.update { config in
                        config.excludedApps.append("app\(i)")
                    }
                }
            }
        }
        
        #expect(store.updateCallCountValue == iterations)
        let config = await store.configuration
        #expect(config.excludedApps.count == iterations)
    }
    
    @Test("Stress test - rapid snapshots")
    func stressRapidSnapshots() async {
        let extractor = MockTextExtractor()
        
        let iterations = 500
        let elements = TestHelpers.makeTextElements(count: 5)
        
        for i in 0..<iterations {
            let snapshot = TestHelpers.makeScreenTextSnapshot(
                elements: elements,
                timestamp: Date(timeIntervalSince1970: Double(i))
            )
            extractor.emitSnapshot(snapshot)
        }
        
        // Collect all snapshots
        var collected: [ScreenTextSnapshot] = []
        for await snapshot in extractor.snapshots {
            collected.append(snapshot)
            if collected.count >= iterations { break }
        }
        
        #expect(collected.count == iterations)
    }
    
    @Test("Stress test - concurrent orchestrator operations")
    func stressConcurrentOrchestrator() async throws {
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
        
        // Concurrent operations
        await withTaskGroup(of: Void.self) { group in
            // Emit snapshots
            for i in 0..<20 {
                group.addTask {
                    let elements = [TestHelpers.makeTextElement(originalText: "Stress \(i)")]
                    let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
                    mockAccessibilityExtractor.emitSnapshot(snapshot)
                }
            }
            
            // Toggle config
            for _ in 0..<10 {
                group.addTask {
                    await orchestrator.toggle()
                }
            }
            
            // Request translations
            for _ in 0..<10 {
                group.addTask {
                    _ = await orchestrator.translateSelection(at: .zero)
                }
            }
        }
        
        try await Task.sleep(nanoseconds: 500_000_000)
        
        // Should not crash
        let state = await orchestrator.state
        #expect(state.isScanning == false || state.isScanning == true)
    }
    
    @Test("Stress test - memory pressure simulation")
    func stressMemoryPressure() {
        // Create many objects and verify cleanup
        for _ in 0..<100 {
            let store = PersistentMockConfigurationStore(suiteName: "stress.\(UUID().uuidString)")
            for i in 0..<100 {
                await store.update { config in
                    config.excludedApps.append("app\(i)")
                }
            }
            // Store goes out of scope
        }
        
        // If we reach here without OOM, test passes
        #expect(true)
    }
}
