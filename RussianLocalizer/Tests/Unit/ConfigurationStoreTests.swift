import Testing
import Foundation
import Combine
import CustomDump
@testable import RussianLocalizerCore
@testable import RussianLocalizerTests

@Suite("ConfigurationStore Tests")
struct ConfigurationStoreTests {
    
    @Test("ConfigurationStore persistence with UserDefaults")
    func configurationStorePersistence() async {
        let suiteName = "test.russianlocalizer.\(UUID().uuidString)"
        let store = ConfigurationStoreImpl(suiteName: suiteName)
        
        // Modify config
        await store.update { config in
            config.targetLanguage = .english
            config.performanceMode = .quality
            config.excludedApps = ["test.app"]
        }
        
        // Verify
        let config = await store.configuration
        #expect(config.targetLanguage == .english)
        #expect(config.performanceMode == .quality)
        #expect(config.excludedApps == ["test.app"])
        
        // Cleanup
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
    
    @Test("ConfigurationStore reset to defaults")
    func configurationStoreReset() async {
        let suiteName = "test.russianlocalizer.reset.\(UUID().uuidString)"
        let store = ConfigurationStoreImpl(suiteName: suiteName)
        
        await store.update { config in
            config.isEnabled = false
            config.targetLanguage = .spanish
        }
        
        await store.reset()
        
        let config = await store.configuration
        #expect(config.isEnabled == true)
        #expect(config.targetLanguage == .russian)
        
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
    
    @Test("ConfigurationStore concurrent access")
    func configurationStoreConcurrentAccess() async {
        let suiteName = "test.russianlocalizer.concurrent.\(UUID().uuidString)"
        let store = ConfigurationStoreImpl(suiteName: suiteName)
        
        // Perform concurrent updates
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<100 {
                group.addTask {
                    await store.update { config in
                        config.excludedApps.append("app\(i)")
                    }
                }
            }
        }
        
        let config = await store.configuration
        #expect(config.excludedApps.count == 100)
        
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
    
    @Test("ConfigurationStore configuration publisher emits changes")
    func configurationStorePublisher() async {
        let suiteName = "test.russianlocalizer.publisher.\(UUID().uuidString)"
        let store = ConfigurationStoreImpl(suiteName: suiteName)
        
        var receivedConfigs: [LocalizerConfiguration] = []
        let task = Task {
            for await config in await store.configurationPublisher.values {
                receivedConfigs.append(config)
                if receivedConfigs.count >= 3 { break }
            }
        }
        
        // Give publisher time to subscribe
        try? await Task.sleep(nanoseconds: 100_000_000)
        
        await store.update { $0.targetLanguage = .english }
        await store.update { $0.targetLanguage = .spanish }
        await store.update { $0.targetLanguage = .russian }
        
        await task.value
        
        #expect(receivedConfigs.count >= 3)
        #expect(receivedConfigs[1].targetLanguage == .english)
        #expect(receivedConfigs[2].targetLanguage == .spanish)
        #expect(receivedConfigs[3].targetLanguage == .russian)
        
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
    
    @Test("ConfigurationStore App Groups sync simulation")
    func configurationStoreAppGroupsSync() async {
        let suiteName = "test.russianlocalizer.sync.\(UUID().uuidString)"
        let store1 = ConfigurationStoreImpl(suiteName: suiteName)
        let store2 = ConfigurationStoreImpl(suiteName: suiteName)
        
        // Update via store1
        await store1.update { config in
            config.targetLanguage = .english
            config.isEnabled = false
        }
        
        // Verify store2 sees the change (simulated by re-reading from UserDefaults)
        // Note: In real App Groups, this would be automatic via Darwin notifications
        let config2 = await store2.configuration
        #expect(config2.targetLanguage == .english)
        #expect(config2.isEnabled == false)
        
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
    
    @Test("ConfigurationStore handles corrupted data gracefully")
    func configurationStoreCorruptedData() async {
        let suiteName = "test.russianlocalizer.corrupt.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        
        // Write corrupted data
        defaults.set("not valid json".data(using: .utf8)!, forKey: "RussianLocalizer.Configuration")
        defaults.synchronize()
        
        // Store should load defaults instead of crashing
        let store = ConfigurationStoreImpl(suiteName: suiteName)
        let config = await store.configuration
        
        // Should have default values
        #expect(config.targetLanguage == .russian)
        #expect(config.isEnabled == true)
        
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }
}

@Suite("MockConfigurationStore Tests")
struct MockConfigurationStoreTests {
    
    @Test("MockConfigurationStore basic operations")
    func mockConfigurationStoreBasic() async {
        let store = MockConfigurationStore()
        
        let initialConfig = await store.configuration
        #expect(initialConfig.targetLanguage == .russian)
        
        await store.update { config in
            config.targetLanguage = .english
        }
        
        let updatedConfig = await store.configuration
        #expect(updatedConfig.targetLanguage == .english)
        #expect(store.updateCallCountValue == 1)
        #expect(store.lastUpdatedConfig?.targetLanguage == .english)
    }
    
    @Test("MockConfigurationStore reset")
    func mockConfigurationStoreReset() async {
        let store = MockConfigurationStore()
        
        await store.update { config in
            config.isEnabled = false
            config.targetLanguage = .spanish
        }
        
        await store.reset()
        
        let config = await store.configuration
        #expect(config.isEnabled == true)
        #expect(config.targetLanguage == .russian)
        #expect(store.resetCallCountValue == 1)
    }
    
    @Test("MockConfigurationStore publisher")
    func mockConfigurationStorePublisher() async {
        let store = MockConfigurationStore()
        
        var configs: [LocalizerConfiguration] = []
        let task = Task {
            for await config in await store.configurationPublisher.values {
                configs.append(config)
                if configs.count >= 3 { break }
            }
        }
        
        try? await Task.sleep(nanoseconds: 50_000_000)
        
        store.setConfiguration(TestHelpers.makeConfiguration(targetLanguage: .english))
        store.setConfiguration(TestHelpers.makeConfiguration(targetLanguage: .spanish))
        store.setConfiguration(TestHelpers.makeConfiguration(targetLanguage: .russian))
        
        await task.value
        
        #expect(configs.count >= 3)
    }
    
    @Test("PersistentMockConfigurationStore simulates persistence")
    func persistentMockConfigurationStorePersistence() async {
        let store = PersistentMockConfigurationStore(suiteName: "test.persist")
        
        await store.update { config in
            config.targetLanguage = .english
            config.excludedApps = ["app1", "app2"]
        }
        
        // Create new instance with same suite name (simulates app restart)
        let store2 = PersistentMockConfigurationStore(suiteName: "test.persist")
        let config = await store2.configuration
        
        #expect(config.targetLanguage == .english)
        #expect(config.excludedApps == ["app1", "app2"])
    }
    
    @Test("PersistentMockConfigurationStore external update simulation")
    func persistentMockConfigurationStoreExternalUpdate() async {
        let store = PersistentMockConfigurationStore(suiteName: "test.external")
        
        var receivedConfigs: [LocalizerConfiguration] = []
        let task = Task {
            for await config in await store.configurationPublisher.values {
                receivedConfigs.append(config)
                if receivedConfigs.count >= 2 { break }
            }
        }
        
        try? await Task.sleep(nanoseconds: 50_000_000)
        
        // Simulate external update (e.g., from keyboard extension)
        store.simulateExternalUpdate(TestHelpers.makeConfiguration(targetLanguage: .spanish))
        
        await task.value
        
        #expect(receivedConfigs.count >= 2)
        #expect(receivedConfigs.last?.targetLanguage == .spanish)
    }
}
