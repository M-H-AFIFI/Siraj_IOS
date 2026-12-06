import SwiftUI
import UIKit
import SirajCore

// MARK: - Step 4: How Adhan Arrives

struct OnboardingAdhanLookStep: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState
    let audioEngine: AdhanAudioEngine
    let scheduler: AdhanNotificationScheduler
    let onGoToAlerts: () -> Void

    @State private var sentTestNotice = false

    private var activePrayerCount: Int {
        ["fajr", "dhuhr", "asr", "maghrib", "isha"]
            .filter { appState.settings.prayerReminders[$0] ?? true }
            .count
    }

    private var isFullAdhan: Bool {
        activePrayerCount > 0 && appState.settings.azanReminderType.lowercased() == "azan"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                OnboardingStepHeader(
                    icon: "iphone.radiowaves.left.and.right",
                    title: theme.t("onb_look_title"),
                    subtitle: theme.t("onb_look_desc")
                )

                if activePrayerCount == 0 {
                    VStack(spacing: 12) {
                        Text(theme.t("onb_look_off_title"))
                            .font(theme.scaledFont(size: 16, weight: .bold))
                            .foregroundStyle(theme.onSurface)
                        Text(theme.t("onb_look_off_body"))
                            .font(theme.scaledFont(size: 13.5))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                        Button(action: onGoToAlerts) {
                            Text(theme.t("onb_look_off_action"))
                                .font(theme.scaledFont(size: 14, weight: .bold))
                                .foregroundStyle(theme.onPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Capsule().fill(theme.primary))
                        }
                        .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                    }
                    .padding(16)
                    .sirajCardSurface(cornerRadius: 22)
                }

                if isFullAdhan {
                    OnboardingDecisionLabel(text: theme.t("onb_look_screen_heading"))

                    HStack(spacing: 12) {
                        adhanStylePreviewCard(
                            isFullScreen: true,
                            selected: appState.settings.isAdhanScreenEnabled,
                            title: theme.t("adhan_screen_setting_title")
                        ) {
                            appState.updateSettings { $0.isAdhanScreenEnabled = true }
                        }

                        adhanStylePreviewCard(
                            isFullScreen: false,
                            selected: !appState.settings.isAdhanScreenEnabled,
                            title: theme.t("reminders_mode_tone_only")
                        ) {
                            appState.updateSettings { $0.isAdhanScreenEnabled = false }
                        }
                    }

                    Text(theme.t(appState.settings.isAdhanScreenEnabled ? "onb_look_screen_body" : "onb_look_notification_body"))
                        .font(theme.scaledFont(size: 13))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)

                    if appState.settings.isAdhanScreenEnabled {
                        SirajSettingsToggleRow(
                            icon: "sun.and.horizon.fill",
                            title: theme.t("adhan_match_prayer_title"),
                            subtitle: theme.t("adhan_match_prayer_body"),
                            isOn: Binding(
                                get: { appState.settings.isAdhanScreenMatchPrayer },
                                set: { v in appState.updateSettings { $0.isAdhanScreenMatchPrayer = v } }
                            )
                        )
                        .sirajCardSurface(cornerRadius: 20)
                    }
                }

                // Live Try It controls
                HStack(spacing: 10) {
                    Button {
                        appState.isBilalPreview = false
                        appState.isAdhanAlertTest = true
                        let nextPrayer = appState.prayerDay.next?.type ?? .fajr
                        appState.activeAdhanAlert = nextPrayer == .sunrise ? .fajr : nextPrayer
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "play.fill")
                            Text(theme.t("reminders_test_notification_title"))
                                .font(theme.scaledFont(size: 14, weight: .bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(theme.onPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(theme.primary))
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.97))

                    Button {
                        Task {
                            let nextPrayer = appState.prayerDay.next?.type ?? .fajr
                            let ok = await scheduler.scheduleTestPrayerNotification(
                                prayer: nextPrayer == .sunrise ? .fajr : nextPrayer,
                                delaySeconds: 5,
                                settings: appState.settings,
                                localizer: appState.localizer,
                                audioEngine: audioEngine
                            )
                            if ok {
                                if appState.settings.isHapticEnabled {
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                }
                                sentTestNotice = true
                                try? await Task.sleep(for: .seconds(5.5))
                                sentTestNotice = false
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: sentTestNotice ? "checkmark.circle.fill" : "bell.badge.fill")
                            Text(theme.t("quran_video_seconds", theme.digits("5")))
                                .font(theme.scaledFont(size: 13, weight: .bold).monospacedDigit())
                        }
                        .foregroundStyle(sentTestNotice ? theme.onPrimary : theme.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(sentTestNotice ? theme.primary : theme.primary.opacity(0.14)))
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.96))
                }

                // Pre-prayer reminder chips
                SirajSettingsSection(title: theme.t("onboarding_alerts_before"), icon: "hourglass") {
                    HStack(spacing: 8) {
                        ForEach(PrePrayerReminder.options, id: \.self) { mins in
                            let active = appState.settings.prePrayerReminderMinutes == mins
                            Button {
                                if appState.settings.isHapticEnabled {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                                appState.updateSettings { $0.prePrayerReminderMinutes = mins }
                            } label: {
                                Text(mins == 0 ? theme.t("pre_prayer_off") : theme.tf("pre_prayer_minutes_short", theme.digits("\(mins)")))
                                    .font(theme.scaledFont(size: 12.5, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? theme.onPrimary : theme.onSurface)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(active ? theme.primary : theme.surfaceVariant.opacity(0.6)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                }

                // Live Activity countdown on Lock Screen & Dynamic Island
                SirajSettingsSection(title: theme.t("ios_live_activity_title"), icon: "timer") {
                    SirajSettingsToggleRow(
                        icon: "timer",
                        title: theme.t("ios_live_activity_title"),
                        subtitle: theme.t("ios_live_activity_desc"),
                        isOn: Binding(
                            get: { appState.settings.liveActivityEnabled },
                            set: { v in appState.updateSettings { $0.liveActivityEnabled = v } }
                        )
                    )
                }

                // Starter daily reminders
                SirajSettingsSection(title: theme.t("onboarding_alerts_also"), icon: "sparkles") {
                    starterReminderToggle(id: "morning_azkar", icon: "sunrise.fill", titleKey: "reminders_morning_azkar_title")
                    Divider().padding(.leading, 62)
                    starterReminderToggle(id: "evening_azkar", icon: "sunset.fill", titleKey: "reminders_evening_azkar_title")
                    Divider().padding(.leading, 62)
                    starterReminderToggle(id: "surat_kahf", icon: "book.fill", titleKey: "reminders_kahf_title")
                }

                Text(theme.t("onboarding_change_later"))
                    .font(theme.scaledFont(size: 12.5))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func adhanStylePreviewCard(
        isFullScreen: Bool,
        selected: Bool,
        title: String,
        onTap: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            if appState.settings.isHapticEnabled {
                UISelectionFeedbackGenerator().selectionChanged()
            }
            onTap()
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            isFullScreen
                                ? LinearGradient(
                                    colors: [Color(argbHex: 0xFF132A46), Color(argbHex: 0xFF0A1424)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                                : LinearGradient(
                                    colors: [theme.surfaceVariant.opacity(0.65), theme.surfaceContainerHigh],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                        )
                        .frame(height: 112)

                    if isFullScreen {
                        VStack(spacing: 6) {
                            Circle()
                                .fill(Color(argbHex: 0xFFF3C669).opacity(0.9))
                                .frame(width: 24, height: 24)
                                .shadow(color: Color(argbHex: 0xFFF3C669).opacity(0.55), radius: 8)
                            Text(theme.t("prayer_fajr"))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                            Capsule()
                                .fill(Color.white.opacity(0.22))
                                .frame(width: 58, height: 14)
                        }
                    } else {
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Circle().fill(theme.primary).frame(width: 14, height: 14)
                                VStack(alignment: .leading, spacing: 2) {
                                    Capsule().fill(theme.onSurface.opacity(0.7)).frame(width: 48, height: 5)
                                    Capsule().fill(theme.onSurfaceVariant.opacity(0.4)).frame(width: 68, height: 4)
                                }
                                Spacer()
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.surface))
                            .shadow(color: Color.black.opacity(0.08), radius: 4, y: 2)
                            .padding(.horizontal, 10)
                            .padding(.top, 10)
                            Spacer()
                        }
                        .frame(height: 112)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(selected ? theme.primary : theme.outline)
                    Text(title)
                        .font(theme.scaledFont(size: 12.5, weight: selected ? .bold : .medium))
                        .foregroundStyle(selected ? theme.primary : theme.onSurface)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(10)
            .sirajCardSurface(cornerRadius: 20, isElevated: selected)
            .overlay(shape.strokeBorder(selected ? theme.primary : Color.clear, lineWidth: selected ? 2 : 0))
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.97))
    }

    private func starterReminderToggle(id: String, icon: String, titleKey: String) -> some View {
        SirajSettingsToggleRow(
            icon: icon,
            title: theme.t(titleKey),
            isOn: Binding(
                get: { appState.settings.suggestedReminders[id] ?? false },
                set: { v in appState.updateSettings { $0.suggestedReminders[id] = v } }
            )
        )
    }
}

// MARK: - Step 5: Quran Reading & Mushaf

struct OnboardingReadingStep: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState

    private var activeEdition: MushafEdition {
        MushafEdition.resolve(appState.settings.mushafEdition)
    }

    private var isReaderDark: Bool {
        switch appState.settings.quranTheme {
        case "Light": return false
        case "Dark": return true
        default: return theme.isDark
        }
    }

    var body: some View {
        let paperPair = MushafColors.resolvePrinted(
            isDark: isReaderDark,
            isBlackMode: isReaderDark && (appState.settings.quranDarkStyle.lowercased() == "black" || appState.settings.isAmoled),
            paperColor: appState.settings.quranPaperColor,
            darkStyle: appState.settings.quranDarkStyle
        )
        let readerThemeBinding = Binding<QuranReadingTheme>(
            get: { QuranReadingTheme(rawValue: appState.settings.quranTheme) ?? .system },
            set: { val in appState.updateSettings { $0.quranTheme = val.rawValue } }
        )

        ScrollView {
            VStack(spacing: 16) {
                OnboardingStepHeader(
                    icon: "book.pages.fill",
                    title: theme.t("onb_easy_reading_title"),
                    subtitle: theme.t("onb_easy_reading_desc")
                )

                // Live miniature Mushaf preview
                VStack(spacing: 8) {
                    Text("بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ﴿١﴾")
                        .font(theme.hafsFont(size: 21))
                        .foregroundStyle(paperPair.ink.color)
                    Text("ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ ﴿٢﴾ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ﴿٣﴾")
                        .font(theme.hafsFont(size: 19))
                        .foregroundStyle(paperPair.ink.color)
                        .multilineTextAlignment(.center)
                }
                .environment(\.layoutDirection, .rightToLeft)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 18)
                .padding(.vertical, 20)
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(paperPair.paper.color)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(theme.gold.opacity(0.45), lineWidth: 1.2)
                )

                // Pages vs Ayah-by-Ayah
                OnboardingDecisionLabel(text: theme.t("onb_easy_reading_layout_heading"))
                HStack(spacing: 10) {
                    layoutCard(
                        icon: "book.pages.fill",
                        title: theme.t("onboarding_reading_pages"),
                        desc: theme.t("onboarding_reading_pages_desc"),
                        selected: appState.settings.isQuranPageView
                    ) {
                        appState.updateSettings { $0.isQuranPageView = true }
                    }
                    layoutCard(
                        icon: "list.bullet.rectangle.portrait.fill",
                        title: theme.t("onboarding_reading_ayahs"),
                        desc: theme.t("onboarding_reading_ayahs_desc"),
                        selected: !appState.settings.isQuranPageView
                    ) {
                        appState.updateSettings { $0.isQuranPageView = false }
                    }
                }

                // Mushaf edition
                SirajSettingsSection(title: theme.t("quran_mushaf_edition_header"), icon: "book.closed.fill") {
                    VStack(spacing: 8) {
                        Text(theme.t("onb_easy_edition_chosen"))
                            .font(theme.scaledFont(size: 12))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        ForEach(MushafEdition.allCases) { ed in
                            let selected = activeEdition == ed
                            Button {
                                if appState.settings.isHapticEnabled {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                                appState.updateSettings { $0.mushafEdition = ed.rawValue }
                            } label: {
                                HStack {
                                    Text(editionTitle(ed))
                                        .font(theme.scaledFont(size: 14, weight: selected ? .bold : .medium))
                                        .foregroundStyle(selected ? theme.primary : theme.onSurface)
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected ? theme.primary : theme.outline)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(selected ? theme.primary.opacity(0.12) : theme.surfaceVariant.opacity(0.4))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                }

                // Reader theme + paper color
                SirajSettingsSection(title: theme.t("settings_mushaf_appearance_header"), icon: "sun.max.fill") {
                    VStack(spacing: 12) {
                        SirajSegmentedPills(options: QuranReadingTheme.allCases, selection: readerThemeBinding) { m in
                            switch m {
                            case .system: return theme.t("settings_mushaf_theme_system_title")
                            case .light: return theme.t("settings_mushaf_theme_light_title")
                            case .dark: return theme.t("settings_mushaf_theme_dark_title")
                            }
                        }

                        if isReaderDark {
                            HStack(spacing: 8) {
                                ForEach(QuranDarkStyle.allCases) { st in
                                    let active = appState.settings.quranDarkStyle.caseInsensitiveCompare(st.rawValue) == .orderedSame
                                    Button {
                                        appState.updateSettings { $0.quranDarkStyle = st.rawValue }
                                    } label: {
                                        Text(darkStyleTitle(st))
                                            .font(theme.scaledFont(size: 13, weight: active ? .bold : .medium))
                                            .foregroundStyle(active ? theme.onPrimary : theme.onSurface)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(Capsule().fill(active ? theme.primary : theme.surfaceVariant.opacity(0.55)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            HStack(spacing: 8) {
                                ForEach(QuranPaperColor.allCases) { paper in
                                    let active = appState.settings.quranPaperColor.caseInsensitiveCompare(paper.rawValue) == .orderedSame
                                    Button {
                                        appState.updateSettings { $0.quranPaperColor = paper.rawValue }
                                    } label: {
                                        Text(paperTitle(paper))
                                            .font(theme.scaledFont(size: 13, weight: active ? .bold : .medium))
                                            .foregroundStyle(active ? theme.onPrimary : theme.onSurface)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(Capsule().fill(active ? theme.primary : theme.surfaceVariant.opacity(0.55)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func layoutCard(icon: String, title: String, desc: String, selected: Bool, onTap: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            if appState.settings.isHapticEnabled {
                UISelectionFeedbackGenerator().selectionChanged()
            }
            onTap()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(selected ? theme.primary : theme.onSurfaceVariant)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(selected ? theme.primary : theme.outline)
                }
                Text(title)
                    .font(theme.scaledFont(size: 14, weight: .bold))
                    .foregroundStyle(selected ? theme.primary : theme.onSurface)
                Text(desc)
                    .font(theme.scaledFont(size: 11.5))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            .padding(13)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .sirajCardSurface(cornerRadius: 20, isElevated: selected)
            .overlay(shape.strokeBorder(selected ? theme.primary : Color.clear, lineWidth: selected ? 2 : 0))
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.97))
    }

    private func editionTitle(_ ed: MushafEdition) -> String {
        switch ed {
        case .madinah: return theme.t("mushaf_name_madinah_v1")
        case .madinah1441: return theme.t("mushaf_name_madinah_1441")
        case .tajweed: return theme.t("mushaf_name_tajweed")
        case .indopak: return theme.t("mushaf_name_indopak")
        case .shamarly: return theme.t("mushaf_name_shamarly")
        }
    }

    private func paperTitle(_ p: QuranPaperColor) -> String {
        switch p {
        case .white: return theme.t("settings_mushaf_color_white_title")
        case .yellowish: return theme.t("settings_mushaf_color_yellowish_title")
        case .sepia: return theme.t("settings_mushaf_color_sepia_title")
        }
    }

    private func darkStyleTitle(_ d: QuranDarkStyle) -> String {
        switch d {
        case .dark: return theme.t("settings_mushaf_dark_charcoal_title")
        case .navy: return theme.t("settings_mushaf_dark_navy_title")
        case .black: return theme.t("settings_mushaf_dark_black_title")
        }
    }
}

// MARK: - Step 6: Favorite Reciter

private enum OnboardingReciterFilter: String, CaseIterable, Identifiable {
    case all, murattal, mujawwad, teacher
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .all: return "reciter_picker_filter_all"
        case .murattal: return "reciter_picker_filter_murattal"
        case .mujawwad: return "reciter_picker_filter_mujawwad"
        case .teacher: return "reciter_picker_filter_teacher"
        }
    }
}

struct OnboardingReciterStep: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState

    @State private var query = ""
    @State private var filter: OnboardingReciterFilter = .all

    private var filteredReciters: [Reciter] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return Reciter.readerReciters.filter { rec in
            let matchesStyle: Bool = {
                switch filter {
                case .all: return true
                case .murattal: return rec.subInfo == nil || rec.subInfo?.localizedCaseInsensitiveContains("Murattal") == true
                case .mujawwad: return rec.subInfo?.localizedCaseInsensitiveContains("Mujawwad") == true
                case .teacher: return rec.subInfo?.localizedCaseInsensitiveContains("Teacher") == true || rec.repeatPitch != nil
                }
            }()
            guard matchesStyle else { return false }
            if q.isEmpty { return true }
            return rec.name.lowercased().contains(q)
                || rec.englishName.lowercased().contains(q)
                || (rec.nameTr?.lowercased().contains(q) ?? false)
                || (rec.nameUr?.lowercased().contains(q) ?? false)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                OnboardingStepHeader(
                    icon: "waveform",
                    title: theme.t("onboarding_reciter_title"),
                    subtitle: theme.t("onboarding_reciter_desc")
                )

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(theme.primary)
                    TextField(theme.t("reciter_picker_search_hint"), text: $query)
                        .font(theme.scaledFont(size: 14.5))
                        .foregroundStyle(theme.onSurface)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(theme.outline)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .sirajCardSurface(cornerRadius: 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(OnboardingReciterFilter.allCases) { item in
                            let active = filter == item
                            Button {
                                filter = item
                            } label: {
                                Text(theme.t(item.titleKey))
                                    .font(theme.scaledFont(size: 12.5, weight: active ? .bold : .medium))
                                    .foregroundStyle(active ? theme.onPrimary : theme.onSurface)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(active ? theme.primary : theme.surfaceVariant.opacity(0.6)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                LazyVStack(spacing: 8) {
                    ForEach(filteredReciters) { rec in
                        let selected = appState.settings.selectedReciterId == rec.id
                        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                        Button {
                            if appState.settings.isHapticEnabled {
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                            appState.updateSettings { $0.selectedReciterId = rec.id }
                        } label: {
                            HStack(spacing: 12) {
                                ReciterAvatarView(
                                    reciterId: rec.id,
                                    name: rec.shortDisplayName(language: theme.language),
                                    photoAsset: rec.photoAssetName,
                                    size: 46,
                                    isSelected: selected
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rec.shortDisplayName(language: theme.language))
                                        .font(theme.scaledFont(size: 15, weight: selected ? .bold : .semibold))
                                        .foregroundStyle(selected ? theme.primary : theme.onSurface)
                                        .lineLimit(1)
                                    let sub = [rec.localizedSubInfo(language: theme.language), rec.riwayah]
                                        .compactMap { $0 }
                                        .filter { !$0.isEmpty }
                                        .joined(separator: " · ")
                                    Text(sub)
                                        .font(theme.scaledFont(size: 12))
                                        .foregroundStyle(theme.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20))
                                    .foregroundStyle(selected ? theme.primary : theme.outline)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .sirajCardSurface(cornerRadius: 18, isElevated: selected)
                            .overlay(shape.strokeBorder(selected ? theme.primary : Color.clear, lineWidth: selected ? 1.8 : 0))
                            .contentShape(shape)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Step 7: Ready Celebration & Summary

struct OnboardingDoneStep: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState
    let scheduler: AdhanNotificationScheduler
    let onBack: () -> Void
    let onStart: () -> Void
    var onSeeWidgets: (() -> Void)? = nil

    @State private var badgeScale: CGFloat = 0.88

    var body: some View {
        let activeIcon = SirajAppIconCatalog.definition(for: appState.settings.selectedAppIcon)
        let cityName = appState.activePlace.displayName(language: theme.language) ?? theme.t("onboarding_location_not_set")
        let methodName = CalculationMethods.byId(appState.settings.calculationMethod)?.name(language: theme.language) ?? appState.settings.calculationMethod
        let fiveKeys = ["fajr", "dhuhr", "asr", "maghrib", "isha"]
        let activePrayerCount = fiveKeys.filter { appState.settings.prayerReminders[$0] ?? true }.count
        let alertsLabel: String = {
            if activePrayerCount == 0 { return theme.t("onboarding_summary_alerts_off") }
            if activePrayerCount == 5 { return theme.t("onboarding_summary_alerts_all") }
            return theme.tf("onboarding_summary_alerts_some", theme.digits("\(activePrayerCount)"))
        }()
        let adhanLabel: String = {
            if activePrayerCount == 0 { return theme.t("onboarding_summary_alerts_off") }
            switch appState.settings.azanReminderType.lowercased() {
            case "silent": return theme.t("onb_summary_adhan_silent")
            case "notification": return theme.t("onb_summary_adhan_tone")
            default: return AdhanVoiceResolver.findVoice(appState.settings.azanSound).localizedTitle(language: theme.language)
            }
        }()
        let lookLabel: String = {
            let pal = theme.t(AppearanceSettingsView.paletteTitleKey(SirajPalettes.canonicalId(appState.settings.themePalette)))
            let mode: String = {
                if theme.isDark && appState.settings.isAmoled { return theme.t("appearance_black") }
                switch appState.settings.themeMode {
                case .light: return theme.t("settings_light")
                case .dark: return theme.t("settings_dark")
                case .system: return theme.t("settings_system_default")
                }
            }()
            var parts = [pal, mode]
            if appState.settings.isLiveBackgroundEnabled {
                parts.append(theme.t(LiveThemeCatalog.definition(for: appState.settings.liveTheme).titleKey))
            }
            if appState.settings.isGlassUi {
                parts.append(theme.t("appearance_glass_badge"))
            }
            return parts.joined(separator: " · ")
        }()
        let readingLabel = theme.t(appState.settings.isQuranPageView ? "onboarding_reading_pages" : "onboarding_reading_ayahs")
        let reciterLabel = Reciter.byId(appState.settings.selectedReciterId).shortDisplayName(language: theme.language)
        let verseRef: String = {
            switch SirajLocalizer.baseLanguage(theme.language) {
            case "ar": return "[ سورة الأحزاب: ٤٦ ]"
            case "ur": return "[ سورۃ الاحزاب: ۴۶ ]"
            case "tr": return "[ Ahzâb Suresi: 46 ]"
            default: return "[ Surah Al-Ahzab: 46 ]"
            }
        }()

        ScrollView {
            VStack(spacing: 16) {
                SirajAppIconBadge(icon: activeIcon, size: 78, cornerRadius: 21, showAmbientGlow: true)
                    .scaleEffect(badgeScale)
                    .padding(.top, 8)
                    .onAppear {
                        if theme.motionEnabled {
                            withAnimation(.spring(response: 0.55, dampingFraction: 0.65)) {
                                badgeScale = 1.0
                            }
                        } else {
                            badgeScale = 1.0
                        }
                    }

                VStack(spacing: 6) {
                    Text(theme.t("onboarding_done_title"))
                        .font(theme.scaledFont(size: 25, weight: .bold))
                        .foregroundStyle(theme.onBackground)
                        .multilineTextAlignment(.center)
                    Text(theme.t("onb_easy_done_desc"))
                        .font(theme.scaledFont(size: 14))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.horizontal, 8)
                }

                // Gold Quranic blessing card
                VStack(spacing: 3) {
                    Text("« وَدَاعِيًا إِلَى ٱللَّهِ بِإِذۡنِهِۦ وَسِرَاجٗا مُّنِيرٗا »")
                        .font(theme.amiriFont(size: 17, weight: .bold))
                        .foregroundStyle(theme.gold)
                        .multilineTextAlignment(.center)
                    Text(verseRef)
                        .font(theme.scaledFont(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.outline)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .sirajCardSurface(cornerRadius: 20)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(theme.gold.opacity(0.45), lineWidth: 1)
                )

                // Grouped summary card
                VStack(spacing: 0) {
                    summaryRow(icon: "location.fill", title: theme.t("onboarding_summary_place"), value: cityName)
                    Divider().padding(.leading, 56)
                    summaryRow(icon: "clock.badge.checkmark.fill", title: theme.t("onboarding_calc_authority"), value: methodName)
                    Divider().padding(.leading, 56)
                    summaryRow(icon: "bell.badge.fill", title: theme.t("onboarding_summary_alerts"), value: alertsLabel)
                    Divider().padding(.leading, 56)
                    summaryRow(icon: "speaker.wave.2.fill", title: theme.t("onb_summary_adhan"), value: adhanLabel)
                    Divider().padding(.leading, 56)
                    summaryRow(icon: "paintpalette.fill", title: theme.t("onboarding_summary_look"), value: lookLabel)
                    Divider().padding(.leading, 56)
                    summaryRow(icon: "book.pages.fill", title: theme.t("onboarding_summary_reading"), value: readingLabel)
                    Divider().padding(.leading, 56)
                    summaryRow(icon: "waveform", title: theme.t("onboarding_summary_reciter"), value: reciterLabel)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .sirajCardSurface(cornerRadius: 22)

                // Widgets teaser card
                if let onSeeWidgets {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Image(systemName: "square.grid.2x2.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(theme.primary)
                                .frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(theme.primary.opacity(0.14)))
                            Text(theme.t("onboarding_polish_widgets_title"))
                                .font(theme.scaledFont(size: 15, weight: .bold))
                                .foregroundStyle(theme.onSurface)
                            Spacer()
                        }
                        Text(theme.t("onboarding_polish_widgets_body"))
                            .font(theme.scaledFont(size: 12.5))
                            .foregroundStyle(theme.onSurfaceVariant)
                        Button {
                            if appState.settings.isHapticEnabled {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                            onSeeWidgets()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "square.grid.2x2")
                                Text(theme.t("onboarding_polish_widgets_action"))
                                    .font(theme.scaledFont(size: 13.5, weight: .bold))
                            }
                            .foregroundStyle(theme.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(theme.primary.opacity(0.12)))
                        }
                        .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                    }
                    .padding(14)
                    .sirajCardSurface(cornerRadius: 20)
                }

                // Primary start CTA
                Button {
                    if appState.settings.isHapticEnabled {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    onStart()
                } label: {
                    HStack(spacing: 8) {
                        Text(theme.t("onboarding_done_cta"))
                            .font(theme.scaledFont(size: 16.5, weight: .bold))
                        Image(systemName: theme.isRTL ? "arrow.left" : "arrow.right")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .foregroundStyle(theme.onPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.primary))
                    .shadow(color: theme.primary.opacity(0.28), radius: 12, y: 5)
                }
                .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                .accessibilityIdentifier("onboarding_finish")

                Button(action: onBack) {
                    HStack(spacing: 6) {
                        Image(systemName: theme.isRTL ? "chevron.right" : "chevron.left")
                            .font(.system(size: 12, weight: .bold))
                        Text(theme.t("onboarding_done_back"))
                            .font(theme.scaledFont(size: 14, weight: .bold))
                    }
                    .foregroundStyle(theme.primary)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
    }

    private func summaryRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.primary)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.primary.opacity(0.12)))
            Text(title)
                .font(theme.scaledFont(size: 13.5))
                .foregroundStyle(theme.onSurfaceVariant)
            Spacer(minLength: 10)
            Text(value)
                .font(theme.scaledFont(size: 13.5, weight: .semibold))
                .foregroundStyle(theme.onSurface)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}
