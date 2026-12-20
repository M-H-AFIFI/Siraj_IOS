import SwiftUI

enum LiveScenesHeritage {

    // MARK: - 1. Star Lattice ("StarLattice")

    static func drawStarLattice(
        ctx: inout GraphicsContext,
        size: CGSize,
        colors: LiveSceneDrawColors,
        t: Double,
        detail: Double
    ) {
        let w = Double(size.width)
        let h = Double(size.height)
        let k = min(1.35, max(0.40, detail))
        let isDark = colors.isDark
        let cell = min(w, h) / 3.4
        guard cell > 8 else { return }
        let outer = cell * 0.36
        let inner = outer * 0.7654
        let deg = Double.pi / 180.0

        var star = Path()
        for j in 0..<16 {
            let a = (Double(j) * 22.5 - 90.0) * deg
            let r = j % 2 == 0 ? outer : inner
            let pt = CGPoint(x: cos(a) * r, y: sin(a) * r)
            if j == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()

        var rosette = Path()
        let roseR = outer * 0.40
        for j in 0..<8 {
            let a = (Double(j) * 45.0 + 22.5) * deg
            let pt = CGPoint(x: cos(a) * roseR, y: sin(a) * roseR)
            if j == 0 { rosette.move(to: pt) } else { rosette.addLine(to: pt) }
        }
        rosette.closeSubpath()

        let x0 = w * 0.5 - cell * (floor(w * 0.5 / cell) + 1.0)
        let y0 = h * 0.5 - cell * (floor(h * 0.5 / cell) + 1.0)
        let cols = Int((w - x0) / cell) + 2
        let rows = Int((h - y0) / cell) + 2
        let tip = outer * 0.7071
        let knot = cell * 0.10

        var centers: [(x: Double, y: Double)] = []
        centers.reserveCapacity(cols * rows)
        var lattice = Path()
        var roses = Path()

        for r in 0..<rows {
            for c in 0..<cols {
                let x = x0 + Double(c) * cell
                let y = y0 + Double(r) * cell
                centers.append((x, y))
                let xf = CGAffineTransform(translationX: x, y: y)
                lattice.addPath(star, transform: xf)
                roses.addPath(rosette, transform: xf)
                lattice.move(to: CGPoint(x: x + outer, y: y))
                lattice.addLine(to: CGPoint(x: x + cell - outer, y: y))
                lattice.move(to: CGPoint(x: x, y: y + outer))
                lattice.addLine(to: CGPoint(x: x, y: y + cell - outer))
                for dx in [-1.0, 1.0] {
                    for dy in [-1.0, 1.0] {
                        let kx = x + dx * cell * 0.5
                        let ky = y + dy * cell * 0.5
                        lattice.move(to: CGPoint(x: x + dx * tip, y: y + dy * tip))
                        lattice.addLine(to: CGPoint(x: kx - dx * knot * 0.5, y: ky - dy * knot * 0.5))
                    }
                }
                let kx = x + cell * 0.5
                let ky = y + cell * 0.5
                lattice.move(to: CGPoint(x: kx, y: ky - knot))
                lattice.addLine(to: CGPoint(x: kx + knot, y: ky))
                lattice.addLine(to: CGPoint(x: kx, y: ky + knot))
                lattice.addLine(to: CGPoint(x: kx - knot, y: ky))
                lattice.closeSubpath()
            }
        }

        let ambientR = max(w, h) * 0.55
        LiveSceneToolkit.drawSoftDisc(
            ctx: &ctx,
            color: colors.accent,
            peakAlpha: (isDark ? 0.18 : 0.14) * k,
            cx: w * (0.24 + 0.08 * sin(t * 0.05)),
            cy: h * 0.16,
            radius: ambientR
        )
        LiveSceneToolkit.drawSoftDisc(
            ctx: &ctx,
            color: colors.accent2,
            peakAlpha: (isDark ? 0.15 : 0.12) * k,
            cx: w * (0.78 + 0.06 * cos(t * 0.04)),
            cy: h * 0.86,
            radius: ambientR
        )

        let span = w + h
        let band = cell * 1.5
        let sweep = (LiveSceneToolkit.positiveMod(t * 0.042, 1.6) - 0.3) * span
        let glowR = outer * 1.9
        var litValues = [Double](repeating: 0, count: centers.count)

        for i in centers.indices {
            let x = centers[i].x
            let y = centers[i].y
            let d = (x + y - sweep) / band
            let swept = exp(-d * d)
            let pulse = pow(max(0.0, sin(t * 0.31 + LiveSceneToolkit.hash(i, 41) * LiveSceneToolkit.twoPi)), 10.0) * 0.7
            let yn = min(1.0, max(0.0, y / h))
            let a = max(swept, pulse) * LiveSceneToolkit.calmMask(yn: yn, center: 0.48, halfSpan: 0.26, dip: 0.70) * k
            litValues[i] = a
            if a < 0.02 || x < -cell || x > w + cell || y < -cell || y > h + cell { continue }
            LiveSceneToolkit.drawSoftDisc(
                ctx: &ctx,
                color: colors.accent,
                peakAlpha: a * (isDark ? 0.34 : 0.26),
                cx: x,
                cy: y,
                radius: glowR
            )
            var sctx = ctx
            sctx.translateBy(x: x, y: y)
            sctx.fill(star, with: .color(colors.accent.color(alpha: a * (isDark ? 0.20 : 0.16))))
        }

        let lineW = max(1.0, cell * 0.0085)
        let stroke = StrokeStyle(lineWidth: lineW, lineJoin: .miter)
        let lineColor = isDark ? colors.shade.lerp(to: colors.accent, 0.50) : colors.ink.lerp(to: colors.accent, 0.30)
        let roseColor = isDark ? colors.accent2 : colors.accent2.lerp(to: colors.ink, 0.25)

        func calmGrad(_ rgb: SceneRGB, baseAlpha: Double) -> Gradient {
            Gradient(stops: (0...8).map { i in
                let yn = Double(i) / 8.0
                let alpha = baseAlpha * LiveSceneToolkit.calmMask(yn: yn, center: 0.48, halfSpan: 0.26, dip: 0.62)
                return Gradient.Stop(color: rgb.color(alpha: alpha), location: yn)
            })
        }

        ctx.stroke(
            lattice,
            with: .linearGradient(calmGrad(lineColor, baseAlpha: (isDark ? 0.62 : 0.34) * k), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)),
            style: stroke
        )
        ctx.stroke(
            roses,
            with: .linearGradient(calmGrad(roseColor, baseAlpha: (isDark ? 0.50 : 0.36) * k), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)),
            style: stroke
        )

