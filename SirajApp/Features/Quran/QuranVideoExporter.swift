import AVFoundation
import CoreGraphics
import CoreImage
import Foundation
import Observation
import SirajCore
import UIKit

enum QuranVideoBackground: Equatable, @unchecked Sendable {
    case scene(VideoScene)
    case clip(VideoClip)
    case photo(UIImage)
}

enum QuranVideoStatus: Equatable {
    case idle
    case fetching(done: Int, total: Int)
    case rendering(progress: Double)
    case ready(url: URL, shape: VideoShape)
    case failed(String)

    var isWorking: Bool {
        switch self {
        case .fetching, .rendering: return true
        default: return false
        }
    }
}

private struct VideoFrameMetrics {
    let textWidth: CGFloat
    let ayahSize: CGFloat
    let maxAyahHeight: CGFloat
    let centerY: CGFloat
    let underSize: CGFloat
    let maxUnderHeight: CGFloat
    let titleTop: CGFloat
    let titleSize: CGFloat
    let smallSize: CGFloat
    let reciterTop: CGFloat
    let markCenterY: CGFloat
    let markSize: CGFloat
    let iconSize: CGFloat

    static func resolve(shape: VideoShape, width w: CGFloat, height h: CGFloat, scale: CGFloat) -> VideoFrameMetrics {
        switch shape {
        case .story:
            return VideoFrameMetrics(
                textWidth: w * 0.84,
                ayahSize: w * 0.070 * scale,
                maxAyahHeight: h * 0.42,
                centerY: h * 0.485,
                underSize: w * 0.032 * scale,
                maxUnderHeight: h * 0.19,
                titleTop: h * 0.072,
                titleSize: w * 0.052,
                smallSize: w * 0.027,
                reciterTop: h * 0.855,
                markCenterY: h * 0.942,
                markSize: w * 0.024,
                iconSize: w * 0.042
            )
        case .square:
            return VideoFrameMetrics(
                textWidth: w * 0.84,
                ayahSize: w * 0.058 * scale,
                maxAyahHeight: h * 0.42,
                centerY: h * 0.495,
                underSize: w * 0.028 * scale,
                maxUnderHeight: h * 0.19,
                titleTop: h * 0.048,
                titleSize: w * 0.045,
                smallSize: w * 0.024,
                reciterTop: h * 0.848,
                markCenterY: h * 0.942,
                markSize: w * 0.023,
                iconSize: w * 0.040
            )
        case .wide:
            return VideoFrameMetrics(
                textWidth: w * 0.76,
                ayahSize: h * 0.068 * scale,
                maxAyahHeight: h * 0.43,
                centerY: h * 0.495,
                underSize: h * 0.031 * scale,
                maxUnderHeight: h * 0.18,
                titleTop: h * 0.046,
                titleSize: h * 0.048,
                smallSize: h * 0.026,
                reciterTop: h * 0.850,
                markCenterY: h * 0.942,
                markSize: h * 0.025,
                iconSize: h * 0.044
            )
        }
    }
}

final class QuranVideoRenderer {
    private struct PreparedPiece {
        let verseAttr: NSAttributedString
        let verseHeight: CGFloat
        let underAttr: NSAttributedString?
        let underHeight: CGFloat
        let startUs: Int64
        let endUs: Int64
        let part: Int
        let slot: CGFloat
        let verseGroupId: Int
    }

    private struct PreparedHeading {
        let titleText: String
        let titleAttr: NSAttributedString
        let titleHeight: CGFloat
        let rangeAttr: NSAttributedString?
        let rangeHeight: CGFloat
    }

    static let outroDurationUs: Int64 = 2_000_000
    private static let wordsScale: CGFloat = 1.5
    private static let fadeInSeconds: Double = 0.36
    private static let fadeOutSeconds: Double = 0.26
    private static let wordsFadeInSeconds: Double = 0.20
    private static let wordsFadeOutSeconds: Double = 0.14

    let width: Int
    let height: Int
    let script: VideoScript
    let background: QuranVideoBackground
    private let appIcon: SirajAppIconDefinition
    private let bgImage: CGImage?
    private let badgeImage: UIImage?
    private let shape: VideoShape
    private let metrics: VideoFrameMetrics
    private let side: Bool
    private let words: Bool
    private let verseWidth: CGFloat
    private let verseLeft: CGFloat
    private let labelLeft: CGFloat
    private let labelWidth: CGFloat
    private let sideLabelTop: CGFloat
    private let accent = UIColor(red: 0.922, green: 0.831, blue: 0.620, alpha: 1.0)
    private let headings: [PreparedHeading?]
    private let reciterAttr: NSAttributedString?
    private let reciterHeight: CGFloat
    private let markAttr: NSAttributedString?
    private let markSizeMeasured: CGSize
    private let markIsRTL: Bool
    private let outroStartUs: Int64?
    private let outroTitleAttr: NSAttributedString?
    private let outroTitleHeight: CGFloat
    private let outroSubAttr: NSAttributedString?
    private let outroSubHeight: CGFloat
    private let bandTop: CGFloat
    private let bandBottom: CGFloat
    private let pieces: [PreparedPiece]

    private static let maxParts = 8

