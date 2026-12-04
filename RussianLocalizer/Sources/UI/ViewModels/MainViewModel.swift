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
    
    public var state: LocalizerState = LocalizerState()
    public var configuration: LocalizerConfiguration = LocalizerConfiguration()
    public var accessibilityStatus: PermissionStatus = .notDetermined
    public var screenCaptureStatus: PermissionStatus = .notDetermined
    public var isLoading = false
    public var showSettings = false
    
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
}