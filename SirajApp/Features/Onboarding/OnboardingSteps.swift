import SwiftUI
import UIKit
import UserNotifications
import SirajCore

struct OnboardingStepHeader: View {
    @Environment(\.sirajTheme) private var theme
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        let compact = theme.textScale >= 1.2
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(theme.primaryContainer.opacity(theme.isDark ? 0.22 : 0.35))
                    .frame(width: compact ? 50 : 58, height: compact ? 50 : 58)
                Circle()
                    .fill(theme.primary.opacity(0.14))
                    .frame(width: compact ? 40 : 46, height: compact ? 40 : 46)
                    .overlay(Circle().strokeBorder(theme.primary.opacity(0.45), lineWidth: 1.5))
                Image(systemName: icon)
                    .font(.system(size: compact ? 18 : 21, weight: .semibold))
                    .foregroundStyle(theme.primary)
            }

            Text(title)
                .font(theme.scaledFont(size: 23, weight: .bold))
                .foregroundStyle(theme.onBackground)
                .multilineTextAlignment(.center)

            Text(subtitle)
                .font(theme.scaledFont(size: 14))
                .foregroundStyle(theme.onSurfaceVariant)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }
}

struct OnboardingDecisionLabel: View {
    @Environment(\.sirajTheme) private var theme
    let text: String

    var body: some View {
        Text(text)
            .font(theme.scaledFont(size: 13, weight: .bold))
            .foregroundStyle(theme.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

// MARK: - Step 0: Language

struct OnboardingLanguageStep: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState

    private struct LangOption: Identifiable {
        let code: String
        let native: String
        let glyph: String
        var id: String { code }

        func subtitle(in active: String) -> String {
            switch (code, active) {
            case ("en", "ar"): return "الإنجليزية"
            case ("en", "tr"): return "İngilizce"
            case ("en", "ur"): return "انگریزی"
            case ("en", _): return "English"
            case ("tr", "ar"): return "التركية"
            case ("tr", "tr"): return "Türkçe"
            case ("tr", "ur"): return "ترکی"
            case ("tr", _): return "Turkish"
            case ("ar", "ar"): return "اللغة العربية"
            case ("ar", "tr"): return "Arapça"
            case ("ar", "ur"): return "عربی زبان"
            case ("ar", _): return "Arabic"
            case ("ur", "ar"): return "الأردية"
            case ("ur", "tr"): return "Urduca"
            case ("ur", "ur"): return "اردو زبان"
            default: return "Urdu"
            }
        }
    }

    private let languages: [LangOption] = [
        LangOption(code: "en", native: "English", glyph: "Aa"),
        LangOption(code: "ar", native: "العربية", glyph: "ع"),
        LangOption(code: "tr", native: "Türkçe", glyph: "Tr"),
        LangOption(code: "ur", native: "اردو", glyph: "Ur")
    ]

    var body: some View {
        let activeIcon = SirajAppIconCatalog.definition(for: appState.settings.selectedAppIcon)
        let activeLang = SirajLocalizer.baseLanguage(appState.settings.language)

        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [theme.gold.opacity(0.22), theme.primary.opacity(0.10), .clear],
                                center: .center,
                                startRadius: 8,
                                endRadius: 68
                            )
                        )
                        .frame(width: 124, height: 124)
                    SirajAppIconBadge(icon: activeIcon, size: 70, cornerRadius: 19, showAmbientGlow: true)
                }
                .padding(.top, 4)

