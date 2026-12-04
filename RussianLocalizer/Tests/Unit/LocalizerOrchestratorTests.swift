import Testing
import Foundation
import Combine
@testable import RussianLocalizerCore

@Suite("LocalizerOrchestrator Tests")
struct LocalizerOrchestratorTests {
    
    var mockConfigStore: MockConfigurationStore!
    var mockPermissionManager: MockPermissionManager!
    var mockAccessibilityExtractor: MockTextExtractor!
    var mockVisionExtractor: MockVisionOCRExtractor!
    var mockTranslator: MockTranslator!
    var mockOverlayController: MockOverlayController!
    var orchestrator: LocalizerOrchestratorImpl!
    
    init() {
        mockConfigStore = MockConfigurationStore()
        mockPermissionManager = MockPermissionManager()
        mockAccessibilityExtractor = MockTextExtractor()
        mockVisionExtractor = MockVisionOCRExtractor()
        mockTranslator = MockTranslator()
        mockOverlayController = MockOverlayController()
        
        orchestrator = LocalizerOrchestratorImpl(
            configurationStore: mockConfigStore,
            permissionManager: mockPermissionManager,
            accessibilityExtractor: mockAccessibilityExtractor,
            visionExtractor: mockVisionExtractor,
            translator: mockTranslator,
            overlayController: mockOverlayController
        )
    }
    
    @Test("LocalizerOrchestrator initial state")
    func localizerOrchestratorInitialState() async {
        let state = await orchestrator.state
        #expect(state.isScanning == false)
        #expect(state.translatedCount == 0)
        #expect(state.currentApp == nil)
        #expect(state.lastError == nil)
    }
    
