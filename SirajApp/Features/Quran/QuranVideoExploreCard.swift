import SwiftUI
import UIKit
import SirajCore

struct QuranVideoExploreCard: View {
    @Environment(\.sirajTheme) private var theme
    let onOpen: (VideoTemplate?) -> Void

    var body: some View {
        let soft = theme.primary.opacity(theme.isDark ? 0.16 : 0.10)
        let wash = theme.primaryContainer.opacity(theme.isGlass ? 0.30 : (theme.isDark ? 0.55 : 0.85))
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let weekday = Calendar.current.component(.weekday, from: Date())
        let picks = VideoTemplate.quickPicks(forCalendarWeekday: weekday)

        VStack(alignment: .leading, spacing: 12) {
            Button {
                if theme.settings.isHapticEnabled {
                    UISelectionFeedbackGenerator().selectionChanged()
                }
                onOpen(nil)
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(theme.t("quran_video_title"))
                                .font(theme.scaledFont(size: 16, weight: .black))
                                .foregroundStyle(theme.onSurface)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Image(systemName: theme.isRTL ? "chevron.left" : "chevron.right")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(theme.primary)
                        }
                        Text(theme.t("quran_video_card_subtitle"))
                            .font(theme.scaledFont(size: 12.5))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    framesFan
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(picks) { tpl in
                        Button {
                            if theme.settings.isHapticEnabled {
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                            onOpen(tpl)
                        } label: {
                            Text(theme.t(tpl.labelKey))
                                .font(theme.scaledFont(size: 12.5, weight: .bold))
                                .foregroundStyle(theme.onSurface)
                                .lineLimit(1)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(soft))
                                .overlay(Capsule().strokeBorder(theme.primary.opacity(0.30), lineWidth: 0.8))
                        }
                        .buttonStyle(ScalePressButtonStyle(scale: 0.94))
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background {
            shape.fill(
                LinearGradient(
                    colors: [wash, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .sirajCardSurface(cornerRadius: 24, isElevated: false)
    }

    private var framesFan: some View {
        let frontShape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            sideFrame(asset: "quran_video_bg_sunset", offsetX: -25, angle: -9)
            sideFrame(asset: "quran_video_bg_aurora", offsetX: 25, angle: 9)

            ZStack {
                Image("quran_video_bg_stars")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 46, height: 70)
                    .clipped()

                Color.black.opacity(0.26)

                ZStack {
                    Circle()
                        .fill(Color.black.opacity(0.42))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 0.8))
                    Image(systemName: "play.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 22, height: 22)

                VStack {
                    Spacer()
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.35))
                        Capsule()
                            .fill(Color.white)
                            .frame(width: 12)
                    }
                    .frame(width: 28, height: 2.5)
                    .padding(.bottom, 7)
                }
            }
            .frame(width: 46, height: 70)
            .clipShape(frontShape)
            .overlay(frontShape.strokeBorder(theme.gold.opacity(0.75), lineWidth: 1.2))
            .zIndex(1)
        }
        .frame(width: 88, height: 78)
        .accessibilityHidden(true)
    }

    private func sideFrame(asset: String, offsetX: CGFloat, angle: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Image(asset)
            .resizable()
            .scaledToFill()
            .frame(width: 38, height: 58)
            .clipped()
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8))
            .rotationEffect(.degrees(angle))
            .offset(x: offsetX, y: 4)
            .opacity(0.92)
    }
}