    init(
        width: Int,
        height: Int,
        script: VideoScript,
        background: QuranVideoBackground,
        appName: String = "Siraj",
        appIcon: SirajAppIconDefinition = SirajAppIconCatalog.all[0]
    ) {
        self.width = max(1, width)
        self.height = max(1, height)
        self.script = script
        self.background = background
        self.appIcon = appIcon
        if height > width { self.shape = .story }
        else if height == width { self.shape = .square }
        else { self.shape = .wide }

        let w = CGFloat(self.width)
        let h = CGFloat(self.height)
        let scale = CGFloat(script.design.textSize.scale)
        let m = VideoFrameMetrics.resolve(shape: self.shape, width: w, height: h, scale: scale)
        self.metrics = m

        let isSide = script.design.layout == .side
        let isWords = script.design.layout == .words
        self.side = isSide
        self.words = isWords

        let vWidth: CGFloat = !isSide ? m.textWidth : (self.shape == .wide ? w * 0.56 : w * 0.84)
        self.verseWidth = vWidth
        self.verseLeft = isSide ? (w * 0.92 - vWidth) : (w - vWidth) / 2
        self.labelLeft = w * 0.08
        let lWidth: CGFloat = self.shape == .wide ? (w * 0.24) : (w * 0.84)
        self.labelWidth = lWidth

        switch background {
        case .scene:
            self.bgImage = nil
        case .clip(let clip):
            self.bgImage = UIImage(named: clip.previewImageAsset)?.cgImage
        case .photo(let img):
            self.bgImage = img.cgImage
        }

        let short = min(w, h)
        let shadow = Self.makeShadow(short: short)
        self.badgeImage = Self.renderSirajBadgeImage(
            pixelSize: max(128, Int((short * 0.24).rounded())),
            icon: appIcon
        )

        // Pre-measure headings for every passage
        let rawHeadings = [VideoHeading(surahTitle: script.labels.surahTitle, rangeLabel: script.labels.rangeLabel)] + script.labels.laterParts
        let effectiveTitleSize = m.titleSize * (isSide ? 0.80 : 1.0)
        let titleFont = UIFont(name: "Amiri-Regular", size: effectiveTitleSize) ?? UIFont.systemFont(ofSize: effectiveTitleSize, weight: .bold)
        let rangeFont = UIFont.systemFont(ofSize: m.smallSize, weight: .medium)
        var builtHeadings: [PreparedHeading?] = []
        for hItem in rawHeadings {
            let trimmedTitle = hItem.surahTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedTitle.isEmpty {
                builtHeadings.append(nil)
            } else {
                let (tAttr, tH) = Self.labelAttr(
                    trimmedTitle,
                    font: titleFont,
                    color: UIColor.white.withAlphaComponent(0.96),
                    shadow: shadow,
                    side: isSide,
                    maxWidth: isSide ? lWidth : m.textWidth
                )
                let rAttr: NSAttributedString?
                let rH: CGFloat
                let trimmedRange = hItem.rangeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmedRange.isEmpty {
                    let built = Self.labelAttr(
                        trimmedRange,
                        font: rangeFont,
                        color: UIColor.white.withAlphaComponent(0.72),
                        shadow: shadow,
                        side: isSide,
                        maxWidth: isSide ? lWidth : m.textWidth
                    )
                    rAttr = built.0
                    rH = built.1
                } else {
                    rAttr = nil
                    rH = 0
                }
                builtHeadings.append(PreparedHeading(
                    titleText: trimmedTitle,
                    titleAttr: tAttr,
                    titleHeight: tH,
                    rangeAttr: rAttr,
                    rangeHeight: rH
                ))
            }
        }
        self.headings = builtHeadings

        // Pre-measure reciter and bottom app watermark
        let recFont = UIFont.systemFont(ofSize: m.smallSize, weight: .semibold)
        let trimmedReciter = script.labels.reciterLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedReciter.isEmpty {
            let built = Self.labelAttr(
                trimmedReciter,
                font: recFont,
                color: UIColor.white.withAlphaComponent(0.84),
                shadow: shadow,
                side: isSide,
                maxWidth: isSide ? lWidth : m.textWidth
            )
            self.reciterAttr = built.0
            self.reciterHeight = built.1
        } else {
            self.reciterAttr = nil
            self.reciterHeight = 0
        }

        let markText = script.labels.madeWith.trimmingCharacters(in: .whitespacesAndNewlines)
        if !markText.isEmpty {
            let markFont = UIFont.systemFont(ofSize: m.markSize, weight: .semibold)
            let attr = Self.singleLineAttr(
                markText,
                font: markFont,
                color: UIColor.white.withAlphaComponent(0.78),
                shadow: shadow
            )
            let sz = attr.size()
            self.markAttr = attr
            self.markSizeMeasured = CGSize(width: min(m.textWidth - m.iconSize * 1.4, ceil(sz.width)), height: ceil(markFont.lineHeight))
            self.markIsRTL = Self.containsRTL(markText)
        } else {
            self.markAttr = nil
            self.markSizeMeasured = .zero
            self.markIsRTL = false
        }

        if let lastEnd = script.verses.last?.endUs, script.durationUs > lastEnd + 200_000 {
            self.outroStartUs = lastEnd
        } else {
            self.outroStartUs = nil
        }

        let cleanAppName = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanAppName.isEmpty {
            let outroTitleSize = short * 0.056
            let outroTitleFont: UIFont = Self.containsRTL(cleanAppName)
                ? (UIFont(name: "Amiri-Bold", size: outroTitleSize * 1.12)
                    ?? UIFont(name: "Amiri-Regular", size: outroTitleSize * 1.12)
                    ?? UIFont.systemFont(ofSize: outroTitleSize, weight: .bold))
                : UIFont.systemFont(ofSize: outroTitleSize, weight: .bold)
            self.outroTitleAttr = Self.singleLineAttr(
                cleanAppName,
                font: outroTitleFont,
                color: UIColor(red: 1.0, green: 0.988, blue: 0.957, alpha: 0.98),
                shadow: shadow
            )
            self.outroTitleHeight = ceil(outroTitleFont.lineHeight)
        } else {
            self.outroTitleAttr = nil
            self.outroTitleHeight = 0
        }

        if !markText.isEmpty {
            let outroSubFont = UIFont.systemFont(ofSize: short * 0.028, weight: .semibold)
            self.outroSubAttr = Self.singleLineAttr(
                markText,
                font: outroSubFont,
                color: UIColor.white.withAlphaComponent(0.82),
                shadow: shadow
            )
            self.outroSubHeight = ceil(outroSubFont.lineHeight)
        } else {
            self.outroSubAttr = nil
            self.outroSubHeight = 0
        }

        // Compute strict non-overlapping vertical verse band between header and footer
        let headerGap = m.ayahSize * 0.42
        let validHeadings = builtHeadings.compactMap { $0 }
        let markTopEdge = m.markCenterY - max(m.iconSize, self.markSizeMeasured.height) * 0.5
        if isSide {
            let recH = self.reciterHeight
            let candidates: [PreparedHeading?] = builtHeadings.isEmpty ? [nil] : builtHeadings
            let maxSideBlock = candidates.map { hd -> CGFloat in
                Self.sideBlockHeight(
                    heading: hd,
                    showSurahName: script.design.showSurahName,
                    showReciter: script.design.showReciter,
                    reciterHeight: recH,
                    metrics: m
                )
            }.max() ?? 0
            let sTop = self.shape == .wide ? (m.centerY - maxSideBlock * 0.5) : m.titleTop
            self.sideLabelTop = sTop
            self.bandTop = (self.shape == .wide || maxSideBlock == 0)
                ? (m.titleTop + headerGap * 0.5)
                : (sTop + maxSideBlock + headerGap)
            self.bandBottom = markTopEdge - m.ayahSize * 0.48
        } else {
            self.sideLabelTop = 0
            if script.design.showSurahName && !validHeadings.isEmpty {
                let maxHeaderBottom = validHeadings.map { hd -> CGFloat in
                    let ruleY = m.titleTop + hd.titleHeight + m.titleSize * 0.28
                    return ruleY + m.titleSize * 0.30 + hd.rangeHeight
                }.max() ?? m.titleTop
                self.bandTop = maxHeaderBottom + headerGap
            } else {
                self.bandTop = m.titleTop + headerGap * 0.5
            }

            let effectiveReciterTop = min(m.reciterTop, markTopEdge - self.reciterHeight - m.markSize * 0.65)
            if script.design.showReciter && self.reciterAttr != nil {
                self.bandBottom = effectiveReciterTop - m.ayahSize * 0.40
            } else {
                self.bandBottom = markTopEdge - m.ayahSize * 0.48
            }
        }

        self.pieces = Self.buildPieces(
            script: script,
            metrics: m,
            verseWidth: vWidth,
            bandHeight: max(m.ayahSize * 1.5, self.bandBottom - self.bandTop),
            side: isSide,
            words: isWords,
            shadow: shadow
        )
    }

