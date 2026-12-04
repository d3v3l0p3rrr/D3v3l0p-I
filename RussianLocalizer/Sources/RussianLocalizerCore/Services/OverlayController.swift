import Foundation
import SwiftUI
import os.log

/// Production-ready overlay controller with SwiftUI state management
/// Zero-recreation updates, smooth animations, touch forwarding
@MainActor
public final class OverlayControllerImpl: OverlayController {
    private let logger = Logger(subsystem: "com.russianlocalizer", category: "OverlayController")

    // State holder - SwiftUI will observe changes
    private final class OverlayState: ObservableObject {
        @Published var elements: [TextElement] = []
        @Published var bounds: CGRect = .zero
        @Published var style: OverlayStyle = .inline
        @Published var isVisible = false

        // Centralized tooltip state
        @Published var visibleTooltipID: UUID?
        private var tooltipTimer: Task<Void, Never>?

        func showTooltip(for elementID: UUID) {
            visibleTooltipID = elementID
            scheduleHide()
        }

        func hideTooltip() {
            visibleTooltipID = nil
            tooltipTimer?.cancel()
            tooltipTimer = nil
        }

        private func scheduleHide() {
            tooltipTimer?.cancel()
            tooltipTimer = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled {
                    await MainActor.run { visibleTooltipID = nil }
                }
            }
        }
    }

    private let state = OverlayState()
    private var window: UIWindow?
    private var hostingController: UIHostingController<OverlayRootView>?

    public init() {}

    // MARK: - OverlayController Protocol

    public func showTranslations(_ elements: [TextElement], in bounds: CGRect) {
        state.elements = elements
        state.bounds = bounds
        state.isVisible = true
        presentOverlay()
    }

    public func updateTranslations(_ elements: [TextElement]) {
        state.elements = elements
    }

    public func hideAll() {
        state.isVisible = false
        dismissOverlay()
    }

    public func setStyle(_ style: OverlayStyle) {
        state.style = style
    }

    // MARK: - Window Management

    private func presentOverlay() {
        guard window == nil else { return }
        createWindow()

        let rootView = OverlayRootView(state: state)
        hostingController = UIHostingController(rootView: rootView)
        hostingController?.view.backgroundColor = .clear
        window?.rootViewController = hostingController
        window?.isHidden = false
    }

    private func dismissOverlay() {
        window?.isHidden = true
        window = nil
        hostingController = nil
    }

    private func createWindow() {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else {
            logger.error("No active window scene")
            return
        }

        let newWindow = PassthroughWindow(windowScene: scene)
        newWindow.windowLevel = .alert + 100 // Above system alerts
        newWindow.backgroundColor = .clear
        newWindow.frame = scene.coordinateSpace.bounds
        window = newWindow
    }
}

/// Window that forwards touches to underlying views except for overlay content
private final class PassthroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hitView = super.hitTest(point, with: event)
        // Forward touches that would hit the root view (transparent background)
        // but allow touches on actual overlay content (tooltips, sidebar, etc.)
        return hitView === rootViewController?.view ? nil : hitView
    }
}

// MARK: - Root View (State-driven, zero recreation)

private struct OverlayRootView: View {
    @ObservedObject var state: OverlayControllerImpl.OverlayState

    var body: some View {
        Group {
            if state.isVisible && !state.elements.isEmpty {
                ZStack {
                    Color.clear
                        .contentShape(Rectangle())
                        .allowsHitTesting(false)

                    switch state.style {
                    case .inline:
                        InlineOverlay(elements: state.elements, screenBounds: state.bounds)
                    case .tooltip:
                        TooltipOverlay(elements: state.elements, screenBounds: state.bounds, state: state)
                    case .sidebar:
                        SidebarOverlay(elements: state.elements, screenBounds: state.bounds)
                    case .minimal:
                        MinimalOverlay(elements: state.elements, screenBounds: state.bounds)
                    }
                }
                .ignoresSafeArea()
                .transition(.opacity.animation(.easeInOut(duration: 0.15)))
            }
        }
        .animation(.easeInOut(duration: 0.15), value: state.isVisible)
        .animation(.easeInOut(duration: 0.15), value: state.style)
    }
}

// MARK: - Inline Overlay

private struct InlineOverlay: View {
    let elements: [TextElement]
    let screenBounds: CGRect

    var body: some View {
        ForEach(elements.filter(\.isTranslated), id: \.id) { element in
            InlineTranslationView(element: element)
                .position(
                    x: element.boundingBox.midX,
                    y: element.boundingBox.midY
                )
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: element.boundingBox)
        }
    }
}

private struct InlineTranslationView: View {
    let element: TextElement
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Text(element.displayText)
            .font(.system(size: fontSize(for: element), weight: .regular, design: .rounded))
            .foregroundStyle(.primary)
            .lineLimit(maxLines(for: element))
            .minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: element.boundingBox.width, height: element.boundingBox.height, alignment: .center)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.1), radius: 2, x: 0, y: 1)
            )
            .padding(2)
            .clipped()
            .accessibilityLabel("Перевод: \(element.displayText)")
            .accessibilityHint("Оригинал: \(element.originalText)")
            .accessibilityAddTraits(.isStaticText)
    }

    private func fontSize(for element: TextElement) -> CGFloat {
        let h = element.boundingBox.height
        let baseSize = max(min(h * 0.85, 28), 10)
        // Scale with Dynamic Type
        let maxSize = min(baseSize * 1.5, 40)
        return min(baseSize, maxSize)
    }

    private func maxLines(for element: TextElement) -> Int {
        max(Int(element.boundingBox.height / fontSize(for: element)), 1)
    }
}

