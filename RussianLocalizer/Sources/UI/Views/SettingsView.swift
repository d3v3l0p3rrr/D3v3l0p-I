import SwiftUI
import Dependencies
import RussianLocalizerCore

/// Minimal, ergonomic settings view
public struct SettingsView: View {
    @Bindable var viewModel: MainViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var showExcludedApps = false
    @State private var showHistory = false
    @State private var showAbout = false
    
    public var body: some View {
        NavigationStack {
            Form {
                // Core Settings
                Section {
                    Toggle("Автоматический перевод", isOn: binding(\.isEnabled))
                        .font(.body.weight(.medium))
                } header: {
                    Label("Основное", systemImage: "switch.2")
                } footer: {
                    Text("Включает постоянный перевод всего текста на экране")
                }
                
                Section {
                    Picker("Язык перевода", selection: binding(\.targetLanguage)) {
                        ForEach(LocalizerConfiguration.TargetLanguage.allCases, id: \.self) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.menu)
                } header: {
                    Label("Язык", systemImage: "globe")
                }
                
                Section {
                    Picker("Режим", selection: binding(\.translationMode)) {
                        ForEach(LocalizerConfiguration.TranslationMode.allCases, id: \.self) { mode in
                            Label(mode.displayName, systemImage: mode.icon).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Label("Режим перевода", systemImage: "wand.and.stars")
                } footer: {
                    Text("Авто — переводит всё сразу. По требованию — тап по тексту. Гибрид — авто для веба, тап для приложений.")
                }
                
                Section {
                    Picker("Стиль наложения", selection: binding(\.overlayStyle)) {
                        ForEach(LocalizerConfiguration.OverlayStyle.allCases, id: \.self) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .pickerStyle(.menu)
                } header: {
                    Label("Отображение", systemImage: "eye")
                } footer: {
                    Text("Встроенный заменяет текст визуально. Подсказка — при наведении. Панель — список сбоку. Минимальный — иконка с развертыванием.")
                }
                
                // Performance
                Section {
                    Picker("Приоритет", selection: binding(\.performanceMode)) {
                        ForEach(LocalizerConfiguration.PerformanceMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Label("Производительность", systemImage: "speedometer")
                } footer: {
                    Text("Экономия — реже сканирует, дольше батарея. Качество — чаще, точнее, больше ресурсов.")
                }
                
                // Excluded Apps
                Section {
                    NavigationLink {
                        ExcludedAppsView(viewModel: ExcludedAppsViewModel(configurationStore: configurationStore))
                    } label: {
                        HStack {
                            Label("Исключенные приложения", systemImage: "eye.slash")
                            Spacer()
                            Text("\(viewModel.configuration.excludedApps.count)")
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Текст в этих приложениях не будет переводиться")
                }
                
                // Advanced
                Section {
                    HStack {
                        Text("Мин. уверенность OCR")
                        Spacer()
                        Slider(
                            value: binding(\.minConfidence),
                            in: 0.3...0.95,
                            step: 0.05
                        ) {
                            Text("Уверенность")
                        } minimumValueLabel: {
                            Text("30%").font(.caption)
                        } maximumValueLabel: {
                            Text("95%").font(.caption)
                        }
                        .frame(width: 150)
                        
                        Text("\(Int(viewModel.configuration.minConfidence * 100))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40)
                    }
                    
                    HStack {
                        Text("Задержка перевода")
                        Spacer()
                        Slider(
                            value: binding(\.translationDelay),
                            in: 0.1...2.0,
                            step: 0.1
                        ) {
                            Text("Задержка")
                        } minimumValueLabel: {
                            Text("0.1с").font(.caption)
                        } maximumValueLabel: {
                            Text("2.0с").font(.caption)
                        }
                        .frame(width: 150)
                        
                        Text("\(viewModel.configuration.translationDelay, specifier: "%.1f")с")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40)
                    }
                    
                    Toggle("Мониторинг буфера обмена", isOn: binding(\.enableClipboardMonitoring))
                        .font(.body.weight(.medium))
                } header: {
                    Label("Тонкая настройка", systemImage: "slider.horizontal.3")
                } footer: {
                    Text("При включении приложение будет отслеживать буфер обмена для перевода скопированного текста. По умолчанию выключено для приватности.")
                }
                
                // Permissions
                Section {
                    PermissionRow(
                        title: "Universal Access",
                        status: viewModel.accessibilityStatus,
                        action: viewModel.accessibilityStatus == .granted ? nil : viewModel.requestAccessibilityPermission,
                        settingsAction: viewModel.openAccessibilitySettings
                    )
                    
                    PermissionRow(
                        title: "Запись экрана (OCR)",
                        status: viewModel.screenCaptureStatus,
                        action: viewModel.screenCaptureStatus == .granted ? nil : viewModel.requestScreenCapturePermission,
                        settingsAction: viewModel.openScreenCaptureSettings
                    )
                } header: {
                    Label("Разрешения", systemImage: "lock.shield")
                } footer: {
                    Text("Universal Access нужен для чтения текста в приложениях. Запись экрана — для OCR в играх и веб-вью.")
                }
                
                // About / Reset
                Section {
                    Button(role: .destructive) {
                        viewModel.resetConfig()
                    } label: {
                        Label("Сбросить настройки", systemImage: "arrow.counterclockwise")
                    }
                    
                    Button {
                        viewModel.exportConfig()
                    } label: {
                        Label("Экспортировать настройки", systemImage: "square.and.arrow.up")
                    }
                    
                    Button {
                        viewModel.showImportConfig = true
                    } label: {
                        Label("Импортировать настройки", systemImage: "square.and.arrow.down")
                    }
                    
                    NavigationLink {
                        TranslationHistoryView()
                    } label: {
                        Label("История переводов", systemImage: "clock.arrow.circlepath")
                    }
                    
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("О приложении", systemImage: "info.circle")
                    }
                } header: {
                    Label("О приложении", systemImage: "info.circle")
                } footer: {
                    Text("Весь перевод происходит на устройстве. Никакие данные не отправляются в сеть.")
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .fileImporter(
                isPresented: $viewModel.showImportConfig,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        viewModel.importConfig(from: url)
                    }
                case .failure(let error):
                    // Handle error
                    print("Import failed: \(error)")
                }
            }
        }
    }
    
    private func binding<T>(_ keyPath: WritableKeyPath<LocalizerConfiguration, T>) -> Binding<T> {
        Binding(
            get: { viewModel.configuration[keyPath: keyPath] },
            set: { viewModel.updateConfig { $0[keyPath: keyPath] = $1 } }
        )
    }
}

extension MainViewModel {
    func updateConfig(_ block: @escaping (inout LocalizerConfiguration) -> Void) {
        Task {
            await configurationStore.update(block)
        }
    }
    
    func resetConfig() {
        Task {
            await configurationStore.reset()
        }
    }
}

struct PermissionRow: View {
    let title: String
    let status: PermissionStatus
    let action: (() -> Void)?
    let settingsAction: () -> Void
    
    var body: some View {
        HStack {
            Label(title, systemImage: statusIcon)
                .foregroundStyle(.primary)
            
            Spacer()
            
            if status == .granted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.title3)
            } else {
                Menu {
                    if let action = action {
                        Button("Запросить доступ", action: action)
                    }
                    Button("Открыть настройки", action: settingsAction)
                } label: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.title3)
                }
            }
        }
    }
    
    private var statusIcon: String {
        switch status {
        case .granted: "lock.open.fill"
        case .denied: "lock.fill"
        case .restricted: "lock.slash.fill"
        case .notDetermined: "lock.open"
        }
    }
}