import Foundation
import UIKit
import os.log

/// Production-ready Accessibility Text Extractor for iOS 18+
/// Uses multiple sources: own app UI, clipboard, keyboard extension, share extension
/// Leverages Darwin notifications for cross-process signaling (payload via App Groups)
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
    // Element cache with LRU eviction and TTL
    private var elementCache: [String: CacheEntry] = [:]
    private var cacheAccessOrder: [String] = []
    private let maxCacheEntries = 500
    private let cacheTTL: TimeInterval = 300 // 5 minutes

    private struct CacheEntry {
        let element: TextElement
        let timestamp: Date
    }

    // Adaptive scanning
    private var consecutiveNoChanges = 0
    private let maxConsecutiveNoChanges = 5
    private var currentScanInterval: TimeInterval = 0.5

    public var isExtracting: Bool {
        get async { scanTask != nil }
    }

    public init(
        configurationStore: ConfigurationStore,
        permissionManager: PermissionManager
    ) {
        self.configurationStore = configurationStore
        self.permissionManager = permissionManager

        (self.snapshots, self.continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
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
        currentScanInterval = currentConfig.performanceMode.scanInterval

        while !Task.isCancelled {
            let hadChanges = await performScan(configuration: currentConfig)

            // Adaptive scan interval logic
            if currentConfig.performanceMode.isAdaptive {
                if hadChanges {
                    // Content changed - scan faster (MIN not MAX)
                    consecutiveNoChanges = 0
                    currentScanInterval = min(currentConfig.performanceMode.scanInterval, 0.2)
                } else {
                    // No changes - gradually slow down
                    consecutiveNoChanges += 1
                    if consecutiveNoChanges >= maxConsecutiveNoChanges {
                        currentScanInterval = min(currentScanInterval * 1.5, 5.0)
                    }
                }
            } else {
                currentScanInterval = currentConfig.performanceMode.scanInterval
            }

            do {
                try await Task.sleep(nanoseconds: UInt64(currentScanInterval * 1_000_000_000))
            } catch {
                break
            }
            currentConfig = await configurationStore.configuration
        }
    }

    @discardableResult
    private func performScan(configuration: LocalizerConfiguration) async -> Bool {
        var newElements: [TextElement] = []

        // 1. Clipboard monitoring (with debounce) - opt-in only
        if configuration.enableClipboardMonitoring,
           let clipboardText = await getClipboardText() {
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

        // 3. Keyboard extension shared text (via App Group)
        if let keyboardText = getSharedTextFromKeyboard(),
           keyboardText != lastKeyboardText {
            lastKeyboardText = keyboardText
            lastKeyboardChange = Date().timeIntervalSince1970
            newElements.append(makeElement(text: keyboardText, source: .keyboardExtension))
        }

        // 4. Share extension incoming (via Darwin notification - payload in App Group)
        // Handled in observeDarwinNotifications()

        guard !newElements.isEmpty else { return false }

        // Deduplicate by text content + quantized position
        let uniqueElements = deduplicate(newElements)

        let screenBounds = UIScreen.main.bounds
        let snapshot = ScreenTextSnapshot(
            elements: uniqueElements,
            screenBounds: screenBounds,
            sourceApp: Bundle.main.bundleIdentifier
        )

        let hadChanges = hasSignificantChanges(snapshot, lastSnapshot)
        if hadChanges {
            lastSnapshot = snapshot
            continuation.yield(snapshot)
        }
        return hadChanges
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
        // Use the correct App Group for keyboard communication
        let sharedDefaults = UserDefaults(suiteName: ConfigurationStoreImpl.keyboardAppGroup)
        return sharedDefaults?.string(forKey: "keyboardSharedText")
    }

    // MARK: - Darwin Notifications (Cross-process signaling only)

    private func observeDarwinNotifications() async {
        // Darwin notifications don't carry payload - read from App Group instead
        for await _ in DarwinNotificationCenter.stream(for: .translationRequested) {
            // Read actual text from App Group (written by share extension)
            if let sharedDefaults = UserDefaults(suiteName: ConfigurationStoreImpl.configAppGroup),
               let text = sharedDefaults.string(forKey: "shareExtensionText"),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {

                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                _ = continuation.yield(ScreenTextSnapshot(
                    elements: [makeElement(text: trimmed, source: .keyboardExtension)],
                    screenBounds: UIScreen.main.bounds,
                    sourceApp: sharedDefaults.string(forKey: "shareExtensionSourceApp")
                ))

                // Clear after reading
                sharedDefaults.removeObject(forKey: "shareExtensionText")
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
        logger.debug("App became active - NOT resetting clipboard baseline")
        // DO NOT reset clipboard baseline here - would swallow text copied in other apps
    }

    // MARK: - Helpers

    private func makeElement(text: String, source: TextElement.Source) -> TextElement {
        let sourceKey = sourceDescription(source)
        let cacheKey = "\(sourceKey)-\(text.stableHash)"

        // Check cache with TTL
        if let cached = elementCache[cacheKey],
           Date().timeIntervalSince(cached.timestamp) < cacheTTL {
            // Update access order
            cacheAccessOrder.removeAll { $0 == cacheKey }
            cacheAccessOrder.append(cacheKey)
            return cached.element
        }

        let element = TextElement(
            boundingBox: .zero, // Updated by overlay if needed
            originalText: text,
            confidence: 1.0,
            source: source
        )

        // Evict expired entries
        evictExpiredEntries()

        // Evict LRU if at capacity
        if elementCache.count >= maxCacheEntries {
            evictLRU()
        }

        elementCache[cacheKey] = CacheEntry(element: element, timestamp: Date())
        cacheAccessOrder.append(cacheKey)
        return element
    }

    private func evictExpiredEntries() {
        let now = Date()
        let expiredKeys = elementCache.compactMap { (key, entry) in
            now.timeIntervalSince(entry.timestamp) > cacheTTL ? key : nil
        }
        for key in expiredKeys {
            elementCache.removeValue(forKey: key)
            cacheAccessOrder.removeAll { $0 == key }
        }
    }

    private func evictLRU() {
        guard let oldestKey = cacheAccessOrder.first else { return }
        elementCache.removeValue(forKey: oldestKey)
        cacheAccessOrder.removeFirst()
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

    /// Deduplicate by text + quantized bounding box (not just lowercased text)
    private func deduplicate(_ elements: [TextElement]) -> [TextElement] {
        var seen = Set<String>()
        return elements.filter { element in
            let key = "\(element.originalText.lowercased())-\(quantize(element.boundingBox))"
            if seen.contains(key) { return false }
            seen.insert(key)
            return true
        }
    }

    private func quantize(_ rect: CGRect) -> String {
        let qx = Int(rect.origin.x / 10) * 10
        let qy = Int(rect.origin.y / 10) * 10
        let qw = Int(rect.width / 10) * 10
        let qh = Int(rect.height / 10) * 10
        return "\(qx),\(qy),\(qw),\(qh)"
    }

    /// Compare both text and quantized positions
    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }
        if abs(new.elements.count - old.elements.count) > 3 { return true }
        let newKeys = Set(new.translatableElements.map { "\($0.originalText.lowercased())-\(quantize($0.boundingBox))" })
        let oldKeys = Set(old.translatableElements.map { "\($0.originalText.lowercased())-\(quantize($0.boundingBox))" })
        return newKeys != oldKeys
    }
}