import SwiftUI
import UIKit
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
    @Environment(\.layoutDirection) private var layoutDirection
    @Binding var selectedTab: SirajTab
    var isCollapsed: Bool = false
    var dockNamespace: Namespace.ID? = nil
    var onReselectTab: ((SirajTab) -> Void)? = nil
    @Namespace private var pillNamespace
    @GestureState private var isScrubbingGesture = false
    @State private var scrubbingTab: SirajTab?
    @State private var dockWidth: CGFloat = 0

    var body: some View {
        let collapsed = theme.settings.isNavAlwaysCompact || (theme.settings.isNavShrinkEnabled && isCollapsed)
        let isRoundedStyle = theme.settings.navBarStyle == .rounded
        let dockHeight: CGFloat = collapsed ? 50 : 62
        let horizontalInset: CGFloat = collapsed ? 46 : 16
        let cornerRadius: CGFloat = isRoundedStyle ? (collapsed ? 18 : 24) : dockHeight / 2
        let innerRadius: CGFloat = isRoundedStyle ? (collapsed ? 14 : 20) : (dockHeight - 8) / 2
        let dockShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let lensShape = RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
        let displayedTab = scrubbingTab ?? selectedTab
        let isScrubbing = scrubbingTab != nil

        let selectedColor = theme.primary
        let idleColor = theme.onSurface.opacity(theme.isDark ? 0.68 : 0.62)

        HStack(spacing: 2) {
            ForEach(SirajTab.allCases) { tab in
                let isSelected = displayedTab == tab
                Button {
                    if selectedTab == tab {
                        if theme.settings.isHapticEnabled {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                        }
                        onReselectTab?(tab)
                        return
                    }
                    if theme.settings.isHapticEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    selectedTab = tab
                } label: {
                    // Full-height Apple Liquid Glass lens wraps icon and label together inside the dock.
                    ZStack {
                        if isSelected {
                            activeSelectionLens(shape: lensShape, accent: selectedColor, lifted: isScrubbing)
                                .scaleEffect(isScrubbing ? 1.07 : 1.0)
                                .matchedGeometryEffect(id: "active_tab_pill", in: pillNamespace)
                        }

                        VStack(spacing: collapsed ? 0 : 2.5) {
                            tabIcon(for: tab, selected: isSelected)
                                .frame(width: collapsed ? 22 : 21, height: collapsed ? 22 : 21)
                                .foregroundStyle(isSelected ? selectedColor : idleColor)
                                .scaleEffect(isSelected ? (isScrubbing ? 1.10 : 1.04) : 1.0)

                            if !collapsed {
                                Text(theme.t(tab.titleKey))
                                    .font(.system(size: min(10.5 * theme.textScale, 12.0), weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? selectedColor : idleColor)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                        }
                        .padding(.horizontal, 4)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(lensShape)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab_\(tab.titleKey)")
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(height: dockHeight)
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { dockWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, w in dockWidth = w }
            }
        }
        .sirajFloatingGlass(in: dockShape, interactive: true)
        .sirajGlassEffectID("floating_tab_dock", in: dockNamespace)
        .simultaneousGesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .local)
                .updating($isScrubbingGesture) { _, state, _ in
                    state = true
                }
                .onChanged { value in
                    guard dockWidth > 0 else { return }
                    let tabs = SirajTab.allCases
                    let slotWidth = dockWidth / CGFloat(tabs.count)
                    let physicalIdx = min(tabs.count - 1, max(0, Int(value.location.x / max(1, slotWidth))))
                    let tabIdx = layoutDirection == .rightToLeft ? (tabs.count - 1 - physicalIdx) : physicalIdx
                    let hovered = tabs[tabIdx]
                    if scrubbingTab != hovered {
                        if theme.settings.isHapticEnabled {
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                        scrubbingTab = hovered
                    }
                }
                .onEnded { _ in
                    if let target = scrubbingTab, selectedTab != target {
                        selectedTab = target
                    }
                    scrubbingTab = nil
                }
        )
        .onChange(of: isScrubbingGesture) { _, active in
            if !active && scrubbingTab != nil {
                scrubbingTab = nil
            }
        }
        .padding(.horizontal, horizontalInset)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            if !theme.isLiveBackground && !theme.isGlass {
                Color.clear
                    .frame(height: dockHeight + 28)
                    .background(
                        LinearGradient(
                            stops: [
                                .init(color: theme.background.opacity(0.0), location: 0.0),
                                .init(color: theme.background.opacity(0.72), location: 0.45),
                                .init(color: theme.background.opacity(0.95), location: 0.85),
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
        .animation(theme.motionEnabled ? .spring(response: 0.30, dampingFraction: 0.80) : nil, value: collapsed)
        .animation(theme.motionEnabled ? .spring(response: 0.26, dampingFraction: 0.78) : nil, value: displayedTab)
        .animation(theme.motionEnabled ? .spring(response: 0.22, dampingFraction: 0.76) : nil, value: isScrubbing)
    }

    @ViewBuilder
    private func activeSelectionLens(shape: RoundedRectangle, accent: Color, lifted: Bool) -> some View {
        if theme.isGlass {
            shape
                .fill(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(theme.isDark ? (lifted ? 0.22 : 0.14) : (lifted ? 0.68 : 0.52)), location: 0.0),
                            .init(color: accent.opacity(theme.isDark ? (lifted ? 0.28 : 0.22) : (lifted ? 0.18 : 0.13)), location: 0.60),
                            .init(color: accent.opacity(theme.isDark ? 0.16 : 0.10), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(theme.isDark ? (lifted ? 0.44 : 0.28) : (lifted ? 0.92 : 0.78)), location: 0.0),
                                .init(color: Color.white.opacity(0.06), location: 0.60),
                                .init(color: accent.opacity(lifted ? 0.28 : 0.16), location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: lifted ? 1.0 : 0.66
                    )
                }
                .shadow(color: lifted ? accent.opacity(theme.isDark ? 0.28 : 0.18) : .clear, radius: lifted ? 8 : 0, y: lifted ? 2 : 0)
        } else {
            shape
                .fill(accent.opacity(theme.isDark ? (lifted ? 0.26 : 0.18) : (lifted ? 0.18 : 0.12)))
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
                .font(.system(size: 19, weight: selected ? .semibold : .regular))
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