        let litOutline = isDark ? colors.accent.lerp(to: colors.highlight, 0.45) : colors.accent
        for i in centers.indices {
            let a = litValues[i]
            if a < 0.02 { continue }
            var sctx = ctx
            sctx.translateBy(x: centers[i].x, y: centers[i].y)
            sctx.stroke(star, with: .color(litOutline.color(alpha: a * (isDark ? 0.70 : 0.55))), style: stroke)
        }
    }

    // MARK: - 2. Gentle Rain ("GentleRain")

    private struct RainDropSpec {
        let speedRatio: Double
        let phase: Double
        let xRatio: Double
        let isNear: Bool
    }

    private static let rainDropSpecs: [RainDropSpec] = (0..<90).map { i in
        let near = LiveSceneToolkit.hash(i, 131) < 0.35
        let baseSpeed = 0.34 + 0.20 * LiveSceneToolkit.hash(i, 139)
        return RainDropSpec(
            speedRatio: baseSpeed * (near ? 1.2 : 1.0),
            phase: LiveSceneToolkit.hash(i, 149),
            xRatio: LiveSceneToolkit.hash(i, 151) * 1.25 - 0.20,
            isNear: near
        )
    }

    static func drawGentleRain(
        ctx: inout GraphicsContext,
        size: CGSize,
        colors: LiveSceneDrawColors,
        t: Double,
        detail: Double
    ) {
        let w = Double(size.width)
        let h = Double(size.height)
        let k = min(1.35, max(0.40, detail))
        let isDark = colors.isDark
        let s = min(w, h) / 400.0
        let water = h * 0.86
        let slant = 0.16
        let behind = colors.skyLowerMid.lerp(to: colors.skyHorizon, 0.5)

        // Drifting soft clouds
        let cloudColor = isDark ? colors.shade.lerp(to: colors.highlight, 0.14) : colors.shade.lerp(to: colors.ink, 0.18)
        for i in 0..<7 {
            let cloudR = w * (0.28 + 0.16 * LiveSceneToolkit.hash(i, 71))
            let cx = (LiveSceneToolkit.positiveMod(LiveSceneToolkit.hash(i, 73) * 1.4 + t * 0.0045 * (0.5 + LiveSceneToolkit.hash(i, 79)), 1.4) - 0.2) * w
            let cy = h * (0.02 + 0.11 * LiveSceneToolkit.hash(i, 83))
            LiveSceneToolkit.drawSoftDisc(
                ctx: &ctx,
                color: cloudColor,
                peakAlpha: (isDark ? 0.42 : 0.34) * k,
                cx: cx,
                cy: cy,
                radius: cloudR,
                scaleX: 1.0,
                scaleY: 0.42
            )
        }

        // Distant hills & reflected silhouette
        var hillPts: [CGPoint] = [CGPoint(x: 0, y: water - h * 0.035)]
        for i in 1...8 {
            hillPts.append(CGPoint(x: w * Double(i) / 8.0, y: water - h * (0.018 + 0.048 * LiveSceneToolkit.hash(i, 61))))
        }
        var hills = LiveSceneToolkit.smoothCurvePath(points: hillPts)
        hills.addLine(to: CGPoint(x: w, y: water))
        hills.addLine(to: CGPoint(x: 0, y: water))
        hills.closeSubpath()

        let hillColor = behind.lerp(to: colors.shade.lerp(to: colors.ink, isDark ? 0.15 : 0.30), (isDark ? 0.75 : 0.48) * k)
        ctx.fill(hills, with: .color(hillColor.color()))

        let waterGrad = Gradient(stops: [
            .init(color: colors.accent.color(alpha: (isDark ? 0.12 : 0.10) * k), location: 0.0),
            .init(color: colors.accent.color(alpha: (isDark ? 0.24 : 0.20) * k), location: 1.0)
        ])
        ctx.fill(
            Path(CGRect(x: 0, y: water, width: w, height: max(0, h - water))),
            with: .linearGradient(waterGrad, startPoint: CGPoint(x: 0, y: water), endPoint: CGPoint(x: 0, y: h))
        )

        var reflCtx = ctx
        reflCtx.translateBy(x: 0, y: water)
        reflCtx.scaleBy(x: 1.0, y: -0.55)
        reflCtx.translateBy(x: 0, y: -water)
        reflCtx.fill(hills, with: .color(hillColor.color(alpha: 0.30)))

        let mistGrad = Gradient(stops: [
            .init(color: colors.highlight.color(alpha: 0.0), location: 0.0),
            .init(color: colors.highlight.color(alpha: (isDark ? 0.08 : 0.42) * k), location: 0.75),
            .init(color: colors.highlight.color(alpha: 0.0), location: 1.0)
        ])
        ctx.fill(
            Path(CGRect(x: 0, y: water - h * 0.08, width: w, height: h * 0.105)),
            with: .linearGradient(mistGrad, startPoint: CGPoint(x: 0, y: water - h * 0.08), endPoint: CGPoint(x: 0, y: water + h * 0.025))
        )

        var horizon = Path()
        horizon.move(to: CGPoint(x: 0, y: water))
        horizon.addLine(to: CGPoint(x: w, y: water))
        ctx.stroke(horizon, with: .color(colors.highlight.color(alpha: (isDark ? 0.16 : 0.40) * k)), lineWidth: max(0.8, 0.5 * s))

        // Water glints
        for i in 0..<10 {
            let gy = water + (h - water) * (0.15 + 0.75 * LiveSceneToolkit.hash(i, 89))
            let gx = w * LiveSceneToolkit.hash(i, 97) + sin(t * 0.3 + Double(i)) * 14.0 * s
            let len = (10.0 + 22.0 * LiveSceneToolkit.hash(i, 101)) * s
            let a = (0.5 + 0.5 * sin(t * 0.8 + Double(i) * 2.1)) * (isDark ? 0.22 : 0.50) * k
            var p = Path()
            p.move(to: CGPoint(x: gx - len / 2, y: gy))
            p.addLine(to: CGPoint(x: gx + len / 2, y: gy))
            ctx.stroke(p, with: .color(colors.highlight.color(alpha: a)), style: StrokeStyle(lineWidth: max(0.8, 0.6 * s), lineCap: .round))
        }

        // Expanding rings on water
        let rippleColor = isDark ? colors.highlight : colors.ink.lerp(to: colors.accent, 0.25)
        let rippleW = max(1.0, 0.55 * s)
        for i in 0..<14 {
            let period = 2.6 + 1.8 * LiveSceneToolkit.hash(i, 103)
            let clock = t / period + LiveSceneToolkit.hash(i, 107)
            let cycle = Int(floor(clock))
            let life = clock - Double(cycle)
            let rx = w * LiveSceneToolkit.hash(i * 31 + cycle, 109)
            let ry = water + (h - water) * (0.12 + 0.80 * LiveSceneToolkit.hash(i * 31 + cycle, 113))
            let depth = 0.6 + 0.4 * (ry - water) / max(1.0, h - water)
            let maxR = (12.0 + 18.0 * LiveSceneToolkit.hash(i, 127)) * s * depth
            let fade = pow(max(0.0, 1.0 - life), 1.5) * (isDark ? 0.42 : 0.40) * k
            for ring in 0..<2 {
                let l = life - Double(ring) * 0.22
                if l <= 0 { continue }
                let r = l * maxR
                let rect = CGRect(x: rx - r, y: ry - r * 0.28, width: r * 2, height: r * 0.56)
                ctx.stroke(Path(ellipseIn: rect), with: .color(rippleColor.color(alpha: fade * (1.0 - Double(ring) * 0.35))), lineWidth: rippleW)
            }
        }

        // Slanting rain streaks sized to 0.07s of fall so frames overlap smoothly at 30fps+
        let dropCount = min(rainDropSpecs.count, Int(Double(rainDropSpecs.count) * (0.55 + 0.45 * k)))
        let dropColor = isDark ? colors.highlight : colors.ink.lerp(to: colors.accent, 0.35)
        let streakSeconds = 0.07
        for i in 0..<dropCount {
            let spec = rainDropSpecs[i]
            let speed = h * spec.speedRatio
            let len = speed * streakSeconds
            let travel = water + len
            let y = LiveSceneToolkit.positiveMod(t * speed + spec.phase * travel, travel) - len
            let x = spec.xRatio * w + y * slant
            let headY = min(y + len, water)
            if headY <= y { continue }
            let mid = min(1.0, max(0.0, (y + headY) * 0.5 / h))
            let baseAlpha = (spec.isNear ? (isDark ? 0.38 : 0.60) : (isDark ? 0.22 : 0.38)) * k
            let alpha = baseAlpha * LiveSceneToolkit.calmMask(yn: mid, center: 0.46, halfSpan: 0.26, dip: 0.50)
            let rawW = spec.isNear ? max(1.4, 0.8 * s) : max(0.9, 0.5 * s)
            let strokeW = isDark ? rawW : rawW * 1.35
            var line = Path()
            line.move(to: CGPoint(x: x, y: y))
            line.addLine(to: CGPoint(x: x + (headY - y) * slant, y: headY))
            ctx.stroke(line, with: .color(dropColor.color(alpha: alpha)), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))
        }
    }

    // MARK: - 3. Palms ("Palms")

    private static let frondUnitPath: Path = buildPalmFrond(length: 100.0)
    private static let palmFrondLayout: [(side: Double, angle: Double, scale: Double)] = [
        (1, -78, 0.78), (1, -46, 0.95), (1, -16, 1.00), (1, 14, 0.86),
        (-1, -64, 0.88), (-1, -32, 1.00), (-1, -2, 0.94), (-1, 24, 0.80)
    ]

    private static func unitVec(_ dx: Double, _ dy: Double) -> (Double, Double) {
        let d = hypot(dx, dy)
        return d < 1e-4 ? (0, 0) : (dx / d, dy / d)
    }

    private static func buildPalmFrond(length len: Double) -> Path {
        var path = Path()
        let cx = len * 0.50, cy = -len * 0.20
        let p1x = len, p1y = len * 0.26
        func at(_ u: Double) -> (Double, Double) {
            let v = 1.0 - u
            return (cx * (2.0 * v * u) + p1x * (u * u), cy * (2.0 * v * u) + p1y * (u * u))
        }
        func tangent(_ u: Double) -> (Double, Double) {
            unitVec(cx * (2.0 * (1.0 - u)) + (p1x - cx) * (2.0 * u), cy * (2.0 * (1.0 - u)) + (p1y - cy) * (2.0 * u))
        }

        let n = 14
        var top: [CGPoint] = []
        var bot: [CGPoint] = []
        for i in 0...n {
            let u = Double(i) / Double(n)
            let (px, py) = at(u)
            let (tx, ty) = tangent(u)
            let (ux, uy) = (ty, -tx)
            let hw = len * (0.014 * (1.0 - u) + 0.003)
            top.append(CGPoint(x: px + ux * hw, y: py + uy * hw))
            bot.append(CGPoint(x: px - ux * hw, y: py - uy * hw))
        }
        path.move(to: top[0])
        for i in 1...n { path.addLine(to: top[i]) }
        for i in stride(from: n, through: 0, by: -1) { path.addLine(to: bot[i]) }
        path.closeSubpath()

        let leaflets = 18
        let bw = len * 0.012
        for j in 1...leaflets {
            let u = 0.08 + 0.90 * Double(j) / Double(leaflets)
            let (px, py) = at(u)
            let (tx, ty) = tangent(u)
            let (ux, uy) = (ty, -tx)
            let sz = len * (0.05 + 0.17 * pow(max(0.0, sin(u * .pi)), 0.7))
            let (dx, dy) = unitVec(tx * 0.42 - ux * 0.91, ty * 0.42 - uy * 0.91)
            let a = CGPoint(x: px + tx * bw, y: py + ty * bw)
            let b = CGPoint(x: px - tx * bw, y: py - ty * bw)
            path.move(to: a)
            path.addLine(to: CGPoint(x: px + dx * sz, y: py + dy * sz))
            path.addLine(to: b)
            path.closeSubpath()
            let (lx, ly) = unitVec(tx * 0.80 + ux * 0.60, ty * 0.80 + uy * 0.60)
            path.move(to: b)
            path.addLine(to: CGPoint(x: px + lx * sz * 0.62, y: py + ly * sz * 0.62))
            path.addLine(to: a)
            path.closeSubpath()
        }
        return path
    }

    private static func drawPalm(
        ctx: inout GraphicsContext,
        base: CGPoint,
        crown: CGPoint,
        bend: Double,
        length: Double,
        color: Color,
        ringColor: Color,
        ringWidth: Double,
        phase: Double,
        t: Double
    ) {
        let bx = Double(base.x), by = Double(base.y)
        let kx = Double(crown.x), ky = Double(crown.y)
        let cx = bx + (kx - bx) * 0.15 + bend
        let cy = (by + ky) * 0.5
        let n = 16
        let wBase = length * 0.080
        let wTop = length * 0.045
        var leftPts: [CGPoint] = []
        var rightPts: [CGPoint] = []
        leftPts.reserveCapacity(n + 1)
        rightPts.reserveCapacity(n + 1)

        for i in 0...n {
            let u = Double(i) / Double(n)
            let v = 1.0 - u
            let px = bx * (v * v) + cx * (2.0 * v * u) + kx * (u * u)
            let py = by * (v * v) + cy * (2.0 * v * u) + ky * (u * u)
            let (dx, dy) = unitVec((cx - bx) * (2.0 * v) + (kx - cx) * (2.0 * u), (cy - by) * (2.0 * v) + (ky - cy) * (2.0 * u))
            let (nx, ny) = (-dy, dx)
            let hw = wBase + (wTop - wBase) * u
            leftPts.append(CGPoint(x: px + nx * hw, y: py + ny * hw))
            rightPts.append(CGPoint(x: px - nx * hw, y: py - ny * hw))
        }

        var trunk = Path()
        trunk.move(to: leftPts[0])
        for i in 1...n { trunk.addLine(to: leftPts[i]) }
        for i in stride(from: n, through: 0, by: -1) { trunk.addLine(to: rightPts[i]) }
        trunk.closeSubpath()
        ctx.fill(trunk, with: .color(color))

        var rings = Path()
        for i in 1..<n {
            rings.move(to: leftPts[i])
            rings.addLine(to: rightPts[i])
        }
        ctx.stroke(rings, with: .color(ringColor), lineWidth: ringWidth)

        let scale = length / 100.0
        let gust = 0.65 + 0.35 * sin(t * 0.13 + phase)
        for (idx, f) in palmFrondLayout.enumerated() {
            let sway = sin(t * 0.55 + phase + Double(idx) * 0.69) * 2.6 * gust * (0.6 + 0.4 * f.scale)
            var fctx = ctx
            fctx.translateBy(x: kx, y: ky)
            fctx.scaleBy(x: f.side * scale * f.scale, y: scale * f.scale)
            fctx.rotate(by: .degrees(f.angle + sway))
            fctx.fill(frondUnitPath, with: .color(color))
        }

        let nut = length * 0.028
        for (ox, oy) in [(-0.030, 0.035), (0.025, 0.040), (0.0, 0.065)] {
            ctx.fill(
                Path(ellipseIn: CGRect(x: kx + length * ox - nut, y: ky + length * oy - nut, width: nut * 2, height: nut * 2)),
                with: .color(color)
            )
        }
    }

    static func drawPalms(
        ctx: inout GraphicsContext,
        size: CGSize,
        colors: LiveSceneDrawColors,
        t: Double,
        detail: Double
    ) {
        let w = Double(size.width)
        let h = Double(size.height)
        let k = min(1.35, max(0.40, detail))
        let isDark = colors.isDark
        let unit = min(w, h * 0.60)
        let s = min(w, h) / 400.0
        let behind = colors.skyLowerMid.lerp(to: colors.skyHorizon, 0.6)
        func blend(_ target: SceneRGB, _ amount: Double) -> SceneRGB {
            behind.lerp(to: target, min(1.0, max(0.0, amount * k)))
        }

        let farDuneColor = blend(colors.shade.lerp(to: colors.accent, 0.22), isDark ? 0.62 : 0.42)
        let groundColor = blend(colors.shade.lerp(to: colors.ink, 0.45), isDark ? 0.90 : 0.60)
        let nearPalm = blend(colors.ink, isDark ? 0.97 : 0.80)
        let backPalm = blend(colors.shade.lerp(to: colors.ink, 0.40), isDark ? 0.82 : 0.58)
        let farPalm = farDuneColor.lerp(to: nearPalm, 0.35)

        let breathe = 0.92 + 0.08 * sin(t * 0.20)
        LiveSceneToolkit.drawSoftDisc(
            ctx: &ctx,
            color: colors.accent,
            peakAlpha: (isDark ? 0.22 : 0.20) * k * breathe,
            cx: w * 0.5,
            cy: h * 0.84,
            radius: w * 0.70,
            scaleX: 1.5,
            scaleY: 0.60
        )

        let sunX = w * 0.70
        let sunY = h * 0.20
        let sunR = min(w, h) * 0.065
        let sunColor = isDark ? colors.highlight : colors.accent
        LiveSceneToolkit.drawSoftDisc(
            ctx: &ctx,
            color: sunColor,
            peakAlpha: (isDark ? 0.22 : 0.30) * k * breathe,
            cx: sunX,
            cy: sunY,
            radius: sunR * 5.5
        )
        ctx.fill(
            Path(ellipseIn: CGRect(x: sunX - sunR, y: sunY - sunR, width: sunR * 2, height: sunR * 2)),
            with: .color(sunColor.color(alpha: (isDark ? 0.88 : 0.62) * k))
        )

        var farDune = LiveSceneToolkit.smoothCurvePath(points: [
            CGPoint(x: 0, y: h * 0.835),
            CGPoint(x: w * 0.18, y: h * 0.815),
            CGPoint(x: w * 0.42, y: h * 0.840),
            CGPoint(x: w * 0.66, y: h * 0.808),
            CGPoint(x: w * 0.86, y: h * 0.830),
            CGPoint(x: w, y: h * 0.818)
        ])
        farDune.addLine(to: CGPoint(x: w, y: h))
        farDune.addLine(to: CGPoint(x: 0, y: h))
        farDune.closeSubpath()
        ctx.fill(farDune, with: .color(farDuneColor.color()))

        let ringRgb = isDark ? colors.shade : colors.highlight
        let ringAlpha = (isDark ? 0.45 : 0.30) * k
        let ringWidth = max(0.8, 0.5 * s)

        drawPalm(ctx: &ctx, base: CGPoint(x: w * 0.64, y: h * 0.865), crown: CGPoint(x: w * 0.655, y: h * 0.800), bend: w * 0.004, length: unit * 0.075, color: farPalm.color(), ringColor: ringRgb.color(alpha: ringAlpha * 0.6), ringWidth: ringWidth, phase: 2.1, t: t)
        drawPalm(ctx: &ctx, base: CGPoint(x: w * 0.30, y: h * 0.925), crown: CGPoint(x: w * 0.355, y: h * 0.790), bend: w * 0.012, length: unit * 0.14, color: backPalm.color(), ringColor: ringRgb.color(alpha: ringAlpha * 0.6), ringWidth: ringWidth, phase: 0.9, t: t)

        var ground = LiveSceneToolkit.smoothCurvePath(points: [
            CGPoint(x: 0, y: h * 0.895),
            CGPoint(x: w * 0.25, y: h * 0.905),
            CGPoint(x: w * 0.55, y: h * 0.896),
            CGPoint(x: w * 0.80, y: h * 0.902),
            CGPoint(x: w, y: h * 0.892)
        ])
        ground.addLine(to: CGPoint(x: w, y: h))
        ground.addLine(to: CGPoint(x: 0, y: h))
        ground.closeSubpath()
        ctx.fill(ground, with: .color(groundColor.color()))

        drawPalm(ctx: &ctx, base: CGPoint(x: -w * 0.02, y: h * 1.02), crown: CGPoint(x: w * 0.17, y: h * 0.700), bend: w * 0.05, length: unit * 0.24, color: nearPalm.color(), ringColor: ringRgb.color(alpha: ringAlpha), ringWidth: ringWidth, phase: 0.0, t: t)
        drawPalm(ctx: &ctx, base: CGPoint(x: w * 1.03, y: h * 1.02), crown: CGPoint(x: w * 0.86, y: h * 0.730), bend: -w * 0.04, length: unit * 0.21, color: nearPalm.color(), ringColor: ringRgb.color(alpha: ringAlpha), ringWidth: ringWidth, phase: 1.7, t: t)

        let moteColor = isDark ? colors.accent.lerp(to: SceneRGB(hex: 0xFFFFE2A8), 0.5) : colors.accent
        for i in 0..<18 {
            let rise = LiveSceneToolkit.positiveMod(t * (0.010 + 0.012 * LiveSceneToolkit.hash(i, 163)) + LiveSceneToolkit.hash(i, 167), 1.0)
            let y = h * (0.96 - rise * 0.30)
            let x = w * LiveSceneToolkit.hash(i, 173) + sin(t * 0.4 + Double(i) * 2.2) * 18.0 * s
            let tw = 0.5 + 0.5 * sin(t * (1.2 + LiveSceneToolkit.hash(i, 179)) + Double(i))
            let fade = sin(rise * .pi)
            let r = i % 4 == 0 ? 2.4 : 1.6
            ctx.fill(
                Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                with: .color(moteColor.color(alpha: (isDark ? 0.70 : 0.45) * k * tw * fade))
            )
        }
    }
}
