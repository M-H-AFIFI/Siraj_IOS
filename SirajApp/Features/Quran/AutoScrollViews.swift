import Foundation
import Observation
import SirajCore
import SwiftUI
import UIKit

@MainActor
@Observable
final class PageAutoScrollController {
    var running = false
    var held = false
    var userDragging = false
    var seconds: Int = AutoScrollPace.defaultSeconds
    var progress: Double = 0
    var pagesPerTurn: Int = 1

    var onAdvancePage: (() -> Bool)?

    private var tickerTask: Task<Void, Never>?

    var isTicking: Bool {
        running && !held && !userDragging
    }

    var secondsLeft: Int {
        max(0, Int(ceil((1.0 - progress) * Double(seconds * max(1, pagesPerTurn)))))
    }

    var hasBegun: Bool {
        progress > 0.001
    }

    func toggle() {
        if running {
            running = false
            stopLoop()
        } else {
            if progress >= 1.0 { progress = 0 }
            running = true
            startLoopIfNeeded()
        }
    }

    func stop() {
        running = false
        stopLoop()
    }

    func resetPageProgress() {
        progress = 0
    }

    func setPace(_ newSeconds: Int) {
        seconds = AutoScrollPace.nearest(newSeconds)
    }

    func syncRunningState() {
        if isTicking {
            startLoopIfNeeded()
        } else {
            stopLoop()
        }
    }

    private func startLoopIfNeeded() {
        guard tickerTask == nil, isTicking else { return }
        tickerTask = Task { [weak self] in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(40))
                guard let self, !Task.isCancelled else { break }
                guard self.isTicking else {
                    self.tickerTask = nil
                    break
                }
                let now = Date()
                let dt = max(0, min(0.25, now.timeIntervalSince(last)))
                last = now
                let totalSec = Double(max(1, self.seconds * max(1, self.pagesPerTurn)))
                let next = min(1.0, self.progress + dt / totalSec)
                self.progress = next
                if next >= 1.0 {
                    let advanced = self.onAdvancePage?() ?? false
                    self.progress = 0
                    if !advanced {
                        self.running = false
                        self.tickerTask = nil
                        break
                    }
                    // Give the page curl a moment to settle before starting the next page's clock.
                    try? await Task.sleep(for: .milliseconds(450))
                    last = Date()
                }
            }
        }
    }

    private func stopLoop() {
        tickerTask?.cancel()
        tickerTask = nil
    }
}

struct AutoScrollDock: View {
    @Environment(\.sirajTheme) private var theme
    let controller: PageAutoScrollController
    let barBackground: Color
    let borderColor: Color
    let inkColor: Color
    let isDarkPage: Bool
    let isPillBar: Bool
    let onToggle: () -> Void
    let onPaceChange: (Int) -> Void

