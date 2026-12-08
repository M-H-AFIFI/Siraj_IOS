import SwiftUI
import SirajCore

enum SirajTab: Int, CaseIterable, Identifiable, Sendable {
    case prayer = 0
    case quran = 1
    case qibla = 2
    case azkar = 3
    case settings = 4

    var id: Int { rawValue }

    var titleKey: String {
        switch self {
        case .prayer: return "nav_prayer"
        case .quran: return "nav_quran"
        case .qibla: return "nav_qibla"
        case .azkar: return "nav_azkar"
        case .settings: return "nav_settings"
        }
    }

    var outlineAssetName: String? {
        switch self {
        case .prayer: return "ic_nav_prayer"
        case .quran: return "ic_nav_quran"
        case .qibla: return "ic_nav_qibla"
        case .azkar: return "ic_nav_azkar"
        case .settings: return nil
        }
    }

    var filledAssetName: String? {
        switch self {
        case .prayer: return "ic_nav_prayer_filled"
        case .quran: return "ic_nav_quran_filled"
        case .qibla: return "ic_nav_qibla_filled"
        case .azkar: return "ic_nav_azkar_filled"
        case .settings: return nil
        }
    }
}

struct FloatingTabBar: View {
    @Environment(\.sirajTheme) private var theme
    @Binding var selectedTab: SirajTab
    var isCollapsed: Bool = false
    @Namespace private var pillNamespace

