import Foundation

public enum VideoShape: String, CaseIterable, Codable, Sendable, Identifiable {
    case story
    case square
    case wide

    public var id: String { rawValue }

    public var ratioW: Int {
        switch self {
        case .story: return 9
        case .square: return 1
        case .wide: return 16
        }
    }

    public var ratioH: Int {
        switch self {
        case .story: return 16
        case .square: return 1
        case .wide: return 9
        }
    }

    public var aspect: Double { Double(ratioW) / Double(ratioH) }

    public func pixelSize(quality: VideoQuality) -> (width: Int, height: Int) {
        let short = quality.shortSide
        let long = short * 16 / 9
        switch self {
        case .story: return (short, long)
        case .square: return (short, short)
        case .wide: return (long, short)
        }
    }
}

public enum VideoQuality: String, CaseIterable, Codable, Sendable, Identifiable {
    case hd
    case fullHd

    public var id: String { rawValue }

    public var shortSide: Int {
        switch self {
        case .hd: return 720
        case .fullHd: return 1080
        }
    }
}

public enum VideoScene: String, CaseIterable, Codable, Sendable, Identifiable {
    case pattern
    case plain

    public var id: String { rawValue }
}

public enum VideoClip: String, CaseIterable, Codable, Sendable, Identifiable {
    case stars
    case sunset
    case clouds
    case horizon
    case sea
    case rain
    case forest
    case waterfall
    case dunes
    case moon
    case aurora
    case mosque
    case mountains
    case lake
    case autumn
    case snow
    case sunrise
    case milkyway
    case lanterns
    case grain
    case gold
    case candle
    case brook
    case meadow
    case palms
    case mist
    case minaret
    case shore

    public var id: String { rawValue }

    public var bytes: Int64 {
        switch self {
        case .stars: return 2_114_707
        case .sunset: return 1_191_224
        case .clouds: return 3_584_277
        case .horizon: return 2_861_884
        case .sea: return 7_827_152
        case .rain: return 6_300_914
        case .forest: return 7_627_606
        case .waterfall: return 7_815_645
        case .dunes: return 1_529_241
        case .moon: return 3_254_843
        case .aurora: return 6_734_401
        case .mosque: return 2_094_314
        case .mountains: return 2_123_334
        case .lake: return 1_855_901
        case .autumn: return 7_830_124
        case .snow: return 7_593_456
        case .sunrise: return 1_429_787
        case .milkyway: return 4_721_877
        case .lanterns: return 6_695_992
        case .grain: return 6_799_251
        case .gold: return 3_163_197
        case .candle: return 327_149
        case .brook: return 3_774_966
        case .meadow: return 6_845_461
        case .palms: return 5_315_924
        case .mist: return 1_650_601
        case .minaret: return 1_274_615
        case .shore: return 7_730_445
        }
    }

    public var fileName: String { "\(rawValue).mp4" }
    public var assetPath: String { "video/backgrounds/v1/\(fileName)" }
    public var cdnURL: String { SirajAssetURLs.cdn(assetPath).absoluteString }
    public var rawURL: String { SirajAssetURLs.raw(assetPath).absoluteString }
    public var previewImageAsset: String { "quran_video_bg_\(rawValue)" }
    public var labelKey: String { "quran_video_clip_\(rawValue)" }
}

public struct VideoSpan: Sendable, Equatable, Hashable {
    public let surah: Int
    public let from: Int
    public let to: Int

    public init(surah: Int, from: Int, to: Int) {
        self.surah = surah
        self.from = from
        self.to = to
    }

    public var verses: Int { max(0, to - from + 1) }
}