    @Test("LocalizerOrchestrator start with granted permissions")
    func localizerOrchestratorStartGranted() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockPermissionManager.setScreenCaptureStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        
        let state = await orchestrator.state
        #expect(state.isScanning == true)
        #expect(mockAccessibilityExtractor.startCallCount == 1)
        #expect(mockVisionExtractor.startCallCount == 1)
    }
    
    @Test("LocalizerOrchestrator start with denied accessibility throws")
    func localizerOrchestratorStartDeniedAccessibility() async {
        mockPermissionManager.setAccessibilityStatus(.denied)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        await #expect(throws: LocalizerError.accessibilityPermissionDenied) {
            try await orchestrator.start()
        }
        
        let state = await orchestrator.state
        #expect(state.isScanning == false)
        #expect(state.lastError == .accessibilityPermissionDenied)
    }
    
    @Test("LocalizerOrchestrator start with notDetermined accessibility succeeds")
    func localizerOrchestratorStartNotDetermined() async throws {
        mockPermissionManager.setAccessibilityStatus(.notDetermined)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        
        let state = await orchestrator.state
        #expect(state.isScanning == true)
        #expect(mockAccessibilityExtractor.startCallCount == 1)
    }
    
    @Test("LocalizerOrchestrator stop")
    func localizerOrchestratorStop() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        await orchestrator.stop()
        
        let state = await orchestrator.state
        #expect(state.isScanning == false)
        #expect(mockAccessibilityExtractor.stopCallCount == 1)
        #expect(mockVisionExtractor.stopCallCount == 1)
        #expect(mockOverlayController.hideCallCount == 1)
    }
    
    @Test("LocalizerOrchestrator toggle updates configuration")
    func localizerOrchestratorToggle() async {
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        await orchestrator.toggle()
        
        let config = await mockConfigStore.configuration
        #expect(config.isEnabled == false)
        #expect(mockConfigStore.updateCallCountValue == 1)
    }
    
    @Test("LocalizerOrchestrator translateSelection")
    func localizerOrchestratorTranslateSelection() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        
        // Set up a snapshot with elements
        let elements = [
            TestHelpers.makeTextElement(
                id: UUID(),
                boundingBox: CGRect(x: 10, y: 10, width: 100, height: 30),
                originalText: "Hello"
            )
        ]
        let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
        mockAccessibilityExtractor.emitSnapshot(snapshot)
        
        // Wait for snapshot to be processed
        try await Task.sleep(nanoseconds: 100_000_000)
        
        let translation = await orchestrator.translateSelection(at: CGPoint(x: 20, y: 20))
        
        #expect(translation != nil)
        #expect(mockTranslator.translateCallCount >= 1)
    }
    
    @Test("LocalizerOrchestrator translateSelection returns nil for no element at point")
    func localizerOrchestratorTranslateSelectionNoElement() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        
        let elements = [
            TestHelpers.makeTextElement(
                boundingBox: CGRect(x: 100, y: 100, width: 100, height: 30),
                originalText: "Far away"
            )
        ]
        let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
        mockAccessibilityExtractor.emitSnapshot(snapshot)
        
        try await Task.sleep(nanoseconds: 100_000_000)
        
        let translation = await orchestrator.translateSelection(at: CGPoint(x: 10, y: 10))
        
        #expect(translation == nil)
    }
    
    @Test("LocalizerOrchestrator state publisher emits changes")
    func localizerOrchestratorStatePublisher() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        var states: [LocalizerState] = []
        let task = Task {
            for await state in await orchestrator.statePublisher.values {
                states.append(state)
                if states.count >= 2 { break }
            }
        }
        
        try await orchestrator.start()
        await task.value
        
        #expect(states.count >= 2)
        #expect(states[0].isScanning == false)
        #expect(states[1].isScanning == true)
    }
    
    @Test("LocalizerOrchestrator watches configuration changes")
    func localizerOrchestratorWatchesConfig() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        
        // Change overlay style via config
        await mockConfigStore.update { config in
            config.overlayStyle = .tooltip
        }
        
        try await Task.sleep(nanoseconds: 200_000_000)
        
        #expect(mockOverlayController.setStyleCallCount >= 1)
        #expect(mockOverlayController.lastStyle == .tooltip)
    }
    
    @Test("LocalizerOrchestrator stops when config disabled")
    func localizerOrchestratorStopsWhenDisabled() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        
        try await orchestrator.start()
        
        let stateBefore = await orchestrator.state
        #expect(stateBefore.isScanning == true)
        
        await mockConfigStore.update { config in
            config.isEnabled = false
        }
        
        try await Task.sleep(nanoseconds: 200_000_000)
        
        let stateAfter = await orchestrator.state
        #expect(stateAfter.isScanning == false)
    }
    
    @Test("LocalizerOrchestrator translation pipeline processes snapshots")
    func localizerOrchestratorTranslationPipeline() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(
            isEnabled: true,
            minConfidence: 0.5
        ))
        mockTranslator.setBatchTranslations(["Перевод 1", "Перевод 2"])
        
        try await orchestrator.start()
        
        let elements = [
            TestHelpers.makeTextElement(
                id: UUID(),
                originalText: "Text 1",
                translatedText: nil,
                confidence: 0.9
            ),
            TestHelpers.makeTextElement(
                id: UUID(),
                originalText: "Text 2",
                translatedText: nil,
                confidence: 0.8
            )
        ]
        let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
        mockAccessibilityExtractor.emitSnapshot(snapshot)
        
        try await Task.sleep(nanoseconds: 300_000_000)
        
        #expect(mockTranslator.translateBatchCallCount >= 1)
        #expect(mockOverlayController.showCallCount >= 1)
        
        let state = await orchestrator.state
        #expect(state.translatedCount >= 2)
    }
    
    @Test("LocalizerOrchestrator filters by confidence threshold")
    func localizerOrchestratorConfidenceFilter() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(
            isEnabled: true,
            minConfidence: 0.9
        ))
        
        try await orchestrator.start()
        
        let elements = [
            TestHelpers.makeTextElement(
                id: UUID(),
                originalText: "High confidence",
                translatedText: nil,
                confidence: 0.95
            ),
            TestHelpers.makeTextElement(
                id: UUID(),
                originalText: "Low confidence",
                translatedText: nil,
                confidence: 0.5
            )
        ]
        let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
        mockAccessibilityExtractor.emitSnapshot(snapshot)
        
        try await Task.sleep(nanoseconds: 300_000_000)
        
        // Only high confidence should be translated
        #expect(mockTranslator.translateBatchCallCount >= 1)
        if let request = mockTranslator.lastBatchTranslateRequest {
            #expect(request.texts.count == 1)
            #expect(request.texts[0] == "High confidence")
        }
    }
    
    @Test("LocalizerOrchestrator handles translation errors")
    func localizerOrchestratorTranslationError() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(isEnabled: true))
        mockTranslator.shouldThrowOnBatchTranslate = true
        
        try await orchestrator.start()
        
        let elements = [
            TestHelpers.makeTextElement(originalText: "Error test", translatedText: nil)
        ]
        let snapshot = TestHelpers.makeScreenTextSnapshot(elements: elements)
        mockAccessibilityExtractor.emitSnapshot(snapshot)
        
        try await Task.sleep(nanoseconds: 300_000_000)
        
        let state = await orchestrator.state
        #expect(state.lastError == .translationUnavailable)
    }
}