    var body: some View {
        let corner: CGFloat = isPillBar ? 28 : 20
        let controlCorner: CGFloat = isPillBar ? 18 : 12
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let shorter = AutoScrollPace.shorter(controller.seconds)
        let longer = AutoScrollPace.longer(controller.seconds)
        let statusText: String = {
            if controller.running && !controller.held {
                let clock = theme.digits(AutoScrollPace.clock(controller.secondsLeft))
                return theme.t("reader_auto_scroll_next_in", clock)
            }
            if controller.running || controller.hasBegun {
                return theme.t("reader_auto_scroll_paused")
            }
            return theme.t("reader_auto_scroll_idle")
        }()

        HStack(spacing: 10) {
            // Play / Pause inside progress ring
            Button(action: onToggle) {
                ZStack {
                    if isPillBar {
                        Circle()
                            .stroke(theme.primary.opacity(isDarkPage ? 0.24 : 0.16), lineWidth: 2.5)
                        Circle()
                            .trim(from: 0, to: controller.progress)
                            .stroke(theme.primary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    } else {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(theme.primary.opacity(isDarkPage ? 0.24 : 0.16), lineWidth: 2.5)
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .trim(from: 0, to: controller.progress)
                            .stroke(theme.primary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }

                    RoundedRectangle(cornerRadius: controlCorner, style: .continuous)
                        .fill(theme.primary)
                        .frame(width: 36, height: 36)

                    Image(systemName: controller.running ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(theme.onPrimary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(theme.t(controller.running ? "reader_auto_scroll_pause" : "reader_auto_scroll_start"))

            VStack(alignment: .leading, spacing: 1) {
                Text(theme.t("reader_auto_scroll_title"))
                    .font(theme.scaledFont(size: 13.5, weight: .bold))
                    .foregroundStyle(inkColor)
                    .lineLimit(1)
                Text(statusText)
                    .font(theme.scaledFont(size: 11.5, weight: controller.running ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(controller.running ? theme.primary : inkColor.opacity(0.65))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Pace stepper (- 1:30 +)
            HStack(spacing: 0) {
                Button {
                    if theme.settings.isHapticEnabled {
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                    onPaceChange(shorter)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.primary.opacity(shorter != controller.seconds ? 1 : 0.35))
                        .frame(width: 34, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(shorter == controller.seconds)
                .accessibilityLabel(theme.t("reader_auto_scroll_less_time"))

                Text(theme.digits(AutoScrollPace.clock(controller.seconds)))
                    .font(theme.scaledFont(size: 13, weight: .bold).monospacedDigit())
                    .foregroundStyle(inkColor)
                    .frame(minWidth: 38)
                    .multilineTextAlignment(.center)

                Button {
                    if theme.settings.isHapticEnabled {
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                    onPaceChange(longer)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.primary.opacity(longer != controller.seconds ? 1 : 0.35))
                        .frame(width: 34, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(longer == controller.seconds)
                .accessibilityLabel(theme.t("reader_auto_scroll_more_time"))
            }
            .background(
                theme.primary.opacity(isDarkPage ? 0.16 : 0.09),
                in: RoundedRectangle(cornerRadius: controlCorner, style: .continuous)
            )
        }
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .frame(height: 56)
        .background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(barBackground)
                shape.fill(
                    LinearGradient(
                        colors: [theme.primary.opacity(isDarkPage ? 0.14 : 0.07), .clear],
                        startPoint: theme.isRTL ? .trailing : .leading,
                        endPoint: theme.isRTL ? .leading : .trailing
                    )
                )
            }
        }
        .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
        .shadow(color: Color.black.opacity(isDarkPage ? 0 : 0.08), radius: 8, y: 2)
    }
}

struct AutoScrollLine: View {
    let progress: Double
    let isVisible: Bool
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            guard isVisible else { return }
            let y = size.height / 2
            let stroke: CGFloat = 2.5
            let left = stroke
            let right = max(left, size.width - stroke)

            var track = Path()
            track.move(to: CGPoint(x: right, y: y))
            track.addLine(to: CGPoint(x: left, y: y))
            ctx.stroke(track, with: .color(color.opacity(0.16)), style: StrokeStyle(lineWidth: stroke, lineCap: .round))

            let p = min(1.0, max(0.0, progress))
            guard p > 0 else { return }
            let head = right - (right - left) * CGFloat(p)
            var fill = Path()
            fill.move(to: CGPoint(x: right, y: y))
            fill.addLine(to: CGPoint(x: head, y: y))
            ctx.stroke(
                fill,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.95), color.opacity(0.42)]),
                    startPoint: CGPoint(x: head, y: y),
                    endPoint: CGPoint(x: right, y: y)
                ),
                style: StrokeStyle(lineWidth: stroke, lineCap: .round)
            )
            ctx.fill(
                Path(ellipseIn: CGRect(x: head - 4.2, y: y - 4.2, width: 8.4, height: 8.4)),
                with: .color(color.opacity(0.24))
            )
            ctx.fill(
                Path(ellipseIn: CGRect(x: head - 2.4, y: y - 2.4, width: 4.8, height: 4.8)),
                with: .color(color)
            )
        }
        .frame(height: 8)
        .opacity(isVisible ? 1 : 0)
        .animation(.easeInOut(duration: 0.30), value: isVisible)
    }
}
