import XCTest
import SQLite3
import zlib
@testable import SirajCore

final class QuranTests: XCTestCase {
    func testMushafEditionResolutionAndPagination() {
        XCTAssertEqual(MushafEdition.resolve(nil), .madinah1441)
        XCTAssertEqual(MushafEdition.resolve(""), .madinah1441)
        XCTAssertEqual(MushafEdition.resolve("kfgqpc_v1"), .madinah)
        XCTAssertEqual(MushafEdition.resolve("madinah_1441"), .madinah1441)
        XCTAssertEqual(MushafEdition.resolve("tajweed_v4"), .tajweed)
        XCTAssertEqual(MushafEdition.resolve("indopak"), .indopak)
        XCTAssertEqual(MushafEdition.resolve("nastaleeq"), .indopak)
        XCTAssertEqual(MushafEdition.resolve("shamarly"), .shamarly)
        XCTAssertEqual(MushafEdition.resolve("unknown"), .madinah)

        XCTAssertEqual(MushafPageBorder.resolve("Auto", edition: .shamarly), .ruled)
        XCTAssertEqual(MushafPageBorder.resolve("Auto", edition: .madinah1441), .none)
        XCTAssertEqual(MushafPageBorder.resolve("Ornate", edition: .madinah), .ornate)
        XCTAssertEqual(MushafPageBorder.fromId("classic"), .classic)
        XCTAssertEqual(ShamarlyMeasures.measureEm(page: 1), 18.80, accuracy: 0.001)
        XCTAssertEqual(ShamarlyMeasures.measureEm(page: 521), 19.92, accuracy: 0.001)

        XCTAssertEqual(MushafEdition.madinah1441.databaseScriptType, "tajweed_v4")
        XCTAssertEqual(MushafEdition.tajweed.databaseScriptType, "tajweed_v4")
        XCTAssertTrue(MushafEdition.madinah1441.usesTajweedFonts)
        XCTAssertTrue(MushafEdition.tajweed.usesTajweedFonts)
        XCTAssertFalse(MushafEdition.madinah.usesTajweedFonts)

        XCTAssertEqual(QuranTables.pageForSurah(1, edition: .madinah), 1)
        XCTAssertEqual(QuranTables.pageForSurah(114, edition: .madinah), 604)
        XCTAssertEqual(QuranTables.pageForSurah(114, edition: .madinah1441), 604)
        XCTAssertEqual(QuranTables.pageForSurah(114, edition: .tajweed), 604)
        XCTAssertEqual(QuranTables.pageForSurah(114, edition: .indopak), 610)
        XCTAssertEqual(QuranTables.pageForSurah(114, edition: .shamarly), 521)

        XCTAssertEqual(QcfGlyphTable.v4Glyph(slot: 0), String(UnicodeScalar(0xFC41)!))
        XCTAssertEqual(QcfGlyphTable.v4Glyph(slot: 187), String(UnicodeScalar(0xFCFC)!))
        XCTAssertEqual(QcfGlyphTable.v4Glyph(slot: 188), "")

        XCTAssertEqual(QuranTables.juzForPage(1, edition: .madinah), 1)
        XCTAssertEqual(QuranTables.juzForPage(582, edition: .madinah), 30)
        XCTAssertEqual(QuranTables.juzForPage(586, edition: .indopak), 30)
        XCTAssertEqual(QuranTables.juzForPage(497, edition: .shamarly), 30)

        XCTAssertEqual(JuzBoundaries.juzOf(surah: 1, ayah: 1), 1)
        XCTAssertEqual(JuzBoundaries.juzOf(surah: 2, ayah: 255), 3)
        XCTAssertEqual(JuzBoundaries.juzOf(surah: 78, ayah: 1), 30)
        XCTAssertEqual(JuzBoundaries.juzOf(surah: 114, ayah: 6), 30)
    }

