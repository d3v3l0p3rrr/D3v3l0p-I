import Foundation
@testable import RussianLocalizerCore

/// Mock PermissionManager for testing
public final class MockPermissionManager: PermissionManager, @unchecked Sendable {
    public var accessibilityStatusValue: PermissionStatus = .notDetermined
    public var screenCaptureStatusValue: PermissionStatus = .notDetermined
    public var accessibilityRequestResult = true
    public var screenCaptureRequestResult = true
    public var settingsOpened = false
    public var screenCaptureSettingsOpened = false
    public var accessibilityRequestCallCount = 0
    public var screenCaptureRequestCallCount = 0
    
    public init() {}
    
    public var accessibilityStatus: PermissionStatus {
        get async { accessibilityStatusValue }
    }
    
    public var screenCaptureStatus: PermissionStatus {
        get async { screenCaptureStatusValue }
    }
    
    public func requestAccessibilityPermission() async -> Bool {
        accessibilityRequestCallCount += 1
        return accessibilityRequestResult
    }
    
    public func requestScreenCapturePermission() async -> Bool {
        screenCaptureRequestCallCount += 1
        return screenCaptureRequestResult
    }
    
    public func openAccessibilitySettings() {
        settingsOpened = true
    }
    
    public func openScreenCaptureSettings() {
        screenCaptureSettingsOpened = true
    }
    
    // Test helpers
    public func setAccessibilityStatus(_ status: PermissionStatus) {
        accessibilityStatusValue = status
    }
    
    public func setScreenCaptureStatus(_ status: PermissionStatus) {
        screenCaptureStatusValue = status
    }
    
    public func reset() {
        accessibilityStatusValue = .notDetermined
        screenCaptureStatusValue = .notDetermined
        accessibilityRequestResult = true
        screenCaptureRequestResult = true
        settingsOpened = false
        screenCaptureSettingsOpened = false
        accessibilityRequestCallCount = 0
        screenCaptureRequestCallCount = 0
    }
}
