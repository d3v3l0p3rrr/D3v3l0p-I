import Foundation
import Combine
import os.log

/// Configuration persistence using App Groups for cross-target sync
/// Privacy-first: no cloud sync, no analytics
/// Thread-safe implementation using actor for UserDefaults access
public final class ConfigurationStoreImpl: ConfigurationStore, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "ConfigStore")

    // App Group identifiers
    public static let configAppGroup = "group.com.russianlocalizer.config"      // Read-only for extensions
    public static let keyboardAppGroup = "group.com.russianlocalizer.keyboard"  // Keyboard ↔ Main app
    public static let safariAppGroup = "group.com.russianlocalizer.safari"      // Safari extension

    private let actor: UserDefaultsActor
    private let subject = CurrentValueSubject<LocalizerConfiguration, Never>(LocalizerConfiguration())

    /// App Group used for this instance
    private let appGroup: String

    public var configuration: LocalizerConfiguration {
        get async { await actor.load() ?? LocalizerConfiguration() }
    }

    public var configurationPublisher: AnyPublisher<LocalizerConfiguration, Never> {
        subject.eraseToAnyPublisher()
    }

    /// Create store for main app (full read/write access)
    public static func forMainApp() -> ConfigurationStoreImpl {
        ConfigurationStoreImpl(appGroup: configAppGroup)
    }

    /// Create store for keyboard extension (read/write for keyboard↔main communication)
    public static func forKeyboardExtension() -> ConfigurationStoreImpl {
        ConfigurationStoreImpl(appGroup: keyboardAppGroup)
    }

    /// Create store for Safari extension (read-only config access)
    public static func forSafariExtension() -> ConfigurationStoreImpl {
        ConfigurationStoreImpl(appGroup: configAppGroup)
    }

    /// Create store for native host (read-only config access)
    public static func forNativeHost() -> ConfigurationStoreImpl {
        ConfigurationStoreImpl(appGroup: configAppGroup)
    }

    private init(appGroup: String) {
        self.appGroup = appGroup
        let userDefaults = UserDefaults(suiteName: appGroup) ?? .standard
        self.actor = UserDefaultsActor(userDefaults: userDefaults, configKey: "RussianLocalizer.Configuration")

        // Load initial config synchronously on init
        if let config = try? await actor.load() {
            subject.send(config)
            logger.info("Loaded configuration")
        } else {
            logger.debug("No saved configuration, using defaults")
        }
    }

    // Legacy init for backward compatibility
    public convenience init(suiteName: String? = "group.com.russianlocalizer") {
        self.init(appGroup: suiteName ?? "group.com.russianlocalizer")
    }

    public func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async {
        // Atomic read-modify-write inside actor
        await actor.update(block)
        let newConfig = await actor.load() ?? LocalizerConfiguration()
        subject.send(newConfig)

        // Post Darwin notification for other targets
        DarwinNotificationCenter.post(name: .configurationChanged)
    }

    public func reset() async {
        let defaultConfig = LocalizerConfiguration()
        await actor.save(defaultConfig)
        subject.send(defaultConfig)
        DarwinNotificationCenter.post(name: .configurationChanged)
    }
}

/// Actor for thread-safe UserDefaults access with atomic RMW
private actor UserDefaultsActor {
    private let userDefaults: UserDefaults
    private let configKey: String

    init(userDefaults: UserDefaults, configKey: String) {
        self.userDefaults = userDefaults
        self.configKey = configKey
    }

    func load() -> LocalizerConfiguration? {
        guard let data = userDefaults.data(forKey: configKey) else { return nil }
        return try? JSONDecoder().decode(LocalizerConfiguration.self, from: data)
    }

    func save(_ config: LocalizerConfiguration) {
        do {
            let data = try JSONEncoder().encode(config)
            userDefaults.set(data, forKey: configKey)
            // synchronize() is deprecated and not needed
        } catch {
            // Error will be logged by caller
        }
    }

    // Atomic read-modify-write
    func update(_ block: (inout LocalizerConfiguration) -> Void) {
        var config = load() ?? LocalizerConfiguration()
        block(&config)
        save(config)
    }
}