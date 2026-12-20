import CoreLocation
import Observation
import SwiftUI
import UIKit
import SirajCore

@MainActor
@Observable
final class QiblaHeadingTracker: NSObject, CLLocationManagerDelegate {
    var azimuth: Double = 0
    var hasValidHeading = false
    var headingUpdateCount: Int = 0
    var accuracy: CompassAccuracy = .unknown
    var compassAvailable: Bool = CLLocationManager.headingAvailable()
    var isRunning = false

    private let manager = CLLocationManager()
    private var isUpdatingLocation = false

    override init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 0.5
        manager.headingOrientation = .portrait
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 250
    }

    func start() {
        compassAvailable = CLLocationManager.headingAvailable()
        guard compassAvailable else { return }
        if !isRunning {
            isRunning = true
            manager.headingOrientation = .portrait
            manager.startUpdatingHeading()
        }
        syncLocationUpdatesForTrueNorth()
    }

    func stop() {
        if isRunning {
            isRunning = false
            manager.stopUpdatingHeading()
        }
        if isUpdatingLocation {
            isUpdatingLocation = false
            manager.stopUpdatingLocation()
        }
    }

    private func syncLocationUpdatesForTrueNorth() {
        guard isRunning else { return }
        let status = manager.authorizationStatus
        let authorized = status == .authorizedWhenInUse || status == .authorizedAlways
        if authorized && !isUpdatingLocation {
            // CoreLocation only populates trueHeading (World Magnetic Model) while location updates are active.
            isUpdatingLocation = true
            manager.startUpdatingLocation()
        } else if !authorized && isUpdatingLocation {
            isUpdatingLocation = false
            manager.stopUpdatingLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.syncLocationUpdatesForTrueNorth()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let headingAcc = newHeading.headingAccuracy
        let trueH = newHeading.trueHeading
        let magH = newHeading.magneticHeading
        Task { @MainActor in
            if headingAcc < 0 {
                // Negative headingAccuracy indicates interference or an uncalibrated magnetometer.
                self.accuracy = .low
                return
            }
            let heading = trueH >= 0 ? trueH : magH
            guard heading >= 0 else { return }
            self.azimuth = heading
            self.hasValidHeading = true
            self.headingUpdateCount &+= 1
            self.accuracy = QiblaAlignment.accuracy(fromHeadingAccuracy: headingAcc)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Location updates run only to keep CoreLocation's magnetic declination model active for trueHeading.
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Heading continues with magnetic fallback if location lookup transiently fails.
    }

    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        false
    }
}

