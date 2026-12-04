import Foundation
import Combine

/// Advanced async testing utilities
public enum AsyncTestHelpers {
    
    /// Runs a test with a timeout
    public static func withTimeout<T>(
        _ timeout: TimeInterval,
        operation: @escaping () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw TestError.timeout("Operation timed out after \(timeout) seconds")
            }
            
            let result = try await group.next()!
            group.cancelAll()
            return result
        }
    }
    
    /// Waits for a condition to become true
    public static func waitUntil(
        timeout: TimeInterval = 5.0,
        pollingInterval: TimeInterval = 0.05,
        condition: @escaping () async -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(Int(timeout))
        while ContinuousClock.now < deadline {
            if await condition() { return }
            try await Task.sleep(nanoseconds: UInt64(pollingInterval * 1_000_000_000))
        }
        throw TestError.timeout("Condition not met within \(timeout) seconds")
    }
    
    /// Collects values from an AsyncStream until a condition is met
    public static func collectFromStream<T>(
        _ stream: AsyncStream<T>,
        until condition: @escaping (T) -> Bool,
        maxCount: Int = 100,
        timeout: TimeInterval = 5.0
    ) async throws -> [T] {
        var results: [T] = []
        
        try await withTimeout(timeout) {
            for await value in stream {
                results.append(value)
                if condition(value) || results.count >= maxCount {
                    break
                }
            }
        }
        
        return results
    }
    
    /// Collects a fixed number of values from an AsyncStream
    public static func collectFirst<T>(
        _ count: Int,
        from stream: AsyncStream<T>,
        timeout: TimeInterval = 5.0
    ) async throws -> [T] {
        var results: [T] = []
        
        try await withTimeout(timeout) {
            for await value in stream {
                results.append(value)
                if results.count >= count { break }
            }
        }
        
        return results
    }
    
    /// Runs multiple async operations concurrently and collects results
    public static func runConcurrently<T>(
        _ operations: [() async throws -> T]
    ) async throws -> [T] {
        try await withThrowingTaskGroup(of: (Int, T).self) { group in
            for (index, operation) in operations.enumerated() {
                group.addTask {
                    let result = try await operation()
                    return (index, result)
                }
            }
            
            var results: [(Int, T)] = []
            for try await result in group {
                results.append(result)
            }
            
            return results.sorted { $0.0 < $1.0 }.map { $0.1 }
        }
    }
    
    /// Debounces an async sequence
    public static func debounce<T>(
        _ stream: AsyncStream<T>,
        for interval: TimeInterval
    ) -> AsyncStream<T> {
        AsyncStream { continuation in
            Task {
                var lastValue: T?
                var lastTime = Date.distantPast
                
                for await value in stream {
                    lastValue = value
                    let now = Date()
                    
                    if now.timeIntervalSince(lastTime) >= interval {
                        if let value = lastValue {
                            continuation.yield(value)
                        }
                        lastTime = now
                    }
                }
                
                // Yield final value if any
                if let value = lastValue {
                    continuation.yield(value)
                }
                continuation.finish()
            }
        }
    }
    
    /// Throttles an async sequence
    public static func throttle<T>(
        _ stream: AsyncStream<T>,
        for interval: TimeInterval
    ) -> AsyncStream<T> {
        AsyncStream { continuation in
            Task {
                var lastYieldTime = Date.distantPast
                
                for await value in stream {
                    let now = Date()
                    if now.timeIntervalSince(lastYieldTime) >= interval {
                        continuation.yield(value)
                        lastYieldTime = now
                    }
                }
                continuation.finish()
            }
        }
    }
}

/// Test error types
public enum TestError: Error, LocalizedError {
    case timeout(String)
    case unexpected(String)
    case setupFailed(String)
    
    public var errorDescription: String? {
        switch self {
        case .timeout(let msg): return "Timeout: \(msg)"
        case .unexpected(let msg): return "Unexpected: \(msg)"
        case .setupFailed(let msg): return "Setup failed: \(msg)"
        }
    }
}

/// Task utilities for testing
public extension Task where Success == Never, Failure == Never {
    /// Sleeps for a duration, checking for cancellation
    static func sleep(seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
    
    static func sleep(milliseconds: Int) async throws {
        try await Task.sleep(nanoseconds: UInt64(milliseconds * 1_000_000))
    }
}

/// Publisher testing extensions
public extension Publisher {
    /// Collects values until completion or timeout
    func collectValues(timeout: TimeInterval = 5.0) async throws -> [Output] {
        var values: [Output] = []
        
        try await AsyncTestHelpers.withTimeout(timeout) {
            for await value in self.values {
                values.append(value)
            }
        }
        
        return values
    }
    
    /// Takes the first n values
    func takeValues(_ count: Int, timeout: TimeInterval = 5.0) async throws -> [Output] {
        var values: [Output] = []
        
        try await AsyncTestHelpers.withTimeout(timeout) {
            for await value in self.values {
                values.append(value)
                if values.count >= count { break }
            }
        }
        
        return values
    }
    
    /// Waits for the next value matching a predicate
    func nextValue(matching predicate: @escaping (Output) -> Bool, timeout: TimeInterval = 5.0) async throws -> Output? {
        try await AsyncTestHelpers.withTimeout(timeout) {
            for await value in self.values {
                if predicate(value) {
                    return value
                }
            }
            return nil
        }
    }
}