@Suite("LocalizerOrchestrator Performance Mode Tests")
struct LocalizerOrchestratorPerformanceModeTests {
    
    var mockConfigStore: MockConfigurationStore!
    var mockPermissionManager: MockPermissionManager!
    var mockAccessibilityExtractor: MockTextExtractor!
    var mockVisionExtractor: MockVisionOCRExtractor!
    var mockTranslator: MockTranslator!
    var mockOverlayController: MockOverlayController!
    var orchestrator: LocalizerOrchestratorImpl!
    
    init() {
        mockConfigStore = MockConfigurationStore()
        mockPermissionManager = MockPermissionManager()
        mockAccessibilityExtractor = MockTextExtractor()
        mockVisionExtractor = MockVisionOCRExtractor()
        mockTranslator = MockTranslator()
        mockOverlayController = MockOverlayController()
        
        orchestrator = LocalizerOrchestratorImpl(
            configurationStore: mockConfigStore,
            permissionManager: mockPermissionManager,
            accessibilityExtractor: mockAccessibilityExtractor,
            visionExtractor: mockVisionExtractor,
            translator: mockTranslator,
            overlayController: mockOverlayController
        )
    }
    
    @Test("LocalizerOrchestrator powerSave mode disables vision extractor")
    func localizerOrchestratorPowerSaveDisablesVision() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockPermissionManager.setScreenCaptureStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(
            isEnabled: true,
            performanceMode: .powerSave
        ))
        
        try await orchestrator.start()
        
        #expect(mockAccessibilityExtractor.startCallCount == 1)
        #expect(mockVisionExtractor.startCallCount == 0)
    }
    
    @Test("LocalizerOrchestrator balanced mode enables vision extractor")
    func localizerOrchestratorBalancedEnablesVision() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockPermissionManager.setScreenCaptureStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(
            isEnabled: true,
            performanceMode: .balanced
        ))
        
        try await orchestrator.start()
        
        #expect(mockAccessibilityExtractor.startCallCount == 1)
        #expect(mockVisionExtractor.startCallCount == 1)
    }
    
    @Test("LocalizerOrchestrator quality mode enables vision extractor")
    func localizerOrchestratorQualityEnablesVision() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockPermissionManager.setScreenCaptureStatus(.granted)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(
            isEnabled: true,
            performanceMode: .quality
        ))
        
        try await orchestrator.start()
        
        #expect(mockAccessibilityExtractor.startCallCount == 1)
        #expect(mockVisionExtractor.startCallCount == 1)
    }
    
    @Test("LocalizerOrchestrator vision extractor not started when screen capture denied")
    func localizerOrchestratorVisionDenied() async throws {
        mockPermissionManager.setAccessibilityStatus(.granted)
        mockPermissionManager.setScreenCaptureStatus(.denied)
        mockConfigStore.setConfiguration(TestHelpers.makeConfiguration(
            isEnabled: true,
            performanceMode: .balanced
        ))
        
        try await orchestrator.start()
        
        #expect(mockAccessibilityExtractor.startCallCount == 1)
        #expect(mockVisionExtractor.startCallCount == 0)
    }
}
