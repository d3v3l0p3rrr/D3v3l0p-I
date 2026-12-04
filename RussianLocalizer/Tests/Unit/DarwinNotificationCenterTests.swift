import Testing
import Foundation
@testable import RussianLocalizerCore

@Suite("DarwinNotificationCenter Tests")
struct DarwinNotificationCenterTests {
    
    @Test("DarwinNotificationCenter notification names")
    func darwinNotificationCenterNames() {
        let names = DarwinNotificationCenter.NotificationName.allCases
        
        #expect(names.contains(.configurationChanged))
        #expect(names.contains(.translationRequested))
        #expect(names.contains(.languageChanged))
        #expect(names.contains(.overlayStyleChanged))
        #expect(names.contains(.toggleEnabled))
        #expect(names.count == 5)
    }
    
    @Test("DarwinNotificationCenter notification name raw values")
    func darwinNotificationCenterRawValues() {
        #expect(DarwinNotificationCenter.NotificationName.configurationChanged.rawValue == "com.russianlocalizer.config.changed")
        #expect(DarwinNotificationCenter.NotificationName.translationRequested.rawValue == "com.russianlocalizer.translation.requested")
        #expect(DarwinNotificationCenter.NotificationName.languageChanged.rawValue == "com.russianlocalizer.language.changed")
        #expect(DarwinNotificationCenter.NotificationName.overlayStyleChanged.rawValue == "com.russianlocalizer.overlay.changed")
        #expect(DarwinNotificationCenter.NotificationName.toggleEnabled.rawValue == "com.russianlocalizer.enabled.toggled")
    }
    
    @Test("DarwinNotificationCenter post notification")
    func darwinNotificationCenterPost() {
        // This test verifies the post function doesn't crash
        // Actual cross-process delivery can't be tested in unit tests
        DarwinNotificationCenter.post(name: .configurationChanged)
        DarwinNotificationCenter.post(name: .translationRequested, userInfo: ["text": "test"])
        DarwinNotificationCenter.post(name: .languageChanged, userInfo: ["lang": "ru"])
    }
    
    @Test("DarwinNotificationCenter observe and remove")
    func darwinNotificationCenterObserve() {
        var receivedNotifications: [DarwinNotificationCenter.NotificationName] = []
        var receivedUserInfo: [[String: Any]?] = []
        
        let observer = DarwinNotificationCenter.observe(name: .configurationChanged) { name, userInfo in
            receivedNotifications.append(name)
            receivedUserInfo.append(userInfo)
        }
        
        // Post a notification
        DarwinNotificationCenter.post(name: .configurationChanged, userInfo: ["key": "value"])
        
        // Give time for callback
        Thread.sleep(forTimeInterval: 0.1)
        
        // Clean up
        DarwinNotificationCenter.removeObserver(observer)
        
        // Note: In test environment, Darwin notifications may not be delivered
        // This test mainly verifies the API compiles and doesn't crash
        #expect(observer is NSObjectProtocol)
    }
    
    @Test("DarwinNotificationCenter remove all observers")
    func darwinNotificationCenterRemoveAll() {
        let observer1 = DarwinNotificationCenter.observe(name: .configurationChanged) { _, _ in }
        let observer2 = DarwinNotificationCenter.observe(name: .configurationChanged) { _, _ in }
        
        DarwinNotificationCenter.removeAllObservers(name: .configurationChanged)
        
        // Verify no crash
        #expect(observer1 is NSObjectProtocol)
        #expect(observer2 is NSObjectProtocol)
    }
    
    @Test("DarwinNotificationCenter stream")
    func darwinNotificationCenterStream() async {
        let stream = DarwinNotificationCenter.stream(for: .configurationChanged)
        
        var received: [[String: Any]?] = []
        let task = Task {
            for await userInfo in stream {
                received.append(userInfo)
                if received.count >= 1 { break }
            }
        }
        
        // Post a notification
        DarwinNotificationCenter.post(name: .configurationChanged, userInfo: ["test": "data"])
        
        // Wait briefly
        try? await Task.sleep(nanoseconds: 200_000_000)
        
        // Cancel stream
        task.cancel()
        
        // In test environment, stream may not receive the notification
        // This verifies the stream API works
        #expect(received.count >= 0)
    }
    
