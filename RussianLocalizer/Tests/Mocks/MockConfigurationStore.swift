import Foundation
import Combine
@testable import RussianLocalizerCore

/// Mock ConfigurationStore for testing
public final class MockConfigurationStore: ConfigurationStore, @unchecked Sendable {
    private let subject = CurrentValueSubject<LocalizerConfiguration, Never>(LocalizerConfiguration())
    private var updateCallCount = 0
    private var resetCallCount = 0
    public private(set) var lastUpdatedConfig: LocalizerConfiguration?
    
    public var configuration: LocalizerConfiguration {
        get async { subject.value }
    }
    
    public var configurationPublisher: AnyPublisher<LocalizerConfiguration, Never> {
        subject.eraseToAnyPublisher()
    }
    
    public init(initialConfig: LocalizerConfiguration = LocalizerConfiguration()) {
        subject.send(initialConfig)
    }
    
    public func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async {
        updateCallCount += 1
        var config = subject.value
        block(&config)
        lastUpdatedConfig = config
        subject.send(config)
    }
    
    public func reset() async {
        resetCallCount += 1
        let defaultConfig = LocalizerConfiguration()
        subject.send(defaultConfig)
    }
    
    // Test helpers
    public var updateCallCountValue: Int { updateCallCount }
    public var resetCallCountValue: Int { resetCallCount }
    
    public func setConfiguration(_ config: LocalizerConfiguration) {
        subject.send(config)
    }
}

/// Mock ConfigurationStore with simulated persistence
public final class PersistentMockConfigurationStore: ConfigurationStore, @unchecked Sendable {
    private let subject = CurrentValueSubject<LocalizerConfiguration, Never>(LocalizerConfiguration())
    private var storage: [String: Data] = [:]
    private let configKey = "RussianLocalizer.Configuration"
    private let suiteName: String
    
    public var configuration: LocalizerConfiguration {
        get async { subject.value }
    }
    
    public var configurationPublisher: AnyPublisher<LocalizerConfiguration, Never> {
        subject.eraseToAnyPublisher()
    }
    
    public init(suiteName: String = "test.mock.config") {
        self.suiteName = suiteName
        loadConfiguration()
    }
    
    public func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async {
        var config = subject.value
        block(&config)
        saveConfiguration(config)
        subject.send(config)
    }
    
    public func reset() async {
        let defaultConfig = LocalizerConfiguration()
        saveConfiguration(defaultConfig)
        subject.send(defaultConfig)
    }
    
    private func loadConfiguration() {
        guard let data = storage[configKey] else { return }
        do {
            let config = try JSONDecoder().decode(LocalizerConfiguration.self, from: data)
            subject.send(config)
        } catch {
            // Ignore decode errors, use defaults
        }
    }
    
    private func saveConfiguration(_ config: LocalizerConfiguration) {
        do {
            let data = try JSONEncoder().encode(config)
            storage[configKey] = data
        } catch {
            // Ignore encode errors
        }
    }
    
    // Test helper to simulate app group sync
    public func simulateExternalUpdate(_ config: LocalizerConfiguration) {
        saveConfiguration(config)
        subject.send(config)
    }
    
    public func getStoredData() -> Data? {
        storage[configKey]
    }
}