struct QiblaCompassView: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.sirajTabActive) private var isTabActive
    let appState: AppState
    let locationService: LocationService

    @State private var tracker = QiblaHeadingTracker()
    @State private var unwrappedAzimuth: Double = 0
    @State private var hasSnappedInitialAzimuth = false
    @State private var isAligned = false
    @State private var isRefreshingLocation = false
    @State private var locationError = false

    private var coordinates: Coordinates {
        Coordinates(latitude: appState.activePlace.latitude, longitude: appState.activePlace.longitude)
    }

    private var qiblaBearing: Double {
        QiblaMath.bearing(from: coordinates)
    }

    private var distanceKm: Double {
        QiblaMath.distanceKm(from: coordinates)
    }

    private var relativeBearing: Double {
        QiblaAlignment.relativeBearing(qiblaBearing: qiblaBearing, unwrappedAzimuth: unwrappedAzimuth)
    }

    private var hasFix: Bool {
        !locationError && !isRefreshingLocation
    }

    private var canAlign: Bool {
        hasFix && tracker.compassAvailable && tracker.hasValidHeading
    }

    var body: some View {
        let alignment = theme.alignmentColors
        let largeText = appState.settings.textScale >= 1.2

        ScrollView {
            VStack(spacing: 0) {
                Text(theme.t("qibla_title"))
                    .font(theme.scaledFont(size: 24, weight: .black))
                    .foregroundStyle(theme.onSurface)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                if isRefreshingLocation {
                    VStack(spacing: 10) {
                        ProgressView()
                            .tint(theme.primary)
                        Text(theme.t("qibla_getting_direction"))
                            .font(theme.scaledFont(size: 15, weight: .semibold))
                            .foregroundStyle(theme.onSurface)
                        Text(theme.t("qibla_wait_msg"))
                            .font(theme.scaledFont(size: 12.5))
                            .foregroundStyle(theme.outline)
                            .multilineTextAlignment(.center)
                    }
                    .padding(40)
                } else if locationError {
                    qiblaErrorCard
                        .padding(.vertical, 20)
                } else {
                    QiblaAstrolabeDial(
                        azimuth: unwrappedAzimuth,
                        qiblaBearing: qiblaBearing,
                        isAligned: isAligned,
                        alignmentColors: alignment
                    )

                    qiblaTurnHint(alignment: alignment)
                        .padding(.top, 12)
                }

                Spacer(minLength: 20)

                if hasFix {
                    makkahInfoCard(alignment: alignment, largeText: largeText)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 124)
        }
        .scrollIndicators(.hidden)
        .sirajScrollEdgeEffects()
        .scrollCollapseTracker(
            enabled: appState.settings.isNavShrinkEnabled && !appState.settings.isNavAlwaysCompact
        ) { collapsed in
            if appState.isTabBarCollapsed != collapsed {
                appState.isTabBarCollapsed = collapsed
            }
        }
        .sirajScreenBackdrop(activePrayer: appState.prayerDay.next?.type)
        .onAppear {
            syncTrackingForVisibility()
        }
        .onDisappear {
            tracker.stop()
        }
        .onChange(of: isTabActive) { _, _ in
            syncTrackingForVisibility()
        }
        .onChange(of: scenePhase) { _, _ in
            syncTrackingForVisibility()
        }
        .onChange(of: tracker.headingUpdateCount) { _, _ in
            guard tracker.hasValidHeading else { return }
            let target = -tracker.azimuth
            if !hasSnappedInitialAzimuth {
                hasSnappedInitialAzimuth = true
                unwrappedAzimuth = target
            } else {
                let delta = QiblaAlignment.shortestDelta(from: unwrappedAzimuth, to: target)
                let next = unwrappedAzimuth + delta
                if theme.motionEnabled {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                        unwrappedAzimuth = next
                    }
                } else {
                    unwrappedAzimuth = next
                }
            }
            updateAlignmentState(forAzimuth: unwrappedAzimuth)
        }
        .onChange(of: qiblaBearing) { _, _ in
            updateAlignmentState(forAzimuth: unwrappedAzimuth)
        }
        .onChange(of: tracker.hasValidHeading) { _, _ in
            updateAlignmentState(forAzimuth: unwrappedAzimuth)
        }
    }

    private func syncTrackingForVisibility() {
        guard isTabActive && scenePhase == .active else {
            tracker.stop()
            return
        }
        locationService.refreshPermissionState()
        if tracker.hasValidHeading {
            unwrappedAzimuth = -tracker.azimuth
            hasSnappedInitialAzimuth = true
        }
        tracker.start()
        Task { await refreshLocationIfNeeded(silentIfCached: true) }
    }

    private func updateAlignmentState(forAzimuth azimuthValue: Double) {
        let rb = QiblaAlignment.relativeBearing(qiblaBearing: qiblaBearing, unwrappedAzimuth: azimuthValue)
        let alignedNow = canAlign && QiblaAlignment.isAligned(relativeBearing: rb, wasAligned: isAligned)
        if alignedNow && !isAligned && appState.settings.isHapticEnabled {
            let gen = UIImpactFeedbackGenerator(style: .medium)
            gen.impactOccurred()
        }
        if alignedNow != isAligned {
            isAligned = alignedNow
        }
    }

    private func refreshLocationIfNeeded(silentIfCached: Bool) async {
        guard !appState.settings.isManualLocation else {
            locationError = false
            return
        }
        locationService.refreshPermissionState()
        let hasCached = appState.settings.cachedLocation != nil
        if hasCached && silentIfCached && !locationService.isLocationAuthorized {
            return
        }
        if !hasCached {
            isRefreshingLocation = true
        }
        locationError = false
        if let place = await locationService.requestCurrentPlace() {
            appState.updateSettings {
                $0.cachedLocation = place
                $0.isManualLocation = false
            }
            tracker.start()
        } else if !hasCached {
            locationError = true
        }
        isRefreshingLocation = false
    }

    private func qiblaTurnHint(alignment: QiblaAlignmentColors) -> some View {
        let offDeg = theme.digits(String(Int(abs(relativeBearing).rounded())))
        let bearingDeg = theme.digits(String(Int(qiblaBearing.rounded())))

        let text: String
        let color: Color
        if !tracker.compassAvailable {
            text = theme.t("tools_qibla_no_compass", bearingDeg)
            color = theme.onSurfaceVariant
        } else if !tracker.hasValidHeading {
            text = theme.t("tools_qibla_compass_checking")
            color = theme.onSurfaceVariant
        } else if isAligned {
            text = theme.t("tools_qibla_facing")
            color = alignment.accent
        } else if relativeBearing > 0 {
            text = theme.t("tools_qibla_turn_right", offDeg)
            color = theme.onSurface
        } else {
            text = theme.t("tools_qibla_turn_left", offDeg)
            color = theme.onSurface
        }

        return Text(text)
            .font(theme.scaledFont(size: isAligned ? 17 : 15.5, weight: isAligned ? .bold : .medium))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .frame(maxWidth: .infinity, minHeight: 48)
    }

    private func makkahInfoCard(alignment: QiblaAlignmentColors, largeText: Bool) -> some View {
        let groupedDistance = Self.formatDistance(distanceKm)
        let localizedDist = theme.digits(groupedDistance)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill((isAligned ? alignment.accent : theme.primary).opacity(isAligned ? 0.15 : 0.12))
                            .frame(width: 36, height: 36)
                        Image(systemName: "location.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(isAligned ? alignment.accent : theme.primary)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(theme.t("tools_qibla_makkah"))
                            .font(theme.scaledFont(size: 14.5, weight: .bold))
                            .foregroundStyle(theme.onSurface)
                            .lineLimit(2)
                        if distanceKm > 0 {
                            Text(theme.t("tools_qibla_distance", localizedDist))
                                .font(theme.scaledFont(size: 12.5, weight: .semibold))
                                .foregroundStyle(theme.primary)
                                .lineLimit(largeText ? 2 : 1)
                        }
                    }
                }

                Spacer(minLength: 4)

                if tracker.compassAvailable && !largeText {
                    compassAccuracyChip
                }
            }

            if tracker.compassAvailable && largeText {
                compassAccuracyChip
            }

            if tracker.compassAvailable {
                if tracker.accuracy == .low {
                    CalibrateFigureEightGuide()
                } else {
                    Text(theme.t("tools_qibla_guide"))
                        .font(theme.scaledFont(size: 12.5))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .lineSpacing(3)
                }
            }
        }
        .padding(20)
        .sirajCardSurface(cornerRadius: 24, isElevated: true)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    isAligned ? alignment.accent.opacity(0.55) : Color.clear,
                    lineWidth: isAligned ? 1.4 : 0
                )
        )
    }

    private var compassAccuracyChip: some View {
        let info: (label: String, tint: Color) = {
            switch tracker.accuracy {
            case .high: return (theme.t("tools_qibla_compass_good"), Color(hex: 0xFF12805C))
            case .medium: return (theme.t("tools_qibla_compass_fair"), Color(hex: 0xFFB7791F))
            case .low: return (theme.t("tools_qibla_compass_poor"), theme.error)
            case .unknown: return (theme.t("tools_qibla_compass_checking"), theme.outline)
            }
        }()

        return HStack(spacing: 6) {
            Circle()
                .fill(info.tint)
                .frame(width: 6, height: 6)
            Text(info.label)
                .font(theme.scaledFont(size: 11, weight: .bold))
                .foregroundStyle(info.tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(info.tint.opacity(0.12)))
    }

    private var qiblaErrorCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(theme.primary.opacity(0.12))
                    .frame(width: 64, height: 64)
                Image(systemName: "location.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(theme.primary)
            }

            Text(theme.t("qibla_title_accurate"))
                .font(theme.scaledFont(size: 19, weight: .black))
                .foregroundStyle(theme.onSurface)
                .multilineTextAlignment(.center)

            Text(theme.t(locationService.isPermissionDenied ? "qibla_desc_permission" : "qibla_desc_failed"))
                .font(theme.scaledFont(size: 14))
                .foregroundStyle(theme.onSurfaceVariant)
                .multilineTextAlignment(.center)

            Button {
                if locationService.isPermissionDenied,
                   let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(settingsURL)
                } else {
                    Task { await refreshLocationIfNeeded(silentIfCached: false) }
                }
            } label: {
                Label(
                    theme.t(locationService.isPermissionDenied ? "qibla_btn_grant_permission" : "qibla_btn_enable_location"),
                    systemImage: "location.fill"
                )
                .font(theme.scaledFont(size: 15, weight: .bold))
                .foregroundStyle(theme.onPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(theme.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                tracker.start()
                Task { await refreshLocationIfNeeded(silentIfCached: false) }
            } label: {
                Label(theme.t("retry"), systemImage: "arrow.clockwise")
                    .font(theme.scaledFont(size: 13.5, weight: .semibold))
                    .foregroundStyle(theme.outline)
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .sirajCardSurface(cornerRadius: 28, isElevated: true)
    }

    private static let distanceFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    private static func formatDistance(_ km: Double) -> String {
        distanceFormatter.string(from: NSNumber(value: Int(km.rounded()))) ?? String(Int(km.rounded()))
    }
}

private struct QiblaAstrolabeDial: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.sirajBackdropPaused) private var externallyPaused
    let azimuth: Double
    let qiblaBearing: Double
    let isAligned: Bool
    let alignmentColors: QiblaAlignmentColors

    private var gold: Color {
        Color(hex: theme.isDark ? 0xFFD4AF37 : 0xFFC59B27)
    }

    private var cardinalSpecs: [(label: String, angle: Double, isNorth: Bool)] {
        let lang = SirajLocalizer.baseLanguage(theme.language)
        switch lang {
        case "ar": return [("ش", 0, true), ("ق", 90, false), ("ج", 180, false), ("غ", 270, false)]
        case "ur": return [("ش", 0, true), ("مش", 90, false), ("ج", 180, false), ("مغ", 270, false)]
        case "tr": return [("K", 0, true), ("D", 90, false), ("G", 180, false), ("B", 270, false)]
        default: return [("N", 0, true), ("E", 90, false), ("S", 180, false), ("W", 270, false)]
        }
    }

    var body: some View {
        let dialA11y = theme.t("tools_qibla_dial_a11y", theme.digits(String(Int(qiblaBearing.rounded()))))
        let dialSize: CGFloat = 328
        let center = CGPoint(x: dialSize / 2, y: dialSize / 2)
        let radius: CGFloat = dialSize / 2 - 24
        let labelR: CGFloat = radius - 30
        let pulsePaused = !(isAligned && theme.motionEnabled) || externallyPaused || scenePhase != .active

        ZStack {
            // 1. Static bezel, graduation rim, Islamic rosette, and top lubber triangle
            Canvas { context, size in
                drawStaticAstrolabe(context: &context, size: size)
            }

            // 2. Isolated aligned glow pulse behind the Kaaba cube so the rotating compass never depends on a paused TimelineView
            if isAligned {
                let pulseSchedule: AnimationTimelineSchedule = ProcessInfo.processInfo.isLowPowerModeEnabled
                    ? .animation(minimumInterval: 1.0 / 24.0, paused: pulsePaused)
                    : .animation(paused: pulsePaused)
                TimelineView(pulseSchedule) { timeline in
                    let pulse: Double = {
                        guard theme.motionEnabled else { return 0.85 }
                        let phase = timeline.date.timeIntervalSinceReferenceDate * (.pi / 1.2)
                        return 0.35 + 0.50 * (0.5 + 0.5 * sin(phase))
                    }()

                    ZStack {
                        Circle()
                            .strokeBorder(alignmentColors.glow.opacity(0.50 * pulse), lineWidth: 1.5)
                            .frame(width: (radius + 4) * 2, height: (radius + 4) * 2)

                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        alignmentColors.glow.opacity(0.70 * pulse),
                                        alignmentColors.hubFill.opacity(0.35 * pulse),
                                        .clear
                                    ],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: 28
                                )
                            )
                            .frame(width: 56, height: 56)
                            .offset(y: -(radius - 2))
                            .rotationEffect(.degrees(qiblaBearing + azimuth))
                    }
                }
                .id(pulsePaused)
                .allowsHitTesting(false)
            }

            // 3. Rotating compass rose, cardinal labels, and Kaaba target vector (GPU-animated at 120Hz)
            ZStack {
                Canvas { context, size in
                    drawRotatingRose(context: &context, size: size)
                }

                ForEach(cardinalSpecs, id: \.angle) { spec in
                    let rad = (spec.angle - 90.0) * .pi / 180.0
                    let x = center.x + labelR * CGFloat(cos(rad))
                    let y = center.y + labelR * CGFloat(sin(rad))
                    Text(spec.label)
                        .font(.system(size: spec.isNorth ? 14 : 12.5, weight: .heavy))
                        .foregroundStyle(
                            spec.isNorth
                                ? Color(hex: 0xFFE65100)
                                : (theme.isDark ? Color.white.opacity(0.86) : Color.black.opacity(0.75))
                        )
                        .rotationEffect(.degrees(-azimuth))
                        .position(x: x, y: y)
                }
            }
            .rotationEffect(.degrees(azimuth))

            centerHub
        }
        .frame(width: dialSize, height: dialSize)
        .padding(6)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dialA11y)
    }

    private var centerHub: some View {
        let degreeText = theme.digits("\(Int(qiblaBearing.rounded()))°")
        let borderGradient: AnyShapeStyle = isAligned
            ? AnyShapeStyle(AngularGradient(
                colors: [alignmentColors.border, alignmentColors.borderLight, alignmentColors.borderDark, alignmentColors.border],
                center: .center
            ))
            : AnyShapeStyle(LinearGradient(
                colors: [theme.outlineVariant.opacity(0.65), theme.outlineVariant.opacity(0.25)],
                startPoint: .top,
                endPoint: .bottom
            ))

        return ZStack {
            Circle()
                .fill(isAligned ? alignmentColors.hubFill : theme.surface)
                .shadow(color: Color.black.opacity(isAligned ? 0.22 : 0.08), radius: isAligned ? 10 : 4, y: 2)
                .overlay(
                    Circle().strokeBorder(borderGradient, lineWidth: isAligned ? 2.5 : 1.2)
                )
                .animation(theme.motionEnabled ? .easeInOut(duration: 0.32) : nil, value: isAligned)

            QiblaDirectionalArrow(
                color: isAligned ? .white : theme.primary,
                shadowAlpha: isAligned ? 0.16 : (theme.isDark ? 0.35 : 0.16)
            )
            // Use continuous unwrapped angle so crossing 180 deg behind Qibla never spins 358 deg backward.
            .rotationEffect(.degrees(qiblaBearing + azimuth))

            VStack(spacing: 1) {
                Spacer()
                Text(degreeText)
                    .font(.system(size: 16, weight: .black).monospacedDigit())
                    .foregroundStyle(isAligned ? .white : theme.onSurface)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if isAligned {
                    Text(theme.t("qibla_aligned"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.22)))
                }
            }
            .padding(.bottom, 12)
        }
        .frame(width: 164, height: 164)
    }

    private func drawStaticAstrolabe(context: inout GraphicsContext, size: CGSize) {
        let w = size.width
        let h = size.height
        guard w > 0, h > 0 else { return }
        let center = CGPoint(x: w / 2, y: h / 2)
        let radius = min(w, h) / 2 - 24

        // Outer brass bezel ring
        let brassColors: [Color] = theme.isDark
            ? [Color(hex: 0xFFD4AF37).opacity(0.45), Color(hex: 0xFF785918).opacity(0.25), Color(hex: 0xFFF3E5AB).opacity(0.50), Color(hex: 0xFF8C6212).opacity(0.30), Color(hex: 0xFFD4AF37).opacity(0.45)]
            : [Color(hex: 0xFFC59B27).opacity(0.50), Color(hex: 0xFF996515).opacity(0.25), Color(hex: 0xFFFDE68A).opacity(0.55), Color(hex: 0xFF926712).opacity(0.35), Color(hex: 0xFFC59B27).opacity(0.50)]

        let outerBezelR = radius + 10
        let outerBezelPath = Path(ellipseIn: CGRect(x: center.x - outerBezelR, y: center.y - outerBezelR, width: outerBezelR * 2, height: outerBezelR * 2))
        context.stroke(
            outerBezelPath,
            with: .conicGradient(Gradient(colors: brassColors), center: center),
            lineWidth: 4
        )

        // Outer fine guide ring
        if !isAligned {
            let fineR = radius + 4
            let finePath = Path(ellipseIn: CGRect(x: center.x - fineR, y: center.y - fineR, width: fineR * 2, height: fineR * 2))
            context.stroke(
                finePath,
                with: .color(theme.outlineVariant.opacity(0.30)),
                lineWidth: 1
            )
        }

        // Inner graduation rim
        let innerRimR = radius - 16
        let innerRimPath = Path(ellipseIn: CGRect(x: center.x - innerRimR, y: center.y - innerRimR, width: innerRimR * 2, height: innerRimR * 2))
        context.stroke(
            innerRimPath,
            with: .color(theme.primary.opacity(theme.isDark ? 0.25 : 0.15)),
            lineWidth: 1.2
        )

        // Top fixed gold lubber triangle
        let tipY = center.y - radius - 12
        var lubber = Path()
        lubber.move(to: CGPoint(x: center.x, y: tipY))
        lubber.addLine(to: CGPoint(x: center.x - 7, y: tipY - 11))
        lubber.addLine(to: CGPoint(x: center.x + 7, y: tipY - 11))
        lubber.closeSubpath()
        context.fill(lubber, with: .color(isAligned ? alignmentColors.accent : gold))

        // 8-pointed Islamic rosette (Khatim)
        var octagram = Path()
        let innerStarR = radius * 0.38
        let outerStarR = radius * 0.54
        for i in 0..<16 {
            let r = (i % 2 == 0) ? outerStarR : innerStarR
            let rad = (Double(i) * 22.5 - 90.0) * .pi / 180.0
            let pt = CGPoint(x: center.x + CGFloat(cos(rad)) * r, y: center.y + CGFloat(sin(rad)) * r)
            if i == 0 { octagram.move(to: pt) } else { octagram.addLine(to: pt) }
        }
        octagram.closeSubpath()
        context.fill(octagram, with: .color(theme.primary.opacity(theme.isDark ? 0.08 : 0.04)))
        context.stroke(octagram, with: .color(theme.primary.opacity(theme.isDark ? 0.18 : 0.10)), lineWidth: 0.8)
    }

    private func drawRotatingRose(context: inout GraphicsContext, size: CGSize) {
        let w = size.width
        let h = size.height
        guard w > 0, h > 0 else { return }
        let center = CGPoint(x: w / 2, y: h / 2)
        let radius = min(w, h) / 2 - 24

        // Degree ticks & 30-degree gold dots (drawn at North-up; parent layer rotates by azimuth)
        for deg in stride(from: 0, to: 360, by: 5) {
            let angleRad = (Double(deg) - 90.0) * .pi / 180.0
            let cosA = CGFloat(cos(angleRad))
            let sinA = CGFloat(sin(angleRad))

            let isMajor30 = deg % 30 == 0
            let isMedium10 = deg % 10 == 0
            let tickLen: CGFloat = isMajor30 ? 16 : (isMedium10 ? 10 : 5)
            let strokeW: CGFloat = isMajor30 ? 2.5 : (isMedium10 ? 1.5 : 0.8)
            let tickColor: Color = isMajor30
                ? theme.primary.opacity(0.75)
                : (isMedium10 ? theme.primary.opacity(0.40) : theme.outlineVariant.opacity(0.30))

            var line = Path()
            line.move(to: CGPoint(x: center.x + radius * cosA, y: center.y + radius * sinA))
            line.addLine(to: CGPoint(x: center.x + (radius - tickLen) * cosA, y: center.y + (radius - tickLen) * sinA))
            context.stroke(line, with: .color(tickColor), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))

            if isMajor30 {
                let dotR = radius + 3
                let dotCenter = CGPoint(x: center.x + dotR * cosA, y: center.y + dotR * sinA)
                let dotRect = CGRect(x: dotCenter.x - 1.8, y: dotCenter.y - 1.8, width: 3.6, height: 3.6)
                context.fill(Path(ellipseIn: dotRect), with: .color(Color(hex: 0xFFD4AF37).opacity(0.85)))
            }
        }

        // Kaaba target vector & cube marker at qiblaBearing
        let kaabaAngle = (qiblaBearing - 90.0) * .pi / 180.0
        let kCos = CGFloat(cos(kaabaAngle))
        let kSin = CGFloat(sin(kaabaAngle))
        let kaabaDist = radius - 2
        let kaabaCenter = CGPoint(x: center.x + kaabaDist * kCos, y: center.y + kaabaDist * kSin)

        var vector = Path()
        vector.move(to: center)
        vector.addLine(to: CGPoint(x: center.x + (radius - 18) * kCos, y: center.y + (radius - 18) * kSin))
        context.stroke(
            vector,
            with: .color(isAligned ? alignmentColors.accent.opacity(0.65) : theme.primary.opacity(0.30)),
            style: StrokeStyle(lineWidth: isAligned ? 2.5 : 1.8, dash: [6, 5])
        )

        var kaabaCtx = context
        kaabaCtx.translateBy(x: kaabaCenter.x, y: kaabaCenter.y)
        kaabaCtx.rotate(by: .degrees(qiblaBearing))

        let cubeRect = CGRect(x: -11, y: -11, width: 22, height: 22)
        kaabaCtx.fill(Path(cubeRect), with: .color(Color(hex: 0xFF1A1A1A)))
        kaabaCtx.fill(Path(CGRect(x: -11, y: -4.5, width: 22, height: 3.5)), with: .color(Color(hex: 0xFFFFD700)))
        kaabaCtx.fill(Path(CGRect(x: 1.5, y: 0, width: 5, height: 7)), with: .color(Color(hex: 0xFFFFC107)))
        kaabaCtx.stroke(Path(cubeRect), with: .color(isAligned ? alignmentColors.accent : Color(hex: 0xFFD4AF37)), lineWidth: 1.2)
    }
}

