import CoreGraphics
import CoreText
import SirajCore
import SwiftUI
import UIKit

private enum PageSettingKind {
    case qcfGlyphs
    case shapedWords
}

private struct RenderedWord {
    let word: MushafWord
    let glyphs: String
    let emWidth: CGFloat
    let isMarker: Bool
    let trailingMark: String?
}

private struct RenderedLine {
    let lineNumber: Int
    let lineType: MushafLineType
    let isCentered: Bool
    let surahNumber: Int?
    let words: [RenderedWord]
    let emWidth: CGFloat
    let marginMark: String?
}

final class PreparedMushafLayout: @unchecked Sendable {
    let page: MushafPage
    let edition: MushafEdition
    fileprivate let setting: PageSettingKind
    let pageFace: QcfFaceMetrics
    let basmalahFace: QcfFaceMetrics?
    let bannerFace: QcfFaceMetrics?
    fileprivate let lines: [RenderedLine]
    let columnEm: CGFloat
    let minColumnEm: CGFloat
    let firstLineNumber: Int
    let lastLineNumber: Int
    let fillsPage: Bool
    let maxSlotFill: CGFloat
    let baselineDropEm: CGFloat
    let naturalGapEm: CGFloat
    let tightGapEm: CGFloat
    let minGapEm: CGFloat
    let maxStretch: CGFloat
    let minStretch: CGFloat
    let wordScaleX: CGFloat
    let emboldenEm: CGFloat
    let basmalahText: String?
    let usesShamarlyTitles: Bool

    fileprivate init(
        page: MushafPage,
        edition: MushafEdition,
        setting: PageSettingKind,
        pageFace: QcfFaceMetrics,
        basmalahFace: QcfFaceMetrics?,
        bannerFace: QcfFaceMetrics?,
        lines: [RenderedLine],
        columnEm: CGFloat,
        minColumnEm: CGFloat,
        firstLineNumber: Int,
        lastLineNumber: Int,
        fillsPage: Bool,
        maxSlotFill: CGFloat,
        baselineDropEm: CGFloat,
        naturalGapEm: CGFloat,
        tightGapEm: CGFloat,
        minGapEm: CGFloat,
        maxStretch: CGFloat,
        minStretch: CGFloat,
        wordScaleX: CGFloat,
        emboldenEm: CGFloat,
        basmalahText: String?,
        usesShamarlyTitles: Bool
    ) {
        self.page = page
        self.edition = edition
        self.setting = setting
        self.pageFace = pageFace
        self.basmalahFace = basmalahFace
        self.bannerFace = bannerFace
        self.lines = lines
        self.columnEm = columnEm
        self.minColumnEm = minColumnEm
        self.firstLineNumber = firstLineNumber
        self.lastLineNumber = lastLineNumber
        self.fillsPage = fillsPage
        self.maxSlotFill = maxSlotFill
        self.baselineDropEm = baselineDropEm
        self.naturalGapEm = naturalGapEm
        self.tightGapEm = tightGapEm
        self.minGapEm = minGapEm
        self.maxStretch = maxStretch
        self.minStretch = minStretch
        self.wordScaleX = wordScaleX
        self.emboldenEm = emboldenEm
        self.basmalahText = basmalahText
        self.usesShamarlyTitles = usesShamarlyTitles
    }
}

final class MushafLayoutCache: @unchecked Sendable {
    static let shared = MushafLayoutCache()

    private let lock = NSLock()
    private var entries: [String: PreparedMushafLayout] = [:]
    private var order: [String] = []

    func get(pageNumber: Int, edition: MushafEdition) -> PreparedMushafLayout? {
        let key = "\(edition.rawValue):\(pageNumber)"
        lock.lock()
        defer { lock.unlock() }
        return entries[key]
    }

    func put(_ layout: PreparedMushafLayout) {
        let key = "\(layout.edition.rawValue):\(layout.page.pageNumber)"
        lock.lock()
        entries[key] = layout
        order.removeAll { $0 == key }
        order.append(key)
        while order.count > 24 {
            let evicted = order.removeFirst()
            entries.removeValue(forKey: evicted)
        }
        lock.unlock()
    }

    func clear() {
        lock.lock()
        entries.removeAll()
        order.removeAll()
        lock.unlock()
    }
}

private struct PlacedWord {
    let word: MushafWord
    let glyphs: String
    let isMarker: Bool
    let left: CGFloat
    let right: CGFloat
    let top: CGFloat
    let bottom: CGFloat
    let baseline: CGFloat
    let glyphX: [CGFloat]
    let lineNumber: Int
    let textSize: CGFloat
    let scaleX: CGFloat
    let trailingMark: String?
    let trailingMarkX: CGFloat
    let hitLeft: CGFloat
    let hitRight: CGFloat
}

private struct PlacedOrnament {
    let face: QcfFaceMetrics
    let text: String
    let glyphX: [CGFloat]
    let baseline: CGFloat
    let textSize: CGFloat
    let shaped: Bool
    let tinted: Bool
    let scaleX: CGFloat
}

private struct PlacedTitleFrame {
    let outline: CGPath
    let rules: CGPath
    let knots: CGPath
}

private struct PlacedMushafPage {
    let words: [PlacedWord]
    let ornaments: [PlacedOrnament]
    let frames: [PlacedTitleFrame]
    let ruleYs: [CGFloat]
    let blockLeft: CGFloat
    let blockRight: CGFloat
    let textSize: CGFloat
    let width: CGFloat
    let height: CGFloat
}

struct MushafFrameStyle {
    let look: MushafPageBorder
    let main: Color
    let trim: Color
    let paper: Color
    let isDark: Bool
    let inset: CGFloat
    let ruleOverhang: CGFloat

    var isRuled: Bool { look == .ruled }

    static func resolve(
        border: MushafPageBorder,
        edition: MushafEdition,
        accent: Color,
        paper: Color,
        isDark: Bool
    ) -> MushafFrameStyle? {
        let resolved = MushafPageBorder.resolve(border.rawValue, edition: edition)
        switch resolved {
        case .auto, .none:
            return nil
        case .line:
            return MushafFrameStyle(look: .line, main: accent, trim: accent, paper: paper, isDark: isDark, inset: 7, ruleOverhang: 0)
        case .classic:
            return MushafFrameStyle(look: .classic, main: accent, trim: accent, paper: paper, isDark: isDark, inset: 9, ruleOverhang: 0)
        case .ornate:
            return MushafFrameStyle(look: .ornate, main: accent, trim: accent, paper: paper, isDark: isDark, inset: 14, ruleOverhang: 0)
        case .ruled:
            let green = isDark ? Color(argbHex: 0xFF5CBF78) : Color(argbHex: 0xFF1E9440)
            let gold = isDark ? Color(argbHex: 0xFFD9B75A) : Color(argbHex: 0xFFB08A2E)
            return MushafFrameStyle(look: .ruled, main: green, trim: gold, paper: paper, isDark: isDark, inset: 7, ruleOverhang: 2.6)
        }
    }
}

struct MushafPageBorderCanvas: View {
    let style: MushafFrameStyle

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            guard w > 8, h > 8 else { return }
            let main = style.main

            func strokeRect(inset: CGFloat, lineWidth: CGFloat, color: Color) {
                let rw = w - 2 * inset
                let rh = h - 2 * inset
                guard rw > 0, rh > 0 else { return }
                ctx.stroke(Path(CGRect(x: inset, y: inset, width: rw, height: rh)), with: .color(color), lineWidth: lineWidth)
            }

            func lozenge(cx: CGFloat, cy: CGFloat, r: CGFloat, color: Color) {
                var p = Path()
                p.move(to: CGPoint(x: cx, y: cy - r))
                p.addLine(to: CGPoint(x: cx + r, y: cy))
                p.addLine(to: CGPoint(x: cx, y: cy + r))
                p.addLine(to: CGPoint(x: cx - r, y: cy))
                p.closeSubpath()
                ctx.fill(p, with: .color(color))
            }

