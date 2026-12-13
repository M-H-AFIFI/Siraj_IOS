import SwiftUI
import SirajCore

struct SirajGlassSpec {
    let cardTint: Color
    let cardOpticalTint: Color
    let elevatedTint: Color
    let pillTint: Color
    let topRim: Color
    let midRim: Color
    let bottomRim: Color
    let innerSheen: Color
    let ambientPrimary: Color
    let ambientSecondary: Color
    let dropShadow: Color
    let usesMaterial: Bool

    static func resolve(theme: SirajResolvedTheme) -> SirajGlassSpec {
        let finish = theme.glassFinish
        let isDark = theme.isDark
        let isBlack = theme.isBlack
        let allowBlur = !theme.reduceGlassEffects

        func pick(_ clear: Double, _ satin: Double, _ frosted: Double) -> Double {
            switch finish {
            case .clear: return clear
            case .satin: return satin
            case .frosted: return frosted
            }
        }

        if isBlack {
            return SirajGlassSpec(
                cardTint: Color.white.opacity(pick(0.055, 0.08, 0.115)),
                cardOpticalTint: Color(argbHex: 0xFF10131C).opacity(pick(0.56, 0.72, 0.84)),
                elevatedTint: Color(argbHex: 0xFF131722).opacity(pick(0.52, 0.68, 0.82)),
                pillTint: Color(argbHex: 0xFF171C28).opacity(pick(0.50, 0.66, 0.80)),
                topRim: Color.white.opacity(pick(0.46, 0.34, 0.24)),
                midRim: Color.white.opacity(pick(0.10, 0.08, 0.06)),
                bottomRim: theme.primary.opacity(pick(0.30, 0.22, 0.14)),
                innerSheen: Color.white.opacity(pick(0.14, 0.09, 0.055)),
                ambientPrimary: theme.primary.opacity(0.18),
                ambientSecondary: theme.gold.opacity(0.11),
                dropShadow: Color.black.opacity(0.46),
                usesMaterial: allowBlur
            )
        } else if isDark {
            return SirajGlassSpec(
                cardTint: Color.white.opacity(pick(0.065, 0.095, 0.135)),
                cardOpticalTint: theme.surface.opacity(pick(0.54, 0.68, 0.82)),
                elevatedTint: theme.surface.opacity(pick(0.46, 0.64, 0.78)),
                pillTint: theme.surfaceVariant.opacity(pick(0.48, 0.64, 0.78)),
                topRim: Color.white.opacity(pick(0.42, 0.30, 0.20)),
                midRim: Color.white.opacity(pick(0.09, 0.07, 0.05)),
                bottomRim: theme.primary.opacity(pick(0.28, 0.20, 0.13)),
                innerSheen: Color.white.opacity(pick(0.13, 0.085, 0.05)),
                ambientPrimary: theme.primary.opacity(0.24),
                ambientSecondary: theme.secondary.opacity(0.16),
                dropShadow: Color.black.opacity(0.34),
                usesMaterial: allowBlur
            )
        } else {
            return SirajGlassSpec(
                cardTint: Color.white.opacity(pick(0.40, 0.56, 0.72)),
                cardOpticalTint: Color.white.opacity(pick(0.62, 0.76, 0.88)),
                elevatedTint: Color.white.opacity(pick(0.48, 0.66, 0.82)),
                pillTint: Color.white.opacity(pick(0.52, 0.68, 0.82)),
                topRim: Color.white.opacity(pick(0.95, 0.84, 0.72)),
                midRim: Color.white.opacity(pick(0.32, 0.24, 0.18)),
                bottomRim: theme.primary.opacity(pick(0.22, 0.16, 0.11)),
                innerSheen: Color.white.opacity(pick(0.48, 0.34, 0.20)),
                ambientPrimary: theme.primary.opacity(0.20),
                ambientSecondary: theme.gold.opacity(0.14),
                dropShadow: Color.black.opacity(0.08),
                usesMaterial: allowBlur
            )
        }
    }