// MARK: - Tooltip Overlay

private struct TooltipOverlay: View {
    let elements: [TextElement]
    let screenBounds: CGRect
    @ObservedObject var state: OverlayControllerImpl.OverlayState

    var body: some View {
        ForEach(elements.filter(\.isTranslated), id: \.id) { element in
            TooltipHitArea(element: element, screenBounds: screenBounds, state: state)
        }
    }
}

private struct TooltipHitArea: View {
    let element: TextElement
    let screenBounds: CGRect
    @ObservedObject var state: OverlayControllerImpl.OverlayState

    var isVisible: Bool {
        state.visibleTooltipID == element.id
    }

    var body: some View {
        Color.clear
            .frame(width: element.boundingBox.width, height: element.boundingBox.height)
            .position(x: element.boundingBox.midX, y: element.boundingBox.midY)
            .onTapGesture { state.showTooltip(for: element.id) }
            .onLongPressGesture(minimumDuration: 0.25) { state.showTooltip(for: element.id) }
            .onHover { hovering in
                if hovering { state.showTooltip(for: element.id) } else { state.hideTooltip() }
            }
            .overlay {
                if state.visibleTooltipID == element.id {
                    TooltipBubble(element: element, screenBounds: screenBounds)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                        .zIndex(1)
                }
            }
    }
}

private struct TooltipBubble: View {
    let element: TextElement
    let screenBounds: CGRect

    var body: some View {
        VStack(spacing: 6) {
            Text(element.originalText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.tail)

            Divider().padding(.horizontal, -4)

            Text(element.displayText)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(4)
                .multilineTextAlignment(.center)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 4)
        )
        .frame(maxWidth: 300)
        .position(
            x: min(max(element.boundingBox.midX, 60), screenBounds.width - 60),
            y: max(element.boundingBox.minY - 50, 60)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Перевод: \(element.displayText)")
        .accessibilityHint("Оригинал: \(element.originalText)")
    }
}

// MARK: - Sidebar Overlay

private struct SidebarOverlay: View {
    let elements: [TextElement]
    let screenBounds: CGRect

    @State private var isExpanded = true

    private var translated: [TextElement] {
        elements.filter(\.isTranslated)
    }

    var body: some View {
        HStack(spacing: 0) {
            if isExpanded {
                expandedSidebar
            } else {
                collapsedSidebar
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .padding(.trailing, 16)
        .padding(.vertical, 100)
    }

    private var expandedSidebar: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Translations (\(translated.count))")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Button { withAnimation(.spring()) { isExpanded = false } } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .background(.regularMaterial)

            Divider()

            // List
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(translated, id: \.id) { element in
                        TranslationSidebarRow(element: element)
                    }
                }
                .padding()
            }
            .background(.regularMaterial)
        }
        .frame(width: min(320, screenBounds.width * 0.85))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.15), radius: 16, x: 0, y: 8)
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    private var collapsedSidebar: some View {
        Button { withAnimation(.spring()) { isExpanded = true } } label: {
            Image(systemName: "text.bubble.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .padding(14)
                .background(Circle().fill(.blue.gradient))
                .shadow(radius: 6)
        }
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }
}

private struct TranslationSidebarRow: View {
    let element: TextElement

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(element.originalText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(element.displayText)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(3)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Перевод: \(element.displayText)")
        .accessibilityHint("Оригинал: \(element.originalText)")
    }
}

// MARK: - Minimal Overlay

private struct MinimalOverlay: View {
    let elements: [TextElement]
    let screenBounds: CGRect

    @State private var showDetail = false
    @State private var selected: TextElement?

    private var translated: [TextElement] { elements.filter(\.isTranslated) }

    var body: some View {
        if !translated.isEmpty {
            // Floating indicator
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    selected = translated.first
                    showDetail = true
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "translate")
                        .font(.caption.weight(.semibold))
                    Text("\(translated.count)")
                        .font(.caption.weight(.medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(.blue.gradient))
                .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 3)
            }
            .position(x: screenBounds.width - 60, y: 60)
            .transition(.scale.combined(with: .opacity))

            // Detail tooltip
            if showDetail, let element = selected {
                MinimalDetailView(
                    element: element,
                    screenBounds: screenBounds,
                    onDismiss: {
                        withAnimation(.spring()) { showDetail = false }
                        selected = nil
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .zIndex(1)
            }
        }
    }
}

private struct MinimalDetailView: View {
    let element: TextElement
    let screenBounds: CGRect
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Translation", systemImage: "text.bubble.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(element.originalText)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Divider()

                Text(element.displayText)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(4)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.2), radius: 12, x: 0, y: 6)
        )
        .frame(maxWidth: 300)
        .position(x: screenBounds.width - 180, y: 140)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Перевод: \(element.displayText)")
        .accessibilityHint("Оригинал: \(element.originalText)")
    }
}