            switch style.look {
            case .auto, .none:
                break
            case .line:
                strokeRect(inset: 0.6, lineWidth: 1.2, color: main)
            case .classic:
                let outer: CGFloat = 2.0
                let inner: CGFloat = 0.8
                let gap: CGFloat = 3.6
                strokeRect(inset: outer / 2, lineWidth: outer, color: main)
                strokeRect(inset: gap + inner / 2, lineWidth: inner, color: main.opacity(0.8))
                let d = (gap + outer) / 2
                let s: CGFloat = 7.0
                let dot: CGFloat = 2.2
                for pt in [CGPoint(x: d, y: d), CGPoint(x: w - d, y: d), CGPoint(x: d, y: h - d), CGPoint(x: w - d, y: h - d)] {
                    ctx.fill(Path(CGRect(x: pt.x - s / 2, y: pt.y - s / 2, width: s, height: s)), with: .color(main))
                    ctx.fill(Path(CGRect(x: pt.x - dot / 2, y: pt.y - dot / 2, width: dot, height: dot)), with: .color(style.paper))
                }
            case .ornate:
                let outer: CGFloat = 1.6
                let inner: CGFloat = 1.0
                let band: CGFloat = 9.0
                var bandPath = Path()
                bandPath.addRect(CGRect(x: 0, y: 0, width: w, height: h))
                bandPath.addRect(CGRect(x: band, y: band, width: max(0, w - band * 2), height: max(0, h - band * 2)))
                ctx.fill(bandPath, with: .color(main.opacity(style.isDark ? 0.14 : 0.09)), style: FillStyle(eoFill: true))
                strokeRect(inset: outer / 2, lineWidth: outer, color: main)
                strokeRect(inset: band - inner / 2, lineWidth: inner, color: main)
                let mid = band / 2
                let r: CGFloat = 2.3
                let step: CGFloat = 10.0
                let lozengeColor = main.opacity(0.7)
                func chain(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
                    let len = hypot(x1 - x0, y1 - y0)
                    let count = Int(len / step)
                    guard count >= 1 else { return }
                    for i in 0...count {
                        let t = CGFloat(i) / CGFloat(count)
                        lozenge(cx: x0 + (x1 - x0) * t, cy: y0 + (y1 - y0) * t, r: r, color: lozengeColor)
                    }
                }
                if w > band * 3.4 {
                    chain(band * 1.6, mid, w - band * 1.6, mid)
                    chain(band * 1.6, h - mid, w - band * 1.6, h - mid)
                }
                if h > band * 3.4 {
                    chain(mid, band * 1.6, mid, h - band * 1.6)
                    chain(w - mid, band * 1.6, w - mid, h - band * 1.6)
                }
                for pt in [CGPoint(x: mid, y: mid), CGPoint(x: w - mid, y: mid), CGPoint(x: mid, y: h - mid), CGPoint(x: w - mid, y: h - mid)] {
                    ctx.fill(Path(CGRect(x: pt.x - mid, y: pt.y - mid, width: band, height: band)), with: .color(main))
                    let cr = mid * 0.62
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - cr, y: pt.y - cr, width: cr * 2, height: cr * 2)), with: .color(style.paper))
                    lozenge(cx: pt.x, cy: pt.y, r: mid * 0.46, color: main)
                }
            case .ruled:
                strokeRect(inset: 0.75, lineWidth: 1.5, color: main)
                strokeRect(inset: 4.0, lineWidth: 0.7, color: style.trim.opacity(0.8))
            }
        }
        .allowsHitTesting(false)
    }
}

enum MushafLayoutBuilder {
    static let nominalLines = 15

    @MainActor
    static func prepare(page: MushafPage, edition: MushafEdition, store: QuranStore) -> PreparedMushafLayout? {
        if let hit = MushafLayoutCache.shared.get(pageNumber: page.pageNumber, edition: edition) {
            return hit
        }
        let built: PreparedMushafLayout?
        switch edition {
        case .madinah, .madinah1441, .tajweed:
            built = prepareQcfPage(page: page, edition: edition, store: store)
                ?? prepareFallbackMadinah(page: page, edition: edition, store: store)
        case .indopak:
            built = prepareIndopak(page: page, store: store)
        case .shamarly:
            built = prepareShamarly(page: page, store: store)
        }
        if let built {
            MushafLayoutCache.shared.put(built)
        }
        return built
    }

    @MainActor
    private static func prepareQcfPage(page: MushafPage, edition: MushafEdition, store: QuranStore) -> PreparedMushafLayout? {
        let isV4 = edition.usesTajweedFonts
        let pageFace: QcfFaceMetrics? = isV4
            ? store.fontCache.v4PageFace(for: page.pageNumber, inColour: edition.isTajweed)
            : store.fontCache.pageFace(for: page.pageNumber)
        let table = isV4 ? store.qcfV4Table : store.qcfTable
        guard let pageFace,
              let table,
              let entry = table.entry(forPage: page.pageNumber) else { return nil }

        let sortedLines = page.lines.sorted { $0.lineNumber < $1.lineNumber }
        let allWords = sortedLines.flatMap(\.words)
        guard allWords.count == entry.slotCounts.count,
              QcfGlyphTable.verifyFingerprint(words: allWords, expected: entry.fingerprint) else {
            return nil
        }

        var wordIndex = 0
        var slot = 0
        var renderedLines: [RenderedLine] = []
        renderedLines.reserveCapacity(sortedLines.count)

        for line in sortedLines {
            var lineWords: [RenderedWord] = []
            lineWords.reserveCapacity(line.words.count)
            for w in line.words {
                let count = Int(entry.slotCounts[wordIndex])
                wordIndex += 1
                var glyphs = ""
                for s in 0..<count {
                    glyphs += isV4 ? QcfGlyphTable.v4Glyph(slot: slot + s) : QcfGlyphTable.v1Glyph(slot: slot + s)
                }
                slot += count
                let em = pageFace.advance(glyphs: glyphs)
                lineWords.append(RenderedWord(
                    word: w,
                    glyphs: glyphs,
                    emWidth: em,
                    isMarker: isMadinahMarker(w.text),
                    trailingMark: nil
                ))
            }
            let totalEm = lineWords.reduce(CGFloat(0)) { $0 + $1.emWidth }
            renderedLines.append(RenderedLine(
                lineNumber: line.lineNumber,
                lineType: line.lineType,
                isCentered: line.isCentered,
                surahNumber: line.surahNumber,
                words: lineWords,
                emWidth: totalEm,
                marginMark: nil
            ))
        }

        let columnEm = renderedLines
            .filter { !$0.words.isEmpty && !$0.isCentered }
            .map(\.emWidth).max()
            ?? renderedLines.filter { !$0.words.isEmpty }.map(\.emWidth).max()
            ?? 0
        guard columnEm > 0 else { return nil }

        let nonEmpty = renderedLines.filter { $0.lineType != .empty }
        let firstLine = nonEmpty.map(\.lineNumber).min() ?? 1
        let lastLine = nonEmpty.map(\.lineNumber).max() ?? nominalLines

        let qcfBasmalah = store.fontCache.basmalah()
        return PreparedMushafLayout(
            page: page,
            edition: edition,
            setting: .qcfGlyphs,
            pageFace: pageFace,
            basmalahFace: qcfBasmalah ?? store.fontCache.madinahFallback(),
            bannerFace: store.fontCache.surahBanner(),
            lines: renderedLines,
            columnEm: columnEm,
            minColumnEm: columnEm,
            firstLineNumber: firstLine,
            lastLineNumber: lastLine,
            fillsPage: false,
            maxSlotFill: 0.80,
            baselineDropEm: (pageFace.ascentEm - pageFace.descentEm) / 2.0,
            naturalGapEm: 0,
            tightGapEm: 0,
            minGapEm: 0,
            maxStretch: 1.0,
            minStretch: 1.0,
            wordScaleX: 1.0,
            emboldenEm: 0,
            basmalahText: qcfBasmalah == nil ? DigitalKhattText.forDisplay("بِسۡمِ ٱللَّهِ ٱلرَّحۡمَـٰنِ ٱلرَّحِيمِ") : nil,
            usesShamarlyTitles: false
        )
    }

