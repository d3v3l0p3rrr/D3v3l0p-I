import SwiftUI
import Dependencies
import RussianLocalizerCore

/// Main app entry view
public struct MainView: View {
    @State private var viewModel = MainViewModel()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var showPermissions = false
    @State private var showOnboarding = false
    
    public init() {}
    
    public var body: some View {
        NavigationStack {
            ZStack {
                // Background
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()
                
                VStack(spacing: 24) {
                    // Header
                    headerView
                    
                    // Main toggle
                    mainToggleView
                    
                    // Status indicators
                    statusView
                    
                    // Quick stats
                    if viewModel.state.isScanning {
                        statsView
                    }
                    
                    // Translation progress
                    progressView
                    
                    Spacer()
                    
                    // Footer actions
                    footerView
                }
                .padding(24)
            }
            .navigationTitle("RussianLocalizer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        viewModel.showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 18, weight: .medium))
                    }
                }
            }
            .sheet(isPresented: $viewModel.showSettings) {
                SettingsView(viewModel: viewModel)
            }
            .sheet(isPresented: $showPermissions) {
                PermissionsView(isPresented: $showPermissions)
            }
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingView(hasCompletedOnboarding: $hasCompletedOnboarding)
            }
            .onAppear {
                viewModel.onAppear()
                checkFirstLaunch()
            }
        }
    }
    
    private func checkFirstLaunch() {
        if !hasCompletedOnboarding {
            showOnboarding = true
        } else if viewModel.accessibilityStatus != .granted {
            // Show permissions after onboarding if not granted
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                showPermissions = true
            }
        }
    }
    
    private var headerView: some View {
        VStack(spacing: 8) {
            Image(systemName: "text.bubble.fill")
                .font(.system(size: 56))
                .foregroundStyle(.blue.gradient)
                .symbolEffect(.pulse, options: .repeating, value: viewModel.state.isScanning)
            
            Text("Системный переводчик")
                .font(.title2.bold())
                .foregroundStyle(.primary)
            
            Text("Весь текст на экране — на русском. Мгновенно.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
    
    private var mainToggleView: some View {
        VStack(spacing: 16) {
            Toggle(isOn: Binding(
                get: { viewModel.configuration.isEnabled },
                set: { _ in viewModel.toggleLocalizer() }
            )) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(viewModel.state.isScanning ? Color.green.gradient : Color.gray.gradient)
                            .frame(width: 44, height: 44)
                        
                        Image(systemName: viewModel.state.isScanning ? "checkmark" : "power")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.state.isScanning ? "Активен" : "Неактивен")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        
                        Text(viewModel.state.isScanning
                             ? "Переводит весь видимый текст"
                             : "Нажмите для включения")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                }
            }
            .toggleStyle(.button)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(viewModel.state.isScanning ? .green : .gray)
            .disabled(viewModel.isLoading)
        }
    }
    
    private var statusView: some View {
        HStack(spacing: 16) {
            PermissionBadge(
                title: "Universal Access",
                status: viewModel.accessibilityStatus,
                onRequest: viewModel.requestAccessibilityPermission,
                onSettings: viewModel.openAccessibilitySettings
            )
            
            PermissionBadge(
                title: "Запись экрана",
                status: viewModel.screenCaptureStatus,
                onRequest: viewModel.requestScreenCapturePermission,
                onSettings: viewModel.openScreenCaptureSettings
            )
        }
    }
    
    private var statsView: some View {
        HStack(spacing: 24) {
            StatItem(
                value: "\(viewModel.state.translatedCount)",
                label: "Переведено",
                icon: "text.badge.checkmark"
            )
            
            StatItem(
                value: viewModel.state.currentApp ?? "—",
                label: "Приложение",
                icon: "app.fill"
            )
            
            StatItem(
                value: viewModel.configuration.targetLanguage.displayName,
                label: "Язык",
                icon: "globe"
            )
        }
        .padding(.vertical, 8)
    }
    
    // Translation progress view
    private var progressView: some View {
        Group {
            if viewModel.isDownloadingModel, let progress = viewModel.translationProgress {
                VStack(spacing: 8) {
                    HStack {
                        Text("Загрузка модели: \(viewModel.downloadingLanguage ?? "")")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(Int(progress.fraction * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    
                    ProgressView(value: progress.fraction)
                        .progressViewStyle(.linear)
                        .tint(.blue)
                    
                    Text(progress.phase.rawValue.capitalized)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
    
    private var footerView: some View {
        VStack(spacing: 12) {
            if let error = viewModel.state.lastError {
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            
            Text("Приватность: весь перевод происходит на устройстве. Никакие данные не покидают ваш iPhone.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
    }
}

struct PermissionBadge: View {
    let title: String
    let status: PermissionStatus
    let onRequest: () -> Void
    let onSettings: () -> Void
    
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 8, height: 8)
                
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            
            Text(statusText)
                .font(.caption2)
                .foregroundStyle(status == .granted ? .green : .orange)
            
            if status != .granted {
                Button("Разрешить", action: onRequest)
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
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

struct StatItem: View {
    let value: String
    let label: String
    let icon: String
    
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(.blue)
            
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}