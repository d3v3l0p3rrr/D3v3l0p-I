import SwiftUI

/// Onboarding flow for first-time users
public struct OnboardingView: View {
    @Binding var hasCompletedOnboarding: Bool
    @State private var currentPage = 0

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            title: "Добро пожаловать в RussianLocalizer",
            subtitle: "Системный переводчик, который делает весь текст на экране читаемым на русском",
            image: "text.bubble.fill",
            color: .blue
        ),
        OnboardingPage(
            title: "Как это работает",
            subtitle: "Приложение использует Accessibility API и OCR для поиска текста, а затем переводит его локально через Apple Translation",
            image: "wand.and.stars",
            color: .purple
        ),
        OnboardingPage(
            title: "Приватность прежде всего",
            subtitle: "Никакие данные не покидают ваше устройство. Перевод происходит полностью офлайн",
            image: "lock.shield.fill",
            color: .green
        ),
        OnboardingPage(
            title: "Разрешения",
            subtitle: "Для работы понадобятся: Universal Access (для чтения текста в приложениях) и Запись экрана (для OCR в играх и веб-вью)",
            image: "hand.raised.fill",
            color: .orange
        ),
        OnboardingPage(
            title: "Готово!",
            subtitle: "Включите переводчик и наслаждайтесь чтением всего на родном языке",
            image: "checkmark.circle.fill",
            color: .mint
        )
    ]

    public init(hasCompletedOnboarding: Binding<Bool>) {
        self._hasCompletedOnboarding = hasCompletedOnboarding
    }

    public var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Pages
                TabView(selection: $currentPage) {
                    ForEach(pages.indices, id: \.self) { index in
                        OnboardingPageView(page: pages[index])
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .animation(.easeInOut, value: currentPage)

                // Bottom actions
                VStack(spacing: 16) {
                    if currentPage < pages.count - 1 {
                        Button("Пропустить") {
                            withAnimation { currentPage = pages.count - 1 }
                        }
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                    } else {
                        Button {
                            completeOnboarding()
                        } label: {
                            Text("Начать пользоваться")
                                .font(.body.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .tint(.blue)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
            }
        }
        .interactiveDismissDisabled()
    }

    private func completeOnboarding() {
        withAnimation(.spring(response: 0.4)) {
            hasCompletedOnboarding = true
        }
    }
}

private struct OnboardingPage {
    let title: String
    let subtitle: String
    let image: String
    let color: Color
}

private struct OnboardingPageView: View {
    let page: OnboardingPage

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            // Icon
            Image(systemName: page.image)
                .font(.system(size: 80, weight: .light))
                .foregroundStyle(page.color.gradient)
                .symbolEffect(.pulse, options: .repeating, value: page.color)

            // Text content
            VStack(spacing: 16) {
                Text(page.title)
                    .font(.title.bold())
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)

                Text(page.subtitle)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()
            Spacer()
        }
        .padding(24)
    }
}