import Foundation
import os.log

/// Wrapper around CFNotificationCenter for inter-process communication
/// Used for syncing configuration between main app, keyboard extension, Safari extension, etc.
/// Note: Darwin notifications do NOT carry userInfo payload - use App Groups (UserDefaults) for data transfer
public struct DarwinNotificationCenter {
    private static let center = CFNotificationCenterGetDarwinNotifyCenter()
    private static let logger = Logger(subsystem: "com.russianlocalizer", category: "DarwinNotifications")

    public enum NotificationName: String, CaseIterable {
        case configurationChanged = "com.russianlocalizer.config.changed"
        case translationRequested = "com.russianlocalizer.translation.requested"
        case languageChanged = "com.russianlocalizer.language.changed"
        case overlayStyleChanged = "com.russianlocalizer.overlay.changed"
        case toggleEnabled = "com.russianlocalizer.enabled.toggled"

        var cfString: CFString {
            rawValue as CFString
        }
    }

    /// Post a notification to all processes in the App Group
    /// Note: userInfo is NOT delivered via Darwin notifications (always nil on receiver)
    /// Use App Groups (UserDefaults) for actual data transfer
    public static func post(name: NotificationName, userInfo: [String: Any]? = nil) {
        CFNotificationCenterPostNotification(
            center,
            name.cfString,
            nil, // observer - not used for Darwin notifications
            nil, // userInfo - NOT delivered via Darwin center
            true // deliver immediately
        )
        logger.debug("Posted notification: \(name.rawValue)")
    }

    /// Observe a notification
    /// Callback runs on a background queue
    /// Note: userInfo parameter will always be nil for Darwin notifications
    public static func observe(
        name: NotificationName,
        queue: DispatchQueue = .global(qos: .utility),
        callback: @escaping @Sendable (NotificationName, [String: Any]?) -> Void
    ) -> ObserverToken {
        let observer = Observer(callback: callback)
        // Single retain - ObserverToken will own the observer
        let observerRef = Unmanaged.passRetained(observer).toOpaque()

        CFNotificationCenterAddObserver(
            center,
            observerRef,
            { _, observerRef, name, _, _ in
                guard let observerRef = observerRef,
                      let name = name?.rawValue as String?,
                      let notificationName = NotificationName(rawValue: name) else { return }

                let observer = Unmanaged<Observer>.fromOpaque(observerRef).takeUnretainedValue()

                // Darwin notifications don't deliver userInfo - always nil
                queue.async {
                    observer.callback(notificationName, nil)
                }
            },
            name.cfString,
            nil,
            .deliverImmediately
        )

        return ObserverToken(observerRef: observerRef)
    }

    /// Remove an observer
    public static func removeObserver(_ token: ObserverToken) {
        CFNotificationCenterRemoveObserver(center, token.observerRef, nil, nil)
        token.release()
    }

    /// Remove all observers for a name
    public static func removeAllObservers(name: NotificationName) {
        CFNotificationCenterRemoveEveryObserver(center, name.cfString)
    }
}

/// Token representing an observer registration - automatically releases on deinit
public final class ObserverToken: @unchecked Sendable {
    let observerRef: UnsafeMutableRawPointer
    private var released = false

    init(observerRef: UnsafeMutableRawPointer) {
        self.observerRef = observerRef
    }

    func release() {
        guard !released else { return }
        released = true
        Unmanaged<Observer>.fromOpaque(observerRef).release()
    }

    deinit {
        release()
    }
}

/// Internal observer holder
private final class Observer: NSObject, @unchecked Sendable {
    let callback: @Sendable (DarwinNotificationCenter.NotificationName, [String: Any]?) -> Void

    init(callback: @escaping @Sendable (DarwinNotificationCenter.NotificationName, [String: Any]?) -> Void) {
        self.callback = callback
        super.init()
    }
}

/// SwiftUI-friendly observation
extension DarwinNotificationCenter {
    /// Creates an AsyncStream for a notification
    /// Note: userInfo will always be nil for Darwin notifications
    public static func stream(for name: NotificationName) -> AsyncStream<[String: Any]?> {
        AsyncStream { continuation in
            let token = observe(name: name) { _, _ in
                continuation.yield(nil) // Darwin notifications don't carry payload
            }

            continuation.onTermination = { _ in
                removeObserver(token)
            }
        }
    }
}