public enum VideoTemplate: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case ayatAlKursi
    case kahfOpening
    case salawat
    case baqarahEnd
    case threeQuls
    case ramadan
    case duas

    public var id: String { rawValue }

    public var labelKey: String {
        switch self {
        case .ayatAlKursi: return "quran_video_tpl_kursi"
        case .kahfOpening: return "quran_video_tpl_kahf"
        case .salawat: return "quran_video_tpl_salawat"
        case .baqarahEnd: return "quran_video_tpl_baqarah_end"
        case .threeQuls: return "quran_video_tpl_quls"
        case .ramadan: return "quran_video_tpl_ramadan"
        case .duas: return "quran_video_tpl_duas"
        }
    }

    public var spans: [VideoSpan] {
        switch self {
        case .ayatAlKursi:
            return [VideoSpan(surah: 2, from: 255, to: 255)]
        case .kahfOpening:
            return [VideoSpan(surah: 18, from: 1, to: 10)]
        case .salawat:
            return [VideoSpan(surah: 33, from: 56, to: 56)]
        case .baqarahEnd:
            return [VideoSpan(surah: 2, from: 285, to: 286)]
        case .threeQuls:
            return [
                VideoSpan(surah: 112, from: 1, to: 4),
                VideoSpan(surah: 113, from: 1, to: 5),
                VideoSpan(surah: 114, from: 1, to: 6)
            ]
        case .ramadan:
            return [
                VideoSpan(surah: 2, from: 183, to: 183),
                VideoSpan(surah: 2, from: 185, to: 185)
            ]
        case .duas:
            return [
                VideoSpan(surah: 2, from: 201, to: 201),
                VideoSpan(surah: 3, from: 8, to: 8),
                VideoSpan(surah: 7, from: 23, to: 23),
                VideoSpan(surah: 14, from: 40, to: 41),
                VideoSpan(surah: 25, from: 74, to: 74)
            ]
        }
    }

    // Calendar weekday: 1 = Sunday ... 6 = Friday, 7 = Saturday
    public static func quickPicks(forCalendarWeekday weekday: Int) -> [VideoTemplate] {
        if weekday == 6 {
            return [.kahfOpening, .salawat, .ayatAlKursi]
        }
        return [.ayatAlKursi, .baqarahEnd, .threeQuls]
    }
}

public enum VideoUnderText: String, CaseIterable, Codable, Sendable, Identifiable {
    case none
    case meaning
    case tafsir

    public var id: String { rawValue }
}

public enum VideoTextSize: String, CaseIterable, Codable, Sendable, Identifiable {
    case small
    case medium
    case large

    public var id: String { rawValue }

    public var scale: Double {
        switch self {
        case .small: return 0.86
        case .medium: return 1.0
        case .large: return 1.14
        }
    }
}

public enum VideoLayout: String, CaseIterable, Codable, Sendable, Identifiable {
    case centred
    case words
    case side

    public var id: String { rawValue }
}

public struct VideoDesign: Codable, Sendable, Equatable {
    public var showSurahName: Bool
    public var showReciter: Bool
    public var under: VideoUnderText
    public var textSize: VideoTextSize
    public var layout: VideoLayout

    public init(
        showSurahName: Bool = true,
        showReciter: Bool = true,
        under: VideoUnderText = .none,
        textSize: VideoTextSize = .medium,
        layout: VideoLayout = .centred
    ) {
        self.showSurahName = showSurahName
        self.showReciter = showReciter
        self.under = under
        self.textSize = textSize
        self.layout = layout
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.showSurahName = try c.decodeIfPresent(Bool.self, forKey: .showSurahName) ?? true
        self.showReciter = try c.decodeIfPresent(Bool.self, forKey: .showReciter) ?? true
        self.under = try c.decodeIfPresent(VideoUnderText.self, forKey: .under) ?? .none
        self.textSize = try c.decodeIfPresent(VideoTextSize.self, forKey: .textSize) ?? .medium
        self.layout = try c.decodeIfPresent(VideoLayout.self, forKey: .layout) ?? .centred
    }
}

public struct VideoHeading: Sendable, Equatable {
    public let surahTitle: String
    public let rangeLabel: String

    public init(surahTitle: String, rangeLabel: String) {
        self.surahTitle = surahTitle
        self.rangeLabel = rangeLabel
    }
}

public struct VideoVerse: Sendable, Equatable {
    public let startUs: Int64
    public let endUs: Int64
    public let text: String
    public let number: Int
    public let under: String?
    public let part: Int

