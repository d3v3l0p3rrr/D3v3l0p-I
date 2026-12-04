import Foundation
import SwiftUI
import os.log

/// Overlay controller for displaying translations on screen
/// Supports multiple styles: inline, tooltip, sidebar, minimal
public final class OverlayControllerImpl: OverlayController, @unchecked Sendable {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "OverlayController")

    private var hostingController: OverlayHostingController?
    private var currentStyle: OverlayStyle = .inline
    private var currentElements: [TextElement] = []
    private var currentBounds: CGRect = .zero

    // Window configuration
    private var window: UIWindow?

    public init() {}

    // MARK: - OverlayController Protocol

    public func showTranslations(_ elements: [TextElement], in bounds: CGRect) {
        currentElements = elements
        currentBounds = bounds

        Task { @MainActor in
            self.presentOverlay()
        }
    }

    public func updateTranslations(_ elements: [TextElement]) {
        currentElements = elements

        Task { @MainActor in
            self.hostingController?.updateElements(elements)
        }
    }

    public func hideAll() {
        Task { @MainActor in
            self.dismissOverlay()
        }
    }

    public func setStyle(_ style: OverlayStyle) {
        currentStyle = style

        Task { @MainActor in
            self.hostingController?.updateStyle(style)
        }
    }

    // MARK: - Presentation

    @MainActor
    private func presentOverlay() {
        guard !currentElements.isEmpty else {
            dismissOverlay()
            return
        }

        // Get or create window
        if window == nil {
            createWindow()
        }

        // Create or update hosting controller
        if hostingController == nil {
            let overlayView = OverlayContainerView(
                elements: currentElements,
                bounds: currentBounds,
                style: currentStyle
            )
            hostingController = OverlayHostingController(rootView: overlayView)
            hostingController?.view.backgroundColor = .clear
            window?.rootViewController = hostingController
        } else {
            hostingController?.updateElements(currentElements)
            hostingController?.updateBounds(currentBounds)
            hostingController?.updateStyle(currentStyle)
        }

        window?.isHidden = false
        logger.debug("Overlay presented with \(self.currentElements.count) elements, style: \(self.currentStyle.rawValue)")
    }

    @MainActor
    private func dismissOverlay() {
        window?.isHidden = true
        hostingController = nil
        logger.debug("Overlay dismissed")
    }

    @MainActor
    private func createWindow() {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else {
            logger.error("No active window scene")
            return
        }

        let newWindow = UIWindow(windowScene: scene)
        newWindow.windowLevel = .alert + 1 // Above normal content
        newWindow.backgroundColor = .clear
        newWindow.isUserInteractionEnabled = false // Pass touches through
        newWindow.frame = scene.coordinateSpace.bounds

        self.window = newWindow
    }
}

// MARK: - Overlay Views

/// Container view that manages different overlay styles
private struct OverlayContainerView: View {
    let elements: [TextElement]
    let bounds: CGRect
    let style: OverlayStyle

    var body: some View {
        ZStack {
            // Invisible background to capture layout bounds
            Color.clear

            switch style {
            case .inline:
                InlineOverlayView(elements: elements, screenBounds: bounds)
            case .tooltip:
                TooltipOverlayView(elements: elements, screenBounds: bounds)
            case .sidebar:
                SidebarOverlayView(elements: elements, screenBounds: bounds)
            case .minimal:
                MinimalOverlayView(elements: elements, screenBounds: bounds)
            }
        }
        .ignoresSafeArea()
    }
}

/// Inline overlay - replaces text visually in-place
private struct InlineOverlayView: View {
    let elements: [TextElement]
    let screenBounds: CGRect

    var body: some View {
        ForEach(elements) { element in
            if element.isTranslated {
                Text(element.displayText)
                    .font(.system(size: estimateFontSize(for: element)))
                    .foregroundColor(.primary)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(.systemBackground).opacity(0.95))
                            .shadow(radius: 2)
                    )
                    .padding(2)
                    .position(
                        x: element.boundingBox.midX,
                        y: element.boundingBox.midY
                    )
                    .frame(
                        width: element.boundingBox.width,
                        height: element.boundingBox.height,
                        alignment: .center
                    )
                    .clipped()
            }
        }
    }

    private func estimateFontSize(for element: TextElement) -> CGFloat {
        let height = element.boundingBox.height
        let textLength = element.displayText.count
        // Rough estimation based on bounding box
        return max(min(height * 0.8, 24), 10)
    }
}

/// Tooltip overlay - shows translation on hover/tap
private struct TooltipOverlayView: View {
    let elements: [TextElement]
    let screenBounds: CGRect

    @State private var visibleElement: TextElement?

