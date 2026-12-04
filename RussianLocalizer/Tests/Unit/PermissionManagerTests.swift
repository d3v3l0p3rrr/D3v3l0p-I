import Testing
import Foundation
@testable import RussianLocalizerCore

@Suite("PermissionManager Tests")
struct PermissionManagerTests {
    
    @Test("PermissionManager default status is notDetermined")
    func permissionManagerDefaultStatus() async {
        let manager = MockPermissionManager()
        
        let accessibilityStatus = await manager.accessibilityStatus
        let screenCaptureStatus = await manager.screenCaptureStatus
        
        #expect(accessibilityStatus == .notDetermined)
        #expect(screenCaptureStatus == .notDetermined)
    }
    
    @Test("PermissionManager accessibility status changes")
    func permissionManagerAccessibilityStatusChanges() async {
        let manager = MockPermissionManager()
        
        manager.setAccessibilityStatus(.granted)
        let grantedStatus = await manager.accessibilityStatus
        #expect(grantedStatus == .granted)
        
        manager.setAccessibilityStatus(.denied)
        let deniedStatus = await manager.accessibilityStatus
        #expect(deniedStatus == .denied)
        
        manager.setAccessibilityStatus(.restricted)
        let restrictedStatus = await manager.accessibilityStatus
        #expect(restrictedStatus == .restricted)
    }
    
    @Test("PermissionManager screen capture status changes")
    func permissionManagerScreenCaptureStatusChanges() async {
        let manager = MockPermissionManager()
        
        manager.setScreenCaptureStatus(.granted)
        let grantedStatus = await manager.screenCaptureStatus
        #expect(grantedStatus == .granted)
        
        manager.setScreenCaptureStatus(.denied)
        let deniedStatus = await manager.screenCaptureStatus
        #expect(deniedStatus == .denied)
    }
    
    @Test("PermissionManager requestAccessibilityPermission returns configured result")
    func permissionManagerRequestAccessibility() async {
        let manager = MockPermissionManager()
        manager.accessibilityRequestResult = true
        
        let result = await manager.requestAccessibilityPermission()
        
        #expect(result == true)
        #expect(manager.accessibilityRequestCallCount == 1)
    }
    
    @Test("PermissionManager requestAccessibilityPermission returns false when configured")
    func permissionManagerRequestAccessibilityDenied() async {
        let manager = MockPermissionManager()
        manager.accessibilityRequestResult = false
        
        let result = await manager.requestAccessibilityPermission()
        
        #expect(result == false)
        #expect(manager.accessibilityRequestCallCount == 1)
    }
    
    @Test("PermissionManager requestScreenCapturePermission returns configured result")
    func permissionManagerRequestScreenCapture() async {
        let manager = MockPermissionManager()
        manager.screenCaptureRequestResult = true
        
        let result = await manager.requestScreenCapturePermission()
        
        #expect(result == true)
        #expect(manager.screenCaptureRequestCallCount == 1)
    }
    
    @Test("PermissionManager openAccessibilitySettings sets flag")
    func permissionManagerOpenAccessibilitySettings() async {
        let manager = MockPermissionManager()
        
        manager.openAccessibilitySettings()
        
        #expect(manager.settingsOpened == true)
    }
    
    @Test("PermissionManager openScreenCaptureSettings sets flag")
    func permissionManagerOpenScreenCaptureSettings() async {
        let manager = MockPermissionManager()
        
        manager.openScreenCaptureSettings()
        
        #expect(manager.screenCaptureSettingsOpened == true)
    }
    
    @Test("PermissionManager reset clears all state")
    func permissionManagerReset() async {
        let manager = MockPermissionManager()
        
        manager.setAccessibilityStatus(.granted)
        manager.setScreenCaptureStatus(.granted)
        manager.openAccessibilitySettings()
        manager.openScreenCaptureSettings()
        _ = await manager.requestAccessibilityPermission()
        _ = await manager.requestScreenCapturePermission()
        
        manager.reset()
        
        let accessibilityStatus = await manager.accessibilityStatus
        let screenCaptureStatus = await manager.screenCaptureStatus
        
        #expect(accessibilityStatus == .notDetermined)
        #expect(screenCaptureStatus == .notDetermined)
        #expect(manager.settingsOpened == false)
        #expect(manager.screenCaptureSettingsOpened == false)
        #expect(manager.accessibilityRequestCallCount == 0)
        #expect(manager.screenCaptureRequestCallCount == 0)
    }
    
    @Test("PermissionStatus equality")
    func permissionStatusEquality() {
        #expect(PermissionStatus.granted == .granted)
        #expect(PermissionStatus.denied != .granted)
        #expect(PermissionStatus.notDetermined != .restricted)
        #expect(PermissionStatus.restricted == .restricted)
    }
}

@Suite("PermissionManagerImpl Integration Tests")
struct PermissionManagerImplIntegrationTests {
    
    @Test("PermissionManagerImpl accessibility status check")
    func permissionManagerImplAccessibilityStatus() async {
        let manager = PermissionManagerImpl()
        let status = await manager.accessibilityStatus
        
        // On iOS, this checks for VoiceOver, Switch Control, or AssistiveTouch
        // In test environment, it will be .notDetermined or .granted
        #expect([.granted, .notDetermined].contains(status))
    }
    
    @Test("PermissionManagerImpl screen capture status check")
    func permissionManagerImplScreenCaptureStatus() async {
        let manager = PermissionManagerImpl()
        let status = await manager.screenCaptureStatus
        
        // In simulator, always .granted; on device depends on permission
        #expect([.granted, .notDetermined].contains(status))
    }
    
    @Test("PermissionManagerImpl requestAccessibilityPermission opens settings")
    func permissionManagerImplRequestAccessibility() async {
        let manager = PermissionManagerImpl()
        let result = await manager.requestAccessibilityPermission()
        
        #expect(result == true) // Always returns true as it opens settings
    }
}