                VStack(spacing: 6) {
                    Text(theme.t("onboarding_lang_title"))
                        .font(theme.scaledFont(size: 24, weight: .bold))
                        .foregroundStyle(theme.onBackground)
                        .multilineTextAlignment(.center)

                    Text(theme.t("onb_easy_lang_desc"))
                        .font(theme.scaledFont(size: 14))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.horizontal, 8)
                }

                Text("بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ")
                    .font(theme.amiriFont(size: 18, weight: .bold))
                    .foregroundStyle(theme.primary)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(theme.primaryContainer.opacity(theme.isDark ? 0.22 : 0.30))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(theme.primary.opacity(0.22), lineWidth: 0.9)
                    )

                VStack(spacing: 12) {
                    ForEach(languages) { item in
                        let selected = activeLang == item.code
                        let cardShape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                        Button {
                            guard !selected else { return }
                            if appState.settings.isHapticEnabled {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                            if theme.motionEnabled {
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                                    appState.updateSettings { $0.language = item.code }
                                }
                            } else {
                                appState.updateSettings { $0.language = item.code }
                            }
                        } label: {
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                                        .fill(selected ? theme.primary : theme.surfaceVariant.opacity(0.65))
                                        .frame(width: 48, height: 48)
                                    Text(item.glyph)
                                        .font(.system(size: item.glyph.count > 1 ? 16 : 20, weight: .bold))
                                        .foregroundStyle(selected ? theme.onPrimary : theme.onSurfaceVariant)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.native)
                                        .font(theme.scaledFont(size: 17, weight: selected ? .bold : .semibold))
                                        .foregroundStyle(selected ? theme.primary : theme.onSurface)
                                    Text(item.subtitle(in: activeLang))
                                        .font(theme.scaledFont(size: 13))
                                        .foregroundStyle(theme.onSurfaceVariant)
                                }

                                Spacer()

                                ZStack {
                                    Circle()
                                        .fill(selected ? theme.primary : .clear)
                                        .overlay(
                                            Circle().strokeBorder(
                                                selected ? Color.clear : theme.outlineVariant.opacity(0.65),
                                                lineWidth: 1.8
                                            )
                                        )
                                        .frame(width: 28, height: 28)
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(theme.onPrimary)
                                            .transition(.scale.combined(with: .opacity))
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background {
                                if selected {
                                    cardShape.fill(theme.primary.opacity(theme.isDark ? 0.18 : 0.11))
                                }
                            }
                            .sirajCardSurface(cornerRadius: 22, isElevated: selected)
                            .overlay(
                                cardShape.strokeBorder(
                                    selected ? theme.primary : Color.clear,
                                    lineWidth: selected ? 2 : 0
                                )
                            )
                            .contentShape(cardShape)
                        }
                        .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                    }
                }

                Text(theme.t("onb_lang_time_note"))
                    .font(theme.scaledFont(size: 12.5))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }
}

// MARK: - Step 1: Appearance

private enum OnboardingTextPreset: Double, CaseIterable, Identifiable {
    case standard = 1.0
    case large = 1.15
    case largest = 1.30

    var id: Double { rawValue }

    static func nearest(to value: Double) -> OnboardingTextPreset {
        if value >= 1.22 { return .largest }
        if value >= 1.08 { return .large }
        return .standard
    }
}

