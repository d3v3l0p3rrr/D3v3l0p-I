import Foundation
import ApplicationServices
import os.log

/// Manages accessibility and screen capture permissions
public final class PermissionManagerImpl: PermissionManager, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "Permissions")
    
    public init() {}
    
    public var accessibilityStatus: PermissionStatus {
        get async {
            let trusted = AXIsProcessTrustedWithOptions([
                kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: false
            ] as CFDictionary)
            
            if trusted {
                return .granted
            }
            
            // Check if we've ever been prompted
            let prompted = UserDefaults.standard.bool(forKey: "AccessibilityPrompted")
            return prompted ? .denied : .notDetermined
        }
    }
    
    public var screenCaptureStatus: PermissionStatus {
        get async {
            #if os(macOS)
            // Check ScreenCaptureKit permission
            return await checkScreenCapturePermissionMac()
            #elseif os(iOS)
            // iOS uses ReplayKit - different model
            return await checkScreenCapturePermissionIOS()
            #endif
        }
    }
    
    public func requestAccessibilityPermission() async -> Bool {
        let options: NSDictionary = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ]
        
        let trusted = AXIsProcessTrustedWithOptions(options)
        
        if !trusted {
            UserDefaults.standard.set(true, forKey: "AccessibilityPrompted")
        }
        
        return trusted
    }
    
    public func requestScreenCapturePermission() async -> Bool {
        #if os(macOS)
        return await requestScreenCaptureMac()
        #elseif os(iOS)
        return await requestScreenCaptureIOS()
        #endif
    }
    
    public func openAccessibilitySettings() {
        #if os(macOS)
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
        #elseif os(iOS)
        let url = URL(string: UIApplication.openSettingsURLString)!
        UIApplication.shared.open(url)
        #endif
    }
    
    public func openScreenCaptureSettings() {
        #if os(macOS)
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
        NSWorkspace.shared.open(url)
        #elseif os(iOS)
        let url = URL(string: UIApplication.openSettingsURLString)!
        UIApplication.shared.open(url)
        #endif
    }
    
    // MARK: - macOS Implementation
    
    #if os(macOS)
    private func checkScreenCapturePermissionMac() async -> PermissionStatus {
        // ScreenCaptureKit permission check
        // This is a simplified check
        return .notDetermined
    }
    
    private func requestScreenCaptureMac() async -> Bool {
        // Would use SCRequestScreenCaptureAccess
        return false
    }
    #endif
    
    // MARK: - iOS Implementation
    
    #if os(iOS)
    import ReplayKit
    
    private func checkScreenCapturePermissionIOS() async -> PermissionStatus {
        // ReplayKit doesn't have a direct status check
        // We'd need to try starting recording
        return .notDetermined
    }
    
    private func requestScreenCaptureIOS() async -> Bool {
        // Present RPSystemBroadcastPickerView
        return false
    }
    #endif
}