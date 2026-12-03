import SwiftUI
import Dependencies

/// Main app entry point
@main
public struct RussianLocalizerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    public init() {
        // Configure dependencies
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
    }
}

/// App delegate for lifecycle management
public class AppDelegate: NSObject, UIApplicationDelegate {
    private var orchestrator: LocalizerOrchestratorImpl?
    
    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Initialize core services
        let configStore = ConfigurationStoreImpl()
        let permissionManager = PermissionManagerImpl()
        let accessibilityExtractor = AccessibilityTextExtractor(
            configurationStore: configStore,
            permissionManager: permissionManager
        )
        let visionExtractor = VisionOCRExtractor(
            configurationStore: configStore,
            permissionManager: permissionManager
        )
        let translator = OnDeviceTranslator()
        let overlayController = OverlayControllerImpl()
        
        orchestrator = LocalizerOrchestratorImpl(
            configurationStore: configStore,
            permissionManager: permissionManager,
            accessibilityExtractor: accessibilityExtractor,
            visionExtractor: visionExtractor,
            translator: translator,
            overlayController: overlayController
        )
        
        // Auto-start if enabled
        Task {
            let config = await configStore.configuration
            if config.isEnabled {
                try? await orchestrator?.start()
            }
        }
        
        return true
    }
    
    public func applicationWillTerminate(_ application: UIApplication) {
        Task {
            await orchestrator?.stop()
        }
    }
    
    public func applicationDidEnterBackground(_ application: UIApplication) {
        // Optionally pause to save battery
    }
    
    public func applicationWillEnterForeground(_ application: UIApplication) {
        // Resume if needed
    }
}