    func testAutoScrollPaceStepsAndMath() {
        XCTAssertEqual(AutoScrollPace.defaultSeconds, 90)
        XCTAssertEqual(AutoScrollPace.nearest(88), 90)
        XCTAssertEqual(AutoScrollPace.nearest(10), 20)
        XCTAssertEqual(AutoScrollPace.nearest(500), 300)
        XCTAssertEqual(AutoScrollPace.shorter(90), 75)
        XCTAssertEqual(AutoScrollPace.longer(90), 105)
        XCTAssertEqual(AutoScrollPace.shorter(20), 20)
        XCTAssertEqual(AutoScrollPace.longer(300), 300)
        XCTAssertEqual(AutoScrollPace.clock(90), "1:30")
        XCTAssertEqual(AutoScrollPace.clock(45), "0:45")
        XCTAssertEqual(AutoScrollPace.clock(300), "5:00")
        XCTAssertEqual(AutoScrollPace.scrollFraction(0.05), 0.0, accuracy: 0.0001)
        XCTAssertEqual(AutoScrollPace.scrollFraction(0.5), 0.5, accuracy: 0.0001)
        XCTAssertEqual(AutoScrollPace.scrollFraction(0.95), 1.0, accuracy: 0.0001)
        XCTAssertEqual(AutoScrollPace.scrollFraction(AutoScrollPace.progressAt(0.35)), 0.35, accuracy: 0.0001)
    }

