import SwiftUI
import UIKit
import SirajCore

struct FajrWakeUpView: View {
    @Environment(\.sirajTheme) private var theme

    let questionCount: Int
    let prayerName: String
    let time: String
    let dates: String
    let skySpec: AdhanSkyAtmosphere
    let matchPrayerSky: Bool
    let onAnswered: () -> Void
    let onCloseDone: () -> Void

    @State private var deck: [WakeQuestion] = []
    @State private var answered = 0
    @State private var cursor = 0
    @State private var picked: Int? = nil
    @State private var wrongShakeTrigger = 0
    @State private var checkProgress: CGFloat = 0

    private let gold = Color(argbHex: 0xFFF2D58C)
    private let rightGreen = Color(argbHex: 0xFF7BE3B4)
    private let wrongRed = Color(argbHex: 0xFFFFA3A3)

    private var isDone: Bool {
        answered >= max(1, questionCount)
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 700
            let orbScale: CGFloat = compact ? 0.50 : 0.62

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        Text(dates)
                            .font(theme.scaledFont(size: 13, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.64))
                            .multilineTextAlignment(.center)

                        AdhanCelestialCenterpiece(
                            spec: skySpec,
                            matchPrayerSky: matchPrayerSky,
                            sounding: !isDone,
                            animate: theme.motionEnabled && !isDone
                        )
                        .frame(width: 224, height: 224)
                        .scaleEffect(orbScale)
                        .frame(width: 224 * orbScale, height: 224 * orbScale)

                        Text(prayerName)
                            .font(.system(size: compact ? 30 : 36, weight: .bold))
                            .foregroundStyle(.white)
                            .shadow(color: Color.black.opacity(0.36), radius: 10, y: 2)

                        Text(time)
                            .font(theme.scaledFont(size: 18, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.82))
                    }

                    Spacer(minLength: compact ? 10 : 18)

                    VStack(spacing: 4) {
                        Text(theme.t("fajr_wake_phrase"))
                            .font(theme.amiriFont(size: compact ? 27 : 31, weight: .bold))
                            .foregroundStyle(gold)
                            .multilineTextAlignment(.center)
                            .shadow(color: gold.opacity(0.45), radius: 14)

                        let meaning = theme.t("fajr_wake_phrase_meaning")
                        if !meaning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(meaning)
                                .font(theme.scaledFont(size: 13.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.68))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.horizontal, 16)

                    Spacer(minLength: compact ? 12 : 20)

                    questionCard

