import Foundation
import Combine
import os.log

/// Configuration persistence using App Groups for cross-target sync
/// Privacy-first: no cloud sync, no analytics
public final class ConfigurationStoreImpl: ConfigurationStore, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "ConfigStore")

    private let userDefaults: UserDefaults
    private let configKey = "RussianLocalizer.Configuration"
    private let subject = CurrentValueSubject<LocalizerConfiguration, Never>(LocalizerConfiguration())

    public var configuration: LocalizerConfiguration {
        get async { subject.value }
    }

    public var configurationPublisher: AnyPublisher<LocalizerConfiguration, Never> {
        subject.eraseToAnyPublisher()
    }

    public init(suiteName: String? = "group.com.russianlocalizer") {
        self.userDefaults = suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
        loadConfiguration()
    }

    public func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async {
        var config = subject.value
        block(&config)
        saveConfiguration(config)
        subject.send(config)

        // Post Darwin notification for other targets
        DarwinNotificationCenter.post(name: .configurationChanged)
    }

    public func reset() async {
        let defaultConfig = LocalizerConfiguration()
        saveConfiguration(defaultConfig)
        subject.send(defaultConfig)
        DarwinNotificationCenter.post(name: .configurationChanged)
    }

    private func loadConfiguration() {
        guard let data = userDefaults.data(forKey: configKey) else {
            logger.debug("No saved configuration, using defaults")
            return
        }

        do {
            let config = try JSONDecoder().decode(LocalizerConfiguration.self, from: data)
            subject.send(config)
            logger.info("Loaded configuration")
        } catch {
            logger.error("Failed to decode configuration: \(error.localizedDescription)")
        }
    }

    private func saveConfiguration(_ config: LocalizerConfiguration) {
        do {
            let data = try JSONEncoder().encode(config)
            userDefaults.set(data, forKey: configKey)
            userDefaults.synchronize()
            logger.debug("Saved configuration")
        } catch {
            logger.error("Failed to encode configuration: \(error.localizedDescription)")
        }
    }
}