    func testQuranVideoClipsTemplatesAndMultiSpanPlanner() throws {
        XCTAssertEqual(VideoClip.allCases.count, 28)
        for clip in VideoClip.allCases {
            XCTAssertGreaterThan(clip.bytes, 0)
            XCTAssertTrue(clip.previewImageAsset.hasPrefix("quran_video_bg_"))
            XCTAssertTrue(clip.labelKey.hasPrefix("quran_video_clip_"))
        }

        XCTAssertEqual(VideoLayout.allCases, [.centred, .words, .side])
        let legacyDesign = Data(#"{"showSurahName":true,"showReciter":false,"under":"none","textSize":"large"}"#.utf8)
        let decodedDesign = try JSONDecoder().decode(VideoDesign.self, from: legacyDesign)
        XCTAssertEqual(decodedDesign.layout, .centred)
        XCTAssertEqual(decodedDesign.textSize, .large)
        XCTAssertFalse(decodedDesign.showReciter)

        XCTAssertEqual(VideoTemplate.allCases.count, 7)
        XCTAssertEqual(VideoTemplate.quickPicks(forCalendarWeekday: 6), [.kahfOpening, .salawat, .ayatAlKursi])
        XCTAssertEqual(VideoTemplate.quickPicks(forCalendarWeekday: 2), [.ayatAlKursi, .baqarahEnd, .threeQuls])

        let opening = Ayah(number: 1, surahNumber: 1, numberInSurah: 1, textUthmani: "بِسْمِ اللَّهِ", juz: 1, page: 1, hizb: 1, rub: 1, sajda: false)
        let ayahs112 = [Ayah(number: 6222, surahNumber: 112, numberInSurah: 1, textUthmani: "قُلْ هُوَ اللَّهُ أَحَدٌ", juz: 30, page: 604, hizb: 60, rub: 240, sajda: false)]
        let ayahs113 = [Ayah(number: 6226, surahNumber: 113, numberInSurah: 1, textUthmani: "قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ", juz: 30, page: 604, hizb: 60, rub: 240, sajda: false)]
        let parts = QuranVideoPlanner.recitationParts(
            spans: [VideoSpan(surah: 112, from: 1, to: 1), VideoSpan(surah: 113, from: 1, to: 1)],
            ayahsOf: { $0 == 112 ? ayahs112 : ayahs113 },
            opening: opening
        )
        XCTAssertEqual(parts.count, 4) // basmala + ayah for each surah
        XCTAssertEqual(parts[0].part, 0)
        XCTAssertEqual(parts[1].part, 0)
        XCTAssertEqual(parts[2].part, 1)
        XCTAssertEqual(parts[3].part, 1)

        let labels = VideoLabels(
            surahTitle: "Al-Ikhlas",
            rangeLabel: "1-4",
            reciterLine: "Reciter",
            madeWith: "Siraj",
            underIsRtl: false,
            laterParts: [VideoHeading(surahTitle: "Al-Falaq", rangeLabel: "1-5")]
        )
        XCTAssertEqual(labels.heading(forPart: 0).surahTitle, "Al-Ikhlas")
        XCTAssertEqual(labels.heading(forPart: 1).surahTitle, "Al-Falaq")
        XCTAssertEqual(labels.heading(forPart: 5).surahTitle, "Al-Ikhlas")
    }

    func testTajweedColoursAndCPALFontPatch() {
        let ink: UInt32 = 0xFF3E2723
        for isDark in [false, true] {
            let full = TajweedColours.palette(isDark: isDark, inkArgb: ink, inColour: true)
            XCTAssertEqual(Set(full.keys), Set(0...15))
            let plain = TajweedColours.palette(isDark: isDark, inkArgb: ink, inColour: false)
            XCTAssertEqual(Set(plain.keys), Set(0...15))
            for (entry, col) in plain {
                if TajweedColours.medallionEntries.contains(entry) {
                    XCTAssertEqual(col, full[entry])
                } else {
                    XCTAssertEqual(col, ink)
                }
            }
            let ruleColors = TajweedColours.rules.map { $0.argb(isDark: isDark) }
            XCTAssertEqual(Set(ruleColors).count, ruleColors.count)
        }

        // Minimal valid COLR + CPAL font with 2 palettes x 16 entries initialized to 1, 2, 3, 4.
        let palettes = 2
        let entries = 16
        func makeFont(withCPAL: Bool = true) -> Data {
            func u16(_ a: inout [UInt8], _ v: Int) { a.append(UInt8((v >> 8) & 0xFF)); a.append(UInt8(v & 0xFF)) }
            func u32(_ a: inout [UInt8], _ v: Int) { u16(&a, (v >> 16) & 0xFFFF); u16(&a, v & 0xFFFF) }
            let stub: [UInt8] = [0, 0, 0, 0]
            var cpal: [UInt8] = []
            u16(&cpal, 0); u16(&cpal, entries); u16(&cpal, palettes); u16(&cpal, entries * palettes); u32(&cpal, 12 + palettes * 2)
            for p in 0..<palettes { u16(&cpal, p * entries) }
            for _ in 0..<(entries * palettes) { cpal.append(contentsOf: [1, 2, 3, 4]) }
            let tables: [(String, [UInt8])] = withCPAL ? [("COLR", stub), ("CPAL", cpal)] : [("COLR", stub)]
            var out: [UInt8] = []
            u32(&out, 0x00010000); u16(&out, tables.count); u16(&out, 0); u16(&out, 0); u16(&out, 0)
            var offset = 12 + tables.count * 16
            for (tag, body) in tables {
                out.append(contentsOf: tag.utf8)
                u32(&out, 0); u32(&out, offset); u32(&out, body.count)
                offset += body.count
            }
            for (_, body) in tables { out.append(contentsOf: body) }
            return Data(out)
        }

        let font = makeFont()
        let patched = TajweedFontPatch.patch(fontData: font, colours: [6: 0xFF09B000, 0: 0x80102030])
        XCTAssertNotNil(patched)
        if let p = patched {
            let cpalStart = 12 + 2 * 16 + 4
            let recordsStart = cpalStart + 12 + palettes * 2
            for pal in 0..<palettes {
                let r6 = recordsStart + (pal * entries + 6) * 4
                XCTAssertEqual(Array(p[r6..<(r6 + 4)]), [0x00, 0xB0, 0x09, 0xFF])
                let r0 = recordsStart + (pal * entries + 0) * 4
                XCTAssertEqual(Array(p[r0..<(r0 + 4)]), [0x30, 0x20, 0x10, 0x80])
                let r5 = recordsStart + (pal * entries + 5) * 4
                XCTAssertEqual(Array(p[r5..<(r5 + 4)]), [1, 2, 3, 4])
            }
        }
        XCTAssertNil(TajweedFontPatch.patch(fontData: makeFont(withCPAL: false), colours: [0: 0xFFFFFFFF]))
        XCTAssertNil(TajweedFontPatch.patch(fontData: Data([0, 1, 2]), colours: [0: 0xFFFFFFFF]))
    }

    func testArabicSearchNormalizationAndMatchRanges() {
        let uthmani = "بِسۡمِ ٱللَّهِ ٱلرَّحۡمَـٰنِ ٱلرَّحِيمِ"
        let folded = ArabicSearchText.normalize(uthmani)
        XCTAssertEqual(folded, "بسم الله الرحمن الرحيم")

        let query = ArabicSearchText.normalizeQuery("  الرحمن  ")
        let ranges = ArabicSearchText.matchRanges(in: uthmani, normalizedQuery: query)
        XCTAssertEqual(ranges.count, 1)
        XCTAssertTrue(String(uthmani[ranges[0]]).contains("ٱلرَّحۡمَـٰنِ"))
    }

    func testSurahNamesAndSearchParser() {
        let fatiha = Surah(number: 1, name: "سُورَةُ ٱلْفَاتِحَةِ", englishName: "Al-Fātiĥah", englishNameTranslation: "The Opening", numberOfAyahs: 7, revelationType: "Meccan")
        let baqarah = Surah(number: 2, name: "سُورَةُ البَقَرَةِ", englishName: "Al-Baqarah", englishNameTranslation: "The Cow", numberOfAyahs: 286, revelationType: "Medinan")
        let imran = Surah(number: 3, name: "سُورَةُ آلِ عِمْرَانَ", englishName: "Āli `Imrān", englishNameTranslation: "Family of Imran", numberOfAyahs: 200, revelationType: "Medinan")

        XCTAssertEqual(fatiha.englishName, "Al-Fātiḥah")
        XCTAssertEqual(imran.englishName, "Āli ʿImrān")
        XCTAssertTrue(SurahNames.matches(imran, query: "imran"))
        XCTAssertTrue(SurahNames.matches(fatiha, query: "الفاتحه"))
        XCTAssertTrue(SurahNames.matches(baqarah, query: "2"))
        XCTAssertFalse(SurahNames.matches(baqarah, query: "20"))

        let surahs = [fatiha, baqarah, imran]
        let ref1 = QuranSearchParser.parseExactAyah("2:255", surahs: surahs)
        XCTAssertEqual(ref1?.surahNumber, 2)
        XCTAssertEqual(ref1?.ayahNumber, 255)

        let ref2 = QuranSearchParser.parseExactAyah("البقرة ٢٥٥", surahs: surahs)
        XCTAssertEqual(ref2?.surahNumber, 2)
        XCTAssertEqual(ref2?.ayahNumber, 255)

        XCTAssertEqual(QuranSearchParser.parseDirectPage("صفحة ٤٢", totalPages: 604), 42)
        XCTAssertEqual(QuranSearchParser.parseDirectPage("page 610", totalPages: 610), 610)
        XCTAssertNil(QuranSearchParser.parseDirectPage("999", totalPages: 604))
    }

    func testShamarlyAndLineBreaksAndTafsirParser() {
        XCTAssertEqual(ShamarlyText.openTanween("هُد\u{0657}ى"), "هُد\u{08F0}ى")
        XCTAssertEqual(ShamarlyText.dotlessFinalYa("فِي"), "فِى")
        let qWord = ShamarlyText.word("\u{06DE}وَقَالَ")
        XCTAssertTrue(qWord.opensQuarter)
        XCTAssertTrue(qWord.text.hasPrefix("* "))

        let breaks = MushafLineBreaksTable.parse("""
            1 3,2c
            2 ends 1:2:4
            """)
        XCTAssertEqual(breaks.pages[1]?.counts, [3, 2])
        XCTAssertEqual(breaks.pages[1]?.centred, [false, true])
        XCTAssertEqual(breaks.ends[2], MushafLineBreaksTable.WordKey(surah: 1, ayah: 2, word: 4))

        let fawazJSON = Data(#"{"quran":[{"chapter":1,"verse":1,"ayah":1,"text":"In the name of Allah"}]}"#.utf8)
        XCTAssertEqual(TafsirPayloadParser.parse(data: fawazJSON).first?.text, "In the name of Allah")

        let cloudJSON = Data(#"{"code":200,"data":{"surahs":[{"number":1,"ayahs":[{"number":1,"text":"Praise be to Allah"}]}]}}"#.utf8)
        XCTAssertEqual(TafsirPayloadParser.parse(data: cloudJSON).first?.text, "Praise be to Allah")

        let flatJSON = Data(#"[{"ayah":7,"text":"Flat commentary"}]"#.utf8)
        XCTAssertEqual(TafsirPayloadParser.parse(data: flatJSON).first?.ayahNumber, 7)
    }

    func testGzipAndZipUnpackerRoundTripAndZipSlipRejection() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("siraj-unpack-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // 1. Gzip compress + gunzipFile round-trip
        let original = Data(String(repeating: "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ\n", count: 200).utf8)
        let gzURL = tmp.appendingPathComponent("sample.txt.gz")
        let outURL = tmp.appendingPathComponent("sample.txt")
        let gzData = try gzipCompress(original)
        try gzData.write(to: gzURL)

        try QuranArchiveUnpacker.gunzipFile(source: gzURL, destination: outURL)
        let unpacked = try Data(contentsOf: outURL)
        XCTAssertEqual(unpacked, original)

        // 2. Stored ZIP unpack round-trip
        let zipURL = tmp.appendingPathComponent("fonts.zip")
        let extractDir = tmp.appendingPathComponent("extracted", isDirectory: true)
        try makeMinimalZip(entries: [("nested/QCF_P001.ttf", Data("FAKE_TTF_DATA".utf8))]).write(to: zipURL)
        try QuranArchiveUnpacker.unzipDirectory(source: zipURL, destination: extractDir, flattenBasename: true)
        XCTAssertEqual(try Data(contentsOf: extractDir.appendingPathComponent("QCF_P001.ttf")), Data("FAKE_TTF_DATA".utf8))

        // 3. Zip-slip rejection
        let evilZipURL = tmp.appendingPathComponent("evil.zip")
        try makeMinimalZip(entries: [("../escape.txt", Data("bad".utf8))]).write(to: evilZipURL)
        XCTAssertThrowsError(try QuranArchiveUnpacker.unzipDirectory(source: evilZipURL, destination: extractDir)) { err in
            XCTAssertEqual(err as? QuranArchiveError, .unsafeZipPath("../escape.txt"))
        }
    }

    func testQuranDatabaseQueriesAndTafsirFallback() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("siraj-db-\(UUID().uuidString).db")
        defer { try? FileManager.default.removeItem(at: tmp) }

        var rawDB: OpaquePointer?
        XCTAssertEqual(sqlite3_open(tmp.path, &rawDB), SQLITE_OK)
        let schema = """
            CREATE TABLE quran_surahs (number INTEGER PRIMARY KEY, name TEXT, englishName TEXT, englishNameTranslation TEXT, numberOfAyahs INTEGER, revelationType TEXT);
            CREATE TABLE quran_ayahs (ayahNumber INTEGER PRIMARY KEY, surahNumber INTEGER, numberInSurah INTEGER, textUthmani TEXT, textSimple TEXT, textIndopak TEXT, juz INTEGER, page INTEGER, hizb INTEGER, rub INTEGER, sajda INTEGER);
            CREATE TABLE quran_mushaf_lines (pageNumber INTEGER, lineNumber INTEGER, scriptType TEXT, lineType TEXT, isCentered INTEGER, surahNumber INTEGER, fontFile TEXT);
            CREATE TABLE quran_mushaf_words (pageNumber INTEGER, lineNumber INTEGER, positionInLine INTEGER, scriptType TEXT, glyphCode INTEGER, text TEXT, isMarker INTEGER, surahNumber INTEGER, ayahNumber INTEGER, wordPosition INTEGER);
            CREATE TABLE quran_tafsirs (ayahNumber INTEGER, edition TEXT, text TEXT, PRIMARY KEY (ayahNumber, edition));
            CREATE TABLE quran_translations (ayahNumber INTEGER, edition TEXT, text TEXT, PRIMARY KEY (ayahNumber, edition));
            INSERT INTO quran_surahs VALUES (1, 'سُورَةُ ٱلْفَاتِحَةِ', 'Al-Faatiha', 'The Opening', 7, 'Meccan');
            INSERT INTO quran_ayahs VALUES (1, 1, 1, 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَـٰنِ ٱلرَّحِيمِ', 'بسم الله الرحمن الرحيم', NULL, 1, 1, 1, 1, 0);
            INSERT INTO quran_ayahs VALUES (2, 1, 2, 'ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَـٰلَمِينَ', 'الحمد لله رب العالمين', NULL, 1, 1, 1, 1, 0);
            INSERT INTO quran_mushaf_lines VALUES (1, 1, 'kfgqpc_v1', 'surah_name', 1, 1, 'QCF_P001.ttf');
            INSERT INTO quran_mushaf_lines VALUES (1, 2, 'kfgqpc_v1', 'ayah', 1, 1, 'QCF_P001.ttf');
            INSERT INTO quran_mushaf_words VALUES (1, 2, 1, 'kfgqpc_v1', 1, 'بِسۡمِ', 0, 1, 1, 1);
            INSERT INTO quran_mushaf_words VALUES (1, 2, 2, 'kfgqpc_v1', 2, '١', 1, 1, 1, 2);
            INSERT INTO quran_tafsirs VALUES (1, 'ar.muyassar', '<p>تفسير البسملة</p>');
            """
        XCTAssertEqual(sqlite3_exec(rawDB, schema, nil, nil, nil), SQLITE_OK)
        sqlite3_close(rawDB)

        let db = try QuranDatabase(path: tmp.path)
        XCTAssertEqual(db.getAllSurahs().count, 1)
        XCTAssertEqual(db.getAyahsForSurah(1).count, 2)

        let page = db.getMushafPage(pageNumber: 1, edition: .madinah)
        XCTAssertEqual(page.pageNumber, 1)
        XCTAssertEqual(page.lines.first?.lineType, .surahName)
        XCTAssertEqual(page.lines[1].words.count, 2)

        // Exact tafsir strips HTML tags, and ayah 2 falls back to ayah 1's covering block in the same surah.
        XCTAssertEqual(db.getTafsir(globalAyahNumber: 1, edition: "ar.muyassar"), "تفسير البسملة")
        XCTAssertEqual(db.getTafsir(globalAyahNumber: 2, edition: "ar.muyassar"), "تفسير البسملة")

        try db.replaceEdition(edition: "en.asad", entries: [TafsirEntry(ayahNumber: 1, text: "In the name of God")])
        XCTAssertTrue(db.getDownloadedTafsirEditions().contains("en.asad"))
        XCTAssertEqual(db.getTafsir(globalAyahNumber: 1, edition: "en.asad"), "In the name of God")

        let hits = db.searchAyahsNormalized(rawQuery: "الرحمن")
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(hits.first?.number, 1)
    }

    // MARK: - Test Archive Builders

    private func gzipCompress(_ input: Data) throws -> Data {
        var stream = z_stream()
        let status = deflateInit2_(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, 15 + 16, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        XCTAssertEqual(status, Z_OK)
        defer { deflateEnd(&stream) }

        var output = Data()
        let bufSize = 16384
        var buffer = [UInt8](repeating: 0, count: bufSize)
        input.withUnsafeBytes { rawIn in
            stream.next_in = UnsafeMutablePointer(mutating: rawIn.bindMemory(to: Bytef.self).baseAddress)
            stream.avail_in = uInt(input.count)
            var ret: Int32 = Z_OK
            repeat {
                buffer.withUnsafeMutableBytes { rawOut in
                    stream.next_out = rawOut.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(bufSize)
                    ret = deflate(&stream, Z_FINISH)
                }
                let produced = bufSize - Int(stream.avail_out)
                if produced > 0 { output.append(contentsOf: buffer[0..<produced]) }
            } while ret == Z_OK
            XCTAssertEqual(ret, Z_STREAM_END)
        }
        return output
    }

    private func makeMinimalZip(entries: [(String, Data)]) -> Data {
        var out = Data()
        var cd = Data()

        func appendU16(_ d: inout Data, _ v: UInt16) {
            d.append(UInt8(v & 0xFF))
            d.append(UInt8((v >> 8) & 0xFF))
        }
        func appendU32(_ d: inout Data, _ v: UInt32) {
            d.append(UInt8(v & 0xFF))
            d.append(UInt8((v >> 8) & 0xFF))
            d.append(UInt8((v >> 16) & 0xFF))
            d.append(UInt8((v >> 24) & 0xFF))
        }

        for (name, payload) in entries {
            let localOffset = UInt32(out.count)
            let nameData = Data(name.utf8)
            let crc = QuranArchiveUnpacker.crc32Checksum(payload)

            appendU32(&out, 0x04034b50)
            appendU16(&out, 20)
            appendU16(&out, 0)
            appendU16(&out, 0) // stored
            appendU16(&out, 0)
            appendU16(&out, 0)
            appendU32(&out, crc)
            appendU32(&out, UInt32(payload.count))
            appendU32(&out, UInt32(payload.count))
            appendU16(&out, UInt16(nameData.count))
            appendU16(&out, 0)
            out.append(nameData)
            out.append(payload)

            appendU32(&cd, 0x02014b50)
            appendU16(&cd, 20)
            appendU16(&cd, 20)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU32(&cd, crc)
            appendU32(&cd, UInt32(payload.count))
            appendU32(&cd, UInt32(payload.count))
            appendU16(&cd, UInt16(nameData.count))
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU16(&cd, 0)
            appendU32(&cd, 0)
            appendU32(&cd, localOffset)
            cd.append(nameData)
        }

        let cdOffset = UInt32(out.count)
        let cdSize = UInt32(cd.count)
        out.append(cd)

        appendU32(&out, 0x06054b50)
        appendU16(&out, 0)
        appendU16(&out, 0)
        appendU16(&out, UInt16(entries.count))
        appendU16(&out, UInt16(entries.count))
        appendU32(&out, cdSize)
        appendU32(&out, cdOffset)
        appendU16(&out, 0)
        return out
    }
}
