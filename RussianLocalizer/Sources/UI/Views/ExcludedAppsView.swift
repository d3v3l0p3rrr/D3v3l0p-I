import SwiftUI
import RussianLocalizerCore

/// View for managing excluded applications
public struct ExcludedAppsView: View {
    @Bindable var viewModel: ExcludedAppsViewModel
    @State private var showingAddSheet = false
    @State private var newAppBundleId = ""
    @State private var newAppName = ""

    public init(viewModel: ExcludedAppsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        List {
            Section {
                if viewModel.excludedApps.isEmpty {
                    ContentUnavailableView(
                        "Нет исключений",
                        systemImage: "checkmark.circle",
                        description: Text("Текст во всех приложениях будет переводиться")
                    )
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(viewModel.excludedApps.sorted(by: { $0.name < $1.name })) { app in
                        ExcludedAppRow(app: app) {
                            viewModel.removeApp(app)
                        }
                    }
                }
            } header: {
                Text("Исключенные приложения")
            } footer: {
                Text("Текст в этих приложениях не будет переводиться автоматически")
            }

            Section {
                Button {
                    showingAddSheet = true
                } label: {
                    Label("Добавить приложение", systemImage: "plus.circle.fill")
                        .foregroundStyle(.blue)
                }
            } footer: {
                Text("Введите Bundle ID приложения (например: com.telegram.ios)")
            }
        }
        .navigationTitle("Исключения")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $viewModel.searchText, prompt: "Поиск приложений")
        .sheet(isPresented: $showingAddSheet) {
            AddExcludedAppView(
                bundleId: $newAppBundleId,
                name: $newAppName,
                onAdd: { bundleId, name in
                    viewModel.addApp(bundleId: bundleId, name: name)
                    newAppBundleId = ""
                    newAppName = ""
                    showingAddSheet = false
                }
            )
        }
    }
}

/// Row for excluded app
private struct ExcludedAppRow: View {
    let app: ExcludedApp
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // App icon placeholder
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.quaternary)
                    .frame(width: 40, height: 40)

                Image(systemName: app.iconName)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(app.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)

                Text(app.bundleId)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "minus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }
}

/// Sheet for adding new excluded app
private struct AddExcludedAppView: View {
    @Binding var bundleId: String
    @Binding var name: String
    let onAdd: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Bundle ID (например: com.telegram.ios)", text: $bundleId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Название (опционально)", text: $name)
                } header: {
                    Text("Информация о приложении")
                } footer: {
                    Text("Bundle ID можно найти в настройках разработчика или через поиск в интернете")
                }

                Section {
                    Button("Добавить") {
                        onAdd(bundleId, name.isEmpty ? bundleId : name)
                    }
                    .disabled(bundleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("Добавить приложение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// ViewModel for excluded apps
@MainActor
@Observable
public final class ExcludedAppsViewModel {
    var excludedApps: [ExcludedApp] = []
    var searchText = ""

    private let configurationStore: ConfigurationStore

    public init(configurationStore: ConfigurationStore) {
        self.configurationStore = configurationStore
        loadApps()
    }

    func loadApps() {
        Task {
            let config = await configurationStore.configuration
            excludedApps = config.excludedApps.map { bundleId in
                ExcludedApp(bundleId: bundleId, name: bundleId)
            }
        }
    }

    func addApp(bundleId: String, name: String) {
        let trimmed = bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !excludedApps.contains(where: { $0.bundleId == trimmed }) else { return }

        let newApp = ExcludedApp(bundleId: trimmed, name: name)
        excludedApps.append(newApp)
        save()
    }

    func removeApp(_ app: ExcludedApp) {
        excludedApps.removeAll { $0.bundleId == app.bundleId }
        save()
    }

    private func save() {
        Task {
            await configurationStore.update { config in
                config.excludedApps = Set(excludedApps.map { $0.bundleId })
            }
        }
    }
}

/// Model for excluded app
public struct ExcludedApp: Identifiable, Hashable {
    public let id = UUID()
    public let bundleId: String
    public let name: String

    public init(bundleId: String, name: String) {
        self.bundleId = bundleId
        self.name = name
    }

    var iconName: String {
        let bundle = bundleId.lowercased()
        if bundle.contains("telegram") { return "paperplane.fill" }
        if bundle.contains("whatsapp") { return "message.fill" }
        if bundle.contains("safari") { return "safari.fill" }
        if bundle.contains("chrome") { return "globe" }
        if bundle.contains("mail") { return "envelope.fill" }
        if bundle.contains("messages") { return "bubble.fill" }
        if bundle.contains("notes") { return "note.text" }
        return "app.fill"
    }
}