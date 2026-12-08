import SwiftUI
import SirajCore

struct TajweedKeyDock: View {
    @Environment(\.sirajTheme) private var theme
    let isDarkPage: Bool
    let barBackground: Color
    let borderColor: Color
    let inkColor: Color
    let isPillBar: Bool
    let onOpenKey: () -> Void

    var body: some View {
        let radius: CGFloat = isPillBar ? 22 : 18
        Button(action: onOpenKey) {
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    ForEach(TajweedColours.rules) { rule in
                        Circle()
                            .fill(Color(argbHex: rule.argb(isDark: isDarkPage)))
                            .frame(width: 10, height: 10)
                    }
                }

                Text(theme.t("tajweed_key_title"))
                    .font(theme.scaledFont(size: 13.5, weight: .semibold))
                    .foregroundStyle(inkColor)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: theme.isRTL ? "chevron.left" : "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(inkColor.opacity(0.6))
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .frame(height: 44)
            .background(barBackground, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(isDarkPage ? 0 : 0.08), radius: 8, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.t("tajweed_key_open"))
    }
}

struct MushafFontsDownloadView: View {
    @Environment(\.sirajTheme) private var theme
    let state: TajweedFontsState
    let inColour: Bool
    let sample: PageFontAyahModel?
    let inkColor: Color
    let onDownload: () -> Void
    var onCancel: (() -> Void)? = nil
    let onChooseAnother: () -> Void

    var body: some View {
        let quiet = inkColor.opacity(0.72)

        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: 24)

                ZStack {
                    if let sample {
                        PageFontAyahView(
                            ayah: sample,
                            fontSize: 28,
                            color: inkColor,
                            centered: true,
                            maxLines: 1
                        )
                    } else {
                        Text("بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ")
                            .font(theme.amiriFont(size: 26))
                            .foregroundStyle(inkColor)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 84)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(inkColor.opacity(0.14), lineWidth: 1)
                )

                Spacer().frame(height: 24)

                Text(theme.t("mushaf_fonts_title"))
                    .font(theme.scaledFont(size: 17, weight: .bold))
                    .foregroundStyle(inkColor)
                    .multilineTextAlignment(.center)

                Spacer().frame(height: 8)

                Text(theme.t("mushaf_fonts_body"))
                    .font(theme.scaledFont(size: 14))
                    .foregroundStyle(quiet)
                    .multilineTextAlignment(.center)

                Spacer().frame(height: 24)

                VStack(spacing: 10) {
                    switch state {
                    case .downloading(let progress):
                        ProgressView(value: min(1, max(0, progress)))
                            .tint(theme.primary)
                            .scaleEffect(x: 1, y: 1.5, anchor: .center)
                        let pct = Int((min(1, max(0, progress)) * 100).rounded())
                        Text(theme.tf("mushaf_fonts_downloading", theme.digits("\(pct)%")))
                            .font(theme.scaledFont(size: 13.5))
                            .foregroundStyle(quiet)
                            .multilineTextAlignment(.center)
                        if let onCancel {
                            Button(action: onCancel) {
                                Text(theme.t("settings_cancel"))
                                    .font(theme.scaledFont(size: 13.5, weight: .semibold))
                                    .foregroundStyle(quiet)
                                    .padding(.top, 2)
                            }
                            .buttonStyle(.plain)
                        }

                    case .installing, .ready:
                        ProgressView()
                            .tint(theme.primary)
                        Text(theme.t("mushaf_fonts_installing"))
                            .font(theme.scaledFont(size: 13.5))
                            .foregroundStyle(quiet)
                            .multilineTextAlignment(.center)
                        if case .installing = state, let onCancel {
                            Button(action: onCancel) {
                                Text(theme.t("settings_cancel"))
                                    .font(theme.scaledFont(size: 13.5, weight: .semibold))
                                    .foregroundStyle(quiet)
                                    .padding(.top, 2)
                            }
                            .buttonStyle(.plain)
                        }

                    case .idle, .failed:
                        if case .failed = state {
                            Text(theme.t("mushaf_fonts_failed"))
                                .font(theme.scaledFont(size: 12.5))
                                .foregroundStyle(theme.error)
                                .multilineTextAlignment(.center)
                        }
                        Button(action: onDownload) {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                Text(theme.t(state == .failed ? "retry" : "mushaf_fonts_download"))
                                    .font(theme.scaledFont(size: 14.5, weight: .semibold))
                            }
                            .foregroundStyle(theme.onPrimary)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 12)
                            .background(theme.primary, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 76)

                Spacer().frame(height: 6)

                Button(action: onChooseAnother) {
                    Text(theme.t("mushaf_fonts_other"))
                        .font(theme.scaledFont(size: 14, weight: .semibold))
                        .foregroundStyle(theme.primary)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 24)
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }
}

struct TajweedKeySheet: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let paperColor: Color
    let onPaperColor: Color
    let isDarkPage: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(theme.t("tajweed_key_intro"))
                        .font(theme.scaledFont(size: 14))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .padding(.bottom, 4)

                    ForEach(TajweedColours.rules) { rule in
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(paperColor)
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(onPaperColor.opacity(0.14), lineWidth: 1)
                                Text(rule.sampleLetter)
                                    .font(theme.amiriFont(size: 26, weight: .bold))
                                    .foregroundStyle(Color(argbHex: rule.argb(isDark: isDarkPage)))
                                    .lineLimit(1)
                            }
                            .frame(width: 48, height: 48)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(theme.t(rule.titleKey))
                                    .font(theme.scaledFont(size: 14.5, weight: .semibold))
                                    .foregroundStyle(theme.onSurface)
                                Text(theme.t(rule.detailKey))
                                    .font(theme.scaledFont(size: 12.5))
                                    .foregroundStyle(theme.onSurfaceVariant)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .navigationTitle(theme.t("tajweed_key_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(theme.t("close")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
