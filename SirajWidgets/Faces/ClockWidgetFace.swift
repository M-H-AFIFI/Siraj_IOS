import SwiftUI
import WidgetKit
import SirajCore

struct ClockWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: SirajWidgetSnapshot
    let clockStyle: ClockStyle
    let background: WidgetBackgroundStyle
    let paletteOverride: String?
}

struct ClockWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ClockWidgetEntry {
        let now = Date()
        return ClockWidgetEntry(
            date: now,
            snapshot: WidgetDataLoader.snapshot(at: now),
            clockStyle: .classic,
            background: .soft,
            paletteOverride: nil
        )
    }

    func snapshot(for configuration: ClockWidgetConfigurationIntent, in context: Context) async -> ClockWidgetEntry {
        let now = Date()
        return ClockWidgetEntry(
            date: now,
            snapshot: WidgetDataLoader.snapshot(at: now),
            clockStyle: configuration.style.model,
            background: configuration.background.model,
            paletteOverride: configuration.palette.overrideId
        )
    }

    func timeline(for configuration: ClockWidgetConfigurationIntent, in context: Context) async -> Timeline<ClockWidgetEntry> {
        let now = Date()
        let settings = WidgetDataLoader.loadSettings()
        let style = configuration.style.model

        // Digital faces advance per minute for an hour; analog dials tick every 5 minutes.
        var dates: [Date] = []
        let cal = Calendar.current
        let base = cal.date(bySetting: .second, value: 0, of: now) ?? now
        if style.isDial {
            for i in 0..<24 {
                dates.append(base.addingTimeInterval(TimeInterval(i * 5 * 60)))
            }
        } else {
            for i in 0..<60 {
                dates.append(base.addingTimeInterval(TimeInterval(i * 60)))
            }
        }

        let entries = dates.map { d in
            ClockWidgetEntry(
                date: d,
                snapshot: WidgetDataLoader.snapshot(at: d, settings: settings),
                clockStyle: style,
                background: configuration.background.model,
                paletteOverride: configuration.palette.overrideId
            )
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct SirajClockWidget: Widget {
    let kind = "SirajClockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: ClockWidgetConfigurationIntent.self, provider: ClockWidgetProvider()) { entry in
            SirajWidgetContainer(
                snapshot: entry.snapshot,
                paletteOverride: entry.paletteOverride,
                backgroundStyle: entry.background
            ) { style in
                ClockWidgetBody(entry: entry, style: style)
            }
        }
        .configurationDisplayName("Prayer Clock")
        .description("Large digital or analog clock paired with Hijri date and next prayer.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct ClockWidgetBody: View {
    @Environment(\.widgetFamily) private var family
    let entry: ClockWidgetEntry
    let style: WidgetPaletteStyle

    var body: some View {
        let snap = entry.snapshot
        let nextName = WidgetDataLoader.t(snap.nextPrayer.type.stringKey, lang: snap.language)
        let nextClock = WidgetDataLoader.formatClock(snap.nextPrayer.time, snapshot: snap)
        let hijriLine = HijriFormatter.format(snap.hijri, lang: snap.language, numeralSystem: snap.settings.numeralSystem)
        let gregLine = HijriFormatter.formatGregorianCompact(snap.place.today(at: snap.date), lang: snap.language, numeralSystem: snap.settings.numeralSystem)

        if entry.clockStyle.isDial && family == .systemMedium {
            HStack(spacing: 16) {
                AnalogClockDialView(date: entry.date, timeZone: snap.place.timeZone, clockStyle: entry.clockStyle, style: style)
                    .frame(width: 112, height: 112)
                    .widgetAccentable()

                VStack(alignment: .leading, spacing: 6) {
                    Text(hijriLine)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(style.primaryText)
                        .lineLimit(1)
                    Text(gregLine)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(style.secondaryText)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Text(nextName)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(style.accent)
                        Text(nextClock)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(style.primaryText)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(style.subtleFill))
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 6) {
                if entry.clockStyle.isDial {
                    AnalogClockDialView(date: entry.date, timeZone: snap.place.timeZone, clockStyle: entry.clockStyle, style: style)
                        .frame(width: 86, height: 86)
                        .widgetAccentable()
                } else if entry.clockStyle == .stacked {
                    stackedClockView(date: entry.date, snap: snap)
                        .widgetAccentable()
                } else {
                    Text(WidgetDataLoader.formatClock(entry.date, snapshot: snap))
                        .font(digitalFont(for: entry.clockStyle))
                        .foregroundStyle(style.primaryText)
                        .minimumScaleFactor(0.55)
                        .lineLimit(1)
                        .widgetAccentable()
                }

                Text(hijriLine)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(style.secondaryText)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(nextName)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(style.accent)
                    Text(nextClock)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(style.primaryText)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(style.subtleFill))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func stackedClockView(date: Date, snap: SirajWidgetSnapshot) -> some View {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = snap.place.timeZone
        let rawHour = cal.component(.hour, from: date)
        let is24 = TimeFormatter.use24Hour(hourFormat: snap.settings.hourFormat)
        let displayHour = is24 ? rawHour : ((rawHour % 12 == 0) ? 12 : (rawHour % 12))
        let minute = cal.component(.minute, from: date)
        let useEastern = DigitFormatter.useEastern(numeralSystem: snap.settings.numeralSystem, lang: snap.language)
        let hText = DigitFormatter.localizeDigits(String(format: "%02d", displayHour), eastern: useEastern, lang: snap.language)
        let mText = DigitFormatter.localizeDigits(String(format: "%02d", minute), eastern: useEastern, lang: snap.language)
        return VStack(spacing: -6) {
            Text(hText)
                .font(.system(size: 36, weight: .black, design: .rounded).monospacedDigit())
                .foregroundStyle(style.primaryText)
            Text(mText)
                .font(.system(size: 36, weight: .light, design: .rounded).monospacedDigit())
                .foregroundStyle(style.accent)
        }
        .lineLimit(1)
    }

    private func digitalFont(for clockStyle: ClockStyle) -> Font {
        switch clockStyle {
        case .classic: return .system(size: 34, weight: .semibold, design: .default)
        case .bold: return .system(size: 38, weight: .black, design: .rounded)
        case .serif: return .system(size: 34, weight: .semibold, design: .serif)
        case .condensed: return .system(size: 38, weight: .bold, design: .default).width(.condensed)
        case .handwritten: return .system(size: 34, weight: .medium, design: .serif).italic()
        case .marker: return .system(size: 36, weight: .heavy, design: .rounded)
        case .thin: return .system(size: 38, weight: .thin, design: .rounded)
        default: return .system(size: 34, weight: .semibold)
        }
    }
}

struct AnalogClockDialView: View {
    let date: Date
    let timeZone: TimeZone
    let clockStyle: ClockStyle
    let style: WidgetPaletteStyle

    private static let arabicHours = ["١٢", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩", "١٠", "١١"]

    var body: some View {
        let cal: Calendar = {
            var c = Calendar(identifier: .gregorian)
            c.timeZone = timeZone
            return c
        }()
        let hour = Double(cal.component(.hour, from: date) % 12)
        let minute = Double(cal.component(.minute, from: date))
        let hourDeg = ((hour + minute / 60.0) / 12.0) * 360.0
        let minuteDeg = (minute / 60.0) * 360.0

        if clockStyle == .numerals {
            numeralsDial(hourDeg: hourDeg, minuteDeg: minuteDeg)
        } else {
            let prefix: String = {
                switch clockStyle {
                case .ink: return "widget_ink"
                case .star: return "widget_star"
                default: return "widget_analog"
                }
            }()

            ZStack {
                Image("\(prefix)_dial_dark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(style.accent.opacity(0.85))

                Image("\(prefix)_hour_dark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(style.primaryText)
                    .rotationEffect(.degrees(hourDeg))

                Image("\(prefix)_minute_dark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(style.accent)
                    .rotationEffect(.degrees(minuteDeg))
            }
        }
    }

    private func numeralsDial(hourDeg: Double, minuteDeg: Double) -> some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let ringR = s * 0.47
            let numR = s * 0.37

            ZStack {
                Circle()
                    .strokeBorder(style.accent.opacity(0.35), lineWidth: max(1.2, s * 0.018))
                    .frame(width: ringR * 2, height: ringR * 2)

                ForEach(0..<12, id: \.self) { idx in
                    let angle = (Double(idx) * 30.0 - 90.0) * .pi / 180.0
                    let x = c.x + CGFloat(cos(angle)) * numR
                    let y = c.y + CGFloat(sin(angle)) * numR
                    Text(Self.arabicHours[idx])
                        .font(.system(size: max(8, s * 0.115), weight: idx % 3 == 0 ? .bold : .medium, design: .rounded))
                        .foregroundStyle(idx % 3 == 0 ? style.primaryText : style.secondaryText)
                        .position(x: x, y: y)
                }

                Capsule()
                    .fill(style.primaryText)
                    .frame(width: max(2.4, s * 0.036), height: s * 0.25)
                    .offset(y: -s * 0.11)
                    .rotationEffect(.degrees(hourDeg))

                Capsule()
                    .fill(style.accent)
                    .frame(width: max(1.8, s * 0.025), height: s * 0.35)
                    .offset(y: -s * 0.16)
                    .rotationEffect(.degrees(minuteDeg))

                Circle()
                    .fill(style.accent)
                    .frame(width: max(4, s * 0.065), height: max(4, s * 0.065))
            }
        }
    }
}