    var body: some View {
        let collapsed = theme.settings.isNavAlwaysCompact || (theme.settings.isNavShrinkEnabled && isCollapsed)
        let isRoundedStyle = theme.settings.navBarStyle == .rounded
        let dockHeight: CGFloat = collapsed ? 52 : 66
        let horizontalInset: CGFloat = collapsed ? 44 : 12
        let cornerRadius: CGFloat = isRoundedStyle ? (collapsed ? 18 : 22) : dockHeight / 2
        let pillHeight: CGFloat = collapsed ? 36 : 32
        let pillCorner: CGFloat = isRoundedStyle ? (collapsed ? 11 : 12) : pillHeight / 2
        let dockShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let pillShape = RoundedRectangle(cornerRadius: pillCorner, style: .continuous)

        let selectedColor = theme.primary
        let idleColor = theme.onSurfaceVariant.opacity(theme.isDark ? 0.85 : 0.78)
        let pillFillColor = theme.isGlass
            ? theme.primary.opacity(theme.isDark ? 0.28 : 0.18)
            : (theme.isDark ? theme.primary.opacity(0.20) : theme.primary.opacity(0.12))

        HStack(spacing: 0) {
            ForEach(SirajTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    if theme.settings.isHapticEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    guard selectedTab != tab else { return }
                    selectedTab = tab
                } label: {
                    VStack(spacing: collapsed ? 0 : 2) {
                        ZStack {
                            if isSelected {
                                activePill(
                                    shape: pillShape,
                                    fill: pillFillColor,
                                    accent: selectedColor
                                )
                                .matchedGeometryEffect(id: "active_tab_pill", in: pillNamespace)
                            }
                            tabIcon(for: tab, selected: isSelected)
                                .frame(width: 23, height: 23)
                                .foregroundStyle(isSelected ? selectedColor : idleColor)
                        }
                        .frame(maxWidth: collapsed ? 44 : 58)
                        .frame(height: pillHeight)
                        .padding(.horizontal, 3)

                        if !collapsed {
                            Text(theme.t(tab.titleKey))
                                .font(.system(size: min(11 * theme.textScale, 13.0), weight: isSelected ? .bold : .medium))
                                .foregroundStyle(isSelected ? selectedColor : idleColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab_\(tab.titleKey)")
            }
        }
        .padding(.horizontal, isRoundedStyle ? 6 : 4)
        .frame(height: dockHeight)
        .background {
            if theme.isGlass {
                let spec = SirajGlassSpec.resolve(theme: theme)
                ZStack {
                    if spec.usesMaterial {
                        dockShape.fill(theme.glassFinish == .frosted ? .regularMaterial : .ultraThinMaterial)
                    }
                    dockShape.fill(spec.elevatedTint)
                    dockShape.fill(
                        LinearGradient(
                            colors: [spec.innerSheen, .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
            } else {
                let baseDock = theme.isBlack ? Color(argbHex: 0xFF101014) : theme.surfaceContainerHigh
                dockShape.fill(theme.isLiveBackground ? baseDock.opacity(theme.isDark ? 0.92 : 0.95) : baseDock)
            }
        }
        .overlay {
            dockShape.strokeBorder(
                LinearGradient(
                    colors: theme.isGlass
                        ? [Color.white.opacity(theme.isDark ? 0.36 : 0.82), theme.primary.opacity(0.28)]
                        : [theme.gold.opacity(theme.isDark ? 0.36 : 0.42), theme.outlineVariant.opacity(0.55)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
        }
        .shadow(color: Color.black.opacity(theme.isDark ? 0.44 : 0.14), radius: 14, x: 0, y: 6)
        .padding(.horizontal, horizontalInset)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            if !theme.isLiveBackground && !theme.isGlass {
                Color.clear
                    .frame(height: dockHeight + 30)
                    .background(
                        LinearGradient(
                            stops: [
                                .init(color: theme.background.opacity(0.0), location: 0.0),
                                .init(color: theme.background.opacity(0.75), location: 0.45),
                                .init(color: theme.background.opacity(0.96), location: 0.85),
                                .init(color: theme.background.opacity(0.98), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        ignoresSafeAreaEdges: .bottom
                    )
                    .allowsHitTesting(false)
            }
        }
        .animation(theme.motionEnabled ? .spring(response: 0.28, dampingFraction: 0.84) : nil, value: collapsed)
        .animation(theme.motionEnabled ? .spring(response: 0.26, dampingFraction: 0.82) : nil, value: selectedTab)
    }

    @ViewBuilder
    private func activePill(shape: RoundedRectangle, fill: Color, accent: Color) -> some View {
        if theme.isGlass {
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0.28), location: 0.0),
                            .init(color: fill, location: 0.45),
                            .init(color: accent.opacity(0.24), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(0.56), location: 0.0),
                                .init(color: Color.white.opacity(0.14), location: 0.52),
                                .init(color: accent.opacity(0.36), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1.05
                    )
                }
        } else {
            shape
                .fill(fill)
                .overlay {
                    shape.strokeBorder(accent.opacity(0.20), lineWidth: 1.0)
                }
        }
    }

    @ViewBuilder
    private func tabIcon(for tab: SirajTab, selected: Bool) -> some View {
        if let name = selected ? tab.filledAssetName : tab.outlineAssetName {
            Image(name)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: selected ? "gearshape.fill" : "gearshape")
                .font(.system(size: 20, weight: selected ? .semibold : .regular))
        }
    }
}

private struct ScrollCollapseMetrics: Equatable {
    let scrolledY: CGFloat
    let maxScrollY: CGFloat
}

struct ScrollCollapseTracker: ViewModifier {
    @Environment(\.sirajTabActive) private var isTabActive
    let enabled: Bool
    let onCollapseChange: (Bool) -> Void
    @State private var anchorY: CGFloat?
    @State private var localCollapsed = false

    private func emit(_ collapsed: Bool) {
        guard localCollapsed != collapsed else { return }
        localCollapsed = collapsed
        onCollapseChange(collapsed)
    }

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: ScrollCollapseMetrics.self) { geo in
                    let scrolled = geo.contentOffset.y + geo.contentInsets.top
                    let maxScroll = max(0, geo.contentSize.height - geo.containerSize.height + geo.contentInsets.top + geo.contentInsets.bottom)
                    return ScrollCollapseMetrics(
                        scrolledY: (scrolled / 4).rounded() * 4,
                        maxScrollY: maxScroll
                    )
                } action: { _, metrics in
                    guard isTabActive else { return }
                    guard enabled else {
                        emit(false)
                        anchorY = metrics.scrolledY
                        return
                    }
                    let y = metrics.scrolledY
                    if y <= 10 {
                        anchorY = y
                        emit(false)
                        return
                    }
                    // Ignore bottom rubber-band overscroll so bouncing at the foot never expands the dock.
                    if metrics.maxScrollY > 24 && y >= metrics.maxScrollY - 12 {
                        anchorY = y
                        return
                    }
                    guard let anchor = anchorY else {
                        anchorY = y
                        return
                    }
                    let delta = y - anchor
                    if delta > 24 {
                        anchorY = y
                        emit(true)
                    } else if delta < -20 {
                        anchorY = y
                        emit(false)
                    }
                }
                .onChange(of: isTabActive) { _, active in
                    if active {
                        localCollapsed = false
                        anchorY = nil
                    }
                }
        } else {
            content
        }
    }
}

extension View {
    func scrollCollapseTracker(enabled: Bool, onCollapseChange: @escaping (Bool) -> Void) -> some View {
        modifier(ScrollCollapseTracker(enabled: enabled, onCollapseChange: onCollapseChange))
    }

    func scrollCollapseTracker(enabled: Bool, isCollapsed: Binding<Bool>) -> some View {
        modifier(ScrollCollapseTracker(enabled: enabled) { collapsed in
            if isCollapsed.wrappedValue != collapsed {
                isCollapsed.wrappedValue = collapsed
            }
        })
    }
}
