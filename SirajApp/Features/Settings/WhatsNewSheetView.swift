import SwiftUI
import SirajCore

enum WhatsNewAction {
    case openQuranSettings
    case openAdhanSettings
    case openQuranVideo
    case openListening
    case openAppearance
    case openWidgets
    case openWorship
    case openAbout
}

struct WhatsNewSheetView: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let onAction: (WhatsNewAction) -> Void
    let onDismissComplete: () -> Void

    @State private var spotlightIndex = 0

    static let currentReleaseVersionCode = 23
    static let currentVersionName = "1.5.8"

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
        let actionLabelKey: String?

        init(
            id: String,
            icon: String,
            titleKey: String,
            bodyKey: String? = nil,
            action: WhatsNewAction? = nil,
            actionLabelKey: String? = nil
        ) {
            self.id = id
            self.icon = icon
            self.titleKey = titleKey
            self.bodyKey = bodyKey
            self.action = action
            self.actionLabelKey = actionLabelKey
        }
    }

    private var spotlights: [SpotlightCardData] {
        [
            SpotlightCardData(
                id: "hajj_adhkar",
                titleKey: "whatsnew_158_hajj_title",
                bodyKey: "whatsnew_158_hajj_body",
                actionLabelKey: "azkar_purpose_hajj",
                action: .openWorship,
                icon: "sparkles",
                tint: Color(argbHex: 0xFF0D9488)
            ),
            SpotlightCardData(
                id: "mushaf_borders",
                titleKey: "whatsnew_157_borders_title",
                bodyKey: "whatsnew_157_borders_body",
                actionLabelKey: "whatsnew_action_page_turn",
                action: .openQuranSettings,
                icon: "book.pages.fill",
                tint: Color(argbHex: 0xFF059669)
            ),
            SpotlightCardData(
                id: "video_layouts",
                titleKey: "whatsnew_157_video_title",
                bodyKey: "whatsnew_157_video_body",
                actionLabelKey: "whatsnew_action_quran_video",
                action: .openQuranVideo,
                icon: "film.stack.fill",
                tint: Color(argbHex: 0xFFD97706)
            ),
            SpotlightCardData(
                id: "clock_faces",
                titleKey: "whatsnew_157_clocks_title",
                bodyKey: "whatsnew_157_clocks_body",
                actionLabelKey: "whatsnew_action_gallery",
                action: .openWidgets,
                icon: "clock.fill",
                tint: Color(argbHex: 0xFF6366F1)
            )
        ]
    }

    private var newChanges: [ChangeRowData] {
        [
            ChangeRowData(
                id: "live_scenes",
                icon: "wand.and.stars",
                titleKey: "whatsnew_157_scenes_title",
                bodyKey: "whatsnew_157_scenes_body",
                action: .openAppearance,
                actionLabelKey: "whatsnew_action_scenes"
            ),
            ChangeRowData(
                id: "contact_us",
                icon: "envelope.fill",
                titleKey: "whatsnew_157_contact_title",
                bodyKey: "whatsnew_157_contact_body",
                action: .openAbout,
                actionLabelKey: "settings_about_siraj"
            )
        ]
    }

    private var improvedChanges: [ChangeRowData] {
        [
            ChangeRowData(
                id: "shamarly_wide",
                icon: "arrow.left.and.right.text.vertical",
                titleKey: "whatsnew_158_shamarly_title",
                bodyKey: "whatsnew_158_shamarly_body",
                action: .openQuranSettings,
                actionLabelKey: "whatsnew_action_quran_settings"
            ),
            ChangeRowData(
                id: "madinah_1441",
                icon: "book.closed.fill",
                titleKey: "whatsnew_157_madinah_title",
                bodyKey: "whatsnew_157_madinah_body",
                action: .openQuranSettings,
                actionLabelKey: "whatsnew_action_quran_settings"
            ),
            ChangeRowData(
                id: "qibla_speed",
                icon: "safari.fill",
                titleKey: "whatsnew_157_qibla_title",
                bodyKey: "whatsnew_157_qibla_body"
            )
        ]
    }

    private var fixedChanges: [ChangeRowData] {
        [
            ChangeRowData(id: "fix_ayah_order", icon: "checkmark.circle.fill", titleKey: "whatsnew_158_fix_ayah_numbers"),
            ChangeRowData(id: "fix_quran_words", icon: "checkmark.circle.fill", titleKey: "whatsnew_158_fix_words"),
            ChangeRowData(id: "fix_turkish", icon: "checkmark.circle.fill", titleKey: "whatsnew_158_fix_turkish"),
            ChangeRowData(id: "fix_video_verses", icon: "checkmark.circle.fill", titleKey: "whatsnew_157_fix_video_verses"),
            ChangeRowData(id: "fix_qibla_text", icon: "checkmark.circle.fill", titleKey: "whatsnew_157_fix_qibla_text"),
            ChangeRowData(id: "fix_shadows", icon: "checkmark.circle.fill", titleKey: "whatsnew_157_fix_shadows"),
            ChangeRowData(id: "fix_type_size", icon: "checkmark.circle.fill", titleKey: "whatsnew_157_fix_type_size")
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
                .sirajScrollEdgeEffects()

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
                        if let action = item.action, let labelKey = item.actionLabelKey {
                            Button {
                                onDismissComplete()
                                dismiss()
                                onAction(action)
                            } label: {
                                Text(theme.t(labelKey))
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
                    SirajSettingsDivider()
                }
            }
        }
    }
}