    func draw(in ctx: CGContext, timeUs: Int64) {
        let w = CGFloat(width)
        let h = CGFloat(height)
        let short = min(w, h)
        let u = short / 1080.0
        let t = CGFloat(Double(timeUs) / 1_000_000.0)

        ctx.saveGState()

        // 1. Backdrop
        switch background {
        case .scene(.pattern):
            drawPatternBackdrop(ctx: ctx, w: w, h: h, u: u, t: t)
        case .scene(.plain):
            drawPlainBackdrop(ctx: ctx, w: w, h: h)
        case .clip, .photo:
            if let cg = bgImage {
                drawAspectFillImage(cg, in: CGRect(x: 0, y: 0, width: w, height: h), ctx: ctx)
            } else {
                drawPlainBackdrop(ctx: ctx, w: w, h: h)
            }
            drawPhotoVeil(ctx: ctx, w: w, h: h)
        }

        let contentAlpha: CGFloat
        let outroProgress: Double
        if let outroStartUs, timeUs >= outroStartUs {
            let sinceOutro = Double(timeUs - outroStartUs) / 1_000_000.0
            contentAlpha = CGFloat(1.0 - smoothstep(sinceOutro / 0.35))
            outroProgress = smoothstep((sinceOutro - 0.16) / 0.50)
        } else {
            contentAlpha = 1.0
            outroProgress = 0.0
        }

        if contentAlpha > 0.01 {
            let fadingContent = contentAlpha < 0.99
            if fadingContent {
                ctx.saveGState()
                ctx.setAlpha(contentAlpha)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            }

            let pieceIdx = pieceIndex(at: timeUs)

            // 2. Header or side label column
            if side {
                drawSideLabels(ctx: ctx, timeUs: timeUs, activePieceIndex: pieceIdx, short: short)
            } else if script.design.showSurahName {
                drawHeader(ctx: ctx, timeUs: timeUs, activePieceIndex: pieceIdx, w: w, short: short)
            }

            // 3. Active Verse + optional under-text strictly clipped to the safe middle band
            if let idx = pieceIdx {
                let piece = pieces[idx]
                let before = idx > 0 ? pieces[idx - 1] : nil
                let after = idx + 1 < pieces.count ? pieces[idx + 1] : nil
                let sinceStart = Double(timeUs - piece.startUs) / 1_000_000.0
                let untilEnd = Double(piece.endUs - timeUs) / 1_000_000.0
                let fadeIn = before == nil ? 1.0 : smoothstep(sinceStart / (words ? Self.wordsFadeInSeconds : Self.fadeInSeconds))
                let fadeOut = after == nil ? 1.0 : smoothstep(untilEnd / (words ? Self.wordsFadeOutSeconds : Self.fadeOutSeconds))
                let alpha = CGFloat(min(fadeIn, fadeOut))

                let underChangesIn = before == nil || before?.verseGroupId != piece.verseGroupId
                let underChangesOut = after == nil || after?.verseGroupId != piece.verseGroupId
                let underAlpha = CGFloat(min(underChangesIn ? fadeIn : 1.0, underChangesOut ? fadeOut : 1.0))

                if bandBottom > bandTop && (alpha > 0.01 || (piece.underAttr != nil && underAlpha > 0.01)) {
                    let underGap: CGFloat = piece.underAttr != nil ? metrics.ayahSize * 0.48 : 0
                    let totalH = piece.slot + underGap + piece.underHeight
                    let availableH = bandBottom - bandTop
                    let idealTop = metrics.centerY - totalH / 2
                    let clampedTop = max(bandTop, min(bandBottom - totalH, idealTop))
                    let rise = words ? 0 : CGFloat(1.0 - fadeIn) * short * 0.012
                    let top = totalH <= availableH ? clampedTop : bandTop
                    let wordsTop = (side ? top + piece.underHeight + underGap : top) + (piece.slot - piece.verseHeight) * 0.5 + rise
                    let underTop = (side ? top : top + piece.slot + underGap) + (underChangesIn ? rise : 0)

                    ctx.saveGState()
                    ctx.clip(to: CGRect(x: 0, y: bandTop, width: w, height: availableH))

                    if alpha > 0.01 {
                        let needsLayer = alpha < 0.99
                        if needsLayer {
                            ctx.saveGState()
                            ctx.setAlpha(alpha)
                            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                        }
                        if words {
                            let grow = CGFloat(0.94 + 0.06 * fadeIn)
                            let cx = verseLeft + verseWidth * 0.5
                            let cy = wordsTop + piece.verseHeight * 0.5
                            ctx.saveGState()
                            ctx.translateBy(x: cx, y: cy)
                            ctx.scaleBy(x: grow, y: grow)
                            ctx.translateBy(x: -cx, y: -cy)
                            drawAttributed(
                                piece.verseAttr,
                                in: CGRect(x: verseLeft, y: wordsTop, width: verseWidth, height: piece.verseHeight + 4),
                                ctx: ctx
                            )
                            ctx.restoreGState()
                        } else {
                            drawAttributed(
                                piece.verseAttr,
                                in: CGRect(x: verseLeft, y: wordsTop, width: verseWidth, height: piece.verseHeight + 4),
                                ctx: ctx
                            )
                        }
                        if needsLayer {
                            ctx.endTransparencyLayer()
                            ctx.restoreGState()
                        }
                    }

                    if let underAttr = piece.underAttr, underAlpha > 0.01 {
                        let underMaxH = max(0, bandBottom - underTop)
                        if underMaxH > 2 {
                            let needsUnderLayer = underAlpha < 0.99
                            if needsUnderLayer {
                                ctx.saveGState()
                                ctx.setAlpha(underAlpha)
                                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                            }
                            drawAttributed(
                                underAttr,
                                in: CGRect(x: verseLeft, y: underTop, width: verseWidth, height: min(piece.underHeight + 4, underMaxH)),
                                ctx: ctx
                            )
                            if needsUnderLayer {
                                ctx.endTransparencyLayer()
                                ctx.restoreGState()
                            }
                        }
                    }

                    ctx.restoreGState()
                }
            }

            // 4. Footer (Reciter line strictly above compact bottom watermark lockup)
            drawFooter(ctx: ctx, w: w)

            if fadingContent {
                ctx.endTransparencyLayer()
                ctx.restoreGState()
            }
        }

        // 5. Closing Siraj logo card after recitation ends
        if outroProgress > 0.01 {
            drawOutro(ctx: ctx, w: w, h: h, short: short, progress: outroProgress)
        }

        ctx.restoreGState()
    }

    private func headingFade(index: Int?, timeUs: Int64, heading: PreparedHeading) -> (alpha: CGFloat, titleChanges: Bool) {
        guard let idx = index, idx >= 0, idx < pieces.count else { return (1.0, false) }
        let piece = pieces[idx]
        var alpha = 1.0
        var titleChanges = false
        if idx > 0 {
            let before = pieces[idx - 1]
            if before.part != piece.part {
                alpha = min(alpha, smoothstep(Double(timeUs - piece.startUs) / 1_000_000.0 / Self.fadeInSeconds))
                let prevTitle = before.part >= 0 && before.part < headings.count ? headings[before.part]?.titleText : nil
                if prevTitle != heading.titleText { titleChanges = true }
            }
        }
        if idx + 1 < pieces.count {
            let after = pieces[idx + 1]
            if after.part != piece.part {
                alpha = min(alpha, smoothstep(Double(piece.endUs - timeUs) / 1_000_000.0 / Self.fadeOutSeconds))
                let nextTitle = after.part >= 0 && after.part < headings.count ? headings[after.part]?.titleText : nil
                if nextTitle != heading.titleText { titleChanges = true }
            }
        }
        return (CGFloat(alpha), titleChanges)
    }

