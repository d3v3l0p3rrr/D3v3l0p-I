import SwiftUI
import Dependencies
import SwiftData
import RussianLocalizerCore

/// Main app entry point
@main
public struct RussianLocalizerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    // SwiftData container for translation history (opt-in)
    private let modelContainer: ModelContainer = {
        let schema = Schema([TranslationRecord.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }()

    public init() {
        // Configure dependencies - these will be used by AppDelegate
        prepareDependencies {
            $0.textExtractor = .liveValue
            $0.translator = .liveValue
            $0.overlayController = .liveValue
            $0.configurationStore = .liveValue
            $0.permissionManager = .liveValue
            $0.localizerOrchestrator = .liveValue
        }
    }

    public var body: some Scene {
        WindowGroup {
            MainView()
                .preferredColorScheme(nil) // Follow system
        }
        .modelContainer(modelContainer)
    }
}

/// App delegate for lifecycle management - uses DI container services
public class AppDelegate: NSObject, UIApplicationDelegate {
    @Dependency(\.localizerOrchestrator) private var orchestrator: LocalizerOrchestrator
    @Dependency(\.configurationStore) private var configStore: ConfigurationStore

    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Auto-start if enabled
        Task {
            let config = await configStore.configuration
            if config.isEnabled {
                try? await orchestrator.start()
            }
        }

        return true
    }

    public func applicationWillTerminate(_ application: UIApplication) {
        Task {
            await orchestrator.stop()
        }
    }

    public func applicationDidEnterBackground(_ application: UIApplication) {
        Task {
            await orchestrator.pause()
        }
    }

    public func applicationWillEnterForeground(_ application: UIApplication) {
        Task {
            await orchestrator.resume()
        }
    }
}