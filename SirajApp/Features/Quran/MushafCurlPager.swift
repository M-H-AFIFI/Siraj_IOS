import Observation
import SwiftUI
import UIKit

private struct MushafCurlActiveKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var mushafCurlActive: Bool {
        get { self[MushafCurlActiveKey.self] }
        set { self[MushafCurlActiveKey.self] = newValue }
    }
}

@MainActor
@Observable
final class MushafTurnController {
    var pendingStep: (token: UUID, delta: Int)?

    func step(delta: Int) {
        guard delta == 1 || delta == -1 else { return }
        pendingStep = (UUID(), delta)
    }
}

private struct PageCurlEffectModifier: ViewModifier, Animatable {
    var progress: Double
    let isTopSheet: Bool
    let isSpread: Bool
    let touchHeight: Double
    let paperColor: Color
    let glow: Double
    let size: CGSize

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let p = min(1.0, max(0.0, progress))
        let active = p > 0.0008 && p < 0.9992 && size.width > 1 && size.height > 1
        let shader = makeShader(progress: p)
        content
            .layerEffect(
                shader,
                maxSampleOffset: CGSize(width: max(1, size.width), height: max(1, size.height)),
                isEnabled: active
            )
            .opacity(isTopSheet && p >= 0.9992 ? 0 : 1)
    }

    private func makeShader(progress p: Double) -> Shader {
        let w = Float(max(1, size.width))
        let h = Float(max(1, size.height))
        let spineX = isSpread ? w * 0.5 : w
        let sheetW = isSpread ? w * 0.5 : w
        let pf = Float(p)

        let maxTilt: Float = 0.32
        let baseTilt = (Float(touchHeight) - 0.5) * 2.0 * maxTilt
        let tilt = baseTilt * (1.0 - Self.smoothstep(0.5, 1.0, pf))
        let nx = cos(tilt)
        let ny = sin(tilt)

        let a = sheetW * nx
        let b = h * ny
        let far = max(max(0, a), max(b, a + b))
        let near = min(min(0, a), min(b, a + b))
        let axis = far + (near - far) * pf

        let roll = sheetW * (0.07 + 0.05 * sin(Float.pi * pf))
        let radius = max(roll, 20.0) * (1.0 - Self.smoothstep(0.72, 1.0, pf))
        let strength = Self.smoothstep(0.0, 0.04, pf) * (1.0 - Self.smoothstep(0.94, 1.0, pf))
        let reach = max(radius * 1.5, 16.0)

        return ShaderLibrary.pageCurl(
            .float2(w, h),
            .float(spineX),
            .float(sheetW),
            .float2(nx, ny),
            .float(axis),
            .float(radius),
            .float(isTopSheet ? 0.0 : 1.0),
            .float(isSpread ? 1.0 : 0.0),
            .float(strength),
            .float(reach),
            .float(Float(glow)),
            .color(paperColor)
        )
    }

    private static func smoothstep(_ from: Float, _ to: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }
}

struct MushafCurlPager<PageContent: View>: View {
    @Binding var currentIndex: Int
    let totalCount: Int
    let isSpread: Bool
    let curlEnabled: Bool
    let motionEnabled: Bool
    let paperColor: Color
    let controller: MushafTurnController?
    var onDragChanged: ((Bool) -> Void)? = nil
    @ViewBuilder let content: (Int) -> PageContent

    @State private var activeDirection: Int = 0 // 1 = turning forward to next, -1 = turning back to previous
    @State private var turnProgress: Double = 0
    @State private var touchHeight: Double = 0.8
    @State private var dragLockedHorizontal: Bool?
    @State private var animToken = UUID()

    private var glowFactor: Double {
        let lum = Double(UIColor(paperColor).perceivedLuminance)
        return min(1.0, max(0.0, (0.30 - lum) / 0.28))
    }