    private func drawHeader(ctx: CGContext, timeUs: Int64, activePieceIndex: Int?, w: CGFloat, short: CGFloat) {
        let part = activePieceIndex.map { pieces[$0].part } ?? 0
        guard part >= 0, part < headings.count, let hd = headings[part] else { return }
        let (alpha, titleChanges) = headingFade(index: activePieceIndex, timeUs: timeUs, heading: hd)
        if alpha <= 0.01 && titleChanges { return }
        let titleAlpha: CGFloat = titleChanges ? alpha : 1.0
        let x = (w - metrics.textWidth) / 2
        let ruleY = metrics.titleTop + hd.titleHeight + metrics.titleSize * 0.28

        let layerTitle = titleAlpha < 0.99
        if layerTitle {
            ctx.saveGState()
            ctx.setAlpha(titleAlpha)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        drawAttributed(hd.titleAttr, in: CGRect(x: x, y: metrics.titleTop, width: metrics.textWidth, height: hd.titleHeight + 2), ctx: ctx)

        let half = metrics.titleSize * 2.0
        let gap = metrics.titleSize * 0.22
        let cx = w / 2
        ctx.saveGState()
        ctx.setStrokeColor(accent.withAlphaComponent(0.47).cgColor)
        ctx.setLineWidth(max(0.75, short * 0.0016))
        ctx.move(to: CGPoint(x: cx - half, y: ruleY))
        ctx.addLine(to: CGPoint(x: cx - gap * 1.6, y: ruleY))
        ctx.move(to: CGPoint(x: cx + gap * 1.6, y: ruleY))
        ctx.addLine(to: CGPoint(x: cx + half, y: ruleY))
        ctx.strokePath()

        ctx.setFillColor(accent.withAlphaComponent(0.70).cgColor)
        ctx.translateBy(x: cx, y: ruleY)
        ctx.rotate(by: .pi / 4)
        ctx.fill(CGRect(x: -gap * 0.42, y: -gap * 0.42, width: gap * 0.84, height: gap * 0.84))
        ctx.restoreGState()
        if layerTitle {
            ctx.endTransparencyLayer()
            ctx.restoreGState()
        }

        if let rangeAttr = hd.rangeAttr, alpha > 0.01 {
            let layerRange = alpha < 0.99
            if layerRange {
                ctx.saveGState()
                ctx.setAlpha(alpha)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            drawAttributed(
                rangeAttr,
                in: CGRect(x: x, y: ruleY + metrics.titleSize * 0.30, width: metrics.textWidth, height: hd.rangeHeight + 2),
                ctx: ctx
            )
            if layerRange {
                ctx.endTransparencyLayer()
                ctx.restoreGState()
            }
        }
    }

    private func drawSideLabels(ctx: CGContext, timeUs: Int64, activePieceIndex: Int?, short: CGFloat) {
        let part = activePieceIndex.map { pieces[$0].part } ?? 0
        let hd: PreparedHeading? = (part >= 0 && part < headings.count) ? headings[part] : nil
        var y = sideLabelTop

        if script.design.showSurahName, let hd {
            let (alpha, titleChanges) = headingFade(index: activePieceIndex, timeUs: timeUs, heading: hd)
            let titleAlpha: CGFloat = titleChanges ? alpha : 1.0
            let ruleY = y + hd.titleHeight + metrics.titleSize * 0.25

            if titleAlpha > 0.01 {
                let layered = titleAlpha < 0.99
                if layered {
                    ctx.saveGState()
                    ctx.setAlpha(titleAlpha)
                    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                }
                drawAttributed(hd.titleAttr, in: CGRect(x: labelLeft, y: y, width: labelWidth, height: hd.titleHeight + 2), ctx: ctx)
                ctx.saveGState()
                ctx.setStrokeColor(accent.withAlphaComponent(0.58).cgColor)
                ctx.setLineWidth(max(1.0, short * 0.0018))
                ctx.move(to: CGPoint(x: labelLeft, y: ruleY))
                ctx.addLine(to: CGPoint(x: labelLeft + metrics.titleSize * 1.6, y: ruleY))
                ctx.strokePath()
                ctx.restoreGState()
                if layered {
                    ctx.endTransparencyLayer()
                    ctx.restoreGState()
                }
            }
            y = ruleY + metrics.titleSize * 0.25
            if let rangeAttr = hd.rangeAttr {
                if alpha > 0.01 {
                    let layered = alpha < 0.99
                    if layered {
                        ctx.saveGState()
                        ctx.setAlpha(alpha)
                        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                    }
                    drawAttributed(rangeAttr, in: CGRect(x: labelLeft, y: y, width: labelWidth, height: hd.rangeHeight + 2), ctx: ctx)
                    if layered {
                        ctx.endTransparencyLayer()
                        ctx.restoreGState()
                    }
                }
                y += hd.rangeHeight
            }
        }

        if script.design.showReciter, let reciterAttr {
            if y > sideLabelTop { y += metrics.smallSize * 0.9 }
            drawAttributed(reciterAttr, in: CGRect(x: labelLeft, y: y, width: labelWidth, height: reciterHeight + 2), ctx: ctx)
        }
    }

    private func drawFooter(ctx: CGContext, w: CGFloat) {
        let markTopEdge = metrics.markCenterY - max(metrics.iconSize, markSizeMeasured.height) * 0.5
        let effectiveReciterTop = min(metrics.reciterTop, markTopEdge - reciterHeight - metrics.markSize * 0.65)

        if !side && script.design.showReciter, let reciterAttr {
            let x = (w - metrics.textWidth) / 2
            drawAttributed(
                reciterAttr,
                in: CGRect(x: x, y: effectiveReciterTop, width: metrics.textWidth, height: reciterHeight + 2),
                ctx: ctx
            )
        }

        if let markAttr {
            let iconSize = metrics.iconSize
            let spacing = iconSize * 0.30
            let totalWidth = iconSize + spacing + markSizeMeasured.width
            let left = side ? labelLeft : (w - totalWidth) / 2
            let iconLeft = markIsRTL ? (left + markSizeMeasured.width + spacing) : left
            let textLeft = markIsRTL ? left : (left + iconSize + spacing)
            let iconRect = CGRect(x: iconLeft, y: metrics.markCenterY - iconSize / 2, width: iconSize, height: iconSize)

            drawSirajBadge(in: iconRect, ctx: ctx)

            let textRect = CGRect(
                x: textLeft,
                y: metrics.markCenterY - markSizeMeasured.height / 2,
                width: markSizeMeasured.width + 2,
                height: markSizeMeasured.height + 2
            )
            drawAttributed(markAttr, in: textRect, ctx: ctx)
        }
    }

    private func drawOutro(ctx: CGContext, w: CGFloat, h: CGFloat, short: CGFloat, progress: Double) {
        let alpha = CGFloat(progress)
        let badgeBase = short * 0.22
        let badgeScale = CGFloat(0.90 + 0.10 * progress)
        let rise = CGFloat(1.0 - progress) * short * 0.016
        let gap1 = short * 0.036
        let gap2 = short * 0.024
        let ruleGap = short * 0.016
        let gap3 = short * 0.024

        var totalH = badgeBase
        if outroTitleAttr != nil { totalH += gap1 + outroTitleHeight }
        totalH += gap2 + ruleGap
        if outroSubAttr != nil { totalH += gap3 + outroSubHeight }

        let topY = (h - totalH) * 0.5 + rise
        let cx = w * 0.5
        let badgeCenterY = topY + badgeBase * 0.5

        ctx.saveGState()
        let needsLayer = alpha < 0.99
        if needsLayer {
            ctx.setAlpha(alpha)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        }

        // Soft ambient glow behind the closing Siraj icon
        let cs = CGColorSpaceCreateDeviceRGB()
        let haloColors = [
            accent.withAlphaComponent(0.28).cgColor,
            Self.uiColor(argb: appIcon.centerColor).withAlphaComponent(0.24).cgColor,
            UIColor.clear.cgColor
        ] as CFArray
        if let halo = CGGradient(colorsSpace: cs, colors: haloColors, locations: [0, 0.45, 1]) {
            let center = CGPoint(x: cx, y: badgeCenterY)
            ctx.drawRadialGradient(
                halo,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: badgeBase * 1.45,
                options: []
            )
        }

        let drawnBadge = badgeBase * badgeScale
        let badgeRect = CGRect(
            x: cx - drawnBadge * 0.5,
            y: badgeCenterY - drawnBadge * 0.5,
            width: drawnBadge,
            height: drawnBadge
        )
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: short * 0.010),
            blur: short * 0.028,
            color: UIColor.black.withAlphaComponent(0.48).cgColor
        )
        drawSirajBadge(in: badgeRect, ctx: ctx)
        ctx.restoreGState()

        var y = topY + badgeBase
        if let outroTitleAttr {
            y += gap1
            let x = (w - metrics.textWidth) * 0.5
            drawAttributed(
                outroTitleAttr,
                in: CGRect(x: x, y: y, width: metrics.textWidth, height: outroTitleHeight + 4),
                ctx: ctx
            )
            y += outroTitleHeight
        }

        let ruleY = y + gap2 + ruleGap * 0.5
        let half = short * 0.14
        let dGap = short * 0.016
        ctx.saveGState()
        ctx.setStrokeColor(accent.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(max(0.85, short * 0.0018))
        ctx.move(to: CGPoint(x: cx - half, y: ruleY))
        ctx.addLine(to: CGPoint(x: cx - dGap * 1.5, y: ruleY))
        ctx.move(to: CGPoint(x: cx + dGap * 1.5, y: ruleY))
        ctx.addLine(to: CGPoint(x: cx + half, y: ruleY))
        ctx.strokePath()

        let diamond = short * 0.011
        ctx.setFillColor(accent.withAlphaComponent(0.82).cgColor)
        ctx.translateBy(x: cx, y: ruleY)
        ctx.rotate(by: .pi / 4)
        ctx.fill(CGRect(x: -diamond * 0.5, y: -diamond * 0.5, width: diamond, height: diamond))
        ctx.restoreGState()

        y += gap2 + ruleGap
        if let outroSubAttr {
            y += gap3
            let x = (w - metrics.textWidth) * 0.5
            drawAttributed(
                outroSubAttr,
                in: CGRect(x: x, y: y, width: metrics.textWidth, height: outroSubHeight + 4),
                ctx: ctx
            )
        }

        if needsLayer {
            ctx.endTransparencyLayer()
        }
        ctx.restoreGState()
    }

    private func drawSirajBadge(in rect: CGRect, ctx: CGContext) {
        if let badgeImage {
            ctx.saveGState()
            ctx.interpolationQuality = .high
            UIGraphicsPushContext(ctx)
            badgeImage.draw(in: rect)
            UIGraphicsPopContext()
            ctx.restoreGState()
            return
        }
        ctx.saveGState()
        let path = UIBezierPath(roundedRect: rect, cornerRadius: rect.width * 0.225).cgPath
        ctx.addPath(path)
        ctx.setFillColor(Self.uiColor(argb: appIcon.centerColor).cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func renderSirajBadgeImage(pixelSize: Int, icon: SirajAppIconDefinition) -> UIImage? {
        let side = max(32, pixelSize)
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { rendererCtx in
            let cg = rendererCtx.cgContext
            let rect = CGRect(origin: .zero, size: size)
            let corner = CGFloat(side) * 0.225
            let badgePath = UIBezierPath(roundedRect: rect, cornerRadius: corner).cgPath

            cg.saveGState()
            cg.addPath(badgePath)
            cg.clip()
            let cs = CGColorSpaceCreateDeviceRGB()
            let colors = [
                uiColor(argb: icon.centerColor).cgColor,
                uiColor(argb: icon.midColor).cgColor,
                uiColor(argb: icon.edgeColor).cgColor
            ] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.55, 1]) {
                let center = CGPoint(x: rect.width * 0.5, y: rect.height * 0.46)
                cg.drawRadialGradient(
                    grad,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: rect.width * 0.68,
                    options: .drawsAfterEndLocation
                )
            }
            cg.restoreGState()

            let emblemH = CGFloat(side) * 0.62
            let emblemW = emblemH * 0.96905
            let emblemRect = CGRect(
                x: (CGFloat(side) - emblemW) * 0.5,
                y: (CGFloat(side) - emblemH) * 0.5,
                width: emblemW,
                height: emblemH
            )
            let emblemColor = uiColor(argb: icon.emblemColor)
            if let rawEmblem = UIImage(named: "ic_siraj_emblem") {
                // Draw the SVG alpha silhouette into a layer and tint via sourceIn so the vector stays crisp at any export size.
                cg.saveGState()
                cg.beginTransparencyLayer(in: emblemRect, auxiliaryInfo: nil)
                rawEmblem.withRenderingMode(.alwaysOriginal).draw(in: emblemRect)
                cg.setBlendMode(.sourceIn)
                cg.setFillColor(emblemColor.cgColor)
                cg.fill(emblemRect)
                cg.endTransparencyLayer()
                cg.restoreGState()
            } else {
                cg.saveGState()
                cg.setFillColor(emblemColor.cgColor)
                cg.translateBy(x: emblemRect.midX, y: emblemRect.midY)
                cg.rotate(by: .pi / 4)
                let r = emblemH * 0.34
                cg.fill(CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                cg.restoreGState()
            }

            let strokeWidth = max(1.0, CGFloat(side) * 0.015)
            let borderRect = rect.insetBy(dx: strokeWidth * 0.5, dy: strokeWidth * 0.5)
            let borderPath = UIBezierPath(
                roundedRect: borderRect,
                cornerRadius: max(1, corner - strokeWidth * 0.5)
            ).cgPath
            cg.saveGState()
            cg.addPath(borderPath)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(icon.isLightGround ? 0.35 : 0.24).cgColor)
            cg.setLineWidth(strokeWidth)
            cg.strokePath()
            cg.restoreGState()
        }
    }

    private static func uiColor(argb: UInt32) -> UIColor {
        let a = CGFloat((argb >> 24) & 0xFF) / 255.0
        let r = CGFloat((argb >> 16) & 0xFF) / 255.0
        let g = CGFloat((argb >> 8) & 0xFF) / 255.0
        let b = CGFloat(argb & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: a)
    }

    private func pieceIndex(at timeUs: Int64) -> Int? {
        guard !pieces.isEmpty else { return nil }
        var lo = 0
        var hi = pieces.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if pieces[mid].startUs <= timeUs { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    private static func sideBlockHeight(
        heading: PreparedHeading?,
        showSurahName: Bool,
        showReciter: Bool,
        reciterHeight: CGFloat,
        metrics m: VideoFrameMetrics
    ) -> CGFloat {
        var y: CGFloat = 0
        if showSurahName, let heading {
            y += heading.titleHeight + m.titleSize * 0.50
            if heading.rangeAttr != nil { y += heading.rangeHeight }
        }
        if showReciter && reciterHeight > 0 {
            if y > 0 { y += m.smallSize * 0.90 }
            y += reciterHeight
        }
        return y
    }

    private static func buildPieces(
        script: VideoScript,
        metrics m: VideoFrameMetrics,
        verseWidth: CGFloat,
        bandHeight: CGFloat,
        side: Bool,
        words: Bool,
        shadow: NSShadow
    ) -> [PreparedPiece] {
        var out: [PreparedPiece] = []
        let underGap = m.ayahSize * 0.48
        let alignment: NSTextAlignment = side ? .right : .center

        for (verseIdx, verse) in script.verses.enumerated() {
            let underFit: (NSAttributedString, CGFloat)?
            if script.design.under != .none, let rawUnder = verse.under?.trimmingCharacters(in: .whitespacesAndNewlines), !rawUnder.isEmpty {
                underFit = fitUnder(
                    text: rawUnder,
                    baseSize: m.underSize * (side ? 0.88 : 1.0),
                    maxWidth: verseWidth,
                    maxHeight: min(m.maxUnderHeight, bandHeight * 0.36),
                    isRTL: script.labels.underIsRtl,
                    side: side,
                    shadow: shadow
                )
            } else {
                underFit = nil
            }

            let room = max(m.ayahSize * 1.4, min(m.maxAyahHeight, bandHeight - (underFit.map { $0.1 + underGap } ?? 0)))
            let segments = words
                ? wordGroups(
                    text: verse.text,
                    number: verse.number,
                    baseSize: m.ayahSize,
                    maxWidth: verseWidth,
                    maxHeight: room,
                    shadow: shadow
                )
                : splitVerseToFit(
                    text: verse.text,
                    number: verse.number,
                    baseSize: m.ayahSize,
                    maxWidth: verseWidth,
                    maxHeight: room,
                    alignment: alignment,
                    shadow: shadow
                )

            let slot = segments.map(\.height).max() ?? 0
            let totalWeight = max(1, segments.reduce(0) { $0 + $1.weight })
            let span = max(1, verse.endUs - verse.startUs)
            var done = 0
            for seg in segments {
                let start = verse.startUs + span * Int64(done) / Int64(totalWeight)
                done += seg.weight
                let end = verse.startUs + span * Int64(done) / Int64(totalWeight)
                out.append(PreparedPiece(
                    verseAttr: seg.attr,
                    verseHeight: seg.height,
                    underAttr: underFit?.0,
                    underHeight: underFit?.1 ?? 0,
                    startUs: start,
                    endUs: end,
                    part: verse.part,
                    slot: slot,
                    verseGroupId: verseIdx
                ))
            }
        }
        return out
    }

    private static func wordGroups(
        text: String,
        number: Int,
        baseSize: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        shadow: NSShadow
    ) -> [(attr: NSAttributedString, height: CGFloat, weight: Int)] {
        let all = joinPauseSigns(text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").map(String.init))
        guard !all.isEmpty else { return [] }
        let groups = balanceWords(all, count: max(1, (all.count + 1) / 2))
        return groups.enumerated().map { idx, group in
            let num = idx == groups.count - 1 ? number : 0
            var chosenSize = baseSize * wordsScale
            var built = buildAyahAttr(words: group, number: num, size: chosenSize, maxWidth: maxWidth, alignment: .center, shadow: shadow)
            for factor in [CGFloat(0.86), 0.74, 0.64] {
                if built.height <= min(maxHeight, built.lineHeight * 1.45) { break }
                chosenSize = baseSize * wordsScale * factor
                built = buildAyahAttr(words: group, number: num, size: chosenSize, maxWidth: maxWidth, alignment: .center, shadow: shadow)
            }
            return (built.attr, built.height, max(1, group.reduce(0) { $0 + $1.count }))
        }
    }

    private static func splitVerseToFit(
        text: String,
        number: Int,
        baseSize: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        alignment: NSTextAlignment,
        shadow: NSShadow
    ) -> [(attr: NSAttributedString, height: CGFloat, weight: Int)] {
        let words = joinPauseSigns(text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").map(String.init))
        guard !words.isEmpty else { return [] }

        for factor in [CGFloat(1.0), 0.92, 0.84, 0.76] {
            let built = buildAyahAttr(words: words, number: number, size: baseSize * factor, maxWidth: maxWidth, alignment: alignment, shadow: shadow)
            if built.height <= maxHeight {
                return [(built.attr, built.height, max(1, words.reduce(0) { $0 + $1.count }))]
            }
        }

        let splitSize = baseSize * 0.86
        for count in 2...maxParts {
            if count > words.count { break }
            let groups = balanceWords(words, count: count)
            let builtGroups = groups.enumerated().map { idx, grp in
                buildAyahAttr(
                    words: grp,
                    number: idx == groups.count - 1 ? number : 0,
                    size: splitSize,
                    maxWidth: maxWidth,
                    alignment: alignment,
                    shadow: shadow
                )
            }
            if builtGroups.allSatisfy({ $0.height <= maxHeight }) || count == maxParts || count == words.count {
                return zip(builtGroups, groups).map { b, grp in
                    (b.attr, b.height, max(1, grp.reduce(0) { $0 + $1.count }))
                }
            }
        }

        let fallback = buildAyahAttr(words: words, number: number, size: baseSize * 0.72, maxWidth: maxWidth, alignment: alignment, shadow: shadow)
        return [(fallback.attr, fallback.height, max(1, words.reduce(0) { $0 + $1.count }))]
    }

    private static func buildAyahAttr(
        words: [String],
        number: Int,
        size: CGFloat,
        maxWidth: CGFloat,
        alignment: NSTextAlignment,
        shadow: NSShadow
    ) -> (attr: NSAttributedString, height: CGFloat, lineHeight: CGFloat) {
        let clean = DigitalKhattText.forDisplay(words.joined(separator: " "))
        let display: String
        if number > 0 {
            let digits = DigitFormatter.localizeDigits(String(number), eastern: true, lang: "ar")
            display = "\(clean)\u{200F} \u{2060}\u{06DD}\(digits)"
        } else {
            display = clean
        }

        let font = UIFont(name: "DigitalKhattOldMadinaRegular", size: size)
            ?? UIFont(name: "Amiri-Regular", size: size)
            ?? UIFont.systemFont(ofSize: size)
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineSpacing = size * 0.24
        style.lineBreakMode = .byWordWrapping
        style.baseWritingDirection = .rightToLeft

        let attr = NSAttributedString(string: display, attributes: [
            .font: font,
            .foregroundColor: UIColor(red: 1.0, green: 0.988, blue: 0.957, alpha: 1.0),
            .paragraphStyle: style,
            .shadow: shadow
        ])
        let bounds = attr.boundingRect(
            with: CGSize(width: maxWidth, height: 10_000),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return (attr, ceil(bounds.height), ceil(font.lineHeight + style.lineSpacing))
    }

    private static func fitUnder(
        text: String,
        baseSize: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        isRTL: Bool,
        side: Bool,
        shadow: NSShadow
    ) -> (NSAttributedString, CGFloat) {
        var size = baseSize
        for attempt in 0..<4 {
            let font = isRTL
                ? (UIFont(name: "Amiri-Regular", size: size * 1.08) ?? UIFont.systemFont(ofSize: size))
                : UIFont.systemFont(ofSize: size, weight: .regular)
            let style = NSMutableParagraphStyle()
            style.alignment = side ? (isRTL ? .right : .left) : .center
            style.lineSpacing = size * 0.22
            style.lineBreakMode = attempt == 3 ? .byTruncatingTail : .byWordWrapping
            style.baseWritingDirection = isRTL ? .rightToLeft : .natural
            var attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor.white.withAlphaComponent(side ? 0.84 : 0.88),
                .paragraphStyle: style,
                .shadow: shadow
            ]
            if side && !isRTL {
                attrs[.kern] = size * 0.05
            }
            let attr = NSAttributedString(string: text, attributes: attrs)
            let bounds = attr.boundingRect(
                with: CGSize(width: maxWidth, height: 10_000),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            )
            let h = ceil(bounds.height)
            if h <= maxHeight || attempt == 3 {
                return (attr, min(h, maxHeight))
            }
            size *= 0.88
        }
        return (NSAttributedString(string: text), maxHeight)
    }

    private static func labelAttr(
        _ text: String,
        font: UIFont,
        color: UIColor,
        shadow: NSShadow,
        side: Bool,
        maxWidth: CGFloat
    ) -> (NSAttributedString, CGFloat) {
        if !side {
            return (singleLineAttr(text, font: font, color: color, shadow: shadow), ceil(font.lineHeight))
        }
        let rtl = containsRTL(text)
        let style = NSMutableParagraphStyle()
        style.alignment = .left
        style.lineBreakMode = .byWordWrapping
        style.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style,
            .shadow: shadow
        ]
        if !rtl {
            attrs[.kern] = font.pointSize * 0.06
        }
        let attr = NSAttributedString(string: text, attributes: attrs)
        let maxTwoLines = ceil(font.lineHeight * 2.15)
        let bounds = attr.boundingRect(
            with: CGSize(width: maxWidth, height: maxTwoLines),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return (attr, min(ceil(bounds.height), maxTwoLines))
    }

    private static func singleLineAttr(
        _ text: String,
        font: UIFont,
        color: UIColor,
        shadow: NSShadow
    ) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        style.baseWritingDirection = containsRTL(text) ? .rightToLeft : .natural
        return NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style,
            .shadow: shadow
        ])
    }

    private static func makeShadow(short: CGFloat) -> NSShadow {
        let s = NSShadow()
        s.shadowBlurRadius = max(1.0, short * 0.008)
        s.shadowOffset = CGSize(width: 0, height: max(0.5, short * 0.0022))
        s.shadowColor = UIColor.black.withAlphaComponent(0.60)
        return s
    }

    private static func containsRTL(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x0590...0x08FF).contains(scalar.value) || (0xFB50...0xFDFF).contains(scalar.value) || (0xFE70...0xFEFF).contains(scalar.value)
        }
    }

