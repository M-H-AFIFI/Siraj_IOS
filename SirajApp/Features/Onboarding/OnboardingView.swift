import SwiftUI
import UIKit
import SirajCore

private enum OnboardingStep: Int, CaseIterable {
    case language = 0
    case appearance = 1
    case location = 2
    case alerts = 3
    case adhanLook = 4
    case reading = 5
    case reciter = 6
    case done = 7

    static let total = allCases.count
}

struct OnboardingView: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState
    let locationService: LocationService
    let audioEngine: AdhanAudioEngine
    let scheduler: AdhanNotificationScheduler
    var onOpenWidgets: (() -> Void)? = nil

    @State private var stepIndex: Int = 0
    @State private var goingForward: Bool = true
    @State private var cityQuery: String = ""

    private var currentStep: OnboardingStep {
        OnboardingStep(rawValue: stepIndex) ?? .language
    }

    var body: some View {
        VStack(spacing: 0) {
            progressHeader
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 6)

            ZStack {
                stepContent
                    .id(stepIndex)
                    .transition(stepTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            if currentStep != .done {
                bottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(theme.motionEnabled ? .easeInOut(duration: 0.24) : nil, value: currentStep == .done)
        .onDisappear {
            if !audioEngine.isPlayingFullAdhan {
                audioEngine.stop()
            }
        }
    }

    private var stepTransition: AnyTransition {
        guard theme.motionEnabled else { return .identity }
        let insertionEdge: Edge = goingForward ? .trailing : .leading
        let removalEdge: Edge = goingForward ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: insertionEdge).combined(with: .opacity),
            removal: .move(edge: removalEdge).combined(with: .opacity)
        )
    }

    @ViewBuilder
    private var stepContent: some View {
        switch currentStep {
        case .language:
            OnboardingLanguageStep(appState: appState)
        case .appearance:
            OnboardingAppearanceStep(appState: appState)
        case .location:
            OnboardingLocationStep(appState: appState, locationService: locationService, cityQuery: $cityQuery)
        case .alerts:
            OnboardingAlertsStep(appState: appState, audioEngine: audioEngine, scheduler: scheduler)
        case .adhanLook:
            OnboardingAdhanLookStep(
                appState: appState,
                audioEngine: audioEngine,
                scheduler: scheduler,
                onGoToAlerts: { navigate(to: OnboardingStep.alerts.rawValue) }
            )
        case .reading:
            OnboardingReadingStep(appState: appState)
        case .reciter:
            OnboardingReciterStep(appState: appState)
        case .done:
            OnboardingDoneStep(
                appState: appState,
                scheduler: scheduler,
                onBack: { navigate(to: OnboardingStep.reciter.rawValue) },
                onStart: {
                    stopPreviewIfNeeded()
                    appState.completeOnboarding()
                },
                onSeeWidgets: onOpenWidgets.map { openWidgets in
                    {
                        stopPreviewIfNeeded()
                        appState.completeOnboarding()
                        openWidgets()
                    }
                }
            )
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 10) {
            HStack {
                if stepIndex > 0 {
                    Button {
                        navigate(to: stepIndex - 1)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: theme.isRTL ? "chevron.right" : "chevron.left")
                                .font(.system(size: 13, weight: .bold))
                            Text(theme.t("back"))
                                .font(theme.scaledFont(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(theme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(theme.primary.opacity(0.11)))
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.95))
                } else {
                    Color.clear.frame(width: 72, height: 32)
                }

                Spacer()

                Text(
                    theme.tf(
                        "onboarding_polish_step_of",
                        theme.digits("\(stepIndex + 1)"),
                        theme.digits("\(OnboardingStep.total)")
                    )
                )
                .font(theme.scaledFont(size: 12.5, weight: .semibold))
                .foregroundStyle(theme.onSurfaceVariant)
            }
            .frame(minHeight: 36)

            HStack(spacing: 5) {
                ForEach(0..<OnboardingStep.total, id: \.self) { idx in
                    let isCurrent = idx == stepIndex
                    let isDone = idx < stepIndex
                    Capsule()
                        .fill(
                            isCurrent
                                ? theme.primary
                                : (isDone ? theme.primary.opacity(0.45) : theme.onSurface.opacity(0.18))
                        )
                        .frame(width: isCurrent ? 28 : 8, height: isCurrent ? 6.5 : 5)
                }
                Spacer(minLength: 0)
            }
            .animation(theme.motionEnabled ? .spring(response: 0.34, dampingFraction: 0.80) : nil, value: stepIndex)
        }
    }

    private var bottomBar: some View {
        let label = stepIndex == 0 ? theme.t("onboarding_continue") : theme.t("next")
        return VStack(spacing: 0) {
            Button {
                if theme.settings.isHapticEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                navigate(to: stepIndex + 1)
            } label: {
                HStack(spacing: 8) {
                    Text(label)
                        .font(theme.scaledFont(size: 16.5, weight: .bold))
                        .contentTransition(.opacity)
                    Image(systemName: theme.isRTL ? "arrow.left" : "arrow.right")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundStyle(theme.onPrimary)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 54)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.primary))
                .shadow(color: theme.primary.opacity(0.26), radius: 12, y: 5)
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.98))
            .accessibilityIdentifier("onboarding_next")
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 16)
        }
        .background(
            LinearGradient(
                stops: [
                    .init(color: theme.background.opacity(0.0), location: 0.0),
                    .init(color: theme.background.opacity(theme.isLiveBackground ? 0.55 : 0.92), location: 0.35),
                    .init(color: theme.background.opacity(theme.isLiveBackground ? 0.78 : 0.98), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            ),
            ignoresSafeAreaEdges: .bottom
        )
    }

    private func navigate(to target: Int) {
        let clamped = min(OnboardingStep.total - 1, max(0, target))
        guard clamped != stepIndex else { return }
        stopPreviewIfNeeded()
        goingForward = clamped > stepIndex
        if theme.motionEnabled {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.88)) {
                stepIndex = clamped
            }
        } else {
            stepIndex = clamped
        }
    }

    private func stopPreviewIfNeeded() {
        if !audioEngine.isPlayingFullAdhan {
            audioEngine.stop()
        }
    }
}
