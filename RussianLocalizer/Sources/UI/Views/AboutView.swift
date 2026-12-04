import SwiftUI

/// About view with app info, licenses, and links
public struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showLicenses = false
    @State private var showPrivacyPolicy = false

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                // App icon and version
                Section {
                    VStack(spacing: 16) {
                        Image("AppIcon") // Will use asset catalog
                            .resizable()
                            .frame(width: 80, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .shadow(radius: 4)

                        Text("RussianLocalizer")
                            .font(.title.bold())

                        Text("Версия \(appVersion) (\(buildNumber))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Text("Системный переводчик для iOS")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                // Description
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("О приложении")
                            .font(.headline)

                        Text("""
                            RussianLocalizer — это системный переводчик, который позволяет видеть весь текст на экране на русском языке.

                            Основные возможности:
                            • Автоматический перевод текста в любых приложениях
                            • OCR для игр, веб-вью и нестандартного рендеринга
                            • Полностью локальный перевод (Apple Translation Framework)
                            • 4 стиля отображения перевода
                            • Клавиатурное расширение для перевода ввода
                            • Safari-расширение для веб-страниц

                            Приватность: никакие данные не покидают ваше устройство.
                            """)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // Links
                Section {
                    Link(destination: URL(string: "https://github.com/russianlocalizer")!) {
                        Label("GitHub репозиторий", systemImage: "chevron.left.forwardslash.chevron.right")
                    }

                    Link(destination: URL(string: "https://github.com/russianlocalizer/issues")!) {
                        Label("Сообщить об ошибке", systemImage: "exclamationmark.bubble")
                    }

                    Link(destination: URL(string: "https://github.com/russianlocalizer/privacy")!) {
                        Label("Политика приватности", systemImage: "hand.raised")
                    }

                    Link(destination: URL(string: "https://github.com/russianlocalizer/discussions")!) {
                        Label("Обсуждения и предложения", systemImage: "bubble.left.and.bubble.right")
                    }
                } header: {
                    Text("Ссылки")
                }

                // Licenses
                Section {
                    Button {
                        showLicenses = true
                    } label: {
                        Label("Лицензии открытого кода", systemImage: "doc.text")
                    }

                    Button {
                        showPrivacyPolicy = true
                    } label: {
                        Label("Политика приватности (полная)", systemImage: "lock.doc")
                    }
                } header: {
                    Text("Юридическое")
                }

                // Credits
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Используемые технологии")
                            .font(.headline)

                        VStack(alignment: .leading, spacing: 4) {
                            CreditRow(name: "Apple Translation Framework", description: "Локальный машинный перевод")
                            CreditRow(name: "Vision Framework", description: "OCR распознавание текста")
                            CreditRow(name: "Swift Dependencies", description: "Dependency injection")
                            CreditRow(name: "Swift Custom Dump", description: "Тестирование")
                            CreditRow(name: "Swift Snapshot Testing", description: "UI тестирование")
                        }
                    }
                    .padding(.vertical, 4)
                }

                // Build info
                Section {
                    HStack {
                        Text("Сборка")
                        Spacer()
                        Text(buildDate)
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("Swift версия")
                        Spacer()
                        Text("6.0")
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text("Минимальная iOS")
                        Spacer()
                        Text("18.0")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Техническая информация")
                }
            }
            .navigationTitle("О приложении")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
            .sheet(isPresented: $showLicenses) {
                LicensesView()
            }
            .sheet(isPresented: $showPrivacyPolicy) {
                PrivacyPolicyView()
            }
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    private var buildDate: String {
        // In real app, this would be injected at build time
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: Date())
    }
}

/// Credit row
private struct CreditRow: View {
    let name: String
    let description: String

    var body: some View {
        HStack {
            Text(name)
                .font(.subheadline.weight(.medium))
            Spacer()
            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// Licenses view
private struct LicensesView: View {
    @Environment(\.dismiss) private var dismiss

    private let licenses: [(name: String, license: String, url: String)] = [
        (
            "swift-dependencies",
            "MIT License",
            "https://github.com/pointfreeco/swift-dependencies"
        ),
        (
            "swift-custom-dump",
            "MIT License",
            "https://github.com/pointfreeco/swift-custom-dump"
        ),
        (
            "swift-snapshot-testing",
            "MIT License",
            "https://github.com/pointfreeco/swift-snapshot-testing"
        ),
        (
            "SwiftFormat",
            "MIT License",
            "https://github.com/nicklockwood/SwiftFormat"
        )
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(licenses, id: \.name) { license in
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Link(license.name, destination: URL(string: license.url)!)
                                .font(.headline)

                            Text(license.license)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Text(fullLicenseText(for: license.name))
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Лицензии")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
    }

    private func fullLicenseText(for name: String) -> String {
        """
        MIT License

        Copyright (c) 2024 Point-Free, Inc.

        Permission is hereby granted, free of charge, to any person obtaining a copy
        of this software and associated documentation files (the "Software"), to deal
        in the Software without restriction, including without limitation the rights
        to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
        copies of the Software, and to permit persons to whom the Software is
        furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all
        copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
        IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
        FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
        LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
        OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
        SOFTWARE.
        """
    }
}

/// Privacy policy view
private struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Политика приватности RussianLocalizer")
                        .font(.title.bold())

                    Text("Последнее обновление: \(Date().formatted(date: .long, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Group {
                        PolicySection(title: "Сбор данных", text: """
                            RussianLocalizer НЕ собирает никакие личные данные.
                            Приложение не имеет аналитики, телеметрии, краш-репортов
                            или любого другого механизма сбора информации о пользователе.
                            """)

                        PolicySection(title: "Перевод на устройстве", text: """
                            Весь перевод происходит локально на вашем устройстве
                            с использованием Apple Translation Framework.
                            Никакой текст не отправляется на серверы Apple или третьих лиц.
                            Модели переводов загружаются один раз и кэшируются локально.
                            """)

                        PolicySection(title: "Разрешения", text: """
                            Приложение запрашивает:
                            • Universal Access — для чтения текста в других приложениях
                            • Запись экрана — для OCR в играх и веб-вью
                            Эти разрешения используются ТОЛЬКО для функции перевода.
                            """)

                        PolicySection(title: "Хранение данных", text: """
                            Настройки сохраняются локально в UserDefaults (App Groups).
                            История переводов (если включена) хранится в SwiftData на устройстве.
                            Кэш переводов хранится в памяти и опционально на диске.
                            Никакие данные не синхронизируются с iCloud или другими сервисами.
                            """)

                        PolicySection(title: "Сторонние сервисы", text: """
                            Приложение не использует сторонние сервисы перевода,
                            аналитику, рекламу или трекеры.
                            Зависимости: только Swift Package Manager библиотеки
                            для архитектуры и тестирования.
                            """)

                        PolicySection(title: "Ваши права", text: """
                            Вы можете в любой момент:
                            • Удалить приложение — все данные удалятся
                            • Очистить историю и кэш в настройках
                            • Отозвать разрешения в настройках iOS
                            • Экспортировать настройки (JSON)
                            """)

                        PolicySection(title: "Контакты", text: """
                            Вопросы по приватности: privacy@russianlocalizer.app
                            GitHub: https://github.com/russianlocalizer/privacy
                            """)
                    }
                }
                .padding()
            }
            .navigationTitle("Приватность")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
    }
}

private struct PolicySection: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)

            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }
}