    /// Keep Quranic pause signs attached to the preceding word so a split segment never starts with one.
    private static func joinPauseSigns(_ words: [String]) -> [String] {
        var out: [String] = []
        out.reserveCapacity(words.count)
        for word in words {
            let hasLetter = word.unicodeScalars.contains { CharacterSet.letters.contains($0) }
            let hasMark = word.unicodeScalars.contains { CharacterSet.nonBaseCharacters.contains($0) }
            if !hasLetter && hasMark, !out.isEmpty {
                out[out.count - 1] += " " + word
            } else {
                out.append(word)
            }
        }
        return out
    }

    private static func balanceWords(_ words: [String], count: Int) -> [[String]] {
        let total = words.reduce(0) { $0 + $1.count + 1 }
        let target = CGFloat(total) / CGFloat(max(1, count))
        var groups: [[String]] = []
        var current: [String] = []
        var length = 0
        for (i, word) in words.enumerated() {
            let left = words.count - i
            let groupsLeft = count - groups.count
            if !current.isEmpty && groupsLeft > 1 && (CGFloat(length) + CGFloat(word.count + 1) / 2.0 > target || left < groupsLeft) {
                groups.append(current)
                current = []
                length = 0
            }
            current.append(word)
            length += word.count + 1
        }
        if !current.isEmpty { groups.append(current) }
        return groups
    }