    private var useCurl: Bool {
        curlEnabled && motionEnabled
    }

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)

            ZStack {
                if activeDirection == 0 {
                    content(currentIndex)
                        .id(currentIndex)
                        .frame(width: w, height: h)
                } else {
                    let topIndex = activeDirection == 1 ? currentIndex : max(1, currentIndex - 1)
                    let bottomIndex = activeDirection == 1 ? min(totalCount, currentIndex + 1) : currentIndex

                    if useCurl {
                        content(bottomIndex)
                            .id(bottomIndex)
                            .environment(\.mushafCurlActive, true)
                            .frame(width: w, height: h)
                            .modifier(PageCurlEffectModifier(
                                progress: turnProgress,
                                isTopSheet: false,
                                isSpread: isSpread,
                                touchHeight: touchHeight,
                                paperColor: paperColor,
                                glow: glowFactor,
                                size: geo.size
                            ))
                            .zIndex(0)

                        content(topIndex)
                            .id(topIndex)
                            .environment(\.mushafCurlActive, true)
                            .frame(width: w, height: h)
                            .modifier(PageCurlEffectModifier(
                                progress: turnProgress,
                                isTopSheet: true,
                                isSpread: isSpread,
                                touchHeight: touchHeight,
                                paperColor: paperColor,
                                glow: glowFactor,
                                size: geo.size
                            ))
                            .zIndex(1)
                    } else {
                        // Clean RTL slide fallback when book curl is disabled or Reduce Motion is on.
                        let shift = CGFloat(turnProgress) * w
                        content(bottomIndex)
                            .id(bottomIndex)
                            .frame(width: w, height: h)
                            .offset(x: shift - w)
                            .zIndex(0)

                        content(topIndex)
                            .id(topIndex)
                            .frame(width: w, height: h)
                            .offset(x: shift)
                            .zIndex(1)
                    }
                }
            }
            .frame(width: w, height: h)
            .clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .local)
                    .onChanged { value in
                        handleDragChanged(value, width: w, height: h)
                    }
                    .onEnded { value in
                        handleDragEnded(value, width: w)
                    }
            )
        }
        .onChange(of: controller?.pendingStep?.token) { _, _ in
            guard let step = controller?.pendingStep else { return }
            controller?.pendingStep = nil
            runProgrammaticTurn(delta: step.delta)
        }
        .onChange(of: currentIndex) { _, _ in
            if activeDirection != 0 {
                animToken = UUID()
                activeDirection = 0
                turnProgress = 0
                dragLockedHorizontal = nil
            }
        }
    }

    private func handleDragChanged(_ value: DragGesture.Value, width: CGFloat, height: CGFloat) {
        let dx = value.translation.width
        let dy = value.translation.height

        if dragLockedHorizontal == nil {
            if abs(dx) < 8 && abs(dy) < 8 { return }
            dragLockedHorizontal = abs(dx) > abs(dy) * 1.15
        }
        guard dragLockedHorizontal == true else { return }

        // Mushaf is bound on the right: dragging left-to-right turns to the next page.
        let desiredDir = dx >= 0 ? 1 : -1
        if desiredDir == 1 && currentIndex >= totalCount {
            return
        }
        if desiredDir == -1 && currentIndex <= 1 {
            return
        }

        if activeDirection == 0 {
            animToken = UUID()
            activeDirection = desiredDir
            onDragChanged?(true)
        }

        touchHeight = min(1.0, max(0.0, Double(value.location.y / max(1, height))))

        if activeDirection == 1 {
            turnProgress = min(1.0, max(0.0, Double(dx / width)))
        } else {
            turnProgress = min(1.0, max(0.0, 1.0 + Double(dx / width)))
        }
    }

    private func handleDragEnded(_ value: DragGesture.Value, width: CGFloat) {
        let wasHorizontal = dragLockedHorizontal == true
        dragLockedHorizontal = nil
        guard wasHorizontal, activeDirection != 0 else { return }
        onDragChanged?(false)

        let dir = activeDirection
        let predictedDx = value.predictedEndTranslation.width
        let velocityX = (predictedDx - value.translation.width) * 4.0

        let commit: Bool
        if dir == 1 {
            commit = (turnProgress >= 0.35 || velocityX > 360) && currentIndex < totalCount
        } else {
            commit = (turnProgress <= 0.65 || velocityX < -360) && currentIndex > 1
        }

        let targetProgress: Double
        if dir == 1 {
            targetProgress = commit ? 1.0 : 0.0
        } else {
            targetProgress = commit ? 0.0 : 1.0
        }
        let targetIndex = commit ? (currentIndex + dir) : currentIndex
        finishTurn(to: targetProgress, nextIndex: targetIndex)
    }

    private func runProgrammaticTurn(delta: Int) {
        let target = currentIndex + delta
        guard target >= 1 && target <= totalCount else { return }

        if !motionEnabled {
            activeDirection = 0
            turnProgress = 0
            currentIndex = target
            return
        }

        animToken = UUID()
        touchHeight = 0.8
        activeDirection = delta
        turnProgress = delta == 1 ? 0.0 : 1.0

        let destinationProgress = delta == 1 ? 1.0 : 0.0
        finishTurn(to: destinationProgress, nextIndex: target, response: 0.52)
    }

    private func finishTurn(to targetProgress: Double, nextIndex: Int, response: Double = 0.40) {
        let token = UUID()
        animToken = token

        if !motionEnabled {
            currentIndex = nextIndex
            activeDirection = 0
            turnProgress = 0
            return
        }

        withAnimation(.spring(response: response, dampingFraction: 1.0)) {
            turnProgress = targetProgress
        } completion: {
            guard animToken == token else { return }
            currentIndex = nextIndex
            activeDirection = 0
            turnProgress = 0
        }
    }
}