private struct QiblaDirectionalArrow: View {
    let color: Color
    let shadowAlpha: Double

    var body: some View {
        Canvas { context, size in
            let path = arrowPath(in: size, offset: .zero)
            let shadow = arrowPath(in: size, offset: CGPoint(x: 1.2, y: 2.2))
            context.fill(shadow, with: .color(Color.black.opacity(shadowAlpha)))
            context.fill(path, with: .color(color))
        }
    }

    private func arrowPath(in size: CGSize, offset: CGPoint) -> Path {
        let cx = size.width / 2 + offset.x
        let cy = size.height / 2 + offset.y
        let totalH: CGFloat = 60
        let headW: CGFloat = 36
        let headH: CGFloat = 24
        let stemW: CGFloat = 8.8
        let halfHeadW = headW / 2
        let halfStemW = stemW / 2
        let tipY = cy - totalH / 2
        let headBaseY = tipY + headH
        let stemBotY = tipY + totalH - halfStemW
        let botCapY = stemBotY + halfStemW
        let rTip: CGFloat = 2.4
        let rWing: CGFloat = 2.4
        let k: CGFloat = 0.5522847

        var p = Path()
        p.move(to: CGPoint(x: cx, y: tipY))
        p.addQuadCurve(to: CGPoint(x: cx - rTip * 0.7, y: tipY + rTip * 1.2), control: CGPoint(x: cx, y: tipY))
        p.addLine(to: CGPoint(x: cx - halfHeadW + rWing * 0.8, y: headBaseY - rWing * 1.2))
        p.addQuadCurve(to: CGPoint(x: cx - halfHeadW + rWing * 1.2, y: headBaseY), control: CGPoint(x: cx - halfHeadW, y: headBaseY))
        p.addLine(to: CGPoint(x: cx - halfStemW, y: headBaseY))
        p.addLine(to: CGPoint(x: cx - halfStemW, y: stemBotY))
        p.addCurve(
            to: CGPoint(x: cx, y: botCapY),
            control1: CGPoint(x: cx - halfStemW, y: stemBotY + halfStemW * k),
            control2: CGPoint(x: cx - halfStemW * k, y: botCapY)
        )
        p.addCurve(
            to: CGPoint(x: cx + halfStemW, y: stemBotY),
            control1: CGPoint(x: cx + halfStemW * k, y: botCapY),
            control2: CGPoint(x: cx + halfStemW, y: stemBotY + halfStemW * k)
        )
        p.addLine(to: CGPoint(x: cx + halfStemW, y: headBaseY))
        p.addLine(to: CGPoint(x: cx + halfHeadW - rWing * 1.2, y: headBaseY))
        p.addQuadCurve(to: CGPoint(x: cx + halfHeadW - rWing * 0.8, y: headBaseY - rWing * 1.2), control: CGPoint(x: cx + halfHeadW, y: headBaseY))
        p.addLine(to: CGPoint(x: cx + rTip * 0.7, y: tipY + rTip * 1.2))
        p.addQuadCurve(to: CGPoint(x: cx, y: tipY), control: CGPoint(x: cx, y: tipY))
        p.closeSubpath()
        return p
    }
}