    @MainActor
    private static func prepareFallbackMadinah(page: MushafPage, edition: MushafEdition, store: QuranStore) -> PreparedMushafLayout? {
        guard let face = store.fontCache.madinahFallback() ?? store.fontCache.shamarly() else { return nil }
        let sortedLines = page.lines.sorted { $0.lineNumber < $1.lineNumber }
        var renderedLines: [RenderedLine] = []
        for line in sortedLines {
            let lineWords: [RenderedWord] = line.words.map { w in
                let marker = w.isMarker || isMadinahMarker(w.text)
                let shown = marker ? "\u{06DD}\(DigitFormatter.localizeDigits(String(w.ayahNumber ?? 1), eastern: true, lang: "ar"))" : w.text
                return RenderedWord(
                    word: w,
                    glyphs: shown,
                    emWidth: max(0.25, face.runAdvance(shown, rtl: !marker)),
                    isMarker: marker,
                    trailingMark: nil
                )
            }
            let totalEm = lineWords.reduce(CGFloat(0)) { $0 + $1.emWidth }
            renderedLines.append(RenderedLine(
                lineNumber: line.lineNumber,
                lineType: line.lineType,
                isCentered: line.isCentered || page.pageNumber <= 2,
                surahNumber: line.surahNumber,
                words: lineWords,
                emWidth: totalEm,
                marginMark: nil
            ))
        }
        let gap: CGFloat = 0.24
        let fullLineWidths: [CGFloat] = renderedLines.compactMap { line in
            guard !line.words.isEmpty && !line.isCentered else { return nil }
            return line.emWidth + gap * CGFloat(max(0, line.words.count - 1))
        }
        let anyLineWidths: [CGFloat] = renderedLines.compactMap { line in
            guard !line.words.isEmpty else { return nil }
            return line.emWidth + gap * CGFloat(max(0, line.words.count - 1))
        }
        let columnEm: CGFloat = fullLineWidths.max() ?? anyLineWidths.max() ?? 16.0
        let nonEmpty = renderedLines.filter { $0.lineType != .empty }
        return PreparedMushafLayout(
            page: page,
            edition: edition,
            setting: .shapedWords,
            pageFace: face,
            basmalahFace: nil,
            bannerFace: store.fontCache.surahBanner(),
            lines: renderedLines,
            columnEm: max(12, columnEm),
            minColumnEm: max(12, columnEm * 0.88),
            firstLineNumber: nonEmpty.map(\.lineNumber).min() ?? 1,
            lastLineNumber: nonEmpty.map(\.lineNumber).max() ?? nominalLines,
            fillsPage: false,
            maxSlotFill: 0.54,
            baselineDropEm: 0.30,
            naturalGapEm: gap,
            tightGapEm: 0.14,
            minGapEm: 0.08,
            maxStretch: 1.06,
            minStretch: 0.90,
            wordScaleX: 1.0,
            emboldenEm: 0,
            basmalahText: ShamarlyText.basmalah,
            usesShamarlyTitles: false
        )
    }

    @MainActor
    private static func prepareIndopak(page: MushafPage, store: QuranStore) -> PreparedMushafLayout? {
        guard let face = store.fontCache.indopak() else { return nil }
        let sortedLines = page.lines.sorted { $0.lineNumber < $1.lineNumber }
        var renderedLines: [RenderedLine] = []

        for line in sortedLines {
            var lineWords: [RenderedWord] = []
            for w in line.words {
                let isMarker = w.isMarker || QuranTables.isIndopakAyahEndMarker(w.text)
                let isPauseOnly = !isMarker && !w.text.unicodeScalars.contains { $0.properties.generalCategory == .otherLetter }
                if isPauseOnly, let last = lineWords.popLast() {
                    lineWords.append(RenderedWord(
                        word: last.word,
                        glyphs: last.glyphs,
                        emWidth: last.emWidth,
                        isMarker: last.isMarker,
                        trailingMark: (last.trailingMark ?? "") + w.text
                    ))
                    continue
                }
                let em = max(0.20, face.runAdvance(w.text, rtl: !isMarker))
                lineWords.append(RenderedWord(
                    word: w,
                    glyphs: w.text,
                    emWidth: em,
                    isMarker: isMarker,
                    trailingMark: nil
                ))
            }
            let totalEm = lineWords.reduce(CGFloat(0)) { $0 + $1.emWidth }
            renderedLines.append(RenderedLine(
                lineNumber: line.lineNumber,
                lineType: line.lineType,
                isCentered: line.isCentered,
                surahNumber: line.surahNumber,
                words: lineWords,
                emWidth: totalEm,
                marginMark: nil
            ))
        }

        let naturalGap: CGFloat = 0.20
        let fullLineWidths: [CGFloat] = renderedLines.compactMap { line in
            guard !line.words.isEmpty && !line.isCentered else { return nil }
            return line.emWidth + naturalGap * CGFloat(max(0, line.words.count - 1))
        }
        let anyLineWidths: [CGFloat] = renderedLines.compactMap { line in
            guard !line.words.isEmpty else { return nil }
            return line.emWidth + naturalGap * CGFloat(max(0, line.words.count - 1))
        }
        let columnEm: CGFloat = fullLineWidths.max() ?? anyLineWidths.max() ?? 16.0
        let nonEmpty = renderedLines.filter { $0.lineType != .empty }

        return PreparedMushafLayout(
            page: page,
            edition: .indopak,
            setting: .shapedWords,
            pageFace: face,
            basmalahFace: nil,
            bannerFace: store.fontCache.surahBanner(),
            lines: renderedLines,
            columnEm: max(12.0, columnEm),
            minColumnEm: max(11.0, columnEm * 0.88),
            firstLineNumber: nonEmpty.map(\.lineNumber).min() ?? 1,
            lastLineNumber: nonEmpty.map(\.lineNumber).max() ?? nominalLines,
            fillsPage: false,
            maxSlotFill: 0.52,
            baselineDropEm: 0.32,
            naturalGapEm: naturalGap,
            tightGapEm: 0.11,
            minGapEm: 0.06,
            maxStretch: 1.08,
            minStretch: 0.88,
            wordScaleX: 0.94,
            emboldenEm: 0,
            basmalahText: "\u{0628}\u{0650}\u{0633}\u{0652}\u{0645}\u{0650} \u{0627}\u{0644}\u{0644}\u{0651}\u{0670}\u{0647}\u{0650} \u{0627}\u{0644}\u{0631}\u{0651}\u{064E}\u{062D}\u{0652}\u{0645}\u{0670}\u{0646}\u{0650} \u{0627}\u{0644}\u{0631}\u{0651}\u{064E}\u{062D}\u{0650}\u{06CC}\u{0652}\u{0645}\u{0650}",
            usesShamarlyTitles: false
        )
    }

    @MainActor
    private static func prepareShamarly(page: MushafPage, store: QuranStore) -> PreparedMushafLayout? {
        guard let face = store.fontCache.shamarly() else { return nil }
        let sortedLines = page.lines.sorted { $0.lineNumber < $1.lineNumber }
        var renderedLines: [RenderedLine] = []

        for line in sortedLines {
            var lineWords: [RenderedWord] = []
            var pendingSajdah = false
            var lineOpensQuarter = false

            for w in line.words {
                let isDigits = !w.text.isEmpty && w.text.allSatisfy { ($0 >= "٠" && $0 <= "٩") || ($0 >= "0" && $0 <= "9") }
                if w.isMarker || isDigits {
                    let med = ShamarlyText.medallion(w.text, sajdah: pendingSajdah)
                    pendingSajdah = false
                    lineWords.append(RenderedWord(
                        word: w,
                        glyphs: med,
                        emWidth: max(0.30, face.runAdvance(med, rtl: false)),
                        isMarker: true,
                        trailingMark: nil
                    ))
                } else {
                    let parsed = ShamarlyText.word(w.text)
                    if parsed.opensQuarter { lineOpensQuarter = true }
                    if parsed.endsSajdah { pendingSajdah = true }
                    lineWords.append(RenderedWord(
                        word: w,
                        glyphs: parsed.text,
                        emWidth: max(0.20, face.runAdvance(parsed.text, rtl: true)),
                        isMarker: false,
                        trailingMark: nil
                    ))
                }
            }
            let totalEm = lineWords.reduce(CGFloat(0)) { $0 + $1.emWidth }
            renderedLines.append(RenderedLine(
                lineNumber: line.lineNumber,
                lineType: line.lineType,
                isCentered: line.isCentered,
                surahNumber: line.surahNumber,
                words: lineWords,
                emWidth: totalEm,
                marginMark: lineOpensQuarter ? String(ShamarlyText.quarterSign) : nil
            ))
        }

        let measureEm = CGFloat(ShamarlyMeasures.measureEm(page: page.pageNumber))
        let nonEmpty = renderedLines.filter { $0.lineType != .empty }

        return PreparedMushafLayout(
            page: page,
            edition: .shamarly,
            setting: .shapedWords,
            pageFace: face,
            basmalahFace: nil,
            bannerFace: nil,
            lines: renderedLines,
            columnEm: measureEm,
            minColumnEm: page.pageNumber <= 2 ? max(13.0, measureEm - 2.2) : measureEm,
            firstLineNumber: nonEmpty.map(\.lineNumber).min() ?? 1,
            lastLineNumber: nonEmpty.map(\.lineNumber).max() ?? nominalLines,
            fillsPage: page.pageNumber <= 2,
            maxSlotFill: 0.56,
            baselineDropEm: 0.40,
            naturalGapEm: 0.175,
            tightGapEm: 0.125,
            minGapEm: 0.105,
            maxStretch: 1.06,
            minStretch: 0.88,
            wordScaleX: 1.0,
            emboldenEm: 0.032,
            basmalahText: ShamarlyText.basmalah,
            usesShamarlyTitles: true
        )
    }

