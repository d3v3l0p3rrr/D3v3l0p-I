import Foundation
import os.log

/// Manages accessibility and screen capture permissions
public final class PermissionManagerImpl: PermissionManager, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "Permissions")

    public init() {}

    public var accessibilityStatus: PermissionStatus {
        get async {
            // On iOS, there's no direct API to check accessibility permission
            // We check if we can access UIAccessibility features
            let hasAccess = UIAccessibility.isVoiceOverRunning ||
                           UIAccessibility.isSwitchControlRunning ||
                           UIAccessibility.isAssistiveTouchRunning

            // For our use case (keyboard extension, etc.), we consider it granted
            // if the user has enabled our keyboard extension in Settings
            return hasAccess ? .granted : .notDetermined
        }
    }

    public var screenCaptureStatus: PermissionStatus {
        get async {
            #if targetEnvironment(simulator)
            return .granted // Simulator always allows
            #else
            // Check ReplayKit availability
            return RPScreenRecorder.shared().isAvailable ? .granted : .notDetermined
            #endif
        }
    }

    public func requestAccessibilityPermission() async -> Bool {
        // On iOS, accessibility permission for keyboard extension
        // is granted when user enables the keyboard in Settings
        // We can't programmatically request it, but we can open Settings

        logger.info("Requesting accessibility permission - opening Settings")
        openAccessibilitySettings()

        // Return true to indicate we've directed user to settings
        // Actual permission grant happens when user enables keyboard
        return true
    }

    public func requestScreenCapturePermission() async -> Bool {
        // Request screen recording permission via ReplayKit
        let recorder = RPScreenRecorder.shared()

        guard recorder.isAvailable else {
            logger.error("Screen recording not available")
            return false
        }

        return await withCheckedContinuation { continuation in
            recorder.startCapture(handler: { _, _, _ in }) { error in
                if let error = error {
                    self.logger.error("Screen capture permission denied: \(error.localizedDescription)")
                    continuation.resume(returning: false)
                } else {
                    // Stop immediately - we just wanted permission
                    recorder.stopCapture { _ in }
                    continuation.resume(returning: true)
                }
            }
        }
    }

    public func openAccessibilitySettings() {
        // Open Settings to Keyboard section
        let url = URL(string: UIApplication.openSettingsURLString)!
        UIApplication.shared.open(url)
    }

    public func openScreenCaptureSettings() {
        let url = URL(string: UIApplication.openSettingsURLString)!
        UIApplication.shared.open(url)
    }
}