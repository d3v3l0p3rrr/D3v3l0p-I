import Foundation
import ApplicationServices
import Combine
import CoreGraphics
import os.log

/// Accessibility-based text extractor - reads UI hierarchy directly
/// Works for most native and many third-party apps
public final class AccessibilityTextExtractor: TextExtractor, @unchecked Sendable {
    public let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation
    
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "AccessibilityExtractor")
    private let configurationStore: ConfigurationStore
    private let permissionManager: PermissionManager
    
    private var observer: AXObserver?
    private var observedApps: Set<pid_t> = []
    private var scanTask: Task<Void, Never>?
    private var lastSnapshot: ScreenTextSnapshot?
    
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
        
        // Check accessibility permission
        let status = await permissionManager.accessibilityStatus
        guard status == .granted else {
            logger.error("Accessibility permission not granted")
            throw LocalizerError.accessibilityPermissionDenied
        }
        
        guard scanTask == nil else { return }
        
        logger.info("Starting accessibility text extraction")
        
        scanTask = Task { [weak self] in
            await self?.scanLoop(configuration: config)
        }
        
        // Observe app switching
        await setupAppObserver()
    }
    
    public func stop() async {
        logger.info("Stopping accessibility text extraction")
        scanTask?.cancel()
        scanTask = nil
        
        if let observer = observer {
            AXObserverRemoveNotification(observer, kAXFocusedUIElementChangedNotification)
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        observedApps.removeAll()
        
        continuation.finish()
    }
    
    private func scanLoop(configuration: LocalizerConfiguration) async {
        var currentConfig = configuration
        
        for await newConfig in await configurationStore.configurationPublisher.values {
            currentConfig = newConfig
            if !newConfig.isEnabled {
                await stop()
                return
            }
        }
        
        // Continuous scanning with configured interval
        while !Task.isCancelled {
            let startTime = CFAbsoluteTimeGetCurrent()
            
            if currentConfig.isEnabled {
                await performScan(configuration: currentConfig)
            }
            
            let elapsed = CFAbsoluteTimeGetCurrent() - startTime
            let sleepTime = max(currentConfig.performanceMode.scanInterval - elapsed, 0.05)
            
            try? await Task.sleep(nanoseconds: UInt64(sleepTime * 1_000_000_000))
            
            // Refresh config
            currentConfig = await configurationStore.configuration
        }
    }
    
    private func performScan(configuration: LocalizerConfiguration) async {
        // Get frontmost application
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else { return }
        
        let pid = frontmostApp.processIdentifier
        let bundleId = frontmostApp.bundleIdentifier ?? ""
        
        // Check if app is excluded
        if configuration.excludedApps.contains(bundleId) {
            return
        }
        
        // Get accessibility element for the app
        let appElement = AXUIElementCreateApplication(pid)
        
        // Extract text elements
        let elements = await extractTextElements(from: appElement, pid: pid, bundleId: bundleId)
        
        guard !elements.isEmpty else { return }
        
        // Get screen bounds
        let screenBounds = NSScreen.main?.frame ?? .zero
        
        let snapshot = ScreenTextSnapshot(
            elements: elements,
            screenBounds: screenBounds,
            sourceApp: bundleId
        )
        
        // Only emit if changed significantly
        if hasSignificantChanges(snapshot, lastSnapshot) {
            lastSnapshot = snapshot
            continuation.yield(snapshot)
        }
    }
    
    private func extractTextElements(
        from element: AXUIElement,
        pid: pid_t,
        bundleId: String
    ) async -> [TextElement] {
        var elements: [TextElement] = []
        
        await traverseElement(element, depth: 0) { elem, frame in
            let texts = extractTextFromElement(elem)
            for text in texts {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, trimmed.count > 1 else { return }
                
                let wrapper = AXUIElementWrapper(elem)
                let element = TextElement(
                    boundingBox: frame,
                    originalText: trimmed,
                    confidence: 1.0,
                    source: .accessibility(wrapper)
                )
                elements.append(element)
            }
        }
        
        return elements
    }
    
    private func traverseElement(
        _ element: AXUIElement,
        depth: Int,
        maxDepth: Int = 20,
        handler: @escaping @Sendable (AXUIElement, CGRect) -> Void
    ) async {
        guard depth < maxDepth else { return }
        
        // Get frame
        var frame: CGRect = .zero
        if let positionRef = copyAttribute(element, kAXPositionAttribute),
           let sizeRef = copyAttribute(element, kAXSizeAttribute) {
            var position = CGPoint.zero
            var size = CGSize.zero
            AXValueGetValue(positionRef as! AXValue, .cgPoint, &position)
            AXValueGetValue(sizeRef as! AXValue, .cgSize, &size)
            frame = CGRect(origin: position, size: size)
        }
        
        // Process this element
        handler(element, frame)
        
        // Recurse into children
        if let childrenRef = copyAttribute(element, kAXChildrenAttribute),
           let children = childrenRef as? [AXUIElement] {
            for child in children {
                await traverseElement(child, depth: depth + 1, maxDepth: maxDepth, handler: handler)
            }
        }
    }
    
    private func extractTextFromElement(_ element: AXUIElement) -> [String] {
        var texts: [String] = []
        
        // Try various text attributes
        let textAttributes = [
            kAXValueAttribute,
            kAXTitleAttribute,
            kAXDescriptionAttribute,
            kAXPlaceholderValueAttribute,
            "AXSelectedText",
            "AXTextContent"
        ]
        
        for attr in textAttributes {
            if let valueRef = copyAttribute(element, attr),
               let text = valueRef as? String,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                texts.append(text)
            }
        }
        
        // For text fields, get selected/insertion point text
        if let roleRef = copyAttribute(element, kAXRoleAttribute),
           let role = roleRef as? String,
           role == kAXTextFieldRole || role == kAXTextAreaRole {
            if let valueRef = copyAttribute(element, kAXValueAttribute),
               let text = valueRef as? String {
                texts.append(text)
            }
        }
        
        return texts
    }
    
    private func copyAttribute(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return result == .success ? value : nil
    }
    
    private func hasSignificantChanges(_ new: ScreenTextSnapshot, _ old: ScreenTextSnapshot?) -> Bool {
        guard let old = old else { return true }
        
        // Quick check: different app or significantly different element count
        if new.sourceApp != old.sourceApp { return true }
        if abs(new.elements.count - old.elements.count) > 3 { return true }
        
        // Check if any text content changed
        let newTexts = Set(new.translatableElements.map { $0.originalText })
        let oldTexts = Set(old.translatableElements.map { $0.originalText })
        
        return newTexts != oldTexts
    }
    
    private func setupAppObserver() async {
        // Create observer for app switching notifications
        var observerRef: AXObserver?
        let callback: @convention(c) (AXObserver, AXUIElement, CFString, UnsafeMutableRawPointer?) -> Void = { _, _, _, context in
            Task { @MainActor in
                guard let extractor = Unmanaged<AccessibilityTextExtractor>.fromOpaque(context!).takeUnretainedValue() as? AccessibilityTextExtractor else { return }
                await extractor.handleAppSwitch()
            }
        }
        
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let result = AXObserverCreate(ProcessInfo.processInfo.processIdentifier, callback, &observerRef)
        
        if result == .success, let observer = observerRef {
            self.observer = observer
            CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
            
            // Observe frontmost app changes
            if let frontmostApp = NSWorkspace.shared.frontmostApplication {
                let appElement = AXUIElementCreateApplication(frontmostApp.processIdentifier)
                AXObserverAddNotification(observer, appElement, kAXFocusedUIElementChangedNotification as CFString, selfPtr)
            }
        }
    }
    
    private func handleAppSwitch() async {
        // App switch handling - next scan will pick up new app
        logger.debug("App switch detected")
    }
}

/// Extension for getting frontmost app on macOS (for testing) / iOS equivalent
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit

extension NSWorkspace {
    static let shared = NSWorkspace()
    
    var frontmostApplication: NSRunningApplication? {
        // On iOS, we'd use a different approach - this is for macOS testing
        nil
    }
}

class NSRunningApplication {
    let processIdentifier: pid_t
    let bundleIdentifier: String?
    
    init(pid: pid_t, bundleId: String?) {
        self.processIdentifier = pid
        self.bundleIdentifier = bundleId
    }
}

class NSScreen {
    static var main: NSScreen? { NSScreen() }
    var frame: CGRect { CGRect(x: 0, y: 0, width: 390, height: 844) }
}
#endif