    private func drawAttributed(_ attr: NSAttributedString, in rect: CGRect, ctx: CGContext) {
        UIGraphicsPushContext(ctx)
        attr.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine], context: nil)
        UIGraphicsPopContext()
    }

    private func drawPatternBackdrop(ctx: CGContext, w: CGFloat, h: CGFloat, u: CGFloat, t: CGFloat) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [
            UIColor(red: 0.071, green: 0.278, blue: 0.224, alpha: 1).cgColor,
            UIColor(red: 0.043, green: 0.173, blue: 0.145, alpha: 1).cgColor,
            UIColor(red: 0.016, green: 0.075, blue: 0.059, alpha: 1).cgColor
        ] as CFArray
        let locs: [CGFloat] = [0, 0.55, 1]
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: locs) {
            let center = CGPoint(x: w * 0.5, y: h * 0.46)
            let radius = hypot(w, h) * 0.62
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: .drawsAfterEndLocation)
        }

        ctx.saveGState()
        ctx.translateBy(x: w * 0.5, y: h * 0.46)
        ctx.rotate(by: t * 0.016)
        let breathe = 1.0 + 0.02 * sin(t * 0.35)
        ctx.scaleBy(x: breathe, y: breathe)
        ctx.setStrokeColor(UIColor(red: 0.831, green: 0.698, blue: 0.416, alpha: 0.21).cgColor)
        ctx.setLineWidth(max(1.0, 1.6 * u))

        let cell = 190 * u
        let reach = hypot(w, h) * 0.6 + cell
        var gy = -reach
        while gy <= reach {
            var gx = -reach
            while gx <= reach {
                strokeStar(ctx: ctx, cx: gx, cy: gy, r: cell * 0.5)
                gx += cell
            }
            gy += cell
        }
        ctx.strokePath()
        ctx.restoreGState()

        // Vignette edge shadow
        let vColors = [
            UIColor.clear.cgColor,
            UIColor.clear.cgColor,
            UIColor(red: 0.008, green: 0.039, blue: 0.031, alpha: 0.70).cgColor
        ] as CFArray
        if let vGrad = CGGradient(colorsSpace: cs, colors: vColors, locations: [0, 0.45, 1]) {
            let center = CGPoint(x: w * 0.5, y: h * 0.46)
            ctx.drawRadialGradient(vGrad, startCenter: center, startRadius: 0, endCenter: center, endRadius: hypot(w, h) * 0.6, options: .drawsAfterEndLocation)
        }
    }

    private func strokeStar(ctx: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat) {
        let inner = r * 0.62
        for turn in 0...1 {
            let a0 = CGFloat(turn) * .pi / 4
            for i in 0...4 {
                let a = a0 + CGFloat(i) * .pi / 2
                let pt = CGPoint(x: cx + cos(a) * inner, y: cy + sin(a) * inner)
                if i == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
            }
        }
        for i in 0..<4 {
            let a = CGFloat(i) * .pi / 2
            ctx.move(to: CGPoint(x: cx + cos(a) * inner, y: cy + sin(a) * inner))
            ctx.addLine(to: CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
        }
    }

    private func drawPlainBackdrop(ctx: CGContext, w: CGFloat, h: CGFloat) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [
            UIColor(red: 0.102, green: 0.102, blue: 0.125, alpha: 1).cgColor,
            UIColor(red: 0.055, green: 0.055, blue: 0.071, alpha: 1).cgColor,
            UIColor(red: 0.024, green: 0.024, blue: 0.031, alpha: 1).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.5, 1]) {
            let center = CGPoint(x: w * 0.5, y: h * 0.45)
            ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: hypot(w, h) * 0.6, options: .drawsAfterEndLocation)
        }
    }

    private func drawAspectFillImage(_ image: CGImage, in rect: CGRect, ctx: CGContext) {
        let iw = CGFloat(image.width)
        let ih = CGFloat(image.height)
        guard iw > 0, ih > 0 else { return }
        let scale = max(rect.width / iw, rect.height / ih)
        let dw = iw * scale
        let dh = ih * scale
        let drawRect = CGRect(x: rect.midX - dw / 2, y: rect.midY - dh / 2, width: dw, height: dh)
        // Flip locally so CGContextDrawImage draws upright in UIKit top-left coordinates.
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.translateBy(x: 0, y: rect.height)
        ctx.scaleBy(x: 1, y: -1)
        let flippedRect = CGRect(x: drawRect.minX, y: rect.height - drawRect.maxY, width: drawRect.width, height: drawRect.height)
        ctx.draw(image, in: flippedRect)
        ctx.restoreGState()
    }

    private func drawPhotoVeil(ctx: CGContext, w: CGFloat, h: CGFloat) {
        ctx.setFillColor(UIColor.black.withAlphaComponent(0.36).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [
            UIColor.black.withAlphaComponent(0.42).cgColor,
            UIColor.clear.cgColor,
            UIColor.clear.cgColor,
            UIColor.black.withAlphaComponent(0.55).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.25, 0.72, 1]) {
            ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
    }

    private func smoothstep(_ x: Double) -> Double {
        let t = min(1.0, max(0.0, x))
        return t * t * (3.0 - 2.0 * t)
    }
}

