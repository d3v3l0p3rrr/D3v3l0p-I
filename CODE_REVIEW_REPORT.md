# RussianLocalizer Code Review Report

**Date:** 2026-12-04  
**Scope:** Sources/RussianLocalizerCore/Services/*.swift, Sources/UI/Views/RussianLocalizerApp.swift, Sources/RussianLocalizerCore/Protocols/Services.swift, Sources/RussianLocalizerCore/Extensions/Dependencies.swift, and related extension targets

---

## Executive Summary

The codebase demonstrates **strong architectural foundations** with proper use of actors, structured concurrency, and dependency injection. However, there are **CRITICAL concurrency bugs**, **memory leaks**, and **platform compliance issues** that must be addressed before production deployment.

---

## 🔴 CRITICAL Issues (Must Fix)

### 1. `@unchecked Sendable` Abuse - Multiple Files

**Location:** `Sources/RussianLocalizerCore/Services/Dependencies.swift` (lines 30, 55, 104, 123, 144, 155)  
**Location:** `Sources/RussianLocalizerCore/Services/*.swift` (all service implementations)

**Problem:** Every production service and preview implementation is marked `@unchecked Sendable` without justification. The compiler cannot verify thread safety.

**Evidence:**
```swift
// Dependencies.swift line 30
private final class TextExtractorPreview: TextExtractor, @unchecked Sendable {
    let snapshots: AsyncStream<ScreenTextSnapshot>
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation  // NOT thread-safe!
}
```

**AsyncStream.Continuation is NOT Sendable** - yielding from multiple threads causes data races.

**Fix:** Remove `@unchecked Sendable` and make types actually thread-safe:
```swift
// Use actors for stateful services
private actor TextExtractorPreview: TextExtractor {
    private let continuation: AsyncStream<ScreenTextSnapshot>.Continuation
    private let snapshots: AsyncStream<ScreenTextSnapshot>
    
    init() {
        (self.snapshots, self.continuation) = AsyncStream.makeStream()
    }
    
    func start() async throws { ... }
    func stop() async { continuation.finish() }
}
```

---

### 2. Data Race in `VisionOCRExtractor.latestFrame` - Line 109

**Location:** `Sources/RussianLocalizerCore/Services/VisionOCRExtractor.swift:109`

**Problem:** `OSAtomicCompareAndSwapPtrBarrier` with `Unmanaged.passUnretained` creates **use-after-free** and **memory leaks**.

```swift
public func receiveFrame(_ pixelBuffer: CVPixelBuffer, timestamp: TimeInterval = Date().timeIntervalSince1970) {
    let _ = OSAtomicCompareAndSwapPtrBarrier(
        nil, 
        Unmanaged.passUnretained(pixelBuffer).toOpaque(), 
        &latestFrame  // UnsafeMutableRawPointer!
    )
    frameTimestamp = timestamp
}
```

**Issues:**
- `passUnretained` doesn't retain - buffer can be deallocated while held
- No corresponding `takeUnretainedValue()` / release on read side
- `latestFrame` is `CVPixelBuffer?` but manipulated as raw pointer
- Atomic only protects pointer swap, not buffer lifetime

**Fix:** Use thread-safe buffer queue with proper retain/release:
```swift
private actor FrameBuffer {
    private var latest: CVPixelBuffer?
    private var timestamp: TimeInterval = 0
    
    func update(_ buffer: CVPixelBuffer, timestamp: TimeInterval) {
        self.latest = buffer  // Automatic retain
        self.timestamp = timestamp
    }
    
    func takeLatest() -> (CVPixelBuffer, TimeInterval)? {
        guard let buffer = latest else { return nil }
        latest = nil
        return (buffer, timestamp)
    }
}
```

---

### 3. Retain Cycle in `OverlayControllerImpl` - Lines 28, 37, 191

**Location:** `Sources/RussianLocalizerCore/Services/OverlayController.swift`

**Problem:** `TooltipHitArea` captures `self` via `showTimer` Task, and `OverlayRootView` holds `@ObservedObject state` which retains the controller.

```swift
// Line 191: Task stored in @State - captures self
@State private var showTimer: Task<Void, Never>?

// Line 225-230: Task captures self implicitly
showTimer = Task {
    try? await Task.sleep(nanoseconds: 3_000_000_000)
    if !Task.isCancelled {
        await MainActor.run { withAnimation { isVisible = false } }
    }
}
```

**Fix:** Use weak capture or structured concurrency:
```swift
private func scheduleHide() {
    showTimer?.cancel()
    showTimer = Task { [weak self] in  // Can't capture self in View - use different pattern
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        await MainActor.run { 
            // Need different approach - use onDisappear or timeline view
        }
    }
}
```

**Better:** Replace Task-based timers with `.onChange` + `TimelineView` or `Timer.publish`.

---

### 4. `DarwinNotificationCenter.Observer` Leak - Lines 42, 52, 64

**Location:** `Sources/RussianLocalizerCore/Extensions/DarwinNotificationCenter.swift`

**Problem:** `Unmanaged.passRetained` creates observer but `removeObserver` calls `takeUnretainedValue()` - **mismatched retain/release**.

```swift
// Line 42: passRetained (+1 retain)
let observer = UnsafeMutableRawPointer(Unmanaged.passRetained(Observer(callback: callback)).toOpaque())

// Line 52: takeUnretainedValue (NO release!)
let observerObj = Unmanaged<Observer>.fromOpaque(observer).takeUnretainedValue()

// Line 68: removeObserver doesn't release the Observer object
CFNotificationCenterRemoveObserver(center, observer, nil, nil)
// Observer instance LEAKED forever
```

**Fix:** Match retain/release:
```swift
public static func removeObserver(_ observer: NSObjectProtocol) {
    CFNotificationCenterRemoveObserver(center, observer, nil, nil)
    // Must release the Observer
    Unmanaged<Observer>.fromOpaque(UnsafeRawPointer(Unmanaged.passUnretained(observer as! Observer).toOpaque())).release()
}
```

**Better:** Wrap in a proper class that handles cleanup in `deinit`.

---

### 5. `AppDelegate` Creates Duplicate Services - Lines 52-72

**Location:** `Sources/UI/Views/RussianLocalizerApp.swift:52-72`

**Problem:** `AppDelegate` creates **new instances** of all services, while `DependencyValues.liveValue` also creates instances. **Two separate orchestrators running simultaneously**.

```swift
// AppDelegate creates its own instances
let configStore = ConfigurationStoreImpl()  // Instance 1
let orchestrator = LocalizerOrchestratorImpl(...)  // Instance 1

// Dependencies extension also creates instances (line 254-283)
let configStore = ConfigurationStoreImpl()  // Instance 2 - DIFFERENT!
let orchestrator = LocalizerOrchestratorImpl(...)  // Instance 2
```

**Consequences:**
- Two orchestrators fighting over overlay window
- Double OCR processing
- Configuration out of sync between instances
- Memory waste

**Fix:** Use single shared instances via dependency injection:
```swift
public class AppDelegate: NSObject, UIApplicationDelegate {
    // Resolve from dependencies, don't create
    private lazy var orchestrator: LocalizerOrchestrator = {
        @Dependency(\.localizerOrchestrator) var orchestrator: LocalizerOrchestrator
        return orchestrator
    }()
    
    // Or use a proper service locator / container
}
```

---

### 6. `AccessibilityTextExtractor` NotificationCenter Leak - Lines 262-281

**Location:** `Sources/RussianLocalizerCore/Services/AccessibilityTextExtractor.swift`

**Problem:** `addObserver` with `self` selector but `removeObserver(self)` in `stopSystemObserving` - **race condition** if `stop()` called while notifications in flight.

```swift
// Line 262-267: Adds self as observer
NotificationCenter.default.addObserver(
    self, selector: #selector(pasteboardChanged), ...
)

// Line 279-281: Removes self
NotificationCenter.default.removeObserver(self)
```

**Issue:** If `pasteboardChanged` fires during `removeObserver`, `self` may be deallocated. Also, `@objc` methods on `@unchecked Sendable` class = **data race on `self`**.

**Fix:** Use `NotificationCenter` publisher API or dedicated observer token:
```swift
private var observerTokens: [NSObjectProtocol] = []

private func startSystemObserving() async {
    await MainActor.run {
        let token1 = NotificationCenter.default.addObserver(
            forName: UIPasteboard.changedNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.pasteboardChanged() }
        observerTokens.append(token1)
        // ...
    }
}

private func stopSystemObserving() async {
    await MainActor.run {
        observerTokens.forEach { NotificationCenter.default.removeObserver($0) }
        observerTokens.removeAll()
    }
}
```

---

### 7. `ConfigurationStoreImpl` Not Thread-Safe - Lines 12-31

**Location:** `Sources/RussianLocalizerCore/Services/ConfigurationStore.swift`

**Problem:** `CurrentValueSubject` is thread-safe for *sending*, but `loadConfiguration()` and `saveConfiguration()` access `userDefaults` **without synchronization** from `update()` which runs on arbitrary threads.

```swift
public func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async {
    var config = subject.value  // Read on arbitrary thread
    block(&config)
    saveConfiguration(config)   // Write to UserDefaults - NOT thread-safe!
    subject.send(config)
}
```

**UserDefaults is NOT thread-safe** for concurrent read/write. Multiple extensions (keyboard, Safari, main app) hitting this simultaneously = **corruption**.

**Fix:** Serialize all UserDefaults access via actor:
```swift
private actor UserDefaultsActor {
    let userDefaults: UserDefaults
    let configKey: String
    
    func load() -> LocalizerConfiguration? { ... }
    func save(_ config: LocalizerConfiguration) { ... }
}

public final class ConfigurationStoreImpl: ConfigurationStore {
    private let actor = UserDefaultsActor(...)
    
    public func update(_ block: @escaping @Sendable (inout LocalizerConfiguration) -> Void) async {
        let config = await actor.load() ?? LocalizerConfiguration()
        var newConfig = config
        block(&newConfig)
        await actor.save(newConfig)
        subject.send(newConfig)
    }
}
```

---

## 🟠 MAJOR Issues (Should Fix)

### 8. `LocalizerOrchestratorImpl.start()` TaskGroup Logic Bug - Lines 57-95

**Location:** `Sources/RussianLocalizerCore/Services/LocalizerOrchestrator.swift`

**Problem:** `try await group.next()` waits for **first task to complete**, not all. If accessibility extractor starts quickly but vision extractor fails to start, the group succeeds but vision never runs.

```swift
try await withThrowingTaskGroup(of: Void.self) { group in
    group.addTask { try await self.accessibilityExtractor.start() }
    group.addTask { try? await self.visionExtractor.start() }  // Errors swallowed!
    group.addTask { await self.pipeline.run(...) }  // Runs forever
    group.addTask { await self.watchConfiguration() }  // Runs forever
    
    try await group.next()  // Returns when FIRST task completes (accessibility)
}  // Other tasks continue but errors ignored!
```

**Fix:** Use proper structured concurrency:
```swift
try await withThrowingTaskGroup(of: Void.self) { group in
    group.addTask { try await self.accessibilityExtractor.start() }
    
    if config.performanceMode != .powerSave {
        let visionStatus = await self.permissionManager.screenCaptureStatus
        if visionStatus == .granted {
            group.addTask { try await self.visionExtractor.start() }
        }
    }
    
    // Start long-running tasks
    group.addTask { await self.pipeline.run(...) }
    group.addTask { await self.watchConfiguration() }
    
    // Wait for startup tasks only
    try await group.next()  // First completion (accessibility start)
    
    // But DON'T exit scope - keep group alive!
    // Better: separate startup from long-running
}
```

**Better architecture:** Separate `startup()` from `run()` phases.

---

### 9. `TranslationPipeline.mergeStreams` Loses Vision Updates - Lines 255-279

**Location:** `Sources/RussianLocalizerCore/Services/LocalizerOrchestrator.swift`

**Problem:** Secondary (vision) stream only yields if `hasSignificantChanges` vs **last vision snapshot**, not vs primary. Vision updates that don't change vision's own last snapshot are dropped even if accessibility hasn't seen them.

```swift
Task {
    for await snapshot in secondary {
        secondaryLatest = snapshot
        if let last = secondaryLatest, hasSignificantChanges(snapshot, last) {
            continuation.yield(snapshot)  // Compares vision-to-vision
        }
    }
}
```

**Fix:** Compare against last *merged* snapshot:
```swift
private func mergeStreams(...) -> AsyncStream<ScreenTextSnapshot> {
    AsyncStream { continuation in
        var lastYielded: ScreenTextSnapshot?
        
        Task {
            for await snapshot in primary {
                lastYielded = snapshot
                continuation.yield(snapshot)
            }
            continuation.finish()
        }
        
        Task {
            for await snapshot in secondary {
                if lastYielded == nil || hasSignificantChanges(snapshot, lastYielded) {
                    lastYielded = snapshot
                    continuation.yield(snapshot)
                }
            }
        }
    }
}
```

---

### 10. `OnDeviceTranslator.BatchProcessor` Concurrency Bug - Lines 360-390

**Location:** `Sources/RussianLocalizerCore/Services/OnDeviceTranslator.swift`

**Problem:** `active` counter modified across task boundaries without synchronization. `defer { active -= 1 }` runs in child task, but `addNext()` reads `active` in parent task - **data race**.

```swift
func process(...) async throws -> [(Int, Output)] {
    try await withThrowingTaskGroup(of: (Int, Output).self) { group in
        var index = 0
        var active = 0  // NOT atomic, accessed from multiple tasks!
        
        func addNext() {
            while index < items.count && active < maxConcurrency {  // Race!
                // ...
                group.addTask {
                    defer { active -= 1 }  // Different task!
                    return try await transform(idx, item)
                }
            }
        }
        // ...
    }
}
```

**Fix:** Use actor or atomic:
```swift
private actor ConcurrencyLimiter {
    var active = 0
    let max: Int
    
    func tryAcquire() -> Bool {
        if active < max { active += 1; return true }
        return false
    }
    
    func release() { active -= 1 }
}

// Or use AsyncSemaphore pattern
```

---

### 11. `VisionOCRExtractor.sharedForExtension` Creates Config Mismatch - Lines 133-139

**Location:** `Sources/RussianLocalizerCore/Services/VisionOCRExtractor.swift`

**Problem:** Broadcast extension gets **default ConfigurationStoreImpl/PermissionManagerImpl** instead of app's configured instances. Extension and main app use different UserDefaults suite or in-memory defaults.

```swift
private static func sharedForExtension() -> VisionOCRExtractor {
    extensionInstance ?? VisionOCRExtractor(
        configurationStore: ConfigurationStoreImpl(),  // Default suite!
        permissionManager: PermissionManagerImpl()
    )
}
```

**Fix:** Require explicit configuration for extension:
```swift
public static func configureForExtension(
    configStore: ConfigurationStore, 
    permissionManager: PermissionManager
) {
    extensionInstance = VisionOCRExtractor(
        configurationStore: configStore,
        permissionManager: permissionManager
    )
}

// In Broadcast Extension:
let configStore = ConfigurationStoreImpl(suiteName: "group.com.russianlocalizer")
let permissionManager = PermissionManagerImpl()
VisionOCRExtractor.configureForExtension(configStore: configStore, permissionManager: permissionManager)
```

---

### 12. Keyboard Extension Creates Own Translator - Line 91, 41

**Location:** `Sources/Keyboard/Sources/KeyboardViewController.swift`

**Problem:** Keyboard extension creates **separate `OnDeviceTranslator` instance** (line 91), duplicating model loading, cache, and sessions. Should share via App Groups or native messaging.

```swift
private func setupServices() {
    translator = OnDeviceTranslator()  // Separate instance!
}
```

**Also:** Line 41 creates `TranslationResult` struct that's not Sendable but used across actors.

**Fix:** Use shared translator via native messaging host or dependency injection through App Groups.

---

### 13. `SafariWebExtensionHandler` Creates Translator Per Request - Lines 41, 64

**Location:** `Sources/RussianLocalizerSafari/SafariWebExtensionHandler.swift`

**Problem:** New `OnDeviceTranslator()` created for **every translation request** - extreme overhead.

```swift
case "translate":
    let translator = OnDeviceTranslator()  // Created per request!
    let translated = try await translator.translate(...)

case "translateBatch":
    let translator = OnDeviceTranslator()  // Created per request!
    let translations = try await translator.translateBatch(...)
```

**Fix:** Singleton or shared instance:
```swift
private let translator = OnDeviceTranslator()  // Created once in init
```

---

### 14. `NativeMessagingHost` Signal Handler Captures Self - Lines 189-194

**Location:** `Sources/RussianLocalizerNativeHost/main.swift`

**Problem:** Signal handlers capture `self` and call async methods - **undefined behavior** in Swift signal context.

```swift
signal(SIGTERM) { _ in
    Task { await self.shutdown() }  // UNSAFE in signal handler!
}
```

**Fix:** Use async-safe flag:
```swift
private var shutdownRequested = false

signal(SIGTERM) { _ in
    shutdownRequested = true  // Async-signal-safe
}

private func readLoop() async {
    while isRunning && !shutdownRequested { ... }
    await shutdown()
}
```

---

### 15. `OverlayControllerImpl` Window Scene Race - Lines 78-83

**Location:** `Sources/RussianLocalizerCore/Services/OverlayController.swift`

**Problem:** `UIApplication.shared.connectedScenes` accessed on `@MainActor` but scene list can change. Force-unwrapped `first(where:)` crashes if no foreground scene.

```swift
@MainActor
private func createWindow() {
    guard let scene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive }) else {
        logger.error("No active window scene")
        return
    }
    // ...
}
```

**Fix:** Handle gracefully, observe scene changes:
```swift
@MainActor
private func createWindow() {
    let scenes = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .filter { $0.activationState == .foregroundActive }
    
    guard let scene = scenes.first else {
        logger.error("No active window scene, retrying...")
        // Schedule retry or use key window fallback
        return
    }
    // ...
}
```

---

## 🟡 MINOR Issues (Nice to Fix)

### 16. Duplicate `stableHash` Extension - Multiple Files

**Location:** `OnDeviceTranslator.swift:395-403`, `AccessibilityTextExtractor.swift:349-355`

**Problem:** Same `djb2` hash implementation duplicated. Should be in shared utility.

---

### 17. `ConfigurationStorePreview` Uses `CurrentValueSubject` Without `@MainActor` - Line 124

**Location:** `Dependencies.swift:124`

**Problem:** `CurrentValueSubject` methods must be called on main thread for SwiftUI. Preview value used in previews may crash.

---

### 18. `TextExtractorPreview` Continuation Never Finished on Error - Lines 40-47

**Location:** `Dependencies.swift`

**Problem:** `start()` yields but if error thrown, continuation never finished - stream hangs.

---

### 19. `VisionOCRExtractor` Metal Context Created But May Fail - Lines 47-48

**Location:** `VisionOCRExtractor.swift`

```swift
self.metalDevice = MTLCreateSystemDefaultDevice()
self.metalContext = metalDevice.map { CIContext(mtlDevice: $0, options: [.cacheIntermediates: false]) }
```

**Issue:** No error handling if Metal unavailable. `preprocessWithMetal` returns `nil` silently.

---

### 20. `LocalizerOrchestratorImpl.translateSelection` Race on Snapshots - Lines 123-126

**Location:** `LocalizerOrchestrator.swift`

```swift
let snapshot = await accessibilityExtractor.snapshots.first(where: { _ in true })
```

**Issue:** `first(where:)` on `AsyncStream` consumes elements. If called concurrently, snapshots lost. Should use latest snapshot from state.

---

### 21. `KeyboardViewController` (Sources/Keyboard) vs (Sources/RussianLocalizerKeyboard) Duplication

**Location:** Two separate keyboard implementations with different architectures. Consolidate.

---

### 22. `OnDeviceTranslator` Cache Key Uses `stableHash` - Line 201

**Location:** `OnDeviceTranslator.swift`

**Problem:** `stableHash` is djb2 (32-bit effective). **Collision risk** for cache keys. Use full text or cryptographic hash.

---

### 23. `AccessibilityTextExtractor.elementCache` No Size Limit Enforcement - Lines 312-314

**Location:** `AccessibilityTextExtractor.swift`

```swift
if elementCache.count > 500 {
    elementCache.removeAll()  // Clears ALL, not LRU!
}
```

**Fix:** Proper LRU eviction.

---

### 24. `PermissionManagerImpl.accessibilityStatus` Logic Flawed - Lines 14-20

**Location:** `PermissionManagerImpl.swift`

```swift
let hasAccess = UIAccessibility.isVoiceOverRunning ||
               UIAccessibility.isSwitchControlRunning ||
               UIAccessibility.isAssistiveTouchRunning
return hasAccess ? .granted : .notDetermined
```

**Issue:** Checks if *system* accessibility features running, not if *our app* has permission. Keyboard extension permission is separate.

---

### 25. `ConfigurationStoreImpl` Uses `userDefaults.synchronize()` - Line 63

**Location:** `ConfigurationStore.swift:63`

**Issue:** `synchronize()` deprecated and blocks. Remove.

---

### 26. Missing `sendable` on Closure Parameters - Multiple Locations

**Location:** `LocalizerOrchestratorImpl.start()` lines 59, 66, 76, 88

Closures capture `self` without `@Sendable` annotation. With strict concurrency, this will warn/error.

---

### 27. `NativeMessagingHost.readExact` Uses `readInBackgroundAndNotify` Incorrectly - Lines 306-313

**Location:** `main.swift`

```swift
let data = try await withCheckedThrowingContinuation { continuation in
    standardInput.readInBackgroundAndNotify(forModes: [.default]) { notification in
        // ...
    }
}
```

**Issue:** `readInBackgroundAndNotify` doesn't take completion handler like this. API misuse.

---

### 28. `DarwinNotificationCenter.stream` Never Cleans Up on Cancellation - Lines 91-100

**Location:** `DarwinNotificationCenter.swift`

```swift
continuation.onTermination = { _ in
    removeObserver(observer)  // Only called on stream termination
}
```

If stream abandoned without iteration, observer leaks.

---

### 29. `OverlayControllerImpl` No Cleanup of `hostingController` View Hierarchy - Lines 70-73

**Location:** `OverlayController.swift`

```swift
@MainActor
private func dismissOverlay() {
    window?.isHidden = true
    window = nil
    hostingController = nil  // hostingController.view still in window hierarchy?
}
```

Should call `hostingController?.willMove(toParent: nil)` and `hostingController?.view.removeFromSuperview()`.

---

### 30. `BatchProcessor` Doesn't Preserve Order for Failed Items - Lines 382-388

**Location:** `OnDeviceTranslator.swift`

```swift
for try await result in group {
    results.append(result)
    addNext()
}
return results.sorted { $0.0 < $1.0 }
```

If any task throws, `try await` propagates error and **partial results lost**. Should collect all results including errors.

---

## Architecture Observations

### Positive Patterns
1. **Actor isolation** for translator internals (SessionPool, TranslationCache, ProgressTracker) ✓
2. **Structured concurrency** with TaskGroups in orchestrator ✓
3. **Dependency injection** via swift-dependencies ✓
4. **Protocol-based design** for testability ✓
5. **App Groups** for cross-target configuration sync ✓
6. **Darwin notifications** for inter-process communication ✓

### Circular Dependency Risk
`Dependencies.swift` (liveValue) creates `ConfigurationStoreImpl` → `LocalizerOrchestratorImpl` → `AccessibilityTextExtractor`/`VisionOCRExtractor` → `ConfigurationStore`/`PermissionManager`. **No circular deps detected** but tight coupling.

### Protocol Witness Issues
`TextExtractor` protocol requires `var isExtracting: Bool { get async }` but `VisionOCRExtractor` implements as `get async { isRunning }` where `isRunning` is non-isolated `var`. **Works but fragile** - should be actor-isolated.

---

## Platform Compliance Checklist

| Feature | Status | Notes |
|---------|--------|-------|
| App Groups (`group.com.russianlocalizer`) | ✅ Used | But inconsistent suite names |
| Keyboard Extension lifecycle | ⚠️ Partial | Memory leaks, duplicate translator |
| Safari Web Extension | ⚠️ Partial | Creates translator per request |
| Broadcast Upload Extension | ❌ Broken | `VisionOCRExtractor.sharedForExtension` config mismatch |
| Native Messaging Host | ⚠️ Partial | Signal handler unsafe |
| Background Modes | ❌ Not Configured | No `UIBackgroundModes` in Info.plist shown |
| Privacy Manifest | ❌ Missing | Required for iOS 17+ |

---

## Performance Recommendations

1. **OCR Frame Processing**: `VisionOCRExtractor.captureLoop()` polls at fixed interval. Use **frame callback** from ReplayKit instead of polling.

2. **Translation Batching**: `OnDeviceTranslator.translateBatch` re-checks cache inside batch (line 92). Good, but cache lookup should be **before** partitioning.

3. **Overlay Rendering**: `OverlayControllerImpl` recreates `TranslationToolbarView` on every update (line 280). Use **state-driven updates** (already done for overlays, but toolbar recreates).

4. **Cache Eviction**: `TranslationCache` uses array for LRU (O(n) remove). Use **doubly-linked list + dictionary** for O(1).

5. **Metal Preprocessing**: `preprocessWithMetal` creates new `CVPixelBuffer` every frame. **Reuse buffer pool**.

---

## Summary by File

| File | Critical | Major | Minor |
|------|----------|-------|-------|
| Dependencies.swift | 1 | 0 | 2 |
| ConfigurationStore.swift | 1 | 0 | 1 |
| PermissionManager.swift | 0 | 0 | 1 |
| OverlayController.swift | 1 | 0 | 2 |
| OnDeviceTranslator.swift | 0 | 1 | 2 |
| LocalizerOrchestrator.swift | 0 | 2 | 1 |
| VisionOCRExtractor.swift | 1 | 1 | 2 |
| AccessibilityTextExtractor.swift | 1 | 0 | 2 |
| DarwinNotificationCenter.swift | 1 | 0 | 1 |
| RussianLocalizerApp.swift | 1 | 0 | 0 |
| KeyboardViewController.swift | 0 | 1 | 1 |
| SafariWebExtensionHandler.swift | 0 | 1 | 0 |
| NativeMessagingHost/main.swift | 1 | 0 | 1 |

**Total: 7 CRITICAL, 6 MAJOR, 13 MINOR**

---

## Recommended Fix Priority

1. **Week 1**: Fix all CRITICAL issues (Sendable, data races, leaks, duplicate services)
2. **Week 2**: Fix MAJOR issues (task group logic, batch processor, extension config)
3. **Week 3**: Address MINOR issues, add privacy manifest, background modes
4. **Week 4**: Performance optimization, testing, documentation

---

*End of Report*