import Foundation

public enum TajweedRule: String, CaseIterable, Sendable, Identifiable {
    case maddLazim
    case maddHamza
    case maddStop
    case maddNatural
    case ghunnah
    case tafkheem
    case qalqalah
    case silent

    public var id: String { rawValue }

    public var paletteEntries: [Int] {
        switch self {
        case .maddLazim: return [3]
        case .maddHamza: return [9]
        case .maddStop: return [4]
        case .maddNatural: return [5]
        case .ghunnah: return [6]
        case .tafkheem: return [7]
        case .qalqalah: return [8]
        case .silent: return [1, 2, 15]
        }
    }

    public var lightRGB: UInt32 {
        switch self {
        case .maddLazim: return 0xB50000
        case .maddHamza: return 0xF40000
        case .maddStop: return 0xFF7B00
        case .maddNatural: return 0xCE9E00
        case .ghunnah: return 0x09B000
        case .tafkheem: return 0x3F48E6
        case .qalqalah: return 0x2FADFF
        case .silent: return 0xA5A5A5
        }
    }

    public var darkRGB: UInt32 {
        switch self {
        case .maddLazim: return 0xFF4A4A
        case .maddHamza: return 0xFF7FA6
        case .maddStop: return 0xFF9A45
        case .maddNatural: return 0xE6C040
        case .ghunnah: return 0x4CCF78
        case .tafkheem: return 0x8F9BFF
        case .qalqalah: return 0x4FD2FF
        case .silent: return 0x8E9494
        }
    }

    public var titleKey: String {
        switch self {
        case .maddLazim: return "tajweed_madd_lazim"
        case .maddHamza: return "tajweed_madd_hamza"
        case .maddStop: return "tajweed_madd_stop"
        case .maddNatural: return "tajweed_madd_natural"
        case .ghunnah: return "tajweed_ghunnah"
        case .tafkheem: return "tajweed_tafkheem"
        case .qalqalah: return "tajweed_qalqalah"
        case .silent: return "tajweed_silent"
        }
    }

    public var detailKey: String {
        switch self {
        case .maddLazim: return "tajweed_madd_lazim_detail"
        case .maddHamza: return "tajweed_madd_hamza_detail"
        case .maddStop: return "tajweed_madd_stop_detail"
        case .maddNatural: return "tajweed_madd_natural_detail"
        case .ghunnah: return "tajweed_ghunnah_detail"
        case .tafkheem: return "tajweed_tafkheem_detail"
        case .qalqalah: return "tajweed_qalqalah_detail"
        case .silent: return "tajweed_silent_detail"
        }
    }

    public var sampleLetter: String {
        switch self {
        case .maddLazim, .maddHamza, .maddStop: return "آ"
        case .maddNatural: return "ـٰ"
        case .ghunnah: return "نّ"
        case .tafkheem: return "ر"
        case .qalqalah: return "قْ"
        case .silent: return "ٱ"
        }
    }

    public func argb(isDark: Bool) -> UInt32 {
        0xFF00_0000 | (isDark ? darkRGB : lightRGB)
    }
}

public enum TajweedColours {
    public static let rules: [TajweedRule] = TajweedRule.allCases
    public static let textEntries: Set<Int> = [0, 13, 14]
    public static let medallionEntries: Set<Int> = [10, 11, 12]

    private static let medallionLight: [Int: UInt32] = [
        10: 0x2CA4AB,
        11: 0xFF0080,
        12: 0xD8E9D8
    ]

    private static let medallionDark: [Int: UInt32] = [
        10: 0x009B68,
        11: 0xAA8A1C,
        12: 0x2E544F
    ]

    // With inColour false every rule draws in ink while the ayah medallion keeps its colours,
    // turning the 1441H tajweed page fonts into the plain-ink 1441H Madinah Mushaf.
    public static func palette(isDark: Bool, inkArgb: UInt32, inColour: Bool = true) -> [Int: UInt32] {
        var result: [Int: UInt32] = [:]
        result.reserveCapacity(16)
        for entry in textEntries {
            result[entry] = inkArgb
        }
        for rule in TajweedRule.allCases {
            let colour = inColour ? rule.argb(isDark: isDark) : inkArgb
            for entry in rule.paletteEntries {
                result[entry] = colour
            }
        }
        let medallion = isDark ? medallionDark : medallionLight
        for (entry, rgb) in medallion {
            result[entry] = 0xFF00_0000 | rgb
        }
        return result
    }
}

