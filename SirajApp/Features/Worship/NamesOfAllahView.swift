import SwiftUI
import UIKit
import SirajCore

struct NamesOfAllahView: View {
    @Environment(\.sirajTheme) private var theme
    let appState: AppState
    let worshipStore: WorshipStore

    @State private var searchQuery = ""
    @State private var selectedName: AllahName?

    private var names: [AllahName] {
        worshipStore.allahNames
    }

    private var nameOfTheDay: AllahName? {
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: appState.currentTime) ?? 1
        return AllahNamesCatalog.nameOfTheDay(from: names, dayOfYear: dayOfYear)
    }

    private var filteredNames: [AllahName] {
        guard !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return names }
        return names.filter { name in
            SearchFolding.matchesFolded(
                query: searchQuery,
                fields: [
                    name.nameAr, name.transliteration,
                    name.meaningEn, name.descriptionEn,
                    name.meaningAr, name.descriptionAr,
                    name.meaningTr, name.descriptionTr,
                    name.meaningUr, name.descriptionUr
                ]
            )
        }
    }

    private var gridColumns: [GridItem] {
        let minWidth: CGFloat = appState.settings.textScale >= 1.2 ? 240 : 156
        return [GridItem(.adaptive(minimum: minWidth), spacing: 12)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let hero = nameOfTheDay {
                    nameOfTheDayCard(hero)
                }

                // Search bar
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(theme.primary)
                    TextField(theme.t("names_of_allah_search_hint"), text: $searchQuery)
                        .font(theme.scaledFont(size: 14.5))
                        .foregroundStyle(theme.onSurface)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(theme.outline)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(theme.t("tools_names_clear_search"))
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .sirajCardSurface(cornerRadius: 18, isElevated: true)

                if filteredNames.isEmpty {
                    VStack(spacing: 8) {
                        Text(theme.t("tools_names_empty_title"))
                            .font(theme.scaledFont(size: 16, weight: .bold))
                            .foregroundStyle(theme.onSurface)
                            .multilineTextAlignment(.center)
                        Text(theme.t("tools_names_empty_body"))
                            .font(theme.scaledFont(size: 14))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                        Button {
                            searchQuery = ""
                        } label: {
                            Text(theme.t("tools_names_clear_search"))
                                .font(theme.scaledFont(size: 14, weight: .bold))
                                .foregroundStyle(theme.primary)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 48)
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 12) {
                        ForEach(filteredNames) { name in
                            nameGridCard(name)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 48)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .sirajScrollEdgeEffects()
        .sirajScreenBackdrop(activePrayer: appState.prayerDay.next?.type)
        .navigationTitle(theme.t("names_of_allah_title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            worshipStore.ensureCatalogLoaded()
        }
        .sheet(item: $selectedName) { picked in
            NameDetailSheet(
                names: names,
                initialName: picked
            )
            .presentationDetents([.medium, .large])
            .sirajSheetSurface()
        }
    }

    private func nameOfTheDayCard(_ name: AllahName) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        let soft = theme.primary.opacity(theme.isDark ? 0.16 : 0.10)

        return Button {
            selectedName = name
        } label: {
            ZStack(alignment: .topTrailing) {
                Image("ic_siraj_allah_word")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 118, height: 118)
                    .foregroundStyle(theme.primary.opacity(0.09))
                    .rotationEffect(.degrees(-12))
                    .padding(.top, 8)
                    .padding(.trailing, 8)

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(theme.primary)
                        Text(theme.t("names_day_badge"))
                            .font(theme.scaledFont(size: 11.5, weight: .black))
                            .foregroundStyle(theme.primary)
                        Text(theme.digits(String(name.number)))
                            .font(theme.scaledFont(size: 11.5, weight: .bold))
                            .foregroundStyle(theme.primary.opacity(0.7))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(soft))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(theme.primary.opacity(0.35), lineWidth: 0.8))

                    Text(name.nameAr)
                        .font(theme.amiriFont(size: 40, weight: .bold))
                        .foregroundStyle(theme.primary)
                        .padding(.vertical, 4)
                        .padding(.top, 8)

                    if !theme.language.hasPrefix("ar") {
                        Text(name.transliteration)
                            .font(theme.scaledFont(size: 16, weight: .black))
                            .foregroundStyle(theme.onSurface)
                            .padding(.top, 2)
                    }

                    Text(name.meaning(language: theme.language))
                        .font(theme.scaledFont(size: 14))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .padding(.top, 3)

                    Divider()
                        .overlay(theme.primary.opacity(0.22))
                        .padding(.vertical, 14)

                    Text(theme.t("names_hadith_text"))
                        .font(theme.scaledFont(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.onSurface)
                        .multilineTextAlignment(.leading)

                    Text(theme.t("names_hadith_source"))
                        .font(theme.scaledFont(size: 11.5))
                        .foregroundStyle(theme.primary)
                        .padding(.top, 3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background {
                shape.fill(
                    LinearGradient(
                        colors: [
                            theme.isGlass
                                ? theme.primary.opacity(theme.isDark ? 0.16 : 0.10)
                                : theme.primaryContainer.opacity(theme.isDark ? 0.48 : 0.72),
                            .clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .sirajCardSurface(cornerRadius: 28, isElevated: true)
        }
        .buttonStyle(.plain)
    }

    private func nameGridCard(_ name: AllahName) -> some View {
        let soft = theme.primary.opacity(theme.isDark ? 0.16 : 0.10)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

        return Button {
            if appState.settings.isHapticEnabled {
                UISelectionFeedbackGenerator().selectionChanged()
            }
            selectedName = name
        } label: {
            ZStack(alignment: .topLeading) {
                Text(theme.digits(String(name.number)))
                    .font(theme.scaledFont(size: 11, weight: .black))
                    .foregroundStyle(theme.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(soft))
                    .padding(10)

                VStack(spacing: 4) {
                    Text(name.nameAr)
                        .font(theme.amiriFont(size: 28, weight: .bold))
                        .foregroundStyle(theme.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.vertical, 2)

                    if !theme.language.hasPrefix("ar") {
                        Text(name.transliteration)
                            .font(theme.scaledFont(size: 13.5, weight: .black))
                            .foregroundStyle(theme.onSurface)
                            .lineLimit(1)
                    }

                    Text(name.meaning(language: theme.language))
                        .font(theme.scaledFont(size: 12))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.top, 36)
                .padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity, minHeight: 162)
            .background(
                LinearGradient(colors: [soft, .clear], startPoint: .top, endPoint: .bottom)
                    .clipShape(shape)
            )
            .sirajCardSurface(cornerRadius: 22)
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.975))
    }
}

private struct NameDetailSheet: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let names: [AllahName]
    @State private var currentNumber: Int

    init(names: [AllahName], initialName: AllahName) {
        self.names = names
        self._currentNumber = State(initialValue: initialName.number)
    }

    var body: some View {
        let index = names.firstIndex(where: { $0.number == currentNumber }) ?? 0
        let name = names.indices.contains(index) ? names[index] : nil
        let soft = theme.primary.opacity(theme.isDark ? 0.16 : 0.10)
        let previous = index > 0 && names.indices.contains(index - 1) ? names[index - 1] : nil
        let next = index + 1 < names.count ? names[index + 1] : nil

        if let name {
            let shareBody = "\(name.nameAr)\n\(name.transliteration)\n\(name.meaning(language: theme.language))\n\n\(name.description(language: theme.language))"
            ZStack(alignment: .topTrailing) {
                ScrollView {
                    VStack(spacing: 16) {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle()
                                    .fill(soft)
                                    .frame(width: 44, height: 44)
                                    .overlay(Circle().strokeBorder(theme.primary.opacity(0.4), lineWidth: 1))
                                Text(theme.digits(String(name.number)))
                                    .font(theme.scaledFont(size: 14, weight: .black))
                                    .foregroundStyle(theme.primary)
                            }

                            Text(name.nameAr)
                                .font(theme.amiriFont(size: 46, weight: .bold))
                                .foregroundStyle(theme.primary)
                                .multilineTextAlignment(.center)
                                .padding(.vertical, 4)

                            if !theme.language.hasPrefix("ar") {
                                Text(name.transliteration)
                                    .font(theme.scaledFont(size: 17, weight: .black))
                                    .foregroundStyle(theme.onSurface)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .padding(.horizontal, 16)
                        .background(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [theme.primary.opacity(theme.isDark ? 0.18 : 0.11), .clear],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .strokeBorder(theme.outlineVariant.opacity(0.28), lineWidth: 0.75)
                        )

                        if !theme.language.hasPrefix("ar") {
                            Text(name.meaning(language: theme.language))
                                .font(theme.scaledFont(size: 16, weight: .bold))
                                .foregroundStyle(theme.onSurface)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity)
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(soft))
                        }

                        Text(name.description(language: theme.language))
                            .font(theme.scaledFont(size: 16))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineSpacing(6)
                            .padding(.horizontal, 4)

                        ShareLink(item: shareBody) {
                            Label(theme.t("quran_action_share"), systemImage: "square.and.arrow.up")
                                .font(theme.scaledFont(size: 13.5, weight: .semibold))
                                .foregroundStyle(theme.primary)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(soft))
                        }
                        .buttonStyle(.plain)

                        HStack {
                            Button {
                                if let previous {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    currentNumber = previous.number
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: theme.isRTL ? "chevron.right" : "chevron.left")
                                    Text(theme.t("previous"))
                                        .font(theme.scaledFont(size: 14, weight: .bold))
                                }
                                .foregroundStyle(previous != nil ? theme.primary : theme.outline.opacity(0.4))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(previous != nil ? soft : Color.clear))
                            }
                            .buttonStyle(.plain)
                            .disabled(previous == nil)

                            Spacer()

                            Text(theme.digits("\(name.number) / \(names.count)"))
                                .font(theme.scaledFont(size: 12.5, weight: .semibold))
                                .foregroundStyle(theme.onSurfaceVariant)

                            Spacer()

                            Button {
                                if let next {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    currentNumber = next.number
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(theme.t("next"))
                                        .font(theme.scaledFont(size: 14, weight: .bold))
                                    Image(systemName: theme.isRTL ? "chevron.left" : "chevron.right")
                                }
                                .foregroundStyle(next != nil ? theme.primary : theme.outline.opacity(0.4))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(next != nil ? soft : Color.clear))
                            }
                            .buttonStyle(.plain)
                            .disabled(next == nil)
                        }
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)

                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .frame(width: 32, height: 32)
                        .sirajFloatingGlass(
                            in: Circle(),
                            interactive: true,
                            fallbackFill: theme.surfaceVariant.opacity(0.65),
                            fallbackBorder: theme.outlineVariant.opacity(0.35)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
                .padding(.trailing, 16)
                .accessibilityLabel(theme.t("close"))
            }
        }
    }
}