    private static func isMadinahMarker(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        return trimmed.unicodeScalars.allSatisfy { ($0.value >= 0x0660 && $0.value <= 0x0669) || $0.value == 0x06DD }
    }

    fileprivate static func place(layout: PreparedMushafLayout, width: CGFloat, height: CGFloat, sideMargin: CGFloat) -> PlacedMushafPage? {
        guard width > 0, height > 0 else { return nil }
        let column = width - 2 * sideMargin
        guard column > 0 else { return nil }

        let usedSlots = max(1, layout.lastLineNumber - layout.firstLineNumber + 1)
        let slots = layout.fillsPage ? usedSlots : max(nominalLines, layout.lastLineNumber)
        let slotHeight = height / CGFloat(slots)
        let face = layout.pageFace

        let columnEm = min(layout.columnEm, max(layout.minColumnEm, column / (slotHeight * layout.maxSlotFill)))
        let textSize = min(column / columnEm, slotHeight * layout.maxSlotFill)
        guard textSize > 0 else { return nil }

        let blockWidth = columnEm * textSize
        let columnRight = (width + blockWidth) / 2.0
        let topOffset = (height - CGFloat(usedSlots) * slotHeight) / 2.0

        var placedWords: [PlacedWord] = []
        var ornaments: [PlacedOrnament] = []
        var frames: [PlacedTitleFrame] = []
        var ruleYs: [CGFloat] = []

        for line in layout.lines {
            let slotTop = topOffset + CGFloat(line.lineNumber - layout.firstLineNumber) * slotHeight
            let slotCentre = slotTop + slotHeight / 2.0
            if line.lineType != .surahName && line.lineType != .empty && line.lineNumber < layout.lastLineNumber {
                ruleYs.append(slotTop + slotHeight)
            }

            if let mark = line.marginMark {
                let margin = columnRight - blockWidth
                let markEm = face.runAdvance(mark)
                if markEm > 0 && margin > 4 {
                    let size = min(textSize * 0.9, margin * 0.72 / markEm)
                    let ink = face.inkBox(mark)
                    ornaments.append(PlacedOrnament(
                        face: face,
                        text: mark,
                        glyphX: [(margin - markEm * size) / 2.0],
                        baseline: slotCentre - ink.centre * size,
                        textSize: size,
                        shaped: true,
                        tinted: true,
                        scaleX: 1.0
                    ))
                }
            }

            if line.lineType == .surahName, let surahNum = line.surahNumber {
                if layout.usesShamarlyTitles, let banner = ShamarlyBanners.forSurah(surahNum) {
                    placeShamarlyTitleFrame(
                        face: face,
                        banner: banner,
                        left: columnRight - blockWidth,
                        right: columnRight,
                        top: max(2, slotTop - slotHeight),
                        bottom: slotTop + slotHeight,
                        textSize: textSize,
                        frames: &frames,
                        ornaments: &ornaments
                    )
                } else if let bannerFace = layout.bannerFace {
                    let glyph = QcfGlyphTable.surahBanner(surahNumber: surahNum)
                    let em = bannerFace.advance(glyphs: glyph)
                    let ink = bannerFace.inkBox(glyph)
                    if !glyph.isEmpty, em > 0 {
                        let size = ink.height > 0
                            ? min(blockWidth * 0.98 / em, slotHeight * 0.94 / ink.height)
                            : blockWidth * 0.98 / em
                        ornaments.append(PlacedOrnament(
                            face: bannerFace,
                            text: glyph,
                            glyphX: [(width - em * size) / 2.0],
                            baseline: slotCentre - ink.centre * size,
                            textSize: size,
                            shaped: false,
                            tinted: true,
                            scaleX: 1.0
                        ))
                    }
                }
            } else if line.lineType == .basmallah && line.words.isEmpty {
                if let text = layout.basmalahText,
                   let textFace = layout.setting == .shapedWords ? face : layout.basmalahFace {
                    let scaleX = layout.setting == .shapedWords ? layout.wordScaleX : 1.0
                    let em = textFace.runAdvance(text) * scaleX
                    let ink = textFace.inkBox(text)
                    if em > 0 {
                        let size = ink.height > 0
                            ? min(min(blockWidth * 0.62 / em, slotHeight * 0.94 / ink.height), textSize)
                            : min(blockWidth * 0.62 / em, textSize)
                        ornaments.append(PlacedOrnament(
                            face: textFace,
                            text: text,
                            glyphX: [(width - em * size) / 2.0],
                            baseline: slotCentre - ink.centre * size,
                            textSize: size,
                            shaped: true,
                            tinted: false,
                            scaleX: scaleX
                        ))
                    }
                } else if let bsmlFace = layout.basmalahFace {
                    let glyphs = QcfGlyphTable.basmalahGlyphs
                    let em = bsmlFace.advance(glyphs: glyphs)
                    let ink = bsmlFace.inkBox(glyphs)
                    if em > 0 {
                        let size = ink.height > 0
                            ? min(blockWidth * 0.52 / em, slotHeight * 0.94 / ink.height)
                            : blockWidth * 0.52 / em
                        var x = (width + em * size) / 2.0
                        var xs: [CGFloat] = []
                        for cu in glyphs.utf16 {
                            x -= bsmlFace.advance(codeUnit: cu) * size
                            xs.append(x)
                        }
                        ornaments.append(PlacedOrnament(
                            face: bsmlFace,
                            text: glyphs,
                            glyphX: xs,
                            baseline: slotCentre - ink.centre * size,
                            textSize: size,
                            shaped: false,
                            tinted: false,
                            scaleX: 1.0
                        ))
                    }
                }
            } else if !line.words.isEmpty && layout.setting == .shapedWords {
                let gaps = line.words.count - 1
                let markerEm = line.words.filter(\.isMarker).reduce(CGFloat(0)) { $0 + $1.emWidth }
                let wordEm = (line.emWidth - markerEm) * layout.wordScaleX
                var lineSize = textSize
                var stretch: CGFloat = 1.0
                let gapEm: CGFloat
                let lineEm: CGFloat

                if line.isCentered || gaps == 0 || wordEm <= 0 {
                    gapEm = layout.naturalGapEm
                    lineEm = markerEm + wordEm + gapEm * CGFloat(gaps)
                } else {
                    stretch = min(layout.maxStretch, (columnEm - markerEm - layout.naturalGapEm * CGFloat(gaps)) / wordEm)
                    if stretch < 1.0 {
                        stretch = min(1.0, max(layout.minStretch, (columnEm - markerEm - layout.tightGapEm * CGFloat(gaps)) / wordEm))
                    }
                    let slack = columnEm - markerEm - wordEm * stretch
                    if slack >= layout.minGapEm * CGFloat(gaps) {
                        gapEm = slack / CGFloat(gaps)
                    } else {
                        lineSize = textSize * columnEm / (markerEm + wordEm * stretch + layout.minGapEm * CGFloat(gaps))
                        gapEm = layout.minGapEm
                    }
                    lineEm = markerEm + wordEm * stretch + gapEm * CGFloat(gaps)
                }

                let gap = gapEm * lineSize
                var x = (line.isCentered || gaps == 0) ? (width + lineEm * lineSize) / 2.0 : columnRight
                let baseline = slotCentre + layout.baselineDropEm * lineSize

                for (index, w) in line.words.enumerated() {
                    let wordStretch = w.isMarker ? 1.0 : layout.wordScaleX * stretch
                    let right = x
                    let left = right - w.emWidth * wordStretch * lineSize
                    let markX = index == gaps ? left + 0.14 * lineSize : left - gap / 2.0
                    placedWords.append(PlacedWord(
                        word: w.word,
                        glyphs: w.glyphs,
                        isMarker: w.isMarker,
                        left: left,
                        right: right,
                        top: slotTop,
                        bottom: slotTop + slotHeight,
                        baseline: baseline,
                        glyphX: [left],
                        lineNumber: line.lineNumber,
                        textSize: lineSize,
                        scaleX: wordStretch,
                        trailingMark: w.trailingMark,
                        trailingMarkX: markX,
                        hitLeft: index == gaps ? left : left - gap / 2.0,
                        hitRight: index == 0 ? right : right + gap / 2.0
                    ))
                    x = left - gap
                }
            } else if !line.words.isEmpty {
                let stretch = (line.isCentered || line.emWidth <= 0) ? 1.0 : columnEm / line.emWidth
                let lineWidth = line.emWidth * stretch * textSize
                var x = line.isCentered ? (width + lineWidth) / 2.0 : columnRight
                let baseline = slotCentre + layout.baselineDropEm * textSize

                for w in line.words {
                    let right = x
                    var xs: [CGFloat] = []
                    xs.reserveCapacity(w.glyphs.utf16.count)
                    for cu in w.glyphs.utf16 {
                        x -= face.advance(codeUnit: cu) * stretch * textSize
                        xs.append(x)
                    }
                    placedWords.append(PlacedWord(
                        word: w.word,
                        glyphs: w.glyphs,
                        isMarker: w.isMarker,
                        left: x,
                        right: right,
                        top: slotTop,
                        bottom: slotTop + slotHeight,
                        baseline: baseline,
                        glyphX: xs,
                        lineNumber: line.lineNumber,
                        textSize: textSize,
                        scaleX: 1.0,
                        trailingMark: nil,
                        trailingMarkX: 0,
                        hitLeft: x,
                        hitRight: right
                    ))
                }
            }
        }

        return PlacedMushafPage(
            words: placedWords,
            ornaments: ornaments,
            frames: frames,
            ruleYs: ruleYs,
            blockLeft: columnRight - blockWidth,
            blockRight: columnRight,
            textSize: textSize,
            width: width,
            height: height
        )
    }