    public init(startUs: Int64, endUs: Int64, text: String, number: Int, under: String? = nil, part: Int = 0) {
        self.startUs = startUs
        self.endUs = endUs
        self.text = text
        self.number = number
        self.under = under
        self.part = part
    }
}

public struct VideoLabels: Sendable, Equatable {
    public let surahTitle: String
    public let rangeLabel: String
    public let reciterLine: String
    public let madeWith: String
    public let underIsRtl: Bool
    public let laterParts: [VideoHeading]

    public init(
        surahTitle: String,
        rangeLabel: String,
        reciterLine: String,
        madeWith: String,
        underIsRtl: Bool,
        laterParts: [VideoHeading] = []
    ) {
        self.surahTitle = surahTitle
        self.rangeLabel = rangeLabel
        self.reciterLine = reciterLine
        self.madeWith = madeWith
        self.underIsRtl = underIsRtl
        self.laterParts = laterParts
    }

    public func heading(forPart part: Int) -> VideoHeading {
        if part > 0 && part - 1 < laterParts.count {
            return laterParts[part - 1]
        }
        return VideoHeading(surahTitle: surahTitle, rangeLabel: rangeLabel)
    }
}

public struct VideoScript: Sendable, Equatable {
    public let verses: [VideoVerse]
    public let labels: VideoLabels
    public let design: VideoDesign
    public let durationUs: Int64

    public init(verses: [VideoVerse], labels: VideoLabels, design: VideoDesign, durationUs: Int64) {
        self.verses = verses
        self.labels = labels
        self.design = design
        self.durationUs = durationUs
    }
}

public struct VersePart: Sendable, Equatable {
    public let surah: Int
    public let ayah: Int
    public let global: Int
    public let text: String
    public let number: Int
    public let part: Int

    public init(surah: Int, ayah: Int, global: Int, text: String, number: Int, part: Int = 0) {
        self.surah = surah
        self.ayah = ayah
        self.global = global
        self.text = text
        self.number = number
        self.part = part
    }
}

public enum QuranVideoPlanner {
    public static let maxVerses = 15

    public static func recitationParts(
        spans: [VideoSpan],
        ayahsOf: (Int) -> [Ayah],
        opening: Ayah?
    ) -> [VersePart] {
        var result: [VersePart] = []
        for (idx, span) in spans.enumerated() {
            let chunk = recitationParts(
                surah: span.surah,
                from: span.from,
                to: span.to,
                ayahs: ayahsOf(span.surah),
                opening: opening,
                part: idx
            )
            result.append(contentsOf: chunk)
        }
        return result
    }

    public static func recitationParts(
        surah: Int,
        from: Int,
        to: Int,
        ayahs: [Ayah],
        opening: Ayah?,
        part: Int = 0
    ) -> [VersePart] {
        var parts: [VersePart] = []
        let includeBasmala = from == 1 && surah != 1 && surah != 9 && opening != nil
        if includeBasmala, let opening {
            parts.append(VersePart(
                surah: 1,
                ayah: 1,
                global: opening.number,
                text: opening.textUthmani.trimmingCharacters(in: .whitespacesAndNewlines),
                number: 0,
                part: part
            ))
        }
        let filtered = ayahs
            .filter { $0.numberInSurah >= from && $0.numberInSurah <= to }
            .sorted { $0.numberInSurah < $1.numberInSurah }
        for a in filtered {
            parts.append(VersePart(
                surah: a.surahNumber,
                ayah: a.numberInSurah,
                global: a.number,
                text: a.textUthmani.trimmingCharacters(in: .whitespacesAndNewlines),
                number: a.numberInSurah,
                part: part
            ))
        }
        if includeBasmala && parts.count > 1 {
            let basmalaText = parts[0].text
            let first = parts[1]
            if !basmalaText.isEmpty && first.text.hasPrefix(basmalaText) {
                let stripped = String(first.text.dropFirst(basmalaText.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                parts[1] = VersePart(surah: first.surah, ayah: first.ayah, global: first.global, text: stripped, number: first.number, part: part)
            }
        }
        return parts
    }
}
