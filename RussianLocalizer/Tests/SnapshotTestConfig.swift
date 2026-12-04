import Foundation
import SnapshotTesting

/// Configuration for snapshot testing
extension Snapshotting where Value == SwiftUI.View, Format == UIImage {
    /// Standard iPhone 15 Pro snapshot configuration
    static var iPhone15Pro: Snapshotting {
        .image(layout: .device(config: .iPhone15Pro))
    }
    
    /// iPhone 15 Pro Max snapshot configuration
    static var iPhone15ProMax: Snapshotting {
        .image(layout: .device(config: .iPhone15ProMax))
    }
    
    /// iPhone SE snapshot configuration
    static var iPhoneSE: Snapshotting {
        .image(layout: .device(config: .iPhoneSe3))
    }
    
    /// iPad Pro snapshot configuration
    static var iPadPro: Snapshotting {
        .image(layout: .device(config: .iPadPro12_9))
    }
}

/// Test device configurations
extension ViewImageConfig {
    static let iPhone15Pro = ViewImageConfig.iPhone15Pro
    static let iPhone15ProMax = ViewImageConfig.iPhone15ProMax
    static let iPhoneSe3 = ViewImageConfig.iPhoneSe3
    static let iPadPro12_9 = ViewImageConfig.iPadPro12_9
}

/// Snapshot testing helpers
public enum SnapshotTestHelpers {
    
    /// Asserts a view matches its snapshot with multiple configurations
    public static func assertSnapshotAcrossDevices<V: View>(
        _ view: V,
        named name: String? = nil,
        record: Bool = false,
        timeout: TimeInterval = 30,
        file: StaticString = #file,
        testName: String = #function,
        line: UInt = #line
    ) {
        let devices: [(String, ViewImageConfig)] = [
            ("iPhone15Pro", .iPhone15Pro),
            ("iPhone15ProMax", .iPhone15ProMax),
            ("iPhoneSE", .iPhoneSe3),
            ("iPadPro", .iPadPro12_9)
        ]
        
        for (deviceName, config) in devices {
            let snapshotName = name.map { "\($0)-\(deviceName)" } ?? deviceName
            
            assertSnapshot(
                of: view,
                as: .image(layout: .device(config: config)),
                named: snapshotName,
                record: record,
                timeout: timeout,
                file: file,
                testName: testName,
                line: line
            )
        }
    }
    
    /// Asserts a view matches its snapshot in both light and dark mode
    public static func assertSnapshotLightDark<V: View>(
        _ view: V,
        named name: String? = nil,
        record: Bool = false,
        timeout: TimeInterval = 30,
        file: StaticString = #file,
        testName: String = #function,
        line: UInt = #line
    ) {
        let baseName = name ?? testName
        
        assertSnapshot(
            of: view,
            as: .image(layout: .device(config: .iPhone15Pro)),
            named: "\(baseName)-light",
            record: record,
            timeout: timeout,
            file: file,
            testName: testName,
            line: line
        )
        
        assertSnapshot(
            of: view.preferredColorScheme(.dark),
            as: .image(layout: .device(config: .iPhone15Pro)),
            named: "\(baseName)-dark",
            record: record,
            timeout: timeout,
            file: file,
            testName: testName,
            line: line
        )
    }
    
    /// Asserts a view matches its snapshot with multiple localizations
    public static func assertSnapshotLocalizations<V: View>(
        _ view: V,
        locales: [Locale] = [Locale(identifier: "en"), Locale(identifier: "ru"), Locale(identifier: "es")],
        named name: String? = nil,
        record: Bool = false,
        timeout: TimeInterval = 30,
        file: StaticString = #file,
        testName: String = #function,
        line: UInt = #line
    ) {
        let baseName = name ?? testName
        
        for locale in locales {
            let localizedView = view.environment(\.locale, locale)
            let localeId = locale.identifier.replacingOccurrences(of: "_", with: "-")
            
            assertSnapshot(
                of: localizedView,
                as: .image(layout: .device(config: .iPhone15Pro)),
                named: "\(baseName)-\(localeId)",
                record: record,
                timeout: timeout,
                file: file,
                testName: testName,
                line: line
            )
        }
    }
}

/// Record mode helper
public func isRecording() -> Bool {
    ProcessInfo.processInfo.environment["SNAPSHOT_RECORD"] == "1"
}

/// Diff tool configuration
public func configureSnapshotTesting() {
    // Configure diff tool if needed
    // SnapshotTesting.diffTool = "ksdiff"
}