    private static func placeShamarlyTitleFrame(
        face: QcfFaceMetrics,
        banner: ShamarlyBanner,
        left: CGFloat,
        right: CGFloat,
        top: CGFloat,
        bottom: CGFloat,
        textSize: CGFloat,
        frames: inout [PlacedTitleFrame],
        ornaments: inout [PlacedOrnament]
    ) {
        let height = bottom - top
        let pad = height * 0.04
        let frameTop = top + pad
        let frameBottom = bottom - pad
        let centreX = (left + right) / 2.0
        let centreY = (frameTop + frameBottom) / 2.0
        let frameHeight = frameBottom - frameTop
        let width = right - left
        let gap = frameHeight * 0.05

        let rules = CGMutablePath()
        rules.addRect(CGRect(x: left, y: frameTop, width: width, height: frameHeight))
        rules.addRect(CGRect(x: left + gap, y: frameTop + gap, width: width - gap * 2, height: frameHeight - gap * 2))

        let cTop = frameTop + frameHeight * 0.13
        let cBottom = frameBottom - frameHeight * 0.13
        let cLeft = left + width * 0.15
        let cRight = right - width * 0.15
        let r = (cBottom - cTop) / 2.0

        let outline = CGMutablePath()
        outline.move(to: CGPoint(x: cLeft + r, y: cTop))
        outline.addLine(to: CGPoint(x: cRight - r, y: cTop))
        outline.addCurve(
            to: CGPoint(x: cRight + r * 0.06, y: centreY),
            control1: CGPoint(x: cRight - r * 0.30, y: cTop),
            control2: CGPoint(x: cRight - r * 0.02, y: centreY - r * 0.40)
        )
        outline.addCurve(
            to: CGPoint(x: cRight - r, y: cBottom),
            control1: CGPoint(x: cRight - r * 0.02, y: centreY + r * 0.40),
            control2: CGPoint(x: cRight - r * 0.30, y: cBottom)
        )
        outline.addLine(to: CGPoint(x: cLeft + r, y: cBottom))
        outline.addCurve(
            to: CGPoint(x: cLeft - r * 0.06, y: centreY),
            control1: CGPoint(x: cLeft + r * 0.30, y: cBottom),
            control2: CGPoint(x: cLeft + r * 0.02, y: centreY + r * 0.40)
        )
        outline.addCurve(
            to: CGPoint(x: cLeft + r, y: cTop),
            control1: CGPoint(x: cLeft + r * 0.02, y: centreY - r * 0.40),
            control2: CGPoint(x: cLeft + r * 0.30, y: cTop)
        )
        outline.closeSubpath()

        let knots = CGMutablePath()
        for side in [-1.0, 1.0] {
            let panelLeft = side < 0 ? left + gap : cRight + r * 0.06
            let panelRight = side < 0 ? cLeft - r * 0.06 : right - gap
            let cx = (panelLeft + panelRight) / 2.0
            let rx = min((panelRight - panelLeft) * 0.30, r * 0.85)
            let ry = min(r * 0.85, rx * 1.15)
            knots.move(to: CGPoint(x: cx, y: centreY - ry))
            knots.addLine(to: CGPoint(x: cx + rx, y: centreY))
            knots.addLine(to: CGPoint(x: cx, y: centreY + ry))
            knots.addLine(to: CGPoint(x: cx - rx, y: centreY))
            knots.closeSubpath()

            rules.move(to: CGPoint(x: cx, y: centreY - ry * 0.5))
            rules.addLine(to: CGPoint(x: cx + rx * 0.5, y: centreY))
            rules.addLine(to: CGPoint(x: cx, y: centreY + ry * 0.5))
            rules.addLine(to: CGPoint(x: cx - rx * 0.5, y: centreY))
            rules.closeSubpath()
            rules.move(to: CGPoint(x: panelLeft, y: centreY))
            rules.addLine(to: CGPoint(x: cx - rx, y: centreY))
            rules.move(to: CGPoint(x: cx + rx, y: centreY))
            rules.addLine(to: CGPoint(x: panelRight, y: centreY))
        }

        frames.append(PlacedTitleFrame(outline: outline, rules: rules, knots: knots))

        let textWidth = (cRight - cLeft) - r * 0.9
        let lineBand = r * 0.90
        let firstMid = centreY - r * 0.46
        let secondMid = centreY + r * 0.48

        for (text, cap, mid) in [(banner.first, textSize, firstMid), (banner.second, textSize * 0.86, secondMid)] {
            let em = face.runAdvance(text, rtl: true)
            let ink = face.inkBox(text)
            guard em > 0, ink.height > 0 else { continue }
            let sz = min(min(cap, textWidth / em), lineBand / ink.height)
            ornaments.append(PlacedOrnament(
                face: face,
                text: text,
                glyphX: [centreX - em * sz / 2.0],
                baseline: mid - ink.centre * sz,
                textSize: sz,
                shaped: true,
                tinted: false,
                scaleX: 1.0
            ))
        }
    }
}

private final class MushafPlacementBox {
    var layoutId: ObjectIdentifier?
    var lastSize: CGSize = .zero
    var lastHasFrame: Bool = false
    var placed: PlacedMushafPage?

    func resolve(layout: PreparedMushafLayout, size: CGSize, hasFrame: Bool) -> PlacedMushafPage? {
        let id = ObjectIdentifier(layout)
        if layoutId == id, lastSize == size, lastHasFrame == hasFrame, let placed {
            return placed
        }
        let margin: CGFloat = hasFrame
            ? max(4, size.width * 0.025)
            : max(8, size.width * 0.045)
        let computed = MushafLayoutBuilder.place(layout: layout, width: size.width, height: size.height, sideMargin: margin)
        layoutId = id
        lastSize = size
        lastHasFrame = hasFrame
        placed = computed
        return computed
    }
}

