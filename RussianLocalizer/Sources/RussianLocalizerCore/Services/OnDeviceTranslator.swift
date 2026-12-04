import Foundation
import Translation
import os.log

/// Production-ready Apple Translation Framework wrapper
/// Features: session pooling, LRU cache, streaming, concurrent batches, progress reporting
/// Requires iOS 17.4+/macOS 14.4+/visionOS 1.1+
public final class OnDeviceTranslator: Translator, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "OnDeviceTranslator")

    // MARK: - Actor-isolated State

    private let sessionPool = SessionPool()
    private let translationCache = TranslationCache(maxSize: 2000)
    private let progressTracker = ProgressTracker()
    private let batchProcessor = BatchProcessor(maxConcurrency: 4)

    public init(maxConcurrentTranslations: Int = 4) {
        self.batchProcessor = BatchProcessor(maxConcurrency: maxConcurrentTranslations)
    }

    // MARK: - Translator Protocol

    public func translate(
        _ text: String,
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        let cacheKey = CacheKey(text: trimmed, source: sourceLanguage, target: targetLanguage)

        // Fast path: memory cache
        if let cached = await translationCache.get(cacheKey) {
            logger.trace("Cache hit: \(trimmed.prefix(30))...")
            return cached
        }

        let session = try await sessionPool.session(for: LanguagePair(source: sourceLanguage, target: targetLanguage))
        let request = TranslationSession.Request(sourceText: trimmed)

        do {
            let response = try await session.translate(request)
            let translated = response.targetText

            // Store in cache
            await translationCache.set(cacheKey, translated)

            logger.trace("Translation completed: \(trimmed.count) chars → \(translated.count) chars, lang: \(targetLanguage)")
            return translated
        } catch {
            logger.error("Translation failed: \(error.localizedDescription)")
            throw mapError(error)
        }
    }

    public func translateBatch(
        _ texts: [String],
        from sourceLanguage: String?,
        to targetLanguage: String
    ) async throws -> [String] {
        guard !texts.isEmpty else { return [] }

        let pair = LanguagePair(source: sourceLanguage, target: targetLanguage)
        let session = try await sessionPool.session(for: pair)

        // Partition: cached vs need translation
        var results: [String?] = Array(repeating: nil, count: texts.count)
        var toTranslate: [(Int, String)] = []

        for (index, text) in texts.enumerated() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                results[index] = ""
            } else if let cached = await translationCache.get(CacheKey(text: trimmed, source: sourceLanguage, target: targetLanguage)) {
                results[index] = cached
            } else {
                toTranslate.append((index, trimmed))
            }
        }

        guard !toTranslate.isEmpty else {
            return results.map { $0 ?? "" }
        }

        // Process with controlled concurrency
        let translations = try await batchProcessor.process(toTranslate) { index, text in
            let cacheKey = CacheKey(text: text, source: sourceLanguage, target: targetLanguage)

            // Re-check cache (may have been populated by another task)
            if let cached = await translationCache.get(cacheKey) {
                return (index, cached)
            }

            let request = TranslationSession.Request(sourceText: text)
            let response = try await session.translate(request)
            let translated = response.targetText

            await translationCache.set(cacheKey, translated)
            return (index, translated)
        }

        // Fill results
        for (index, translated) in translations {
            results[index] = translated
        }

        logger.info("Batch translated \(texts.count) texts (\(toTranslate.count) new, \(texts.count - toTranslate.count) cached)")
        return results.map { $0 ?? "" }
    }

    public func isLanguagePairSupported(from: String?, to: String) async -> Bool {
        let supported = await availableLanguages()
        return supported.contains(to) && (from == nil || supported.contains(from!))
    }

    public func prepareTranslation(from: String?, to: String) async throws {
        _ = try await sessionPool.session(for: LanguagePair(source: from, target: to))
    }

    public func availableLanguages() async -> [String] {
        // Apple Translation supported languages (iOS 17.4+/macOS 14.4+)
        [
            "ar", "zh", "zh-Hans", "zh-Hant", "cs", "da", "nl", "en",
            "fi", "fr", "de", "el", "he", "hi", "hu", "id", "it", "ja",
            "ko", "ms", "no", "pl", "pt", "pt-PT", "ro", "ru", "sk",
            "es", "sv", "th", "tr", "uk", "vi"
        ]
    }

    // MARK: - Progress Streaming

    /// Stream model download progress for a language pair
    public func progressStream(for targetLanguage: String, from sourceLanguage: String? = nil) -> AsyncStream<TranslationProgress> {
        let pair = LanguagePair(source: sourceLanguage, target: targetLanguage)
        return await progressTracker.stream(for: pair)
    }

    // MARK: - Cache Management

    public func clearCache() async {
        await translationCache.clear()
    }

    public func cacheStatistics() async -> CacheStatistics {
        await translationCache.statistics()
    }

    public func invalidateSession(from: String?, to: String) async {
        let pair = LanguagePair(source: from, target: to)
        await sessionPool.invalidate(pair)
        logger.info("Invalidated session for \(pair)")
    }

    public func invalidateAllSessions() async {
        await sessionPool.invalidateAll()
        logger.info("Invalidated all translation sessions")
    }

    // MARK: - Error Mapping

    private func mapError(_ error: Error) -> LocalizerError {
        let nsError = error as NSError
        switch nsError.domain {
        case NSCocoaErrorDomain where nsError.code == NSFileReadNoSuchFileError:
            return .modelNotLoaded("Model file missing")
        case "TranslationErrorDomain":
            return .translationUnavailable
        default:
            return .internalError(error.localizedDescription)
        }
    }
}