    var body: some View {
        ForEach(elements) { element in
            if element.isTranslated {
                // Invisible hit area over original text
                Color.clear
                    .frame(width: element.boundingBox.width, height: element.boundingBox.height)
                    .position(
                        x: element.boundingBox.midX,
                        y: element.boundingBox.midY
                    )
                    .onTapGesture {
                        withAnimation(.spring(response: 0.2)) {
                            visibleElement = visibleElement?.id == element.id ? nil : element
                        }
                    }
                    .onLongPressGesture(minimumDuration: 0.3) {
                        withAnimation(.spring(response: 0.2)) {
                            visibleElement = visibleElement?.id == element.id ? nil : element
                        }
                    }
            }
        }
        .overlay {
            if let visible = visibleElement {
                TooltipBubble(element: visible, screenBounds: screenBounds)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
}

private struct TooltipBubble: View {
    let element: TextElement
    let screenBounds: CGRect

    var body: some View {
        VStack(spacing: 4) {
            Text(element.originalText)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(2)

            Text(element.displayText)
                .font(.body)
                .foregroundColor(.primary)
                .fontWeight(.medium)
                .lineLimit(3)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
        )
        .position(
            x: min(max(element.boundingBox.midX, 60), screenBounds.width - 60),
            y: element.boundingBox.minY - 60
        )
        .onTapGesture {
            // Dismiss on tap outside
        }
    }
}

/// Sidebar overlay - floating panel with all translations
private struct SidebarOverlayView: View {
    let elements: [TextElement]
    let screenBounds: CGRect

    @State private var isExpanded = true

    var translatedElements: [TextElement] {
        elements.filter { $0.isTranslated }
    }

    var body: some View {
        HStack(spacing: 0) {
            if isExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    // Header
                    HStack {
                        Text("Translations")
                            .font(.headline)
                            .foregroundColor(.primary)

                        Spacer()

                        Button(action: { withAnimation { isExpanded = false } }) {
                            Image(systemName: "chevron.left")
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding()
                    .background(Color(.systemBackground))

                    Divider()

                    // Translation list
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(translatedElements) { element in
                                TranslationRow(element: element)
                            }
                        }
                        .padding()
                    }
                    .background(Color(.systemBackground))
                }
                .frame(width: min(300, screenBounds.width * 0.8))
                .background(Color(.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.2), radius: 16, x: 0, y: 8)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                Button(action: { withAnimation { isExpanded = true } }) {
                    Image(systemName: "text.bubble.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                        .padding(12)
                        .background(Circle().fill(Color.accentColor))
                        .shadow(radius: 4)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .padding(.trailing, 16)
        .padding(.vertical, 100)
    }
}

private struct TranslationRow: View {
    let element: TextElement

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(element.originalText)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)

            Text(element.displayText)
                .font(.body)
                .foregroundColor(.primary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }
}

/// Minimal overlay - small indicator, tap to expand
private struct MinimalOverlayView: View {
    let elements: [TextElement]
    let screenBounds: CGRect

    @State private var showTooltip = false
    @State private var selectedElement: TextElement?

    var translatedCount: Int {
        elements.filter { $0.isTranslated }.count
    }

    var body: some View {
        if translatedCount > 0 {
            Button(action: {
                withAnimation(.spring(response: 0.3)) {
                    showTooltip.toggle()
                }
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "translate")
                        .font(.caption)
                    Text("\(translatedCount)")
                        .font(.caption.weight(.medium))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.accentColor))
                .shadow(color: .black.opacity(0.2), radius: 4, x: 0, y: 2)
            }
            .position(x: screenBounds.width - 50, y: 50)
            .transition(.scale.combined(with: .opacity))

            if showTooltip, let element = elements.filter({ $0.isTranslated }).first {
                MinimalTooltip(element: element, screenBounds: screenBounds) {
                    withAnimation(.spring(response: 0.3)) {
                        showTooltip = false
                    }
                }
                .transition(.opacity.combined(with: .scale))
            }
        }
    }
}

private struct MinimalTooltip: View {
    let element: TextElement
    let screenBounds: CGRect
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Translation")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)

                Spacer()

                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }

            Text(element.originalText)
                .font(.body)
                .foregroundColor(.primary)
                .lineLimit(2)

            Divider()

            Text(element.displayText)
                .font(.body.weight(.medium))
                .foregroundColor(.primary)
                .lineLimit(3)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 6)
        )
        .frame(maxWidth: 280)
        .position(x: screenBounds.width - 180, y: 120)
    }
}

// MARK: - Hosting Controller

private final class OverlayHostingController: UIHostingController<OverlayContainerView> {
    func updateElements(_ elements: [TextElement]) {
        rootView = OverlayContainerView(elements: elements, bounds: rootView.bounds, style: rootView.style)
    }

    func updateBounds(_ bounds: CGRect) {
        rootView = OverlayContainerView(elements: rootView.elements, bounds: bounds, style: rootView.style)
    }

    func updateStyle(_ style: OverlayStyle) {
        rootView = OverlayContainerView(elements: rootView.elements, bounds: rootView.bounds, style: style)
    }
}