struct OnboardingAppearanceStep: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.sirajBackdropPaused) private var backdropPaused
    let appState: AppState

    private let paletteCols = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        let modeBinding = Binding<ThemeMode>(
            get: { appState.settings.themeMode },
            set: { val in appState.updateSettings { $0.themeMode = val } }
        )
        let finishBinding = Binding<GlassFinish>(
            get: { appState.settings.glassFinish },
            set: { val in appState.updateSettings { $0.glassFinish = val } }
        )
        let textPresetBinding = Binding<OnboardingTextPreset>(
            get: { OnboardingTextPreset.nearest(to: appState.settings.textScale) },
            set: { preset in appState.updateSettings { $0.textScale = preset.rawValue } }
        )

        ScrollView {
            VStack(spacing: 16) {
                OnboardingStepHeader(
                    icon: "paintpalette.fill",
                    title: theme.t("onb_easy_style_title"),
                    subtitle: theme.t("onb_easy_style_desc")
                )

                livePreviewCard

                // Mode + True Black + Glass
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(theme.t("appearance_mode_title"))
                            .font(theme.scaledFont(size: 14, weight: .semibold))
                            .foregroundStyle(theme.onSurface)
                        SirajSegmentedPills(options: ThemeMode.allCases, selection: modeBinding) { mode in
                            switch mode {
                            case .system: return theme.t("live_theme_mode_system")
                            case .light: return theme.t("live_theme_mode_light")
                            case .dark: return theme.t("live_theme_mode_dark")
                            }
                        }
                    }
                    .padding(14)

                    if theme.isDark {
                        Divider().padding(.leading, 16)
                        SirajSettingsToggleRow(
                            icon: "moon.stars.fill",
                            title: theme.t("live_theme_amoled_title"),
                            subtitle: theme.t("live_theme_amoled_desc"),
                            isOn: Binding(
                                get: { appState.settings.isAmoled },
                                set: { on in appState.updateSettings { $0.isAmoled = on } }
                            )
                        )
                    }

                    Divider().padding(.leading, 16)
                    SirajSettingsToggleRow(
                        icon: "sparkles.rectangle.stack.fill",
                        title: theme.t("appearance_glass_ui"),
                        subtitle: theme.t("appearance_glass_ui_desc"),
                        isOn: Binding(
                            get: { appState.settings.isGlassUi },
                            set: { on in appState.updateSettings { $0.isGlassUi = on } }
                        )
                    )

                    if appState.settings.isGlassUi {
                        Divider().padding(.leading, 16)
                        SirajSegmentedPills(options: GlassFinish.allCases, selection: finishBinding) { finish in
                            switch finish {
                            case .clear: return theme.t("live_theme_glass_style_clear")
                            case .satin: return theme.t("live_theme_glass_style_satin")
                            case .frosted: return theme.t("live_theme_glass_style_frosted")
                            }
                        }
                        .padding(14)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .sirajCardSurface(cornerRadius: 22)

                // Palettes
                SirajSettingsSection(title: theme.t("appearance_palette_title"), icon: "paintpalette.fill") {
                    LazyVGrid(columns: paletteCols, spacing: 10) {
                        ForEach(SirajPalettes.all) { palette in
                            paletteTile(palette)
                        }
                    }
                    .padding(14)
                }

                // Live Background scenes
                SirajSettingsSection(title: theme.t("looks_background_title"), icon: "sparkles") {
                    LiveScenePicker(
                        selectedSceneId: appState.settings.isLiveBackgroundEnabled ? appState.settings.liveTheme : nil
                    ) { chosen in
                        appState.updateSettings { snap in
                            if let chosen {
                                snap.isLiveBackgroundEnabled = true
                                snap.liveTheme = chosen
                            } else {
                                snap.isLiveBackgroundEnabled = false
                            }
                        }
                    }
                    .padding(.vertical, 14)
                }

                // Text Size
                SirajSettingsSection(title: theme.t("guide_text_size_title"), icon: "textformat.size") {
                    SirajSegmentedPills(options: OnboardingTextPreset.allCases, selection: textPresetBinding) { preset in
                        switch preset {
                        case .standard: return theme.t("guide_text_size_default")
                        case .large: return theme.t("guide_text_size_large")
                        case .largest: return theme.t("guide_text_size_largest")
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

    private var livePreviewCard: some View {
        let activeIcon = SirajAppIconCatalog.definition(for: appState.settings.selectedAppIcon)
        let activeScene = LiveThemeCatalog.definition(for: appState.settings.liveTheme)
        let heroShape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let sceneColors = LiveSceneDrawColors.resolve(
            scheme: theme.scheme,
            isTimeSyncEnabled: appState.settings.isWeatherBackgroundEnabled
        )

        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                SirajAppIconBadge(icon: activeIcon, size: 36, cornerRadius: 10)
                VStack(alignment: .leading, spacing: 1) {
                    Text(theme.t("app_name"))
                        .font(theme.scaledFont(size: 14.5, weight: .bold))
                        .foregroundStyle(theme.onSurface)
                    Text(theme.t("appearance_preview_badge"))
                        .font(theme.scaledFont(size: 11.5, weight: .semibold))
                        .foregroundStyle(theme.primary)
                }
                Spacer()
                if appState.settings.isGlassUi {
                    Text(theme.t("appearance_glass_badge"))
                        .font(theme.scaledFont(size: 10.5, weight: .bold))
                        .foregroundStyle(theme.primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(theme.primary.opacity(0.15)))
                }
            }

            Text(theme.t("appearance_preview_ayah"))
                .font(theme.scaledFont(size: 13.5, weight: .medium))
                .foregroundStyle(theme.onSurface)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background {
                    if appState.settings.isGlassUi {
                        innerShape.fill(.ultraThinMaterial)
                            .overlay(innerShape.fill(theme.surface.opacity(theme.isDark ? 0.22 : 0.42)))
                    } else {
                        innerShape.fill(theme.surfaceContainerHigh.opacity(0.92))
                    }
                }
        }
        .padding(14)
        .background {
            ZStack {
                LinearGradient(
                    colors: [
                        theme.primaryContainer.opacity(theme.isDark ? 0.45 : 0.72),
                        theme.surface
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                if appState.settings.isLiveBackgroundEnabled {
                    LiveSceneArtwork(
                        themeId: activeScene.id,
                        intensity: appState.settings.liveBackgroundIntensity,
                        isTimeSyncEnabled: appState.settings.isWeatherBackgroundEnabled,
                        animate: !backdropPaused,
                        fps: 24.0
                    )
                    LinearGradient(
                        colors: [
                            sceneColors.veil.color(alpha: theme.isDark ? 0.30 : 0.22),
                            sceneColors.veil.color(alpha: theme.isDark ? 0.36 : 0.26)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .clipShape(heroShape)
        .overlay(
            heroShape.strokeBorder(
                appState.settings.isGlassUi
                    ? Color.white.opacity(theme.isDark ? 0.22 : 0.58)
                    : theme.outlineVariant.opacity(0.55),
                lineWidth: 0.9
            )
        )
    }

    private func paletteTile(_ palette: PaletteDefinition) -> some View {
        let selected = SirajPalettes.canonicalId(appState.settings.themePalette) == palette.id
        let spec = SirajColorSchemeSpec.resolve(palette: palette.id, isDark: theme.isDark, isBlack: theme.isBlack)
        let primaryCol = Color(argb: spec.primary)
        let secondaryCol = Color(argb: spec.secondary)
        let onPrimaryCol = Color(argb: spec.onPrimary)
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)

        return Button {
            if appState.settings.isHapticEnabled {
                UISelectionFeedbackGenerator().selectionChanged()
            }
            appState.updateSettings { $0.themePalette = palette.id }
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(primaryCol)
                        .frame(width: 30, height: 30)
                        .overlay(alignment: .bottomTrailing) {
                            Circle().fill(secondaryCol).frame(width: 12, height: 12)
                        }
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(onPrimaryCol)
                    }
                }
                Text(theme.t(AppearanceSettingsView.paletteTitleKey(palette.id)))
                    .font(theme.scaledFont(size: 13, weight: selected ? .bold : .medium))
                    .foregroundStyle(selected ? theme.onSurface : theme.onSurfaceVariant)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                shape.fill(
                    selected
                        ? primaryCol.opacity(theme.isGlass ? 0.18 : 0.12)
                        : (theme.isGlass ? theme.surface.opacity(theme.isDark ? 0.20 : 0.45) : theme.surface)
                )
            )
            .overlay(
                shape.strokeBorder(selected ? primaryCol : theme.outlineVariant.opacity(0.4), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.97))
    }
}

// MARK: - Step 2: Location & Calculation

private enum OnboardingLocationMode: String, CaseIterable, Identifiable {
    case auto
    case manual
    var id: String { rawValue }
}

struct OnboardingLocationStep: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState
    let locationService: LocationService
    @Binding var cityQuery: String

    @State private var mode: OnboardingLocationMode = .auto
    @State private var showMoreCalc = false

    var body: some View {
        let activeMethod = CalculationMethods.byId(appState.settings.calculationMethod)
        let isHanafi = appState.settings.madhab.lowercased() == "hanafi"

        ScrollView {
            VStack(spacing: 16) {
                OnboardingStepHeader(
                    icon: "location.fill",
                    title: theme.t("onb_easy_loc_title"),
                    subtitle: theme.t("onb_easy_loc_desc")
                )

                OnboardingDecisionLabel(text: theme.t("onb_easy_loc_mode_heading"))

                SirajSegmentedPills(options: OnboardingLocationMode.allCases, selection: $mode) { item in
                    switch item {
                    case .auto: return theme.t("settings_automatic_gps")
                    case .manual: return theme.t("settings_manual_override")
                    }
                }

                if let loc = appState.settings.cachedLocation {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(theme.primary.opacity(0.14))
                                .frame(width: 40, height: 40)
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(theme.primary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc.displayName(language: theme.language) ?? loc.timeZoneId)
                                .font(theme.scaledFont(size: 16, weight: .bold))
                                .foregroundStyle(theme.onSurface)
                            Text(activeMethod?.name(language: theme.language) ?? appState.settings.calculationMethod)
                                .font(theme.scaledFont(size: 12))
                                .foregroundStyle(theme.primary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .sirajCardSurface(cornerRadius: 20, isElevated: true)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(theme.primary.opacity(0.45), lineWidth: 1.4)
                    )
                }

                if mode == .auto {
                    VStack(spacing: 14) {
                        Text(theme.t("onb_easy_loc_why"))
                            .font(theme.scaledFont(size: 13.5))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)

                        Button {
                            Task {
                                if let place = await locationService.requestCurrentPlace() {
                                    select(place: place, manual: false)
                                } else if locationService.isPermissionDenied {
                                    mode = .manual
                                }
                            }
                        } label: {
                            HStack(spacing: 9) {
                                if locationService.isLocating {
                                    ProgressView().tint(theme.onPrimary)
                                } else {
                                    Image(systemName: "location.fill")
                                }
                                Text(theme.t("onb_easy_loc_allow"))
                                    .font(theme.scaledFont(size: 15, weight: .bold))
                            }
                            .foregroundStyle(theme.onPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(theme.primary))
                        }
                        .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                        .disabled(locationService.isLocating)
                    }
                    .padding(16)
                    .sirajCardSurface(cornerRadius: 22)
                }

                if let errKey = locationService.errorKey {
                    HStack(spacing: 10) {
                        Image(systemName: "location.slash.fill")
                            .foregroundStyle(.orange)
                        Text(theme.t(errKey))
                            .font(theme.scaledFont(size: 13))
                            .foregroundStyle(theme.onSurface)
                        Spacer()
                        if locationService.isPermissionDenied {
                            Button(theme.t("open_settings")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(theme.scaledFont(size: 13, weight: .bold))
                            .foregroundStyle(theme.primary)
                        }
                    }
                    .padding(14)
                    .sirajCardSurface(cornerRadius: 16)
                }

                if mode == .manual {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(theme.primary)
                        TextField(theme.t("settings_search_city_hint"), text: $cityQuery)
                            .font(theme.scaledFont(size: 14.5))
                            .foregroundStyle(theme.onSurface)
                        if !cityQuery.isEmpty {
                            Button { cityQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(theme.outline)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .sirajCardSurface(cornerRadius: 16)

                    let matches = Cities.search(cityQuery, limit: 12)
                    LazyVStack(spacing: 8) {
                        ForEach(matches) { city in
                            let selected = appState.settings.cachedLocation?.cityName == city.name
                            Button {
                                if appState.settings.isHapticEnabled {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                                select(place: Place.fromCity(city), manual: true)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(city.displayName(language: theme.language))
                                            .font(theme.scaledFont(size: 15, weight: .semibold))
                                            .foregroundStyle(selected ? theme.primary : theme.onSurface)
                                        Text(city.displayCountry(language: theme.language))
                                            .font(theme.scaledFont(size: 12))
                                            .foregroundStyle(theme.onSurfaceVariant)
                                    }
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(theme.primary)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .sirajCardSurface(cornerRadius: 16)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(selected ? theme.primary : Color.clear, lineWidth: selected ? 1.6 : 0)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Expandable Calculation Method + Asr Madhab
                VStack(spacing: 0) {
                    Button {
                        withAnimation(theme.motionEnabled ? .spring(response: 0.34, dampingFraction: 0.84) : nil) {
                            showMoreCalc.toggle()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "clock.badge.checkmark.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(theme.primary)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(theme.primary.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(theme.t("onboarding_calc_authority"))
                                    .font(theme.scaledFont(size: 14, weight: .bold))
                                    .foregroundStyle(theme.onSurface)
                                Text("\(activeMethod?.name(language: theme.language) ?? appState.settings.calculationMethod) · \(theme.t(isHanafi ? "madhab_hanafi_short" : "madhab_shafi_short"))")
                                    .font(theme.scaledFont(size: 12))
                                    .foregroundStyle(theme.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: showMoreCalc ? "chevron.up" : "chevron.down")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(theme.primary)
                        }
                        .padding(14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if showMoreCalc {
                        Divider().padding(.leading, 16)
                        VStack(alignment: .leading, spacing: 12) {
                            Text(theme.t("onb_easy_calc_hint_local"))
                                .font(theme.scaledFont(size: 12.5))
                                .foregroundStyle(theme.onSurfaceVariant)

                            Text(theme.t("settings_calc_madhab_title"))
                                .font(theme.scaledFont(size: 13, weight: .bold))
                                .foregroundStyle(theme.onSurface)

                            HStack(spacing: 8) {
                                madhabButton(id: "Shafi", title: theme.t("madhab_shafi_short"), selected: !isHanafi)
                                madhabButton(id: "Hanafi", title: theme.t("madhab_hanafi_short"), selected: isHanafi)
                            }

                            VStack(spacing: 6) {
                                ForEach(CalculationMethods.all) { method in
                                    let sel = appState.settings.calculationMethod == method.id
                                    Button {
                                        appState.updateSettings { $0.calculationMethod = method.id }
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(method.name(language: theme.language))
                                                    .font(theme.scaledFont(size: 13.5, weight: sel ? .bold : .medium))
                                                    .foregroundStyle(sel ? theme.primary : theme.onSurface)
                                                Text(method.whereUsed(language: theme.language))
                                                    .font(theme.scaledFont(size: 11.5))
                                                    .foregroundStyle(theme.onSurfaceVariant)
                                            }
                                            Spacer()
                                            Image(systemName: sel ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(sel ? theme.primary : theme.outline)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(sel ? theme.primary.opacity(0.11) : theme.surfaceVariant.opacity(0.35))
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .sirajCardSurface(cornerRadius: 20)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            mode = appState.settings.isManualLocation ? .manual : .auto
        }
    }

    private func madhabButton(id: String, title: String, selected: Bool) -> some View {
        Button {
            appState.updateSettings { $0.madhab = id }
        } label: {
            Text(title)
                .font(theme.scaledFont(size: 13, weight: selected ? .bold : .medium))
                .foregroundStyle(selected ? theme.onPrimary : theme.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Capsule().fill(selected ? theme.primary : theme.surfaceVariant.opacity(0.65)))
        }
        .buttonStyle(.plain)
    }

    private func select(place: Place, manual: Bool) {
        let country = place.resolvedCountryCode
        appState.updateSettings {
            $0.cachedLocation = place
            $0.isManualLocation = manual
            $0.calculationMethod = CalculationMethods.recommended(forCountryCode: country)
            $0.madhab = CalculationMethods.recommendedMadhab(forCountryCode: country)
        }
    }
}

// MARK: - Step 3: Prayer Alerts & Adhan Caller

private enum OnboardingAlertMode: String, CaseIterable, Identifiable {
    case azan
    case notification
    case silent
    var id: String { rawValue }
}

struct OnboardingAlertsStep: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState
    let audioEngine: AdhanAudioEngine
    let scheduler: AdhanNotificationScheduler

    private var isAuthorized: Bool {
        scheduler.authStatus == .authorized || scheduler.authStatus == .provisional || scheduler.authStatus == .ephemeral
    }

    private let fivePrayers: [PrayerType] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    var body: some View {
        let modeBinding = Binding<OnboardingAlertMode>(
            get: { OnboardingAlertMode(rawValue: appState.settings.azanReminderType.lowercased()) ?? .azan },
            set: { val in appState.updateSettings { $0.azanReminderType = val.rawValue } }
        )
        let selectedVoiceId = AdhanVoiceResolver.findVoice(appState.settings.azanSound).id
        let mosqueVoices = AdhanCatalog.groups.filter(\.isMosque).flatMap { g in AdhanCatalog.voices.filter { $0.group == g.key } }
        let muezzinVoices = AdhanCatalog.groups.filter { !$0.isMosque }.flatMap { g in AdhanCatalog.voices.filter { $0.group == g.key } }

        ScrollView {
            VStack(spacing: 16) {
                OnboardingStepHeader(
                    icon: "bell.badge.fill",
                    title: theme.t("onboarding_alerts_title"),
                    subtitle: theme.t("onb_easy_alerts_desc")
                )

                // Master notification permission card
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill((isAuthorized ? theme.primary : theme.gold).opacity(0.15))
                                .frame(width: 40, height: 40)
                            Image(systemName: isAuthorized ? "bell.badge.fill" : "bell.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(isAuthorized ? theme.primary : theme.gold)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(theme.t("onboarding_alerts_master"))
                                .font(theme.scaledFont(size: 15, weight: .bold))
                                .foregroundStyle(theme.onSurface)
                            Text(theme.t(isAuthorized ? "onboarding_summary_alerts_all" : "onb_easy_alerts_why"))
                                .font(theme.scaledFont(size: 12))
                                .foregroundStyle(isAuthorized ? theme.primary : theme.onSurfaceVariant)
                        }
                        Spacer()
                        if isAuthorized {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 22))
                                .foregroundStyle(theme.primary)
                        }
                    }

                    if !isAuthorized {
                        Button {
                            if scheduler.authStatus == .denied {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            } else {
                                Task { _ = await scheduler.requestAuthorization() }
                            }
                        } label: {
                            Text(theme.t(scheduler.authStatus == .denied ? "open_settings" : "onboarding_alerts_master"))
                                .font(theme.scaledFont(size: 14.5, weight: .bold))
                                .foregroundStyle(theme.onPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Capsule().fill(theme.primary))
                        }
                        .buttonStyle(ScalePressButtonStyle(scale: 0.98))
                    }
                }
                .padding(14)
                .sirajCardSurface(cornerRadius: 22, isElevated: isAuthorized)

                // Which prayers
                SirajSettingsSection(title: theme.t("prayer_reminders_header"), icon: "clock.fill") {
                    HStack(spacing: 6) {
                        ForEach(fivePrayers) { prayer in
                            let key = prayer.lowercaseKey
                            let on = appState.settings.prayerReminders[key] ?? true
                            Button {
                                if appState.settings.isHapticEnabled {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                }
                                appState.updateSettings { $0.prayerReminders[key] = !on }
                            } label: {
                                VStack(spacing: 5) {
                                    Image(prayer.iconAssetName)
                                        .renderingMode(.template)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 18, height: 18)
                                    Text(theme.t(prayer.stringKey))
                                        .font(theme.scaledFont(size: 11, weight: on ? .bold : .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                }
                                .foregroundStyle(on ? theme.onPrimary : theme.onSurfaceVariant)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(on ? theme.primary : theme.surfaceVariant.opacity(0.5))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                }

                // Alert sound type
                SirajSettingsSection(title: theme.t("onb_easy_alerts_sound_heading"), icon: "speaker.wave.2.fill") {
                    VStack(spacing: 12) {
                        SirajSegmentedPills(options: OnboardingAlertMode.allCases, selection: modeBinding) { mode in
                            switch mode {
                            case .azan: return theme.t("reminders_mode_full_azan")
                            case .notification: return theme.t("reminders_mode_tone_only")
                            case .silent: return theme.t("reminders_mode_silent")
                            }
                        }

                        if appState.settings.azanReminderType.lowercased() == "azan" {
                            Divider()
                            SirajSettingsToggleRow(
                                icon: "sun.horizon.fill",
                                title: theme.t("fajr_adhan_title"),
                                subtitle: theme.t("fajr_adhan_body"),
                                isOn: Binding(
                                    get: { appState.settings.fajrAdhanEnabled },
                                    set: { v in appState.updateSettings { $0.fajrAdhanEnabled = v } }
                                )
                            )
                            .padding(.horizontal, -14)
                        }
                    }
                    .padding(14)
                }

                if appState.settings.azanReminderType.lowercased() == "azan" {
                    voiceGroupSection(title: theme.t("adhan_voices_mosques"), voices: mosqueVoices, selectedId: selectedVoiceId)
                    voiceGroupSection(title: theme.t("adhan_voices_muezzins"), voices: muezzinVoices, selectedId: selectedVoiceId)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .task {
            await scheduler.refreshStatus()
        }
    }

    private func voiceGroupSection(title: String, voices: [AdhanVoice], selectedId: String) -> some View {
        SirajSettingsSection(title: title, icon: "music.mic") {
            ForEach(Array(voices.enumerated()), id: \.element.id) { idx, voice in
                let selected = voice.id == selectedId
                let playing = audioEngine.playingVoiceId == voice.id && !audioEngine.isPlayingFullAdhan
                let downloading = audioEngine.downloadingVoiceIds.contains(voice.id)
                let downloaded = audioEngine.isDownloaded(voice)

                HStack(spacing: 12) {
                    Button {
                        if appState.settings.isHapticEnabled {
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                        appState.updateSettings { $0.azanSound = voice.id }
                        if !downloaded {
                            Task { await audioEngine.downloadVoice(voice) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            ZStack(alignment: .bottomTrailing) {
                                AdhanVoiceAvatar(voice: voice, size: 44, isSelected: selected)
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 16))
                                        .foregroundStyle(theme.primary)
                                        .background(Circle().fill(theme.surface))
                                        .offset(x: 4, y: 4)
                                }
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(voice.localizedTitle(language: theme.language))
                                    .font(theme.scaledFont(size: 14, weight: selected ? .bold : .semibold))
                                    .foregroundStyle(selected ? theme.primary : theme.onSurface)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                if let variant = voice.localizedVariant(language: theme.language), !variant.isEmpty {
                                    Text(variant)
                                        .font(theme.scaledFont(size: 11.5))
                                        .foregroundStyle(theme.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 4)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if downloading {
                        ProgressView().frame(width: 34, height: 34)
                    } else {
                        Button {
                            audioEngine.playPreview(voiceId: voice.id, volume: appState.settings.adhanVolume)
                        } label: {
                            Image(systemName: playing ? "stop.circle.fill" : "play.circle.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(playing ? theme.gold : theme.primary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)

                if idx < voices.count - 1 {
                    Divider().padding(.leading, 70)
                }
            }
        }
    }
}