private struct CalibrateFigureEightGuide: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.sirajBackdropPaused) private var externallyPaused

    var body: some View {
        let paused = !theme.motionEnabled || externallyPaused || scenePhase != .active
        let guideSchedule: AnimationTimelineSchedule = ProcessInfo.processInfo.isLowPowerModeEnabled
            ? .animation(minimumInterval: 1.0 / 24.0, paused: paused)
            : .animation(paused: paused)
        HStack(spacing: 12) {
            TimelineView(guideSchedule) { timeline in
                let phase = theme.motionEnabled
                    ? (timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4) * 2.0 * .pi
                    : 0.0

                Canvas { context, size in
                    let cx = size.width / 2
                    let cy = size.height / 2
                    let a = size.width / 2 - 4
                    let b = size.height / 2 - 3
                    var loop = Path()
                    for i in 0...48 {
                        let t = Double(i) / 48.0 * 2.0 * .pi
                        let x = cx + a * CGFloat(sin(t))
                        let y = cy + 2 * b * CGFloat(sin(t) * cos(t))
                        if i == 0 { loop.move(to: CGPoint(x: x, y: y)) } else { loop.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    context.stroke(loop, with: .color(theme.error.opacity(0.45)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

                    let dotX = cx + a * CGFloat(sin(phase))
                    let dotY = cy + 2 * b * CGFloat(sin(phase) * cos(phase))
                    context.fill(
                        Path(ellipseIn: CGRect(x: dotX - 3.5, y: dotY - 3.5, width: 7, height: 7)),
                        with: .color(theme.error)
                    )
                }
            }
            .id(paused)
            .frame(width: 56, height: 32)

            Text(theme.t("tools_qibla_calibrate_now"))
                .font(theme.scaledFont(size: 12.5))
                .foregroundStyle(theme.onSurface)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.error.opacity(0.08)))
    }
}