private enum MushafCanvasRenderer {
    static func draw(
        ctx: CGContext,
        layout: PreparedMushafLayout,
        placed: PlacedMushafPage,
        inkColor: UIColor,
        accentColor: UIColor,
        frameMainColor: UIColor?,
        frameTrimColor: UIColor?,
        isRuledFrame: Bool,
        ruleOverhang: CGFloat,
        highlightSurah: Int?,
        highlightAyah: Int?,
        isDarkPage: Bool
    ) {
        let outlineColor = frameMainColor ?? accentColor
        let trimColor = frameTrimColor ?? accentColor

        // 0. Horizontal rules between lines on ruled pages (Shamarly print style)
        if isRuledFrame, !placed.ruleYs.isEmpty {
            ctx.saveGState()
            ctx.setStrokeColor(outlineColor.withAlphaComponent(isDarkPage ? 0.45 : 0.50).cgColor)
            ctx.setLineWidth(0.7)
            let leftX = max(2, placed.blockLeft - ruleOverhang)
            let rightX = min(placed.width - 2, placed.blockRight + ruleOverhang)
            for y in placed.ruleYs {
                ctx.move(to: CGPoint(x: leftX, y: y))
                ctx.addLine(to: CGPoint(x: rightX, y: y))
            }
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 1. Shamarly title frames
        for frame in placed.frames {
            ctx.saveGState()
            ctx.setFillColor(outlineColor.withAlphaComponent(0.11).cgColor)
            ctx.addPath(frame.outline)
            ctx.fillPath()

            ctx.setFillColor(trimColor.withAlphaComponent(0.20).cgColor)
            ctx.addPath(frame.knots)
            ctx.fillPath()

            ctx.setStrokeColor(trimColor.withAlphaComponent(0.75).cgColor)
            ctx.setLineWidth(max(0.75, 0.034 * placed.textSize))
            ctx.addPath(frame.rules)
            ctx.strokePath()

            ctx.setStrokeColor(trimColor.cgColor)
            ctx.setLineWidth(max(1.0, 0.047 * placed.textSize))
            ctx.addPath(frame.knots)
            ctx.strokePath()

            ctx.setStrokeColor(outlineColor.cgColor)
            ctx.setLineWidth(max(1.1, 0.055 * placed.textSize))
            ctx.addPath(frame.outline)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 2. Highlight pill bands for active ayah
        if let hAyah = highlightAyah {
            let matching = placed.words.filter { w in
                let sMatch = highlightSurah == nil || w.word.surahNumber == nil || w.word.surahNumber == highlightSurah
                return sMatch && w.word.ayahNumber == hAyah
            }
            let byLine = Dictionary(grouping: matching, by: \.lineNumber)
            let fill = accentColor.withAlphaComponent(isDarkPage ? 0.24 : 0.14)
            ctx.setFillColor(fill.cgColor)
            for (_, rowWords) in byLine {
                guard let minX = rowWords.map(\.left).min(),
                      let maxX = rowWords.map(\.right).max(),
                      let top = rowWords.map(\.top).min(),
                      let bot = rowWords.map(\.bottom).max() else { continue }
                let pill = CGRect(x: minX - 3, y: top + 2, width: (maxX - minX) + 6, height: max(8, (bot - top) - 4))
                let path = UIBezierPath(roundedRect: pill, cornerRadius: 8)
                ctx.addPath(path.cgPath)
                ctx.fillPath()
            }
        }

        // 3. Ornaments (Surah banners, Basmalah, Shamarly margin rub' signs)
        for ornament in placed.ornaments {
            let color = ornament.tinted ? accentColor : inkColor
            let ctFont = ornament.face.font(size: ornament.textSize)
            if ornament.shaped {
                drawShapedText(
                    ctx: ctx,
                    text: ornament.text,
                    ctFont: ctFont,
                    x: ornament.glyphX.first ?? 0,
                    baselineY: ornament.baseline,
                    scaleX: ornament.scaleX,
                    color: color,
                    strokeEm: ornament.face === layout.pageFace ? layout.emboldenEm : 0,
                    textSize: ornament.textSize
                )
            } else {
                drawQcfGlyphs(
                    ctx: ctx,
                    text: ornament.text,
                    ctFont: ctFont,
                    xs: ornament.glyphX,
                    baselineY: ornament.baseline,
                    color: color
                )
            }
        }

        // 4. Words
        let inkArgb = inkColor.argbValue
        for w in placed.words {
            let color = (w.isMarker && !layout.pageFace.isColorFont) ? accentColor : inkColor
            let ctFont = layout.pageFace.isColorFont
                ? layout.pageFace.font(size: w.textSize, inkArgb: inkArgb, isDark: isDarkPage)
                : layout.pageFace.font(size: w.textSize)
            if layout.setting == .qcfGlyphs {
                drawQcfGlyphs(
                    ctx: ctx,
                    text: w.glyphs,
                    ctFont: ctFont,
                    xs: w.glyphX,
                    baselineY: w.baseline,
                    color: color
                )
            } else {
                drawShapedText(
                    ctx: ctx,
                    text: w.glyphs,
                    ctFont: ctFont,
                    x: w.glyphX.first ?? w.left,
                    baselineY: w.baseline,
                    scaleX: w.scaleX,
                    color: color,
                    strokeEm: layout.emboldenEm,
                    textSize: w.textSize
                )
                if let mark = w.trailingMark {
                    drawShapedText(
                        ctx: ctx,
                        text: mark,
                        ctFont: ctFont,
                        x: w.trailingMarkX,
                        baselineY: w.baseline,
                        scaleX: 1.0,
                        color: inkColor,
                        strokeEm: 0,
                        textSize: w.textSize
                    )
                }
            }
        }
    }

    private static func drawQcfGlyphs(
        ctx: CGContext,
        text: String,
        ctFont: CTFont,
        xs: [CGFloat],
        baselineY: CGFloat,
        color: UIColor
    ) {
        let units = Array(text.utf16)
        guard units.count == xs.count else { return }
        // Draw each glyph slot as a single-unit CTLine so CoreText renders COLR/CPAL color layers
        // properly while preventing AAT contextual shaping across adjacent words.
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor
        ]

        for i in units.indices {
            let ch = String(utf16CodeUnits: [units[i]], count: 1)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: ch, attributes: attrs))
            ctx.saveGState()
            ctx.translateBy(x: xs[i], y: baselineY)
            ctx.scaleBy(x: 1.0, y: -1.0)
            ctx.textMatrix = .identity
            ctx.textPosition = .zero
            CTLineDraw(line, ctx)
            ctx.restoreGState()
        }
    }

    private static func drawShapedText(
        ctx: CGContext,
        text: String,
        ctFont: CTFont,
        x: CGFloat,
        baselineY: CGFloat,
        scaleX: CGFloat,
        color: UIColor,
        strokeEm: CGFloat,
        textSize: CGFloat
    ) {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): kCFBooleanTrue as Any
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))

        ctx.saveGState()
        ctx.translateBy(x: x, y: baselineY)
        ctx.scaleBy(x: scaleX, y: -1.0)
        ctx.textMatrix = .identity
        ctx.textPosition = .zero
        ctx.setFillColor(color.cgColor)
        if strokeEm > 0 {
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(strokeEm * textSize)
            ctx.setLineJoin(.round)
            ctx.setTextDrawingMode(.fillStroke)
        } else {
            ctx.setTextDrawingMode(.fill)
        }
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}

private final class MushafTouchOverlayUIView: UIView {
    var onTap: (() -> Void)?
    var onLongPress: ((CGPoint) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)

        let lp = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        lp.minimumPressDuration = 0.32
        lp.cancelsTouchesInView = false
        addGestureRecognizer(lp)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func handleTap() {
        onTap?()
    }

    @objc private func handleLongPress(_ gr: UILongPressGestureRecognizer) {
        guard gr.state == .began else { return }
        onLongPress?(gr.location(in: self))
    }
}

private struct MushafTouchOverlay: UIViewRepresentable {
    let onTap: () -> Void
    let onLongPress: (CGPoint) -> Void

    func makeUIView(context: Context) -> MushafTouchOverlayUIView {
        let view = MushafTouchOverlayUIView()
        view.onTap = onTap
        view.onLongPress = onLongPress
        return view
    }

    func updateUIView(_ uiView: MushafTouchOverlayUIView, context: Context) {
        uiView.onTap = onTap
        uiView.onLongPress = onLongPress
    }
}

private struct MushafPageCanvasView: View {
    @Environment(\.mushafCurlActive) private var isCurlActive
    let layout: PreparedMushafLayout
    let inkColor: Color
    let accentColor: Color
    let frameStyle: MushafFrameStyle?
    let highlightSurah: Int?
    let highlightAyah: Int?
    let isDarkPage: Bool
    let onTap: () -> Void
    let onAyahLongPress: (Int, Int) -> Void

    @State private var placementBox = MushafPlacementBox()