    var specularRimGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: topRim, location: 0.0),
                .init(color: midRim, location: 0.42),
                .init(color: midRim.opacity(0.5), location: 0.74),
                .init(color: bottomRim, location: 1.0)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    static func nativeGlass(
        theme: SirajResolvedTheme,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> Glass {
        let base: Glass
        switch theme.glassFinish {
        case .clear:
            if let tint {
                base = .clear.tint(tint)
            } else if theme.isBlack {
                base = .clear.tint(Color(argbHex: 0xFF0E121B).opacity(0.24))
            } else {
                base = .clear
            }
        case .satin:
            if let tint {
                base = .regular.tint(tint)
            } else if theme.isBlack {
                base = .regular.tint(Color(argbHex: 0xFF101520).opacity(0.20))
            } else {
                base = .regular
            }
        case .frosted:
            if let tint {
                base = .regular.tint(tint)
            } else {
                let frostedTint: Color = theme.isBlack
                    ? Color(argbHex: 0xFF141824).opacity(0.54)
                    : (theme.isDark ? theme.surface.opacity(0.46) : Color.white.opacity(0.56))
                base = .regular.tint(frostedTint)
            }
        }
        return interactive ? base.interactive() : base
    }
    #endif
}

// Batches sibling Liquid Glass controls into a single Metal backdrop pass and enables fluid morphing on iOS 26+.
struct SirajGlassContainer<Content: View>: View {
    @Environment(\.sirajTheme) private var theme
    let spacing: CGFloat
    let alwaysActive: Bool
    let content: Content

