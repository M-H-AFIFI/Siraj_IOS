import SwiftUI
import SirajCore

enum WhatsNewAction {
    case openQuranSettings
    case openAdhanSettings
    case openQuranVideo
    case openListening
    case openAppearance
}

struct WhatsNewSheetView: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let onAction: (WhatsNewAction) -> Void
    let onDismissComplete: () -> Void

    @State private var spotlightIndex = 0

    static let currentReleaseVersionCode = 20
    static let currentVersionName = "1.5.6"

    private struct SpotlightCardData: Identifiable {
        let id: String
        let titleKey: String
        let bodyKey: String
        let actionLabelKey: String
        let action: WhatsNewAction
        let icon: String
        let tint: Color
    }

    private struct ChangeRowData: Identifiable {
        let id: String
        let icon: String
        let titleKey: String
        let bodyKey: String?
        let action: WhatsNewAction?
    }

    private var spotlights: [SpotlightCardData] {
        [
            SpotlightCardData(
                id: "tajweed",
                titleKey: "whatsnew_156_tajweed_title",
                bodyKey: "whatsnew_156_tajweed_body",
                actionLabelKey: "whatsnew_action_quran_settings",
                action: .openQuranSettings,
                icon: "book.pages.fill",
                tint: Color(argbHex: 0xFF0D9488)
            ),
            SpotlightCardData(
                id: "page_turn",
                titleKey: "whatsnew_156_page_turn_title",
                bodyKey: "whatsnew_156_page_turn_body",
                actionLabelKey: "whatsnew_action_page_turn",
                action: .openQuranSettings,
                icon: "book.fill",
                tint: Color(argbHex: 0xFFD97706)
            ),
            SpotlightCardData(
                id: "bilal",
                titleKey: "whatsnew_156_fajr_wake_title",
                bodyKey: "whatsnew_156_fajr_wake_body",
                actionLabelKey: "whatsnew_go_adhan",
                action: .openAdhanSettings,
                icon: "sun.horizon.fill",
                tint: Color(argbHex: 0xFF6366F1)
            ),
            SpotlightCardData(
                id: "auto_scroll",
                titleKey: "whatsnew_156_auto_scroll_title",
                bodyKey: "whatsnew_156_auto_scroll_body",
                actionLabelKey: "whatsnew_action_auto_scroll",
                action: .openQuranSettings,
                icon: "play.circle.fill",
                tint: Color(argbHex: 0xFF059669)
            )
        ]
    }

    private var newChanges: [ChangeRowData] {
        [
            ChangeRowData(id: "teachers", icon: "graduationcap.fill", titleKey: "whatsnew_156_teachers_title", bodyKey: "whatsnew_156_teachers_body", action: nil)
        ]
    }

    private var improvedChanges: [ChangeRowData] {
        [
            ChangeRowData(id: "quotes", icon: "text.quote", titleKey: "whatsnew_156_quotes_title", bodyKey: "whatsnew_156_quotes_body", action: nil),
            ChangeRowData(id: "video", icon: "film.stack.fill", titleKey: "whatsnew_156_video_title", bodyKey: "whatsnew_156_video_body", action: .openQuranVideo),
            ChangeRowData(id: "downloads", icon: "arrow.down.circle.fill", titleKey: "whatsnew_156_downloads_title", bodyKey: "whatsnew_156_downloads_body", action: nil),
            ChangeRowData(id: "refresh", icon: "sparkles", titleKey: "whatsnew_156_refresh_title", bodyKey: "whatsnew_156_refresh_body", action: nil),
            ChangeRowData(id: "back", icon: "chevron.backward.circle.fill", titleKey: "whatsnew_156_back_title", bodyKey: "whatsnew_156_back_body", action: nil)
        ]
    }

    private var fixedChanges: [ChangeRowData] {
        [
            ChangeRowData(id: "fix_glass", icon: "checkmark.circle.fill", titleKey: "whatsnew_156_fix_glass", bodyKey: nil, action: nil),
            ChangeRowData(id: "fix_tap", icon: "checkmark.circle.fill", titleKey: "whatsnew_156_fix_tap_after_back", bodyKey: nil, action: nil),
            ChangeRowData(id: "fix_ayah", icon: "checkmark.circle.fill", titleKey: "whatsnew_155_fix_ayah_numbers", bodyKey: nil, action: nil),
            ChangeRowData(id: "fix_rare", icon: "checkmark.circle.fill", titleKey: "whatsnew_155_fix_rare_crashes", bodyKey: nil, action: nil),
            ChangeRowData(id: "fix_lang", icon: "checkmark.circle.fill", titleKey: "whatsnew_155_fix_language", bodyKey: nil, action: nil)
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        headerBanner
                        spotlightCarousel
                        changeSection(titleKey: "whatsnew_section_new", items: newChanges)
                        changeSection(titleKey: "whatsnew_section_improved", items: improvedChanges)
                        changeSection(titleKey: "whatsnew_section_fixed", items: fixedChanges)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)

                VStack(spacing: 0) {
                    Divider()
                    Button {
                        onDismissComplete()
                        dismiss()
                    } label: {
                        Text(theme.t("whatsnew_done"))
                            .font(theme.scaledFont(size: 16, weight: .bold))
                            .foregroundStyle(theme.onPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(theme.primary))
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                }
                .background {
                    if !theme.isGlass || theme.reduceGlassEffects {
                        theme.background.opacity(0.95)
                    } else {
                        Rectangle().fill(.ultraThinMaterial)
                    }
                }
            }
            .navigationTitle(theme.t("whatsnew_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(theme.t("close")) {
                        onDismissComplete()
                        dismiss()
                    }
                }
            }
        }
        .sirajSheetSurface()
        .onDisappear {
            onDismissComplete()
        }
    }

    private var headerBanner: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(theme.primary.opacity(0.14))
                    .frame(width: 56, height: 56)
                SirajEmblemMark(height: 36, tint: theme.gold)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(theme.t("whatsnew_version", theme.digits(Self.currentVersionName)))
                    .font(theme.scaledFont(size: 13, weight: .bold))
                    .foregroundStyle(theme.primary)
                Text(theme.t("whatsnew_title"))
                    .font(theme.scaledFont(size: 22, weight: .black))
                    .foregroundStyle(theme.onSurface)
                Text(theme.t("whatsnew_intro"))
                    .font(theme.scaledFont(size: 13))
                    .foregroundStyle(theme.onSurfaceVariant)
            }
            Spacer(minLength: 0)
        }
    }

    private var spotlightCarousel: some View {
        VStack(spacing: 10) {
            TabView(selection: $spotlightIndex) {
                ForEach(Array(spotlights.enumerated()), id: \.element.id) { idx, card in
                    spotlightCard(card)
                        .padding(.horizontal, 2)
                        .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 256)

            HStack(spacing: 6) {
                ForEach(0..<spotlights.count, id: \.self) { idx in
                    Capsule()
                        .fill(idx == spotlightIndex ? theme.primary : theme.outlineVariant.opacity(0.5))
                        .frame(width: idx == spotlightIndex ? 20 : 7, height: 7)
                        .animation(theme.motionEnabled ? .spring(response: 0.3, dampingFraction: 0.78) : nil, value: spotlightIndex)
                }
            }
        }
    }

    private func spotlightCard(_ card: SpotlightCardData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(card.tint.opacity(0.18))
                        .frame(width: 44, height: 44)
                    Image(systemName: card.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(card.tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(theme.t("whatsnew_spotlight"))
                        .font(theme.scaledFont(size: 10.5, weight: .black))
                        .foregroundStyle(card.tint)
                        .textCase(.uppercase)
                    Text(theme.t(card.titleKey))
                        .font(theme.scaledFont(size: 16, weight: .bold))
                        .foregroundStyle(theme.onSurface)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            Text(theme.t(card.bodyKey))
                .font(theme.scaledFont(size: 13))
                .foregroundStyle(theme.onSurfaceVariant)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            Button {
                onDismissComplete()
                dismiss()
                onAction(card.action)
            } label: {
                HStack(spacing: 5) {
                    Text(theme.t(card.actionLabelKey))
                        .font(theme.scaledFont(size: 13, weight: .bold))
                    Image(systemName: theme.isRTL ? "arrow.left" : "arrow.right")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(card.tint)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(card.tint.opacity(0.14)))
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.96))
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sirajCardSurface(cornerRadius: 24, isElevated: true)
    }

    private func changeSection(titleKey: String, items: [ChangeRowData]) -> some View {
        SirajSettingsSection(title: theme.t(titleKey)) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: item.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.primary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(theme.primary.opacity(0.12)))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(theme.t(item.titleKey))
                            .font(theme.scaledFont(size: 14.5, weight: .semibold))
                            .foregroundStyle(theme.onSurface)
                        if let bodyKey = item.bodyKey {
                            Text(theme.t(bodyKey))
                                .font(theme.scaledFont(size: 12.5))
                                .foregroundStyle(theme.onSurfaceVariant)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let action = item.action {
                            Button {
                                onDismissComplete()
                                dismiss()
                                onAction(action)
                            } label: {
                                Text(theme.t("whatsnew_action_quran_video"))
                                    .font(theme.scaledFont(size: 12.5, weight: .bold))
                                    .foregroundStyle(theme.primary)
                                    .padding(.top, 2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                if idx < items.count - 1 {
                    Divider().padding(.leading, 16)
                }
            }
        }
    }
}