    var body: some View {
        let uiInk = UIColor(inkColor)
        let uiAccent = UIColor(accentColor)
        let uiFrameMain = frameStyle.map { UIColor($0.main) }
        let uiFrameTrim = frameStyle.map { UIColor($0.trim) }

        Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            guard size.width > 1, size.height > 1,
                  let placed = placementBox.resolve(layout: layout, size: size, hasFrame: frameStyle != nil) else { return }
            context.withCGContext { cgCtx in
                MushafCanvasRenderer.draw(
                    ctx: cgCtx,
                    layout: layout,
                    placed: placed,
                    inkColor: uiInk,
                    accentColor: uiAccent,
                    frameMainColor: uiFrameMain,
                    frameTrimColor: uiFrameTrim,
                    isRuledFrame: frameStyle?.isRuled == true,
                    ruleOverhang: frameStyle?.ruleOverhang ?? 0,
                    highlightSurah: highlightSurah,
                    highlightAyah: highlightAyah,
                    isDarkPage: isDarkPage
                )
            }
        }
        .overlay {
            // Omit UIViewRepresentable during Metal page curl so SwiftUI's layerEffect rasterizes purely in Metal.
            if !isCurlActive {
                MushafTouchOverlay(
                    onTap: onTap,
                    onLongPress: { pt in
                        handleLongPress(at: pt)
                    }
                )
            }
        }
    }

    private func handleLongPress(at pt: CGPoint) {
        guard let placed = placementBox.placed else { return }
        guard let hit = placed.words.first(where: {
            pt.x >= $0.hitLeft && pt.x <= $0.hitRight && pt.y >= $0.top && pt.y <= $0.bottom
        }) else { return }

        let lineSurah = layout.lines.first(where: { $0.lineNumber == hit.lineNumber })?.surahNumber
        let precedingSurah = layout.lines
            .filter { $0.lineType == .surahName && $0.lineNumber <= hit.lineNumber }
            .max(by: { $0.lineNumber < $1.lineNumber })?.surahNumber
        let surah = hit.word.surahNumber
            ?? lineSurah
            ?? precedingSurah
            ?? layout.page.ayahs.first(where: { $0.numberInSurah == hit.word.ayahNumber })?.surahNumber
        if let surah, let ayah = hit.word.ayahNumber {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onAyahLongPress(surah, ayah)
        }
    }
}

struct MushafPageView: View {
    @Environment(\.sirajTheme) private var theme
    let pageNumber: Int
    let edition: MushafEdition
    let quranStore: QuranStore
    let paperColor: Color
    let inkColor: Color
    let accentColor: Color
    let isDarkPage: Bool
    var pageBorder: MushafPageBorder = .auto
    let isBookmarked: Bool
    let highlightSurah: Int?
    let highlightAyah: Int?
    let onTapPage: () -> Void
    let onAyahLongPress: (Int, Int) -> Void
    var onTapSurah: (() -> Void)? = nil
    var onTapJuz: (() -> Void)? = nil

    @State private var loadedPage: MushafPage?
    @State private var prepared: PreparedMushafLayout?