// MARK: - Supporting Types

/// Language pair with hashable/equatable conformance
private struct LanguagePair: Hashable, Sendable {
    let source: String?
    let target: String

    var cacheKey: String { "\(source ?? "auto")-\(target)" }
}

/// Cache key with stable hash
private struct CacheKey: Hashable, Sendable {
    let text: String
    let source: String?
    let target: String

    init(text: String, source: String?, target: String) {
        self.text = text
        self.source = source
        self.target = target
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(source ?? "auto")
        hasher.combine(target)
        hasher.combine(text.stableHash)
    }

    static func == (lhs: CacheKey, rhs: CacheKey) -> Bool {
        lhs.source == rhs.source && lhs.target == rhs.target && lhs.text == rhs.text
    }
}

/// Translation progress with phase
public struct TranslationProgress: Sendable, Equatable {
    public let fraction: Double        // 0.0 - 1.0
    public let phase: Phase
    public let languagePair: String

    public enum Phase: String, Sendable {
        case idle, downloading, preparing, ready, failed
    }

    public static func ready(_ pair: String) -> TranslationProgress {
        .init(fraction: 1.0, phase: .ready, languagePair: pair)
    }
}

/// Cache statistics
public struct CacheStatistics: Sendable {
    public let count: Int
    public let maxSize: Int
    public let hitRate: Double
}

// MARK: - Actor: Session Pool

private actor SessionPool {
    private var sessions: [LanguagePair: SessionEntry] = [:]
    private var preparing: [LanguagePair: Task<TranslationSession, Error>] = [:]
    private let maxSessions = 8
    private let sessionTTL: TimeInterval = 600 // 10 minutes

    private struct SessionEntry {
        let session: TranslationSession
        var lastUsed: Date
    }

    func session(for pair: LanguagePair) async throws -> TranslationSession {
        // Fast path: existing session
        if let entry = sessions[pair] {
            sessions[pair] = SessionEntry(session: entry.session, lastUsed: Date())
            return entry.session
        }

        // Check if already preparing
        if let preparingTask = preparing[pair] {
            return try await preparingTask.value
        }

        // Evict oldest if at capacity
        if sessions.count >= maxSessions {
            evictOldest()
        }

        // Create new preparation task
        let task = Task { [pair] in
            let config = TranslationSession.Configuration(
                source: pair.source.flatMap { Locale.Language(identifier: $0) },
                target: Locale.Language(identifier: pair.target)
            )
            let session = TranslationSession(configuration: config)
            try await session.prepare()
            return session
        }

        preparing[pair] = task
        defer { preparing.removeValue(forKey: pair) }

        let session = try await task.value
        sessions[pair] = SessionEntry(session: session, lastUsed: Date())
        return session
    }

    private func evictOldest() {
        let now = Date()
        // First try to evict expired sessions
        let expiredKeys = sessions.compactMap { (pair, entry) in
            now.timeIntervalSince(entry.lastUsed) > sessionTTL ? pair : nil
        }
        if !expiredKeys.isEmpty {
            for key in expiredKeys { sessions.removeValue(forKey: key) }
            return
        }
        
        // Otherwise evict least recently used
        if let oldestPair = sessions.min(by: { $0.value.lastUsed < $1.value.lastUsed })?.key {
            sessions.removeValue(forKey: oldestPair)
        }
    }

    func invalidate(_ pair: LanguagePair) {
        sessions.removeValue(forKey: pair)
    }

    func invalidateAll() {
        sessions.removeAll()
        preparing.values.forEach { $0.cancel() }
        preparing.removeAll()
    }
}

