import SwiftData
import SwiftUI

struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    @State private var step = UserDefaults.standard.integer(forKey: "onboardingStep")
    @State private var advancing = true
    @State private var stepFeedback = 0
    private let stepCount = 5

    @ScaledMetric(relativeTo: .largeTitle) private var heroIconSize: CGFloat = 56
    @ScaledMetric(relativeTo: .largeTitle) private var heroBoxSize: CGFloat = 108
    @ScaledMetric(relativeTo: .title) private var featureIconSize: CGFloat = 30

    private var stepTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .move(edge: advancing ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: advancing ? .leading : .trailing).combined(with: .opacity)
            )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Group {
                    switch step {
                    case 0: welcomeStep
                    case 1: monthlyCategoriesStep
                    case 2: carryoverStep
                    case 3: aiScanStep
                    default: notificationsStep
                    }
                }
                .id(step)
                .transition(stepTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { bottomBar }
            .toolbar {
                if step > 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            advancing = false
                            withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                                step -= 1
                            }
                            stepFeedback += 1
                        } label: {
                            Image(systemName: "chevron.backward")
                        }
                        .accessibilityLabel("Common.Back")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Onboarding.Skip") {
                            stepFeedback += 1
                            hasCompletedOnboarding = true
                        }
                    }
                }
            }
            .sensoryFeedback(.impact(flexibility: .soft), trigger: stepFeedback)
            .task {
                DefaultData.seedIfNeeded(context: modelContext)
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 16) {
            if step == 0 {
                Text("Onboarding.Privacy")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            Button {
                if step == stepCount - 1 {
                    stepFeedback += 1
                    hasCompletedOnboarding = true
                } else {
                    advancing = true
                    withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                        step += 1
                    }
                    stepFeedback += 1
                }
            } label: {
                Text(step == stepCount - 1 ? LocalizedStringKey("Onboarding.Start") : LocalizedStringKey("Onboarding.Continue"))
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    // MARK: - Step 1: Welcome (feature list, "What's New" style)

    private var welcomeStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 16) {
                    Image(systemName: "chart.pie.fill")
                        .font(.system(size: heroIconSize))
                        .foregroundStyle(.white, Color.accentColor)
                        .frame(width: heroBoxSize, height: heroBoxSize)
                        .background(Color.accentColor.gradient, in: .rect(cornerRadius: 24))
                        .shadow(color: colorScheme == .light ? Color.accentColor.opacity(0.35) : .clear, radius: 18, y: 8)
                    Text("Onboarding.Welcome.Title")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
                .padding(.bottom, 40)

                VStack(alignment: .leading, spacing: 28) {
                    featureRow(
                        icon: "list.bullet.rectangle.portrait.fill",
                        title: "Onboarding.Feature.MonthlyCategories.Title",
                        subtitle: "Onboarding.Feature.MonthlyCategories.Subtitle"
                    )
                    featureRow(
                        icon: "plus.circle.fill",
                        title: "Onboarding.Feature.QuickLog.Title",
                        subtitle: "Onboarding.Feature.QuickLog.Subtitle"
                    )
                    featureRow(
                        icon: "chart.bar.xaxis",
                        title: "Onboarding.Feature.Insights.Title",
                        subtitle: "Onboarding.Feature.Insights.Subtitle"
                    )
                }
                .padding(.horizontal, 36)
            }
        }
    }

    private func featureRow(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: featureIconSize))
                .foregroundStyle(Color.accentColor)
                .frame(width: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Later steps

    private var monthlyCategoriesStep: some View {
        VStack(spacing: 0) {
            stepHeader(
                icon: "list.bullet.rectangle.portrait.fill",
                title: "Onboarding.MonthlyCategories.Title",
                subtitle: "Onboarding.MonthlyCategories.Subtitle"
            )
            MonthlyCategoriesView(isEmbedded: true)
                .scrollContentBackground(.hidden)
        }
    }

    private var carryoverStep: some View {
        VStack(spacing: 0) {
            stepHeader(
                icon: "arrow.triangle.2.circlepath",
                title: "More.Leftovers",
                subtitle: "Carryover.Footer"
            )
            List {
                OnboardingCarryoverSection()
            }
            .scrollContentBackground(.hidden)
        }
    }

    private var aiScanStep: some View {
        VStack(spacing: 0) {
            stepHeader(
                icon: "doc.text.viewfinder",
                title: "Onboarding.AIScan.Title",
                subtitle: "Onboarding.AIScan.Subtitle"
            )
            AISettingsView(isEmbedded: true)
                .scrollContentBackground(.hidden)
        }
    }

    private var notificationsStep: some View {
        VStack(spacing: 0) {
            stepHeader(
                icon: "bell.badge.fill",
                title: "Onboarding.Notifications.Title",
                subtitle: "Onboarding.Notifications.Subtitle"
            )
            NotificationSettingsView(isEmbedded: true)
                .scrollContentBackground(.hidden)
        }
    }

    private func stepHeader(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        OnboardingStepHeader(icon: icon, title: title, subtitle: subtitle)
    }
}
