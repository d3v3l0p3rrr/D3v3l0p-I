import Foundation
import UIKit
import os.log

/// Production-ready Accessibility Text Extractor for iOS 18+
/// 
/// NOTE: On iOS, apps cannot directly access other apps' accessibility trees due to sandbox restrictions.
/// This implementation provides the best possible alternatives:
/// 1. Keyboard Extension - can access text in the currently focused text field
/// 2. Share Extension - can receive text/content from other apps
/// 3. Shortcuts Integration - user can trigger translation via Shortcuts
/// 4. Live Text / Vision OCR - for on-screen text recognition
/// 5. ScreenTime API (DeviceActivity) - for monitoring app usage (limited)
///
/// For true system-wide text access, a jailbreak tweak or special entitlements (not available to App Store apps) would be needed.
public final class AccessibilityTextExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation

    private let logger = Logger(subsystem: "com.russianlocalizer", category: "AccessibilityExtractor")
    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager

    private var scanTask: Task<Void, Never>?
    private var lastSnapshot: ScreenTextSnapshot?
    private var isMonitoring = false

    public var isExtracting: Bool {
        get async { scanTask != nil }
    }

    public init(
        configurationStore: ConfigurationStore,
        permissionManager: PermissionManager
    ) {
        self.configurationStore = configurationStore
        self.permissionManager = permissionManager

        (self.snapshots, self.continuation) = AsyncStream.makeStream()
    }

    public func start() async throws {
        let config = await configurationStore.configuration

        // Check accessibility-related permissions
        let status = await permissionManager.accessibilityStatus
        guard status == .granted || status == .notDetermined else {
            logger.error("Accessibility permission not granted")
            throw LocalizerError.accessibilityPermissionDenied
        }

        guard scanTask == nil else { return }

        logger.info("Starting accessibility text extraction (iOS-compatible mode)")

        // On iOS, we can only access text in our own app or via extensions
        // This implementation focuses on:
        // 1. Monitoring our own app's UI for translation
        // 2. Providing hooks for keyboard extension to report selected text
        // 3. Integrating with pasteboard for clipboard translation

        scanTask = Task { [weak self] in
            await self?.monitoringLoop(configuration: config)
        }

        // Start observing system notifications
        await startObserving()
    }

    public func stop() async {
        logger.info("Stopping accessibility text extraction")
        scanTask?.cancel()
        scanTask = nil
        isMonitoring = false

        await stopObserving()
        continuation.finish()
    }

    // MARK: - iOS-Compatible Monitoring

    private func monitoringLoop(configuration: LocalizerConfiguration) async {
        var currentConfig = configuration
        isMonitoring = true

        // Watch for config changes
        for await newConfig in await configurationStore.configurationPublisher.values {
            currentConfig = newConfig
            if !newConfig.isEnabled {
                await stop()
                return
            }
        }

        // Main loop - on iOS we primarily monitor:
        // 1. UIPasteboard for clipboard changes
        // 2. Our own app's UI hierarchy
        // 3. Notifications from keyboard extension
        while !Task.isCancelled && isMonitoring {
            await performScan(configuration: currentConfig)

            let interval = currentConfig.performanceMode.scanInterval
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            currentConfig = await configurationStore.configuration
        }
    }

    private func performScan(configuration: LocalizerConfiguration) async {
        var elements: [TextElement] = []

        // 1. Check clipboard for new content
        if let clipboardText = await getClipboardText(),
           !clipboardText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            elements.append(TextElement(
                boundingBox: .zero,
                originalText: clipboardText,
                confidence: 1.0,
                source: .accessibility(AXUIElementWrapper())
            ))
        }

        // 2. Scan our own app's visible UI (for in-app translation)
        let appElements = await scanOwnAppUI()
        elements.append(contentsOf: appElements)

        // 3. Check for shared text from keyboard extension (via App Groups)
        if let sharedText = getSharedTextFromKeyboard() {
            elements.append(TextElement(
                boundingBox: .zero,
                originalText: sharedText,
                confidence: 1.0,
                source: .accessibility(AXUIElementWrapper())
            ))
        }

        guard !elements.isEmpty else { return }

        let screenBounds = UIScreen.main.bounds
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: screenBounds,
            sourceApp: Bundle.main.bundleIdentifier
        )

        if hasSignificantChanges(snapshot, lastSnapshot) {
            lastSnapshot = snapshot
            continuation.yield(snapshot)
        }
    }

    private func scanOwnAppUI() async -> [TextElement] {
        var elements: [TextElement] = []

        await MainActor.run {
            guard let windowScene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
                  let window = windowScene.windows.first(where: { $0.isKeyWindow }) else {
                return
            }

            elements = extractTextFromView(window, depth: 0)
        }

        return elements
    }

    private func extractTextFromView(_ view: UIView, depth: Int) -> [TextElement] {
        guard depth < 20 else { return [] }

        var elements: [TextElement] = []

        // Extract text from common text-containing views
        if let label = view as? UILabel, let text = label.text, !text.isEmpty {
            elements.append(TextElement(
                boundingBox: label.convert(label.bounds, to: nil),
                originalText: text,
                confidence: 1.0,
                source: .accessibility(AXUIElementWrapper())
            ))
        } else if let textField = view as? UITextField, let text = textField.text, !text.isEmpty {
            elements.append(TextElement(
                boundingBox: textField.convert(textField.bounds, to: nil),
                originalText: text,
                confidence: 1.0,
                source: .accessibility(AXUIElementWrapper())
            ))
        } else if let textView = view as? UITextView, let text = textView.text, !text.isEmpty {
            elements.append(TextElement(
                boundingBox: textView.convert(textView.bounds, to: nil),
                originalText: text,
                confidence: 1.0,
                source: .accessibility(AXUIElementWrapper())
            ))
        } else if let button = view as? UIButton, let title = button.title(for: .normal), !title.isEmpty {
            elements.append(TextElement(
                boundingBox: button.convert(button.bounds, to: nil),
                originalText: title,
                confidence: 1.0,
                source: .accessibility(AXUIElementWrapper())
            ))
        }

        // Recurse into subviews
        for subview in view.subviews {
            elements.append(contentsOf: extractTextFromView(subview, depth: depth + 1))
        }

        return elements
    }

    // MARK: - Clipboard Monitoring

    private func getClipboardText() async -> String? {
        await MainActor.run {
            UIPasteboard.general.string
        }
    }

    // MARK: - Keyboard Extension Integration

    private func getSharedTextFromKeyboard() -> String? {
        let sharedDefaults = UserDefaults(suiteName: "group.com.russianlocalizer")
        return sharedDefaults?.string(forKey: "keyboardSharedText")
    }

    // MARK: - Notifications

    private func startObserving() async {
        await MainActor.run {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(pasteboardChanged),
                name: UIPasteboard.changedNotification,
                object: nil
            )

            NotificationCenter.default.addObserver(
                self,
                selector: #selector(appDidBecomeActive),
                name: UIApplication.didBecomeActiveNotification,
                object: nil
            )
        }
    }

    private func stopObserving() async {
        await MainActor.run {
            NotificationCenter.default.removeObserver(self)
        }
    }

    @objc private func pasteboardChanged() {
        // Clipboard changed - next scan will pick it up
        logger.debug("Pasteboard changed")
    }

    @objc private func appDidBecomeActive() {
        logger.debug("App became active")
    }

    // MARK: - Helpers

    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }

        if abs(new.elements.count - old.elements.count) > 3 { return true }

        let newTexts = Set(new.translatableElements.map { $0.originalText })
        let oldTexts = Set(old.translatableElements.map { $0.originalText })

        return newTexts != oldTexts
    }
}

// MARK: - AXUIElementWrapper (iOS stub)

/// On iOS, AXUIElement is not available. This is a stub for compatibility.
public struct AXUIElementWrapper: Hashable, Sendable {
    public init() {}
    public init(_ element: Any?) {}

    public func hash(into hasher: inout Hasher) {
        hasher.combine("ios-stub")
    }

    public static func == (lhs: AXUIElementWrapper, rhs: AXUIElementWrapper) -> Bool {
        true
    }
}