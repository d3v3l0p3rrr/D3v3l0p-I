import Foundation
import UIKit
import os.log

/// Production-ready Accessibility Text Extractor for iOS 18+
/// Uses multiple sources: own app UI, clipboard, keyboard extension, share extension
/// Leverages Darwin notifications for cross-process communication
public final class AccessibilityTextExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation

    private let logger = Logger(subsystem: "com.russianlocalizer", category: "AccessibilityExtractor")
    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager

    private var scanTask: Task<Void, Never>?
    private var configObserverTask: Task<Void, Never>?
    private var notificationObserverTask: Task<Void, Never>?
    private var lastSnapshot: ScreenTextSnapshot?

    // Clipboard state
    private var lastClipboardContent: String = ""
    private var lastClipboardChange: TimeInterval = 0

    // Keyboard extension shared state
    private var lastKeyboardText: String = ""
    private var lastKeyboardChange: TimeInterval = 0

    // Text element cache to avoid duplicates
    private var elementCache: [String: TextElement] = [:]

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

        let status = await permissionManager.accessibilityStatus
        guard status == .granted || status == .notDetermined else {
            logger.error("Accessibility permission not granted")
            throw LocalizerError.accessibilityPermissionDenied
        }

        guard scanTask == nil else { return }

        logger.info("Starting accessibility text extraction")

        // Initialize clipboard baseline
        lastClipboardContent = await getClipboardText() ?? ""

        // Start tasks
        scanTask = Task { [weak self] in
            await self?.monitoringLoop(configuration: config)
        }

        configObserverTask = Task { [weak self] in
            await self?.observeConfig()
        }

        notificationObserverTask = Task { [weak self] in
            await self?.observeDarwinNotifications()
        }

        // Observe system notifications
        await startSystemObserving()
    }

    public func stop() async {
        logger.info("Stopping accessibility text extraction")
        scanTask?.cancel()
        scanTask = nil

        configObserverTask?.cancel()
        configObserverTask = nil

        notificationObserverTask?.cancel()
        notificationObserverTask = nil

        await stopSystemObserving()
        elementCache.removeAll()
        continuation.finish()
    }

    // MARK: - Monitoring Loop

    private func monitoringLoop(configuration: LocalizerConfiguration) async {
        var currentConfig = configuration

        while !Task.isCancelled {
            await performScan(configuration: currentConfig)

            let interval = currentConfig.performanceMode.scanInterval
            do {
                try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            } catch {
                break
            }
            currentConfig = await configurationStore.configuration
        }
    }

    private func performScan(configuration: LocalizerConfiguration) async {
        var newElements: [TextElement] = []

        // 1. Clipboard monitoring (with debounce)
        if let clipboardText = await getClipboardText() {
            let trimmed = clipboardText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && trimmed != lastClipboardContent {
                lastClipboardContent = trimmed
                lastClipboardChange = Date().timeIntervalSince1970
                newElements.append(makeElement(text: trimmed, source: .clipboard))
            }
        }

        // 2. Own app UI scanning
        let appElements = await scanOwnAppUI()
        newElements.append(contentsOf: appElements)

        // 3. Keyboard extension shared text
        if let keyboardText = getSharedTextFromKeyboard(),
           keyboardText != lastKeyboardText {
            lastKeyboardText = keyboardText
            lastKeyboardChange = Date().timeIntervalSince1970
            newElements.append(makeElement(text: keyboardText, source: .keyboard))
        }

        // 4. Share extension incoming (via Darwin notification)
        // Handled in observeDarwinNotifications()

        guard !newElements.isEmpty else { return }

        // Deduplicate by text content
        let uniqueElements = deduplicate(newElements)

        let screenBounds = UIScreen.main.bounds
        let snapshot = ScreenTextSnapshot(
            elements: uniqueElements,
            screenBounds: screenBounds,
            sourceApp: Bundle.main.bundleIdentifier
        )

        if hasSignificantChanges(snapshot, lastSnapshot) {
            lastSnapshot = snapshot
            continuation.yield(snapshot)
        }
    }

    // MARK: - Own App UI Scanning (Enhanced)

    private func scanOwnAppUI() async -> [TextElement] {
        var elements: [TextElement] = []

        await MainActor.run {
            guard let windowScene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
                  let window = windowScene.windows.first(where: { $0.isKeyWindow }) else {
                return
            }

            elements = scanViewHierarchy(window, depth: 0)
        }

        return elements
    }

    private func scanViewHierarchy(_ view: UIView, depth: Int) -> [TextElement] {
        guard depth < 25 else { return [] }

        var elements: [TextElement] = []

        // Extract text from view
        if let text = extractText(from: view) {
            let frame = view.convert(view.bounds, to: nil)
            if frame.width > 10 && frame.height > 10 { // Filter tiny views
                elements.append(TextElement(
                    boundingBox: frame,
                    originalText: text,
                    confidence: 1.0,
                    source: .accessibility(AXUIElementWrapper(view: view))
                ))
            }
        }

        // Recurse efficiently - skip hidden/transparent views
        for subview in view.subviews where !subview.isHidden && subview.alpha > 0.01 {
            elements.append(contentsOf: scanViewHierarchy(subview, depth: depth + 1))
        }

        return elements
    }

    private func extractText(from view: UIView) -> String? {
        // Prioritize by view type for better accuracy
        switch view {
        case let label as UILabel:
            return label.text?.isEmpty == false ? label.text : nil
        case let textField as UITextField:
            return textField.text?.isEmpty == false ? textField.text : nil
        case let textView as UITextView:
            return textView.text?.isEmpty == false ? textView.text : nil
        case let button as UIButton:
            return button.title(for: .normal)?.isEmpty == false ? button.title(for: .normal) : nil
        case let searchBar as UISearchBar:
            return searchBar.text?.isEmpty == false ? searchBar.text : nil
        case let textView as UITextView where textView is UITextField:
            return (textView as? UITextField)?.text?.isEmpty == false ? (textView as? UITextField)?.text : nil
        default:
            // Check accessibility label for other views
            if let label = view.accessibilityLabel, !label.isEmpty {
                return label
            }
            return nil
        }
    }

    // MARK: - Clipboard Monitoring

    private func getClipboardText() async -> String? {
        await MainActor.run { UIPasteboard.general.string }
    }

    // MARK: - Keyboard Extension Integration

    private func getSharedTextFromKeyboard() -> String? {
        let sharedDefaults = UserDefaults(suiteName: "group.com.russianlocalizer")
        return sharedDefaults?.string(forKey: "keyboardSharedText")
    }

    // MARK: - Darwin Notifications (Cross-process)

    private func observeDarwinNotifications() async {
        for await notification in DarwinNotificationCenter.stream(for: .translationRequested) {
            if let text = notification?["text"] as? String {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    _ = continuation.yield(ScreenTextSnapshot(
                        elements: [makeElement(text: trimmed, source: .shareExtension)],
                        screenBounds: UIScreen.main.bounds,
                        sourceApp: notification?["sourceApp"] as? String
                    ))
                }
            }
        }
    }

    // MARK: - System Notifications

    private func startSystemObserving() async {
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

    private func stopSystemObserving() async {
        await MainActor.run {
            NotificationCenter.default.removeObserver(self)
        }
    }

    @objc private func pasteboardChanged() {
        logger.trace("Pasteboard changed notification")
    }

    @objc private func appDidBecomeActive() {
        logger.debug("App became active - refreshing clipboard baseline")
        Task {
            lastClipboardContent = await getClipboardText() ?? ""
        }
    }

    // MARK: - Helpers

    private func makeElement(text: String, source: TextElement.Source) -> TextElement {
        let sourceKey = sourceDescription(source)
        let cacheKey = "\(sourceKey)-\(text.stableHash)"
        if let cached = elementCache[cacheKey] {
            return cached
        }

        let element = TextElement(
            boundingBox: .zero, // Updated by overlay if needed
            originalText: text,
            confidence: 1.0,
            source: source
        )

        // Simple LRU cache
        if elementCache.count > 500 {
            elementCache.removeAll()
        }
        elementCache[cacheKey] = element
        return element
    }

    private func sourceDescription(_ source: TextElement.Source) -> String {
        switch source {
        case .accessibility: return "accessibility"
        case .vision: return "vision"
        case .clipboard: return "clipboard"
        case .keyboardExtension: return "keyboardExtension"
        case .manual: return "manual"
        }
    }

    private func deduplicate(_ elements: [TextElement]) -> [TextElement] {
        var seen = Set<String>()
        return elements.filter { element in
            let key = element.originalText.lowercased()
            if seen.contains(key) { return false }
            seen.insert(key)
            return true
        }
    }

    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }
        if abs(new.elements.count - old.elements.count) > 3 { return true }
        return Set(new.translatableElements.map(\.originalText)) != Set(old.translatableElements.map(\.originalText))
    }
}

// MARK: - AXUIElementWrapper (iOS stub with view reference)

/// Lightweight wrapper for view reference
public struct AXUIElementWrapper: Hashable, Sendable {
    private let id: ObjectIdentifier?

    public init() { self.id = nil }
    public init(view: UIView) { self.id = ObjectIdentifier(view) }
    public init(_ element: Any?) { self.id = element.map(ObjectIdentifier.init) }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id?.hashValue ?? 0)
    }

    public static func == (lhs: AXUIElementWrapper, rhs: AXUIElementWrapper) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - String Extension

private extension String {
    var stableHash: String {
        var hash: UInt64 = 5381
        for byte in utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        return String(hash, radix: 16)
    }
}