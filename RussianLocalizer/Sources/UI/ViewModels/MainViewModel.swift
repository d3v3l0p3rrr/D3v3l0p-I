import Foundation
import SwiftUI
import Combine
import Dependencies
import RussianLocalizerCore

/// Main view model for the app
@MainActor
@Observable
public final class MainViewModel {
    @ObservationIgnored
    @Dependency(\.localizerOrchestrator) var orchestrator
    
    @ObservationIgnored
    @Dependency(\.configurationStore) var configurationStore
    
    @ObservationIgnored
    @Dependency(\.permissionManager) var permissionManager
    
    @ObservationIgnored
    @Dependency(\.translator) var translator
    
    public var state: LocalizerState = LocalizerState()
    public var configuration: LocalizerConfiguration = LocalizerConfiguration()
    public var accessibilityStatus: PermissionStatus = .notDetermined
    public var screenCaptureStatus: PermissionStatus = .notDetermined
    public var isLoading = false
    public var showSettings = false
    
    // Translation progress
    public var translationProgress: TranslationProgress?
    public var isDownloadingModel = false
    public var downloadingLanguage: String?
    
    // Config import/export
    public var showImportConfig = false
    
    private var cancellables: Set<AnyCancellable> = []
    
    public init() {}
    
    public func onAppear() {
        // Subscribe to state updates
        Task {
            for await state in await orchestrator.statePublisher.values {
                self.state = state
            }
        }
        
        Task {
            for await config in await configurationStore.configurationPublisher.values {
                self.configuration = config
            }
        }
        
        refreshPermissions()
        
        // Pre-warm translation model for target language
        prewarmTranslationModel()
    }
    
    public func refreshPermissions() {
        Task {
            accessibilityStatus = await permissionManager.accessibilityStatus()
            screenCaptureStatus = await permissionManager.screenCaptureStatus()
        }
    }
    
    public func startLocalizer() {
        Task {
            isLoading = true
            do {
                try await orchestrator.start()
            } catch {
                // Error handled in state
            }
            isLoading = false
        }
    }
    
    public func stopLocalizer() {
        Task {
            await orchestrator.stop()
        }
    }
    
    public func toggleLocalizer() {
        Task {
            await orchestrator.toggle()
        }
    }
    
    public func requestAccessibilityPermission() {
        Task {
            let granted = await permissionManager.requestAccessibilityPermission()
            if granted {
                refreshPermissions()
                if configuration.isEnabled {
                    startLocalizer()
                }
            }
        }
    }
    
    public func requestScreenCapturePermission() {
        Task {
            let granted = await permissionManager.requestScreenCapturePermission()
            if granted {
                refreshPermissions()
            }
        }
    }
    
    public func openAccessibilitySettings() {
        permissionManager.openAccessibilitySettings()
    }
    
    public func openScreenCaptureSettings() {
        permissionManager.openScreenCaptureSettings()
    }
    
    public func translateAtPoint(_ point: CGPoint) {
        Task {
            if let translation = await orchestrator.translateSelection(at: point) {
                // Could show a toast or update UI
                print("Translation: \(translation)")
            }
        }
    }
    
    public func exportConfig() {
        Task {
            let config = await configurationStore.configuration
            do {
                let data = try JSONEncoder().encode(config)
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("RussianLocalizer_Config.json")
                try data.write(to: url)
                
                await MainActor.run {
                    let activityVC = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                    if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                       let rootVC = windowScene.windows.first?.rootViewController {
                        rootVC.present(activityVC, animated: true)
                    }
                }
            } catch {
                // Handle error
            }
        }
    }
    
    public func importConfig(from url: URL) {
        Task {
            do {
                let data = try Data(contentsOf: url)
                let config = try JSONDecoder().decode(LocalizerConfiguration.self, from: data)
                await configurationStore.update { _ in
                    // This is a bit awkward - we need to replace the whole config
                    // For now, we'll update each property
                }
                // Better approach: reset and apply new config
                await configurationStore.update { current in
                    current.isEnabled = config.isEnabled
                    current.targetLanguage = config.targetLanguage
                    current.translationMode = config.translationMode
                    current.overlayStyle = config.overlayStyle
                    current.performanceMode = config.performanceMode
                    current.excludedApps = config.excludedApps
                    current.minConfidence = config.minConfidence
                    current.translationDelay = config.translationDelay
                    current.enableClipboardMonitoring = config.enableClipboardMonitoring
                }
            } catch {
                // Handle error
            }
        }
    }
    
    private func prewarmTranslationModel() {
        Task {
            isDownloadingModel = true
            downloadingLanguage = configuration.targetLanguage.rawValue
            defer { isDownloadingModel = false; downloadingLanguage = nil }
            
            do {
                let translator = OnDeviceTranslator()
                // Start progress monitoring
                for await progress in translator.progressStream(for: configuration.targetLanguage.rawValue) {
                    await MainActor.run {
                        self.translationProgress = progress
                    }
                    if progress.phase == .ready {
                        break
                    }
                }
                try await translator.prepareTranslation(from: nil, to: configuration.targetLanguage.rawValue)
            } catch {
                // Model download failed - will retry on first translation
            }
        }
    }
}