enum QuranVideoExportPipeline {
    nonisolated static func exportVideo(
        parts: [VersePart],
        reciterId: String,
        underTexts: [Int: String],
        labels: VideoLabels,
        design: VideoDesign,
        background: QuranVideoBackground,
        shape: VideoShape,
        quality: VideoQuality,
        appName: String = "Siraj",
        appIcon: SirajAppIconDefinition = SirajAppIconCatalog.all[0],
        onProgress: @escaping @Sendable (QuranVideoStatus) -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        let cacheDir = fm.temporaryDirectory.appendingPathComponent("siraj-video-work-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: cacheDir) }

        let ayahAudioCache = (fm.urls(for: .cachesDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory)
            .appendingPathComponent("SirajVideoAyahs/\(reciterId)", isDirectory: true)
        try? fm.createDirectory(at: ayahAudioCache, withIntermediateDirectories: true)

        // 1. Download recitation MP3 per verse part via background session (reusing local cache) & measure durations
        var audioURLs: [URL] = []
        var verses: [VideoVerse] = []
        var cursorUs: Int64 = 0

        for (idx, part) in parts.enumerated() {
            try Task.checkCancellation()
            onProgress(.fetching(done: idx, total: parts.count))
            let remoteStr = ReciterAudioURLs.ayahAudioURL(reciterId: reciterId, surah: part.surah, ayah: part.ayah)
            guard URL(string: remoteStr) != nil else { continue }
            let localMP3 = ayahAudioCache.appendingPathComponent("\(part.surah)_\(part.ayah).mp3")
            let existingSize = (try? fm.attributesOfItem(atPath: localMP3.path)[.size] as? NSNumber)?.int64Value ?? 0
            if existingSize < 512 {
                _ = try await SirajBackgroundDownloader.shared.download(
                    id: "video-ayah/\(reciterId)/\(part.surah)_\(part.ayah)",
                    groupId: "video-ayah",
                    urls: [remoteStr],
                    destination: localMP3,
                    minBytes: 512
                )
            }
            audioURLs.append(localMP3)

            let asset = AVURLAsset(url: localMP3)
            let cmDur = try await asset.load(.duration)
            let durSec = cmDur.seconds.isFinite && cmDur.seconds > 0.2 ? cmDur.seconds : 3.0
            let durUs = Int64(durSec * 1_000_000.0)
            verses.append(VideoVerse(
                startUs: cursorUs,
                endUs: cursorUs + durUs,
                text: part.text,
                number: part.number,
                under: part.number > 0 ? underTexts[part.global] : nil,
                part: part.part
            ))
            cursorUs += durUs
        }

        onProgress(.fetching(done: parts.count, total: parts.count))
        guard !verses.isEmpty, cursorUs > 0 else {
            throw NSError(domain: "SirajVideo", code: -1, userInfo: [NSLocalizedDescriptionKey: "No verses available"])
        }

        let totalDurationUs = cursorUs + QuranVideoRenderer.outroDurationUs
        let script = VideoScript(verses: verses, labels: labels, design: design, durationUs: totalDurationUs)
        let dims = shape.pixelSize(quality: quality)
        let renderer = QuranVideoRenderer(
            width: dims.width,
            height: dims.height,
            script: script,
            background: background,
            appName: appName,
            appIcon: appIcon
        )

        // 2. Render video-only H.264 file via AVAssetWriter and mux inside a background task assertion
        return try await SirajBackgroundTask.run(name: "ExportQuranVideo") {
        let videoOnlyURL = cacheDir.appendingPathComponent("video_only.mp4")
        let writer = try AVAssetWriter(outputURL: videoOnlyURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: dims.width,
            AVVideoHeightKey: dims.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: quality == .fullHd ? 6_000_000 : 3_200_000
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false

        let pixelAttrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: dims.width,
            kCVPixelBufferHeightKey as String: dims.height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: pixelAttrs)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let fps = 24
        let totalSeconds = Double(totalDurationUs) / 1_000_000.0
        let totalFrames = max(1, Int(ceil(totalSeconds * Double(fps))))
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        for frameIndex in 0..<totalFrames {
            try Task.checkCancellation()
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(8))
            }
            guard let pool = adaptor.pixelBufferPool else { break }
            var pbOut: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOut)
            guard let pb = pbOut else { continue }

            CVPixelBufferLockBaseAddress(pb, [])
            if let base = CVPixelBufferGetBaseAddress(pb),
               let ctx = CGContext(
                data: base,
                width: dims.width,
                height: dims.height,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
               ) {
                // Flip CoreGraphics coordinate space so top-left is (0,0) matching UIKit drawing.
                ctx.translateBy(x: 0, y: CGFloat(dims.height))
                ctx.scaleBy(x: 1, y: -1)
                let timeUs = Int64(Double(frameIndex) / Double(fps) * 1_000_000.0)
                renderer.draw(in: ctx, timeUs: timeUs)
            }
            CVPixelBufferUnlockBaseAddress(pb, [])

            let pts = CMTime(value: CMTimeValue(frameIndex), timescale: CMTimeScale(fps))
            adaptor.append(pb, withPresentationTime: pts)

            if frameIndex % 6 == 0 || frameIndex == totalFrames - 1 {
                onProgress(.rendering(progress: Double(frameIndex + 1) / Double(totalFrames) * 0.85))
            }
        }

        input.markAsFinished()
        await withCheckedContinuation { cont in
            writer.finishWriting { cont.resume() }
        }
        guard writer.status == .completed else {
            throw writer.error ?? NSError(domain: "SirajVideo", code: -2)
        }

        // 3. Mux rendered video with concatenated recitation MP3 audio
        let composition = AVMutableComposition()
        let vAsset = AVURLAsset(url: videoOnlyURL)
        if let vTrack = try await vAsset.loadTracks(withMediaType: .video).first,
           let compV = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let vDur = try await vAsset.load(.duration)
            try compV.insertTimeRange(CMTimeRange(start: .zero, duration: vDur), of: vTrack, at: .zero)
        }