public enum TajweedFontPatch {
    private static let cpalTag: [UInt8] = [0x43, 0x50, 0x41, 0x4C]

    // Rewrites OpenType CPAL colour records in memory so COLR v0 page glyphs follow the paper ink
    // and light/dark tajweed rule palette without touching offsets or table lengths.
    public static func patch(fontData: Data, colours: [Int: UInt32]) -> Data? {
        guard fontData.count >= 12 else { return nil }
        var bytes = [UInt8](fontData)
        guard let cpal = findTable(bytes, tag: cpalTag) else { return nil }
        let start = cpal.lowerBound
        let length = cpal.count
        guard length >= 12 else { return nil }

        let entries = u16(bytes, start + 2)
        let palettes = u16(bytes, start + 4)
        let records = u16(bytes, start + 6)
        guard let recordsRel = u32(bytes, start + 8) else { return nil }
        let indicesEnd = 12 + palettes * 2
        let recordsAt = start + recordsRel
        guard indicesEnd <= length,
              recordsAt >= start,
              recordsAt + records * 4 <= cpal.upperBound else {
            return nil
        }

        for p in 0..<palettes {
            let first = u16(bytes, start + 12 + p * 2)
            for (entry, argb) in colours {
                guard entry >= 0, entry < entries, first + entry < records else { continue }
                // OpenType CPAL colour records are stored blue, green, red, alpha.
                let at = recordsAt + (first + entry) * 4
                bytes[at] = UInt8(argb & 0xFF)
                bytes[at + 1] = UInt8((argb >> 8) & 0xFF)
                bytes[at + 2] = UInt8((argb >> 16) & 0xFF)
                bytes[at + 3] = UInt8((argb >> 24) & 0xFF)
            }
        }

        return Data(bytes)
    }

    private static func findTable(_ b: [UInt8], tag: [UInt8]) -> Range<Int>? {
        let count = u16(b, 4)
        guard 12 + count * 16 <= b.count else { return nil }
        for i in 0..<count {
            let rec = 12 + i * 16
            if b[rec] == tag[0] && b[rec + 1] == tag[1] && b[rec + 2] == tag[2] && b[rec + 3] == tag[3] {
                guard let offset = u32(b, rec + 8), let length = u32(b, rec + 12) else { return nil }
                guard offset >= 0, length >= 0, offset + length <= b.count else { return nil }
                return offset..<(offset + length)
            }
        }
        return nil
    }

    private static func u16(_ b: [UInt8], _ at: Int) -> Int {
        (Int(b[at]) << 8) | Int(b[at + 1])
    }

    private static func u32(_ b: [UInt8], _ at: Int) -> Int? {
        let val = (UInt64(b[at]) << 24) | (UInt64(b[at + 1]) << 16) | (UInt64(b[at + 2]) << 8) | UInt64(b[at + 3])
        guard val <= UInt64(Int.max) else { return nil }
        return Int(val)
    }
}

public struct AyahAudioTiming: Sendable, Equatable {
    public let surahNumber: Int
    public let ayahNumber: Int
    public let startMs: Int64
    public let endMs: Int64

    public init(surahNumber: Int, ayahNumber: Int, startMs: Int64, endMs: Int64) {
        self.surahNumber = surahNumber
        self.ayahNumber = ayahNumber
        self.startMs = startMs
        self.endMs = endMs
    }
}

public enum BundledReciterTimings {
    public static let bundledReciterIds: Set<String> = ["ar.husarykids"]

    public static func parseTSV(_ text: String) -> [Int: [AyahAudioTiming]] {
        var bySurah: [Int: [AyahAudioTiming]] = [:]
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let cols = line.split(separator: "\t")
            guard cols.count >= 4,
                  let surah = Int(cols[0]),
                  let ayah = Int(cols[1]),
                  let from = Int64(cols[2]),
                  let to = Int64(cols[3]) else { continue }
            bySurah[surah, default: []].append(
                AyahAudioTiming(surahNumber: surah, ayahNumber: ayah, startMs: from, endMs: to)
            )
        }
        for key in bySurah.keys {
            bySurah[key]?.sort { $0.ayahNumber < $1.ayahNumber }
        }
        return bySurah
    }

    public static func ayah(atMs positionMs: Int64, in segments: [AyahAudioTiming]) -> AyahAudioTiming? {
        guard !segments.isEmpty else { return nil }
        if let exact = segments.first(where: { positionMs >= $0.startMs && positionMs < $0.endMs }) {
            return exact
        }
        return segments.last(where: { positionMs >= $0.startMs }) ?? segments.first
    }
}