    var body: some View {
        let _ = quranStore.v1FontsGeneration
        let _ = quranStore.tajweedFontsGeneration
        let resolvedLayout = prepared ?? MushafLayoutCache.shared.get(pageNumber: pageNumber, edition: edition)
        let activePage = loadedPage ?? resolvedLayout?.page ?? quranStore.cachedMushafPage(pageNumber: pageNumber, edition: edition)
        let isRightPage = pageNumber % 2 != 0
        let surahTitle = activePage?.surahName ?? quranStore.surahs.first(where: { $0.number == QuranTables.surahForPage(pageNumber, edition: edition) })?.name ?? ""
        let juzNum = activePage?.juzNumber ?? QuranTables.juzForPage(pageNumber, edition: edition)
        let frameStyle = MushafFrameStyle.resolve(
            border: pageBorder,
            edition: edition,
            accent: accentColor,
            paper: paperColor,
            isDark: isDarkPage
        )
        let chromeAccent = frameStyle?.main ?? accentColor

        ZStack(alignment: isRightPage ? .topTrailing : .topLeading) {
            paperColor

            if isBookmarked {
                silkBookmarkRibbon
                    .padding(.horizontal, 8)
            }

            VStack(spacing: 2) {
                mushafHeaderRow(
                    surahName: surahTitle,
                    juzNumber: juzNum,
                    isRightPage: isRightPage,
                    ribbonInset: isBookmarked ? 28 : 0,
                    tint: chromeAccent
                )

                ZStack {
                    if let frameStyle {
                        MushafPageBorderCanvas(style: frameStyle)
                    }
                    Group {
                        if let resolvedLayout {
                            MushafPageCanvasView(
                                layout: resolvedLayout,
                                inkColor: inkColor,
                                accentColor: chromeAccent,
                                frameStyle: frameStyle,
                                highlightSurah: highlightSurah,
                                highlightAyah: highlightAyah,
                                isDarkPage: isDarkPage,
                                onTap: onTapPage,
                                onAyahLongPress: onAyahLongPress
                            )
                        } else {
                            Color.clear
                                .contentShape(Rectangle())
                                .onTapGesture { onTapPage() }
                        }
                    }
                    .padding(frameStyle?.inset ?? 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                mushafFooterBadge(pageNumber: pageNumber, tint: chromeAccent)
            }
            .padding(.horizontal, 6)
            .padding(.top, 2)
            .padding(.bottom, 4)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .task(id: "\(edition.rawValue)-\(pageNumber)-\(quranStore.v1FontsGeneration)-\(quranStore.tajweedFontsGeneration)") {
            if let hit = MushafLayoutCache.shared.get(pageNumber: pageNumber, edition: edition) {
                loadedPage = hit.page
                prepared = hit
                return
            }
            if let cached = quranStore.cachedMushafPage(pageNumber: pageNumber, edition: edition) {
                loadedPage = cached
                prepared = MushafLayoutBuilder.prepare(page: cached, edition: edition, store: quranStore)
            } else if let fetched = await quranStore.loadMushafPageAsync(pageNumber: pageNumber, edition: edition) {
                loadedPage = fetched
                prepared = MushafLayoutBuilder.prepare(page: fetched, edition: edition, store: quranStore)
            }
        }
    }

    private var silkBookmarkRibbon: some View {
        Canvas { ctx, sz in
            var path = Path()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: sz.width, y: 0))
            path.addLine(to: CGPoint(x: sz.width, y: sz.height))
            path.addLine(to: CGPoint(x: sz.width / 2, y: max(0, sz.height - 12)))
            path.addLine(to: CGPoint(x: 0, y: sz.height))
            path.closeSubpath()
            ctx.fill(path, with: .color(theme.primary))
            ctx.stroke(path, with: .color(Color(hex: 0xFFFFD54F).opacity(0.6)), lineWidth: 1)
        }
        .frame(width: 22, height: 52)
    }

    private func mushafHeaderRow(surahName: String, juzNumber: Int, isRightPage: Bool, ribbonInset: CGFloat, tint: Color) -> some View {
        let cleanSurah = surahName
            .replacingOccurrences(of: "سُورَةُ", with: "")
            .replacingOccurrences(of: "سورة", with: "")
            .trimmingCharacters(in: .whitespaces)
        let displaySurah = cleanSurah.isEmpty ? "" : "سورة \(cleanSurah)"
        let juzText = "الجزء \(DigitFormatter.localizeDigits(String(juzNumber), eastern: true, lang: "ar"))"
        let headerColor = tint.opacity(0.95)

        return HStack {
            if isRightPage {
                headerLabelButton(juzText, action: onTapJuz)
                Spacer()
                headerLabelButton(displaySurah, action: onTapSurah)
            } else {
                headerLabelButton(displaySurah, action: onTapSurah)
                Spacer()
                headerLabelButton(juzText, action: onTapJuz)
            }
        }
        .font(theme.amiriFont(size: 16, weight: .bold))
        .foregroundStyle(headerColor)
        .padding(.leading, 8 + (isRightPage ? 0 : ribbonInset))
        .padding(.trailing, 8 + (isRightPage ? ribbonInset : 0))
        .frame(minHeight: 30)
    }

    @ViewBuilder
    private func headerLabelButton(_ text: String, action: (() -> Void)?) -> some View {
        if let action, !text.isEmpty {
            Button(action: action) {
                Text(text)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Text(text)
        }
    }

    private func mushafFooterBadge(pageNumber: Int, tint: Color) -> some View {
        let pageText = DigitFormatter.localizeDigits(String(pageNumber), eastern: true, lang: "ar")
        return HStack {
            Spacer()
            Text(pageText)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(inkColor.opacity(0.85))
                .padding(.horizontal, 14)
                .frame(height: 26)
                .background {
                    Canvas { ctx, sz in
                        let w = sz.width
                        let h = sz.height
                        let r = h / 2
                        let outer = Path(roundedRect: CGRect(x: 0.5, y: 0.5, width: w - 1, height: h - 1), cornerRadius: r)
                        ctx.fill(outer, with: .color(tint.opacity(0.08)))
                        ctx.stroke(outer, with: .color(tint.opacity(0.75)), lineWidth: 1)

                        let inset: CGFloat = 2.5
                        if w > inset * 2 && h > inset * 2 {
                            let inner = Path(roundedRect: CGRect(x: inset, y: inset, width: w - inset * 2, height: h - inset * 2), cornerRadius: (h - inset * 2) / 2)
                            ctx.stroke(inner, with: .color(tint.opacity(0.35)), lineWidth: 0.6)
                        }

                        var wings = Path()
                        wings.move(to: CGPoint(x: -7, y: h / 2)); wings.addLine(to: CGPoint(x: 0, y: h / 2))
                        wings.move(to: CGPoint(x: w, y: h / 2)); wings.addLine(to: CGPoint(x: w + 7, y: h / 2))
                        ctx.stroke(wings, with: .color(tint.opacity(0.7)), lineWidth: 0.8)
                        ctx.fill(Path(ellipseIn: CGRect(x: -8.2, y: h / 2 - 1.2, width: 2.4, height: 2.4)), with: .color(tint))
                        ctx.fill(Path(ellipseIn: CGRect(x: w + 5.8, y: h / 2 - 1.2, width: 2.4, height: 2.4)), with: .color(tint))
                    }
                }
            Spacer()
        }
        .frame(minHeight: 28)
    }
}

extension UIColor {
    var argbValue: UInt32 {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if getRed(&r, green: &g, blue: &b, alpha: &a) {
            let ai = UInt32(max(0, min(255, Int((a * 255).rounded()))))
            let ri = UInt32(max(0, min(255, Int((r * 255).rounded()))))
            let gi = UInt32(max(0, min(255, Int((g * 255).rounded()))))
            let bi = UInt32(max(0, min(255, Int((b * 255).rounded()))))
            return (ai << 24) | (ri << 16) | (gi << 8) | bi
        }
        var w: CGFloat = 0
        if getWhite(&w, alpha: &a) {
            let ai = UInt32(max(0, min(255, Int((a * 255).rounded()))))
            let wi = UInt32(max(0, min(255, Int((w * 255).rounded()))))
            return (ai << 24) | (wi << 16) | (wi << 8) | wi
        }
        return 0xFF1E1B18
    }

    var perceivedLuminance: CGFloat {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 1
        if getRed(&r, green: &g, blue: &b, alpha: &a) {
            return 0.2126 * r + 0.7152 * g + 0.0722 * b
        }
        var w: CGFloat = 0
        if getWhite(&w, alpha: &a) { return w }
        return 0
    }
}

final class PageFontAyahUIView: UIView {
    private static let fontScale: CGFloat = 0.86
    private static let linePitch: CGFloat = 1.02

    var ayah: PageFontAyahModel? { didSet { setNeedsDisplay() } }
    var fontSize: CGFloat = 24 { didSet { setNeedsDisplay() } }
    var inkColor: UIColor = .label { didSet { setNeedsDisplay() } }
    var centered: Bool = false { didSet { setNeedsDisplay() } }
    var maxLines: Int = .max { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { fatalError() }

    private func wrapLines(availableWidth: CGFloat) -> (lines: [[PageFontAyahWord]], truncated: Bool, textPx: CGFloat, lineHeight: CGFloat) {
        guard let ayah, !ayah.words.isEmpty else { return ([], false, 0, 0) }
        let textPx = fontSize * Self.fontScale
        let lineHeight = (ayah.ascentEm + ayah.descentEm) * textPx * Self.linePitch
        let limit = availableWidth > 1 ? availableWidth : ayah.words.reduce(CGFloat(0)) { $0 + $1.emWidth * textPx }

        var lines: [[PageFontAyahWord]] = []
        var current: [PageFontAyahWord] = []
        var used: CGFloat = 0

        for word in ayah.words {
            let w = word.emWidth * textPx
            if !current.isEmpty && used + w > limit {
                lines.append(current)
                current = []
                used = 0
            }
            current.append(word)
            used += w
        }
        if !current.isEmpty { lines.append(current) }

        let cut = lines.count > maxLines
        if cut {
            var kept = Array(lines.prefix(maxLines))
            if var last = kept.last {
                let ellipsisRoom = textPx * 0.9
                while last.count > 1 && last.reduce(CGFloat(0), { $0 + $1.emWidth * textPx }) + ellipsisRoom > limit {
                    last.removeLast()
                }
                kept[kept.count - 1] = last
            }
            return (kept, true, textPx, lineHeight)
        }
        return (lines, false, textPx, lineHeight)
    }

    func measuredSize(proposedWidth: CGFloat?) -> CGSize {
        guard let ayah, !ayah.words.isEmpty else { return .zero }
        let widthLimit = proposedWidth ?? 10_000
        let wrapped = wrapLines(availableWidth: widthLimit)
        let widest = wrapped.lines.map { line in
            line.reduce(CGFloat(0)) { $0 + $1.emWidth * wrapped.textPx }
        }.max() ?? 0
        let resolvedWidth = proposedWidth ?? widest
        let height = CGFloat(max(1, wrapped.lines.count)) * wrapped.lineHeight
        return CGSize(width: ceil(resolvedWidth), height: ceil(height))
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let ayah, !ayah.words.isEmpty else { return }
        let wrapped = wrapLines(availableWidth: bounds.width)
        let textPx = wrapped.textPx
        let lineHeight = wrapped.lineHeight
        let topPad = (lineHeight - (ayah.ascentEm + ayah.descentEm) * textPx) / 2.0
        let inkArgb = inkColor.argbValue
        let isDarkPaper = inkColor.perceivedLuminance > 0.5

        ctx.saveGState()
        ctx.setFillColor(inkColor.cgColor)
        ctx.setTextDrawingMode(.fill)

        for (row, words) in wrapped.lines.enumerated() {
            let baseline = CGFloat(row) * lineHeight + topPad + ayah.ascentEm * textPx
            let lineWidth = words.reduce(CGFloat(0)) { $0 + $1.emWidth * textPx }
            var right = centered ? (bounds.width + lineWidth) / 2.0 : bounds.width

            for word in words {
                let ctFont = word.face.isColorFont
                    ? word.face.font(size: textPx, inkArgb: inkArgb, isDark: isDarkPaper)
                    : word.face.font(size: textPx)
                let attrs: [NSAttributedString.Key: Any] = [
                    NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): inkColor.cgColor
                ]
                var x = right
                for cu in word.glyphs.utf16 {
                    x -= word.face.advance(codeUnit: cu) * textPx
                    let ch = String(utf16CodeUnits: [cu], count: 1)
                    let line = CTLineCreateWithAttributedString(NSAttributedString(string: ch, attributes: attrs))
                    ctx.saveGState()
                    ctx.translateBy(x: x, y: baseline)
                    ctx.scaleBy(x: 1.0, y: -1.0)
                    ctx.textMatrix = .identity
                    ctx.textPosition = .zero
                    CTLineDraw(line, ctx)
                    ctx.restoreGState()
                }
                right -= word.emWidth * textPx
            }

            if wrapped.truncated && row == wrapped.lines.count - 1 {
                let dots = NSAttributedString(
                    string: "…",
                    attributes: [
                        .font: UIFont.systemFont(ofSize: textPx * 0.6),
                        .foregroundColor: inkColor
                    ]
                )
                let line = CTLineCreateWithAttributedString(dots)
                let dotW = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
                ctx.saveGState()
                ctx.translateBy(x: max(0, right - dotW), y: baseline)
                ctx.scaleBy(x: 1.0, y: -1.0)
                ctx.textMatrix = .identity
                ctx.textPosition = .zero
                CTLineDraw(line, ctx)
                ctx.restoreGState()
            }
        }
        ctx.restoreGState()
    }
}

struct PageFontAyahView: UIViewRepresentable {
    let ayah: PageFontAyahModel
    var fontSize: CGFloat = 24
    let color: Color
    var centered: Bool = false
    var maxLines: Int = .max

    func makeUIView(context: Context) -> PageFontAyahUIView {
        let view = PageFontAyahUIView()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ uiView: PageFontAyahUIView, context: Context) {
        uiView.ayah = ayah
        uiView.fontSize = fontSize
        uiView.inkColor = UIColor(color)
        uiView.centered = centered
        uiView.maxLines = maxLines
        uiView.accessibilityLabel = ayah.spokenText
        uiView.isAccessibilityElement = true
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PageFontAyahUIView, context: Context) -> CGSize? {
        uiView.measuredSize(proposedWidth: proposal.width)
    }
}