                    Text(theme.t("fajr_wake_hint"))
                        .font(theme.scaledFont(size: 12.5))
                        .foregroundStyle(Color.white.opacity(isDone ? 0 : 0.50))
                        .multilineTextAlignment(.center)
                        .padding(.top, 14)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, compact ? 10 : 18)
                .frame(minHeight: geo.size.height)
            }
        }
        .onAppear {
            if deck.isEmpty {
                deck = loadDeck()
            }
        }
    }

    private var questionCard: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(spacing: 12) {
            progressDots

            if isDone {
                awakeMoment
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
            } else if let q = WakeQuestions.at(deck, index: cursor) {
                questionBody(q)
                    .id(cursor)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(x: theme.isRTL ? -28 : 28)),
                        removal: .opacity.combined(with: .offset(x: theme.isRTL ? 28 : -28))
                    ))
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .frame(maxWidth: 460)
        .background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .animation(theme.motionEnabled ? .easeInOut(duration: 0.30) : nil, value: cursor)
        .animation(theme.motionEnabled ? .easeInOut(duration: 0.35) : nil, value: isDone)
    }

    private var progressDots: some View {
        let total = max(1, questionCount)
        return HStack(spacing: 7) {
            ForEach(0..<total, id: \.self) { i in
                let filled = i < answered
                let current = i == answered && !isDone
                Capsule()
                    .fill(filled ? gold : (current ? Color.white.opacity(0.86) : Color.white.opacity(0.24)))
                    .frame(width: current ? 24 : 9, height: 9)
                    .animation(theme.motionEnabled ? .spring(response: 0.32, dampingFraction: 0.72) : nil, value: answered)
            }
        }
        .frame(height: 10)
    }

    private func questionBody(_ q: WakeQuestion) -> some View {
        let wrong = picked != nil && picked != q.correct
        let progressText = theme.t(
            "fajr_wake_progress",
            theme.digits(String(answered + 1)),
            theme.digits(String(max(1, questionCount)))
        )

        return VStack(spacing: 10) {
            Text(progressText)
                .font(theme.scaledFont(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.62))

            Text(q.question)
                .font(theme.scaledFont(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)

            VStack(spacing: 10) {
                ForEach(Array(q.answers.enumerated()), id: \.offset) { idx, answer in
                    let role = pillRole(index: idx, correct: q.correct)
                    answerPill(text: answer, role: role, enabled: picked == nil, shakeWrong: idx == picked && wrong) {
                        handlePick(index: idx, question: q)
                    }
                }
            }

            Group {
                if let picked {
                    Text(theme.t(picked == q.correct ? "fajr_wake_right" : "fajr_wake_try_another"))
                        .font(theme.scaledFont(size: 13.5, weight: .medium))
                        .foregroundStyle(picked == q.correct ? rightGreen : wrongRed)
                } else {
                    Text(" ")
                        .font(theme.scaledFont(size: 13.5))
                }
            }
            .frame(minHeight: 20)
        }
    }

    private enum WakePillRole {
        case idle, chosenRight, chosenWrong, revealedRight, dimmed
    }

    private func pillRole(index: Int, correct: Int) -> WakePillRole {
        guard let picked else { return .idle }
        if index == picked && index == correct { return .chosenRight }
        if index == picked { return .chosenWrong }
        if index == correct { return .revealedRight }
        return .dimmed
    }

    private func answerPill(
        text: String,
        role: WakePillRole,
        enabled: Bool,
        shakeWrong: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let fill: Color = {
            switch role {
            case .idle: return Color.white.opacity(0.11)
            case .chosenRight: return rightGreen.opacity(0.30)
            case .chosenWrong: return wrongRed.opacity(0.26)
            case .revealedRight: return rightGreen.opacity(0.15)
            case .dimmed: return Color.white.opacity(0.04)
            }
        }()
        let border: Color = {
            switch role {
            case .idle: return Color.white.opacity(0.24)
            case .chosenRight: return rightGreen.opacity(0.95)
            case .chosenWrong: return wrongRed.opacity(0.90)
            case .revealedRight: return rightGreen.opacity(0.60)
            case .dimmed: return Color.white.opacity(0.10)
            }
        }()
        let icon: String? = {
            switch role {
            case .chosenRight, .revealedRight: return "checkmark"
            case .chosenWrong: return "xmark"
            default: return nil
            }
        }()

        return Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(role == .chosenWrong ? wrongRed : rightGreen)
                }
                Text(text)
                    .font(theme.scaledFont(size: 16, weight: .medium))
                    .foregroundStyle(Color.white.opacity(role == .dimmed ? 0.42 : 1.0))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(border, lineWidth: 1))
            .scaleEffect(role == .chosenRight ? 1.02 : 1.0)
            .modifier(WakeShakeEffect(shakes: shakeWrong ? CGFloat(wrongShakeTrigger) : 0))
            .animation(theme.motionEnabled ? .easeInOut(duration: 0.22) : nil, value: role)
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.97))
        .disabled(!enabled)
    }

    private var awakeMoment: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [gold.opacity(0.38), gold.opacity(0.10), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 52
                        )
                    )
                    .frame(width: 104, height: 104)

                Circle()
                    .fill(gold.opacity(0.18))
                    .frame(width: 58, height: 58)

                Circle()
                    .trim(from: 0, to: min(1, checkProgress * 1.45))
                    .stroke(gold, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    .frame(width: 58, height: 58)
                    .rotationEffect(.degrees(-90))

                Path { p in
                    p.move(to: CGPoint(x: 16, y: 29))
                    p.addLine(to: CGPoint(x: 25, y: 38))
                    p.addLine(to: CGPoint(x: 42, y: 20))
                }
                .trim(from: 0, to: max(0, (checkProgress - 0.35) / 0.65))
                .stroke(Color.white, style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
                .frame(width: 58, height: 58)
            }
            .onAppear {
                if theme.motionEnabled {
                    withAnimation(.easeOut(duration: 0.85)) {
                        checkProgress = 1.0
                    }
                } else {
                    checkProgress = 1.0
                }
            }

            Text(theme.t("fajr_wake_done_title"))
                .font(theme.scaledFont(size: 22, weight: .bold))
                .foregroundStyle(.white)

            Text(theme.t("fajr_wake_done_body"))
                .font(theme.scaledFont(size: 15))
                .foregroundStyle(Color.white.opacity(0.78))
                .multilineTextAlignment(.center)

            Button(action: onCloseDone) {
                Text(theme.t("adhan_screen_close"))
                    .font(theme.scaledFont(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(.vertical, 8)
    }

    private func handlePick(index: Int, question: WakeQuestion) {
        guard picked == nil, !isDone else { return }
        picked = index
        let isRight = (index == question.correct)
        if theme.settings.isHapticEnabled {
            let gen = UINotificationFeedbackGenerator()
            gen.notificationOccurred(isRight ? .success : .error)
        }
        if !isRight && theme.motionEnabled {
            withAnimation(.easeInOut(duration: 0.42)) {
                wrongShakeTrigger += 1
            }
        }
        let pauseMs = isRight ? 680 : 1200
        Task {
            try? await Task.sleep(for: .milliseconds(pauseMs))
            if isRight {
                answered += 1
            }
            cursor += 1
            picked = nil
            if answered >= max(1, questionCount) {
                onAnswered()
            }
        }
    }

    private func loadDeck() -> [WakeQuestion] {
        let seed = UInt64(bitPattern: Int64(Date().timeIntervalSince1970 * 1000))
        if let url = Bundle.main.url(forResource: "fajr_wake_questions", withExtension: "json", subdirectory: "Data")
            ?? Bundle.main.url(forResource: "fajr_wake_questions", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            let parsed = WakeQuestions.parseJSON(data, language: theme.language, seed: seed) {
                theme.digits($0)
            }
            if !parsed.isEmpty { return parsed }
        }
        return [
            WakeQuestion(id: "fallback_1", question: "How many prayers are obligatory each day?", answers: ["Three", "Five", "Seven"], correct: 1),
            WakeQuestion(id: "fallback_2", question: "Which prayer is prayed before sunrise?", answers: ["Fajr", "Maghrib", "Isha"], correct: 0),
            WakeQuestion(id: "fallback_3", question: "How many rak'ahs is the obligatory Fajr prayer?", answers: ["Two", "Three", "Four"], correct: 0)
        ]
    }
}

private struct WakeShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let dx = sin(shakes * .pi * 4) * 10 * (1 - abs(shakes.truncatingRemainder(dividingBy: 1)))
        return ProjectionTransform(CGAffineTransform(translationX: dx, y: 0))
    }
}
