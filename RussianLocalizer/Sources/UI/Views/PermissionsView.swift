import SwiftUI
import RussianLocalizerCore

/// Guided permission granting flow
public struct PermissionsView: View {
    @Binding var isPresented: Bool
    @StateObject private var viewModel = PermissionsViewModel()

    public init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                VStack(spacing: 24) {
                    // Header
                    VStack(spacing: 12) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(.blue.gradient)

                        Text("Разрешения для работы")
                            .font(.title2.bold())
                            .foregroundStyle(.primary)

                        Text("Нам нужно ваше разрешение для перевода текста в других приложениях")
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }

                    // Permission cards
                    VStack(spacing: 16) {
                        PermissionCard(
                            title: "Universal Access",
                            subtitle: "Чтение текста в приложениях",
                            description: "Позволяет найти и перевести текст в Telegram, WhatsApp, Safari, почте и других приложениях",
                            icon: "accessibility.fill",
                            color: .blue,
                            status: viewModel.accessibilityStatus,
                            isRequired: true,
                            action: { viewModel.requestAccessibility() },
                            settingsAction: { viewModel.openAccessibilitySettings() }
                        )

                        PermissionCard(
                            title: "Запись экрана",
                            subtitle: "OCR для игр и веб-вью",
                            description: "Нужно для распознавания текста в играх, браузерах и приложениях с нестандартным рендерингом",
                            icon: "record.circle.fill",
                            color: .orange,
                            status: viewModel.screenCaptureStatus,
                            isRequired: false,
                            action: { viewModel.requestScreenCapture() },
                            settingsAction: { viewModel.openScreenCaptureSettings() }
                        )
                    }
                    .padding(.horizontal, 20)

                    Spacer()

                    // Continue button
                    Button {
                        isPresented = false
                    } label: {
                        Text(viewModel.allRequiredGranted ? "Продолжить" : "Продолжить без опциональных")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(viewModel.allRequiredGranted ? .green : .blue)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)

                    // Privacy note
                    Text("Все разрешения используются только для перевода на устройстве. Данные не отправляются в сеть.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            }
            .navigationTitle("Разрешения")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { isPresented = false }
                }
            }
            .onAppear { viewModel.refresh() }
        }
    }
}

private struct PermissionCard: View {
    let title: String
    let subtitle: String
    let description: String
    let icon: String
    let color: Color
    let status: PermissionStatus
    let isRequired: Bool
    let action: () -> Void
    let settingsAction: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                // Icon
                ZStack {
                    Circle()
                        .fill(color.gradient)
                        .frame(width: 56, height: 56)

                    Image(systemName: icon)
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(.white)
                }

                // Info
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.primary)

                        if isRequired {
                            Text("Обязательно")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.red.opacity(0.15), in: Capsule())
                                .foregroundStyle(.red)
                        }
                    }

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                // Status indicator
                VStack(spacing: 4) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 12, height: 12)

                    Text(statusText)
                        .font(.caption2)
                        .foregroundStyle(statusColor)
                }
            }

            // Action buttons
            if status != .granted {
                HStack(spacing: 12) {
                    Button("Разрешить", action: action)
                        .font(.callout.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .tint(color)

                    Button("Настройки", action: settingsAction)
                        .font(.callout.weight(.medium))
                        .buttonStyle(.bordered)
                }
            } else {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Разрешение получено")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.green)
                    Spacer()
                }
            }
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(status == .granted ? Color.green.opacity(0.3) : Color.clear, lineWidth: 1)
        )
    }

    private var statusColor: Color {
        switch status {
        case .granted: .green
        case .denied: .red
        case .restricted: .orange
        case .notDetermined: .gray
        }
    }

    private var statusText: String {
        switch status {
        case .granted: "Разрешено"
        case .denied: "Запрещено"
        case .restricted: "Ограничено"
        case .notDetermined: "Не запрошено"
        }
    }
}

@MainActor
private class PermissionsViewModel: ObservableObject {
    @Published var accessibilityStatus: PermissionStatus = .notDetermined
    @Published var screenCaptureStatus: PermissionStatus = .notDetermined

    private let permissionManager = PermissionManagerImpl()

    var allRequiredGranted: Bool {
        accessibilityStatus == .granted
    }

    func refresh() {
        Task {
            accessibilityStatus = await permissionManager.accessibilityStatus
            screenCaptureStatus = await permissionManager.screenCaptureStatus
        }
    }

    func requestAccessibility() {
        Task {
            _ = await permissionManager.requestAccessibilityPermission()
            refresh()
        }
    }

    func requestScreenCapture() {
        Task {
            _ = await permissionManager.requestScreenCapturePermission()
            refresh()
        }
    }

    func openAccessibilitySettings() {
        permissionManager.openAccessibilitySettings()
    }

    func openScreenCaptureSettings() {
        permissionManager.openScreenCaptureSettings()
    }
}