        if let compA = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            var audioCursor = CMTime.zero
            for mp3URL in audioURLs {
                let aAsset = AVURLAsset(url: mp3URL)
                if let aTrack = try await aAsset.loadTracks(withMediaType: .audio).first {
                    let aDur = try await aAsset.load(.duration)
                    try? compA.insertTimeRange(CMTimeRange(start: .zero, duration: aDur), of: aTrack, at: audioCursor)
                    audioCursor = CMTimeAdd(audioCursor, aDur)
                }
            }
        }

        let finalURL = fm.temporaryDirectory.appendingPathComponent("Siraj-Quran-\(Int(Date().timeIntervalSince1970)).mp4")
        if fm.fileExists(atPath: finalURL.path) { try? fm.removeItem(at: finalURL) }

        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "SirajVideo", code: -3)
        }
        exporter.outputURL = finalURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true

        await exporter.export()
        guard exporter.status == .completed else {
            throw exporter.error ?? NSError(domain: "SirajVideo", code: -4)
        }
        onProgress(.rendering(progress: 1.0))
        return finalURL
        }
    }
}

@MainActor
@Observable
final class QuranVideoJobStore {
    var status: QuranVideoStatus = .idle
    var exportedPlayer: AVPlayer?
    var notificationLanguage: String = "en"

    private let localizer: SirajLocalizer
    private var exportTask: Task<Void, Never>?

    init(localizer: SirajLocalizer = SirajLocalizer(bundle: .main, subdirectory: "Data"), language: String = "en") {
        self.localizer = localizer
        self.notificationLanguage = language
    }

    private func loc(_ key: String) -> String {
        localizer.string(key, lang: notificationLanguage)
    }

    private func loc(_ key: String, _ args: Any...) -> String {
        localizer.formatArray(key, lang: notificationLanguage, args: args)
    }

    func startExport(
        parts: [VersePart],
        reciterId: String,
        underTexts: [Int: String],
        labels: VideoLabels,
        design: VideoDesign,
        background: QuranVideoBackground,
        shape: VideoShape,
        quality: VideoQuality,
        appName: String,
        appIcon: SirajAppIconDefinition
    ) {
        guard !parts.isEmpty else { return }
        exportTask?.cancel()
        exportedPlayer?.pause()
        exportedPlayer = nil

        let workId = "quran_video"
        let noticeTitle = loc("quran_video_notice_title")
        SirajBackgroundWorkNotifier.shared.ensurePermissionIfNeeded()
        SirajBackgroundWorkNotifier.shared.registerCancel(workId: workId) { [weak self] in
            self?.cancel()
        }

        status = .fetching(done: 0, total: parts.count)
        SirajBackgroundWorkNotifier.shared.postProgress(
            workId: workId,
            title: noticeTitle,
            body: loc("quran_video_fetching", "0", String(parts.count)),
            percent: 0,
            stageKey: "video_fetch",
            route: "quran_video",
            force: true
        )

        exportTask = Task { [weak self] in
            guard let self else { return }
            do {
                let outURL = try await QuranVideoExportPipeline.exportVideo(
                    parts: parts,
                    reciterId: reciterId,
                    underTexts: underTexts,
                    labels: labels,
                    design: design,
                    background: background,
                    shape: shape,
                    quality: quality,
                    appName: appName,
                    appIcon: appIcon
                ) { [weak self] update in
                    Task { @MainActor [weak self] in
                        guard let self, !Task.isCancelled else { return }
                        self.status = update
                        switch update {
                        case .fetching(let done, let total):
                            let pct = total > 0 ? Int((Double(done) / Double(total) * 25.0).rounded()) : 0
                            SirajBackgroundWorkNotifier.shared.postProgress(
                                workId: workId,
                                title: noticeTitle,
                                body: self.loc("quran_video_fetching", String(done), String(total)),
                                percent: pct,
                                stageKey: "video_fetch",
                                route: "quran_video"
                            )
                        case .rendering(let p):
                            let pct = Int((min(1.0, max(0, p)) * 100.0).rounded())
                            let overall = 25 + Int((min(1.0, max(0, p)) * 75.0).rounded())
                            SirajBackgroundWorkNotifier.shared.postProgress(
                                workId: workId,
                                title: noticeTitle,
                                body: self.loc("quran_video_rendering", "\(pct)%"),
                                percent: overall,
                                stageKey: "video_render",
                                route: "quran_video"
                            )
                        default:
                            break
                        }
                    }
                }
                guard !Task.isCancelled else {
                    self.status = .idle
                    SirajBackgroundWorkNotifier.shared.clear(workId: workId)
                    return
                }
                self.exportedPlayer = AVPlayer(url: outURL)
                self.status = .ready(url: outURL, shape: shape)
                SirajBackgroundWorkNotifier.shared.postCompleted(
                    workId: workId,
                    title: self.loc("quran_video_ready"),
                    body: self.loc("quran_video_notice_ready", self.loc("app_name")),
                    route: "quran_video"
                )
            } catch is CancellationError {
                self.status = .idle
                SirajBackgroundWorkNotifier.shared.clear(workId: workId)
            } catch {
                let nsErr = error as NSError
                let isNetwork = nsErr.domain == NSURLErrorDomain || nsErr.domain == "SirajDownload"
                let detail = self.loc(isNetwork ? "quran_video_failed_offline" : "quran_video_failed_render")
                self.status = .failed(detail)
                SirajBackgroundWorkNotifier.shared.postFailed(
                    workId: workId,
                    title: self.loc("quran_video_notice_failed"),
                    body: detail,
                    route: "quran_video"
                )
            }
        }
    }

    func cancel() {
        exportTask?.cancel()
        exportTask = nil
        SirajBackgroundDownloader.shared.cancelGroup("video-ayah")
        status = .idle
        SirajBackgroundWorkNotifier.shared.clear(workId: "quran_video")
    }

    func reset() {
        exportedPlayer?.pause()
        exportedPlayer = nil
        if !status.isWorking {
            status = .idle
        }
    }
}
