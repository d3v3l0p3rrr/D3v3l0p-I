import Foundation
import SwiftUI
import Combine
import CoreGraphics
import os.log

/// Manages translation overlays on screen
public final class OverlayControllerImpl: OverlayController, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "Overlay")
    
    // SwiftUI overlay window (managed by UI layer)
    private var overlayWindow: OverlayWindow?
    private var currentStyle: LocalizerConfiguration.OverlayStyle = .inline
    private var displayedElements: [TextElement] = []
    
    public init() {}
    
    public func showTranslations(_ elements: [TextElement], in bounds: CGRect) {
        Task { @MainActor in
            self.displayedElements = elements
            await self.updateOverlayWindow(bounds: bounds)
        }
    }
    
    public func updateTranslations(_ elements: [TextElement]) {
        Task { @MainActor in
            self.displayedElements = elements
            self.overlayWindow?.updateElements(elements)
        }
    }
    
    public func hideAll() {
        Task { @MainActor in
            self.displayedElements = []
            self.overlayWindow?.hide()
        }
    }
    
    public func setStyle(_ style: LocalizerConfiguration.OverlayStyle) {
        currentStyle = style
        Task { @MainActor in
            self.overlayWindow?.setStyle(style)
        }
    }
    
    @MainActor
    private func updateOverlayWindow(bounds: CGRect) {
        if overlayWindow == nil {
            overlayWindow = OverlayWindow(style: currentStyle)
        }
        
        overlayWindow?.updateElements(displayedElements)
        overlayWindow?.show(in: bounds)
    }
}

/// SwiftUI-based overlay window
@MainActor
final class OverlayWindow: ObservableObject {
    @Published var elements: [TextElement] = []
    @Published var isVisible: Bool = false
    @Published var style: LocalizerConfiguration.OverlayStyle
    @Published var bounds: CGRect = .zero
    
    private var hostingController: NSHostingController<OverlayView>?
    
    init(style: LocalizerConfiguration.OverlayStyle) {
        self.style = style
        setupWindow()
    }
    
    private func setupWindow() {
        let view = OverlayView(controller: self)
        hostingController = NSHostingController(rootView: view)
        hostingController?.view.wantsLayer = true
        hostingController?.view.layer?.backgroundColor = CGColor.clear
    }
    
    func updateElements(_ elements: [TextElement]) {
        self.elements = elements
    }
    
    func show(in bounds: CGRect) {
        self.bounds = bounds
        isVisible = true
        // Position window
        hostingController?.view.frame = bounds
    }
    
    func hide() {
        isVisible = false
    }
    
    func setStyle(_ style: LocalizerConfiguration.OverlayStyle) {
        self.style = style
    }
}

/// Main overlay SwiftUI view
struct OverlayView: View {
    @ObservedObject var controller: OverlayWindow
    
    var body: some View {
        ZStack {
            // Invisible background to capture taps
            Color.clear
                .contentShape(Rectangle())
            
            ForEach(controller.elements) { element in
                TranslationOverlayElement(
                    element: element,
                    style: controller.style
                )
                .position(
                    x: element.boundingBox.midX,
                    y: element.boundingBox.midY
                )
            }
        }
        .frame(width: controller.bounds.width, height: controller.bounds.height)
        .allowsHitTesting(false) // Let touches pass through to underlying apps
    }
}

/// Individual translation overlay element
struct TranslationOverlayElement: View {
    let element: TextElement
    let style: LocalizerConfiguration.OverlayStyle
    
    @State private var isExpanded = false
    @State private var hover = false
    
    var body: some View {
        Group {
            switch style {
            case .inline:
                InlineTranslationView(element: element)
            case .tooltip:
                TooltipTranslationView(element: element, isHovered: hover)
                    .onHover { hover = $0 }
            case .sidebar:
                SidebarTranslationView(element: element)
            case .minimal:
                MinimalTranslationView(element: element, isExpanded: $isExpanded)
                    .onTapGesture { isExpanded.toggle() }
            }
        }
        .animation(.easeInOut(duration: 0.15), value: element.translatedText)
        .animation(.easeInOut(duration: 0.15), value: hover)
    }
}

struct InlineTranslationView: View {
    let element: TextElement
    
    var body: some View {
        if let translated = element.translatedText {
            Text(translated)
                .font(.system(size: fontSize(for: element.boundingBox.height)))
                .foregroundStyle(.primary)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(.regularMaterial)
                        .shadow(radius: 2)
                )
                .padding(2)
                .transition(.opacity.combined(with: .scale))
        }
    }
    
    private func fontSize(for height: CGFloat) -> CGFloat {
        max(min(height * 0.8, 28), 10)
    }
}

struct TooltipTranslationView: View {
    let element: TextElement
    let isHovered: Bool
    
    var body: some View {
        if isHovered, let translated = element.translatedText {
            VStack(spacing: 4) {
                Text(element.originalText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(translated)
                    .font(.body)
                    .foregroundStyle(.primary)
            }
            .padding(10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .shadow(radius: 8)
            .offset(y: -element.boundingBox.height - 10)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

struct SidebarTranslationView: View {
    let element: TextElement
    
    var body: some View {
        if let translated = element.translatedText {
            HStack {
                Text(element.originalText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Text(translated)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

struct MinimalTranslationView: View {
    let element: TextElement
    @Binding var isExpanded: Bool
    
    var body: some View {
        Group {
            if isExpanded, let translated = element.translatedText {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Оригинал:")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(element.originalText)
                        .font(.caption)
                        .foregroundStyle(.primary)
                    Divider()
                    Text("Перевод:")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(translated)
                        .font(.body)
                        .foregroundStyle(.primary)
                }
                .padding(10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                .shadow(radius: 4)
            } else if element.isTranslated {
                Image(systemName: "text.bubble.fill")
                    .font(.caption)
                    .foregroundStyle(.blue)
                    .padding(6)
                    .background(.regularMaterial, in: Circle())
                    .shadow(radius: 2)
            }
        }
    }
}

// Platform-specific window hosting
#if os(macOS)
import AppKit
typealias NSHostingController = NSHostingController
#elseif os(iOS)
import UIKit
typealias NSHostingController = UIHostingController
#endif