    init(spacing: CGFloat = 16, alwaysActive: Bool = false, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.alwaysActive = alwaysActive
        self.content = content()
    }

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), (alwaysActive || theme.isGlass), !theme.reduceGlassEffects {
            GlassEffectContainer(spacing: spacing) {
                content
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// Navigation and floating control chrome: true native Liquid Glass on iOS 26+, lightweight optical fallback on iOS 17-18 or Performance Mode.
struct SirajFloatingGlassModifier<S: InsettableShape>: ViewModifier {
    @Environment(\.sirajTheme) private var theme
    let shape: S
    let tint: Color?
    let interactive: Bool
    let alwaysGlass: Bool
    let fallbackFill: Color?
    let fallbackBorder: Color?

    func body(content: Content) -> some View {
        let glassActive = alwaysGlass || theme.isGlass
        if glassActive {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *), !theme.reduceGlassEffects {
                content
                    .glassEffect(
                        SirajGlassSpec.nativeGlass(theme: theme, tint: tint, interactive: interactive),
                        in: shape
                    )
            } else {
                opticalGlassFallback(content: content)
            }
            #else
            opticalGlassFallback(content: content)
            #endif
        } else {
            let baseFill = fallbackFill ?? (theme.isBlack ? Color(argbHex: 0xFF101014) : theme.surfaceContainerHigh)
            let resolvedFill = theme.isLiveBackground ? baseFill.opacity(theme.isDark ? 0.92 : 0.95) : baseFill
            content
                .background(shape.fill(resolvedFill))
                .overlay {
                    if let fallbackBorder {
                        shape.strokeBorder(fallbackBorder, lineWidth: 0.75)
                    } else {
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [theme.gold.opacity(theme.isDark ? 0.34 : 0.40), theme.outlineVariant.opacity(0.52)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.75
                        )
                    }
                }
                .shadow(color: Color.black.opacity(theme.isDark ? 0.38 : 0.12), radius: 12, x: 0, y: 5)
        }
    }

    @ViewBuilder
    private func opticalGlassFallback(content: Content) -> some View {
        let spec = SirajGlassSpec.resolve(theme: theme)
        let fillTint = tint ?? (spec.usesMaterial ? spec.elevatedTint : spec.cardOpticalTint)
        content
            .background {
                ZStack {
                    if spec.usesMaterial {
                        shape.fill(theme.glassFinish == .frosted ? .regularMaterial : .ultraThinMaterial)
                    }
                    shape.fill(fillTint)
                    shape.fill(
                        LinearGradient(
                            stops: [
                                .init(color: spec.innerSheen, location: 0.0),
                                .init(color: .clear, location: 0.46)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
            .overlay {
                shape.strokeBorder(spec.specularRimGradient, lineWidth: 0.85)
            }
            .shadow(
                color: spec.dropShadow,
                radius: spec.usesMaterial ? 14 : 8,
                x: 0,
                y: spec.usesMaterial ? 6 : 3
            )
    }
}

struct SirajGlassEffectIDModifier<ID: Hashable & Sendable>: ViewModifier {
    @Environment(\.sirajTheme) private var theme
    let id: ID
    let namespace: Namespace.ID?
    let alwaysActive: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), let namespace, (alwaysActive || theme.isGlass), !theme.reduceGlassEffects {
            content.glassEffectID(id, in: namespace)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// Content cards follow Apple's layer separation: dense scrolling rows avoid live backdrop blur passes so A13-A15 GPUs stay locked at 60/120fps.
struct SirajCardSurfaceModifier: ViewModifier {
    @Environment(\.sirajTheme) private var theme
    let cornerRadius: CGFloat
    let isElevated: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if theme.isGlass {
            let spec = SirajGlassSpec.resolve(theme: theme)
            let useLiveBlur = isElevated && spec.usesMaterial
            content
                .background {
                    ZStack {
                        if useLiveBlur {
                            shape.fill(theme.glassFinish == .frosted ? .regularMaterial : .ultraThinMaterial)
                            shape.fill(spec.elevatedTint)
                        } else {
                            shape.fill(isElevated ? spec.elevatedTint : spec.cardOpticalTint)
                        }
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: spec.innerSheen, location: 0.0),
                                    .init(color: .clear, location: 0.48)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
                .overlay {
                    shape.strokeBorder(spec.specularRimGradient, lineWidth: isElevated ? 0.85 : 0.72)
                }
                .shadow(
                    color: theme.reduceGlassEffects ? .clear : spec.dropShadow.opacity(isElevated ? 0.92 : 0.40),
                    radius: isElevated ? 12 : 4,
                    x: 0,
                    y: isElevated ? 5 : 2
                )
        } else if theme.isLiveBackground {
            let useLiveBlur = isElevated && !theme.reduceGlassEffects
            let fillAlpha: Double = {
                if useLiveBlur {
                    return theme.isBlack ? 0.70 : (theme.isDark ? 0.74 : 0.80)
                }
                return theme.isBlack ? 0.86 : (theme.isDark ? 0.88 : 0.92)
            }()
            content
                .background {
                    if useLiveBlur {
                        shape.fill(.ultraThinMaterial)
                            .overlay(shape.fill(theme.surface.opacity(fillAlpha)))
                    } else {
                        shape.fill(theme.surface.opacity(fillAlpha))
                    }
                }
                .overlay {
                    shape.strokeBorder(theme.outlineVariant.opacity(0.42), lineWidth: 0.66)
                }
        } else {
            content
                .background(shape.fill(isElevated ? theme.surfaceContainerHigh : theme.surface))
                .overlay {
                    shape.strokeBorder(theme.outlineVariant.opacity(theme.isDark ? 0.38 : 0.48), lineWidth: 0.66)
                }
                .shadow(
                    color: Color.black.opacity(theme.isDark ? 0.24 : 0.05),
                    radius: isElevated ? 12 : 6,
                    x: 0,
                    y: isElevated ? 5 : 2
                )
        }
    }
}

// Unified modal sheet chrome: native iOS 26/27 Liquid Glass when Glass UI is active, themed surface fallback otherwise.
struct SirajSheetSurfaceModifier: ViewModifier {
    @Environment(\.sirajTheme) private var theme

    func body(content: Content) -> some View {
        let styled = content
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(theme.isGlass ? 32 : 28)

        #if compiler(>=6.2)
        if #available(iOS 26.0, *), theme.isGlass && !theme.reduceGlassEffects {
            if theme.isBlack {
                styled.presentationBackground(.ultraThinMaterial)
            } else {
                styled
            }
        } else {
            fallbackBackground(styled)
        }
        #else
        fallbackBackground(styled)
        #endif
    }

    @ViewBuilder
    private func fallbackBackground<V: View>(_ view: V) -> some View {
        if theme.isGlass && !theme.reduceGlassEffects {
            view.presentationBackground(.regularMaterial)
        } else {
            view.presentationBackground(theme.background)
        }
    }
}

private struct SirajBackdropPausedKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct SirajTabActiveKey: EnvironmentKey {
    static let defaultValue: Bool = true
}

extension EnvironmentValues {
    var sirajBackdropPaused: Bool {
        get { self[SirajBackdropPausedKey.self] }
        set { self[SirajBackdropPausedKey.self] = newValue }
    }

    var sirajTabActive: Bool {
        get { self[SirajTabActiveKey.self] }
        set { self[SirajTabActiveKey.self] = newValue }
    }
}

struct SirajScreenBackdropModifier: ViewModifier {
    @Environment(\.sirajBackdropPaused) private var externallyPaused
    let activePrayer: PrayerType?
    @State private var isVisible = true

    func body(content: Content) -> some View {
        ZStack {
            SirajRootBackdrop(
                activePrayer: activePrayer,
                isPaused: externallyPaused || !isVisible
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .allowsHitTesting(false)

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
    }
}

extension View {
    func sirajCardSurface(cornerRadius: CGFloat = 24, isElevated: Bool = false) -> some View {
        modifier(SirajCardSurfaceModifier(cornerRadius: cornerRadius, isElevated: isElevated))
    }

    func sirajFloatingGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = true,
        alwaysGlass: Bool = false,
        fallbackFill: Color? = nil,
        fallbackBorder: Color? = nil
    ) -> some View {
        modifier(
            SirajFloatingGlassModifier(
                shape: shape,
                tint: tint,
                interactive: interactive,
                alwaysGlass: alwaysGlass,
                fallbackFill: fallbackFill,
                fallbackBorder: fallbackBorder
            )
        )
    }

    func sirajGlassEffectID<ID: Hashable & Sendable>(
        _ id: ID,
        in namespace: Namespace.ID?,
        alwaysActive: Bool = false
    ) -> some View {
        modifier(SirajGlassEffectIDModifier(id: id, namespace: namespace, alwaysActive: alwaysActive))
    }

    func sirajScreenBackdrop(activePrayer: PrayerType? = nil) -> some View {
        modifier(SirajScreenBackdropModifier(activePrayer: activePrayer))
    }

    func sirajSheetSurface() -> some View {
        modifier(SirajSheetSurfaceModifier())
    }

    @ViewBuilder
    func sirajScrollEdgeEffects(_ edges: Edge.Set = [.top, .bottom]) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: edges)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

struct SirajRootBackdrop: View {
    @Environment(\.sirajTheme) private var theme
    var activePrayer: PrayerType? = nil
    var isPaused: Bool = false

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()

            if theme.isLiveBackground {
                LiveThemeBackdrop(
                    themeId: theme.settings.liveTheme,
                    intensity: theme.settings.liveBackgroundIntensity,
                    isTimeSyncEnabled: theme.settings.isWeatherBackgroundEnabled,
                    activePrayer: activePrayer,
                    isPaused: isPaused
                )
                .ignoresSafeArea()
            } else if theme.isGlass {
                glassAmbientBackdrop
                    .ignoresSafeArea()
            }
        }
    }

    private var glassAmbientBackdrop: some View {
        let spec = SirajGlassSpec.resolve(theme: theme)
        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RadialGradient(
                    colors: [spec.ambientPrimary, .clear],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: max(w, h) * 0.75
                )
                RadialGradient(
                    colors: [spec.ambientSecondary, .clear],
                    center: .bottomTrailing,
                    startRadius: 20,
                    endRadius: max(w, h) * 0.7
                )
                if theme.settings.isGlassMesh || theme.glassFinish == .frosted {
                    RadialGradient(
                        colors: [theme.primaryContainer.opacity(theme.isDark ? 0.16 : 0.24), .clear],
                        center: UnitPoint(x: 0.75, y: 0.3),
                        startRadius: 10,
                        endRadius: w * 0.65
                    )
                }
            }
        }
        .drawingGroup()
    }
}

// Pre-blurred 96x96 artwork texture scaled to fill full-screen players, avoiding full-resolution Gaussian blur passes.
struct PlayerArtworkAura: View, Equatable {
    let asset: String
    let isDark: Bool
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let scale = max(1.0, max(width, height) / 96.0 * 1.24)
        Image(asset)
            .resizable()
            .scaledToFill()
            .frame(width: 96, height: 96)
            .clipped()
            .saturation(isDark ? 1.55 : 1.35)
            .blur(radius: 14)
            .drawingGroup()
            .scaleEffect(scale)
            .frame(width: width, height: height)
            .clipped()
            .opacity(isDark ? 0.44 : 0.24)
    }
}