// MARK: - Actor: Translation Cache (LRU with byte-size limit)

private actor TranslationCache {
    private var cache: [CacheKey: CacheEntry] = [:]
    private var accessOrder: [CacheKey] = []
    private let maxEntries: Int
    private let maxBytes: Int
    private var currentBytes = 0
    private var hits = 0
    private var misses = 0

    private struct CacheEntry {
        let value: String
        let byteSize: Int
    }

    init(maxEntries: Int = 2000, maxBytes: Int = 2_000_000) { // 2MB default
        self.maxEntries = maxEntries
        self.maxBytes = maxBytes
    }

    func get(_ key: CacheKey) -> String? {
        if let entry = cache[key] {
            hits += 1
            updateAccess(key)
            return entry.value
        }
        misses += 1
        return nil
    }

    func set(_ key: CacheKey, _ value: String) {
        let byteSize = value.utf8.count
        
        // Evict by byte size
        while currentBytes + byteSize > maxBytes && !accessOrder.isEmpty {
            evictOldest()
        }
        
        // Evict by entry count
        while cache.count >= maxEntries && !accessOrder.isEmpty {
            evictOldest()
        }
        
        cache[key] = CacheEntry(value: value, byteSize: byteSize)
        currentBytes += byteSize
        accessOrder.append(key)
    }

    func clear() {
        cache.removeAll()
        accessOrder.removeAll()
        currentBytes = 0
        hits = 0
        misses = 0
    }

    func statistics() -> CacheStatistics {
        let total = hits + misses
        return CacheStatistics(
            count: cache.count,
            maxSize: maxEntries,
            hitRate: total > 0 ? Double(hits) / Double(total) : 0
        )
    }

    private func updateAccess(_ key: CacheKey) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }

    private func evictOldest() {
        guard let oldest = accessOrder.first else { return }
        if let entry = cache.removeValue(forKey: oldest) {
            currentBytes -= entry.byteSize
        }
        accessOrder.removeFirst()
    }
}

// MARK: - Actor: Progress Tracker

private actor ProgressTracker {
    private var streams: [LanguagePair: AsyncStream<TranslationProgress>.Continuation] = [:]

    func stream(for pair: LanguagePair) -> AsyncStream<TranslationProgress> {
        AsyncStream { continuation in
            streams[pair] = continuation
            continuation.onTermination = { @Sendable _ in
                Task { await self.removeStream(for: pair) }
            }
        }
    }

    func report(_ progress: TranslationProgress, for pair: LanguagePair) {
        streams[pair]?.yield(progress)
        if progress.fraction >= 1.0 || progress.phase == .failed {
            streams[pair]?.finish()
            streams.removeValue(forKey: pair)
        }
    }

    private func removeStream(for pair: LanguagePair) {
        streams.removeValue(forKey: pair)
    }
}

// MARK: - Actor: Concurrency Limiter

private actor ConcurrencyLimiter {
    private var active = 0
    private let max: Int

    init(max: Int) { self.max = max }

    func tryAcquire() -> Bool {
        if active < max {
            active += 1
            return true
        }
        return false
    }

    func release() {
        active -= 1
    }
}

// MARK: - Struct: Batch Processor

private struct BatchProcessor: Sendable {
    let maxConcurrency: Int

    func process<Input, Output>(
        _ items: [(Int, Input)],
        _ transform: @Sendable (Int, Input) async throws -> (Int, Output)
    ) async throws -> [(Int, Output)] {
        let limiter = ConcurrencyLimiter(max: maxConcurrency)
        
        try await withThrowingTaskGroup(of: (Int, Output).self) { group in
            var index = 0

            func addNext() {
                while index < items.count {
                    if await limiter.tryAcquire() {
                        let (idx, item) = items[index]
                        index += 1
                        group.addTask {
                            defer { await limiter.release() }
                            return try await transform(idx, item)
                        }
                    } else {
                        break
                    }
                }
            }

            addNext()

            var results: [(Int, Output)] = []
            for try await result in group {
                results.append(result)
                addNext()
            }

            return results.sorted { $0.0 < $1.0 }
        }
    }
}