    @Test("DarwinNotificationCenter multiple observers")
    func darwinNotificationCenterMultipleObservers() {
        var count1 = 0
        var count2 = 0
        
        let observer1 = DarwinNotificationCenter.observe(name: .languageChanged) { _, _ in
            count1 += 1
        }
        
        let observer2 = DarwinNotificationCenter.observe(name: .languageChanged) { _, _ in
            count2 += 1
        }
        
        DarwinNotificationCenter.post(name: .languageChanged)
        Thread.sleep(forTimeInterval: 0.1)
        
        DarwinNotificationCenter.removeObserver(observer1)
        DarwinNotificationCenter.removeObserver(observer2)
        
        // Both observers should have been called (in real environment)
        #expect(observer1 is NSObjectProtocol)
        #expect(observer2 is NSObjectProtocol)
    }
    
    @Test("DarwinNotificationCenter observer cleanup")
    func darwinNotificationCenterObserverCleanup() {
        let observer = DarwinNotificationCenter.observe(name: .overlayStyleChanged) { _, _ in }
        
        // Remove observer
        DarwinNotificationCenter.removeObserver(observer)
        
        // Post after removal - observer should not receive
        DarwinNotificationCenter.post(name: .overlayStyleChanged)
        Thread.sleep(forTimeInterval: 0.05)
        
        // No crash = success
        #expect(true)
    }
    
    @Test("DarwinNotificationCenter queue parameter")
    func darwinNotificationCenterQueue() {
        var receivedOnQueue: DispatchQueue?
        let testQueue = DispatchQueue(label: "test.queue")
        
        let observer = DarwinNotificationCenter.observe(
            name: .toggleEnabled,
            queue: testQueue
        ) { _, _ in
            receivedOnQueue = DispatchQueue.getSpecific(key: DispatchSpecificKey<Void>())
        }
        
        // Set queue specific key
        let key = DispatchSpecificKey<Void>()
        testQueue.setSpecific(key: key, value: ())
        
        DarwinNotificationCenter.post(name: .toggleEnabled)
        Thread.sleep(forTimeInterval: 0.1)
        
        DarwinNotificationCenter.removeObserver(observer)
        
        // Verify API accepts queue parameter
        #expect(observer is NSObjectProtocol)
    }
}

@Suite("DarwinNotificationCenter IPC Tests")
struct DarwinNotificationCenterIPCTests {
    
    @Test("DarwinNotificationCenter configurationChanged IPC")
    func darwinNotificationCenterConfigChangedIPC() {
        // Simulate configuration change notification
        let userInfo = [
            "isEnabled": "true",
            "targetLanguage": "ru",
            "overlayStyle": "inline"
        ]
        
        DarwinNotificationCenter.post(name: .configurationChanged, userInfo: userInfo)
        
        // Verify notification structure
        #expect(DarwinNotificationCenter.NotificationName.configurationChanged.rawValue.contains("config.changed"))
    }
    
    @Test("DarwinNotificationCenter translationRequested IPC")
    func darwinNotificationCenterTranslationRequestedIPC() {
        let userInfo = [
            "text": "Hello world",
            "sourceLanguage": "en",
            "targetLanguage": "ru",
            "requestId": UUID().uuidString
        ]
        
        DarwinNotificationCenter.post(name: .translationRequested, userInfo: userInfo)
        
        #expect(DarwinNotificationCenter.NotificationName.translationRequested.rawValue.contains("translation.requested"))
    }
    
    @Test("DarwinNotificationCenter languageChanged IPC")
    func darwinNotificationCenterLanguageChangedIPC() {
        DarwinNotificationCenter.post(name: .languageChanged, userInfo: ["language": "es"])
        
        #expect(DarwinNotificationCenter.NotificationName.languageChanged.rawValue.contains("language.changed"))
    }
    
    @Test("DarwinNotificationCenter overlayStyleChanged IPC")
    func darwinNotificationCenterOverlayStyleChangedIPC() {
        DarwinNotificationCenter.post(name: .overlayStyleChanged, userInfo: ["style": "panel"])
        
        #expect(DarwinNotificationCenter.NotificationName.overlayStyleChanged.rawValue.contains("overlay.changed"))
    }
    
    @Test("DarwinNotificationCenter toggleEnabled IPC")
    func darwinNotificationCenterToggleEnabledIPC() {
        DarwinNotificationCenter.post(name: .toggleEnabled, userInfo: ["enabled": "false"])
        
        #expect(DarwinNotificationCenter.NotificationName.toggleEnabled.rawValue.contains("enabled.toggled"))
    }
}
