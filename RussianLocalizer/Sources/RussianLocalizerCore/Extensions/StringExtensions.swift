import Foundation

/// Shared string utilities for the RussianLocalizerCore module
public extension String {
    /// Fast stable hash for caching (djb2 algorithm)
    /// Returns a hex string representation of the hash
    var stableHash: String {
        var hash: UInt64 = 5381
        for byte in utf8 {
            hash = hash &* 33 &+ UInt64(byte)
        }
        return String(hash, radix: 16)
    }
}