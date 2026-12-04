import Foundation
import Combine
@testable import RussianLocalizerCore

/// Mock LocalizerOrchestrator for testing
public final class MockLocalizerOrchestrator: LocalizerOrchestrator, @unchecked Sendable {
    private let stateSubject = CurrentValueSubject<LocalizerState, Never>(LocalizerState())
    
    public var startCallCount = 0
    public var stopCallCount = 0
    public var toggleCallCount = 0
    public var translateSelectionCallCount = 0
    public var shouldThrowOnStart = false
    public var mockTranslateSelectionResult: String? = "Mock translation"
    public var mockState: LocalizerState = LocalizerState()
    
    public var state: LocalizerState {
        get async { stateSubject.value }
    }
    
    public var statePublisher: AnyPublisher<LocalizerState, Never> {
        stateSubject.eraseToAnyPublisher()
    }
    
    public init() {}
    
    public func start() async throws {
        startCallCount += 1
        if shouldThrowOnStart {
            throw LocalizerError.accessibilityPermissionDenied
        }
        mockState.isScanning = true
        stateSubject.send(mockState)
    }
    
    public func stop() async {
        stopCallCount += 1
        mockState.isScanning = false
        stateSubject.send(mockState)
    }
    
    public func toggle() async {
        toggleCallCount += 1
        mockState.isScanning.toggle()
        stateSubject.send(mockState)
    }
    
    public func translateSelection(at point: CGPoint) async -> String? {
        translateSelectionCallCount += 1
        return mockTranslateSelectionResult
    }
    
    // Test helpers
    public func setState(_ state: LocalizerState) {
        mockState = state
        stateSubject.send(state)
    }
    
    public func updateState(_ block: (inout LocalizerState) -> Void) {
        var state = mockState
        block(&state)
        mockState = state
        stateSubject.send(state)
    }
    
    public func reset() {
        startCallCount = 0
        stopCallCount = 0
        toggleCallCount = 0
        translateSelectionCallCount = 0
        shouldThrowOnStart = false
        mockTranslateSelectionResult = "Mock translation"
        mockState = LocalizerState()
        stateSubject.send(mockState)
    }
}
