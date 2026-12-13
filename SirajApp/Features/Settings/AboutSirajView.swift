import SwiftUI
import UIKit
import SirajCore

struct AboutSirajView: View {
    @Environment(\.sirajTheme) private var theme
    @Environment(\.openURL) private var openURL
    let appState: AppState
    var onShowWhatsNew: (() -> Void)? = nil

    @State private var copiedEmail = false

    private let contactEmail = "siiraj.contact@gmail.com"
    private let websiteURL = URL(string: "https://siiraj.vercel.app/")!
    private let developerURL = URL(string: "https://eng-afifi.vercel.app/")!
    private let facebookURL = URL(string: "https://www.facebook.com/profile.php?id=61595315297174")!
    private let instagramURL = URL(string: "https://www.instagram.com/siiraj.app")!
    private let shahdLinkedInURL = URL(string: "https://www.linkedin.com/in/shahd-hany-afifi-300437388/")!
    private let omarLinkedInURL = URL(string: "https://www.linkedin.com/in/omar-h-assi/")!

    private var versionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        return theme.tf("about_version", theme.digits(short))
    }

    private var devTint: Color {
        Color(argbHex: theme.isDark ? 0xFF14B8A6 : 0xFF0F766E)
    }

    private var designTint: Color {
        Color(argbHex: theme.isDark ? 0xFF818CF8 : 0xFF4F46E5)
    }

    private var mediaTint: Color {
        Color(argbHex: theme.isDark ? 0xFFFB7185 : 0xFFE11D48)
    }

    private var mailTint: Color {
        Color(argbHex: theme.isDark ? 0xFFF87171 : 0xFFEA4335)
    }

    private var facebookTint: Color {
        Color(argbHex: theme.isDark ? 0xFF60A5FA : 0xFF1877F2)
    }

    private var instagramTint: Color {
        Color(argbHex: theme.isDark ? 0xFFF472B6 : 0xFFE1306C)
    }

    var body: some View {
        let activeIcon = SirajAppIconCatalog.definition(for: appState.settings.selectedAppIcon)

        ScrollView {
            VStack(spacing: 18) {
                heroHeader(icon: activeIcon)

                // Story
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.primary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(theme.primary.opacity(0.12)))

                        Text(theme.t("about_story_title"))
                            .font(theme.scaledFont(size: 16, weight: .black))
                            .foregroundStyle(theme.primary)
                    }

                    Text(theme.t("about_story_body"))
                        .font(theme.scaledFont(size: 14))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(18)
                .sirajCardSurface(cornerRadius: 22)

                // Core promises (grouped iOS settings card)
                VStack(spacing: 0) {
                    pillarRow(icon: "leaf.fill", title: theme.t("about_pillar1_title"), desc: theme.t("about_pillar1_desc"))
                    Divider().padding(.leading, 62)
                    pillarRow(icon: "lock.shield.fill", title: theme.t("about_pillar2_title"), desc: theme.t("about_pillar2_desc"))
                    Divider().padding(.leading, 62)
                    pillarRow(icon: "checkmark.seal.fill", title: theme.t("about_pillar3_title"), desc: theme.t("about_pillar3_desc"))
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .sirajCardSurface(cornerRadius: 22)

                // Share, official website & social channels
                shareAndSocialCard

                // Contact
                contactCard

                // Developer
                developerCard

                // Contributors
                contributorsCard

                // Closing Du'a
                Text(theme.t("about_duaa_text"))
                    .font(theme.scaledFont(size: 13.5, weight: .medium))
                    .foregroundStyle(theme.primary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(theme.primary.opacity(theme.isDark ? 0.10 : 0.06))
                    )
                    .sirajCardSurface(cornerRadius: 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 108)
        }
        .scrollIndicators(.hidden)
        .sirajScrollEdgeEffects()
        .sirajScreenBackdrop(activePrayer: appState.prayerDay.next?.type)
        .navigationTitle(theme.t("about_siraj_screen_title"))
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Hero Header

    private func heroHeader(icon: SirajAppIconDefinition) -> some View {
        VStack(spacing: 10) {
            SirajAppIconBadge(icon: icon, size: 88, cornerRadius: 22, showAmbientGlow: true)
                .padding(.top, 4)

            Text(theme.t("app_name"))
                .font(theme.scaledFont(size: 26, weight: .black))
                .foregroundStyle(theme.primary)

            Text(theme.t("splash_verse"))
                .font(theme.amiriFont(size: 17, weight: .bold))
                .foregroundStyle(theme.onSurface)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 12)

            HStack(spacing: 8) {
                Text(versionString)
                    .font(theme.scaledFont(size: 12.5, weight: .bold))
                    .foregroundStyle(theme.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(theme.primary.opacity(0.12)))
                    .overlay(Capsule().strokeBorder(theme.primary.opacity(0.24), lineWidth: 0.75))

                if let onShowWhatsNew {
                    Button(action: onShowWhatsNew) {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 11.5, weight: .bold))
                            Text(theme.t("whatsnew_title"))
                                .font(theme.scaledFont(size: 12.5, weight: .bold))
                        }
                        .foregroundStyle(theme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(theme.primary.opacity(0.12)))
                        .overlay(Capsule().strokeBorder(theme.primary.opacity(0.24), lineWidth: 0.75))
                    }
                    .buttonStyle(ScalePressButtonStyle(scale: 0.96))
                }
            }
            .padding(.top, 2)

            Text(theme.t("about_siraj_badge"))
                .font(theme.scaledFont(size: 12.5, weight: .medium))
                .foregroundStyle(theme.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(22)
        .sirajCardSurface(cornerRadius: 26, isElevated: true)
    }

    // MARK: - Share, Website & Social

    private var shareAndSocialCard: some View {
        VStack(spacing: 0) {
            ShareLink(item: theme.t("about_share_text")) {
                HStack(spacing: 14) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.primary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(theme.primary.opacity(0.12)))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(theme.t("about_share_label"))
                            .font(theme.scaledFont(size: 15, weight: .semibold))
                            .foregroundStyle(theme.onSurface)
                        Text(theme.t("about_share_desc"))
                            .font(theme.scaledFont(size: 12))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: theme.isRTL ? "chevron.left" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.outline)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.985))

            Divider().padding(.leading, 62)

            Button {
                triggerHaptic()
                openURL(websiteURL)
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "globe")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.primary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(theme.primary.opacity(0.12)))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(theme.t("about_website_label"))
                            .font(theme.scaledFont(size: 15, weight: .semibold))
                            .foregroundStyle(theme.onSurface)
                        Text("siiraj.vercel.app")
                            .font(theme.scaledFont(size: 12.5, weight: .medium))
                            .foregroundStyle(theme.primary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.outline)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.985))

            Divider().padding(.leading, 16)

            SirajGlassContainer(spacing: 24) {
                HStack(spacing: 24) {
                    socialButton(asset: "ic_facebook", label: "Facebook", tint: facebookTint, url: facebookURL)
                    socialButton(asset: "ic_instagram", label: "Instagram", tint: instagramTint, url: instagramURL)
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .sirajCardSurface(cornerRadius: 22)
    }

    private func socialButton(asset: String, label: String, tint: Color, url: URL) -> some View {
        Button {
            triggerHaptic()
            openURL(url)
        } label: {
            Image(asset)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 22, height: 22)
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .sirajFloatingGlass(
                    in: Circle(),
                    tint: tint.opacity(theme.isDark ? 0.16 : 0.10),
                    interactive: true,
                    fallbackFill: tint.opacity(0.12),
                    fallbackBorder: tint.opacity(0.22)
                )
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.92))
        .accessibilityLabel(label)
    }

    // MARK: - Contact

    private var contactCard: some View {
        HStack(spacing: 12) {
            Button {
                triggerHaptic()
                if let url = URL(string: "mailto:\(contactEmail)") {
                    openURL(url)
                }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "envelope.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(mailTint)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(mailTint.opacity(0.14)))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(theme.t("about_contact_label"))
                            .font(theme.scaledFont(size: 15, weight: .bold))
                            .foregroundStyle(theme.onSurface)
                        Text(contactEmail)
                            .font(theme.scaledFont(size: 12.5, weight: .semibold))
                            .foregroundStyle(mailTint)
                            .lineLimit(1)
                        Text(theme.t("about_contact_desc"))
                            .font(theme.scaledFont(size: 12))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.985))

            Button {
                triggerHaptic()
                UIPasteboard.general.string = contactEmail
                copiedEmail = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.6))
                    copiedEmail = false
                }
            } label: {
                Image(systemName: copiedEmail ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(copiedEmail ? theme.primary : theme.onSurfaceVariant)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(theme.surfaceVariant.opacity(0.55)))
            }
            .buttonStyle(ScalePressButtonStyle(scale: 0.90))
            .accessibilityLabel(theme.t("quran_action_copy"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .sirajCardSurface(cornerRadius: 22)
    }

    // MARK: - Developer

    private var developerCard: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            triggerHaptic()
            openURL(developerURL)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(devTint)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(devTint.opacity(0.14)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(theme.t("about_developed_by_label"))
                        .font(theme.scaledFont(size: 11.5, weight: .semibold))
                        .foregroundStyle(devTint)
                    Text("M.H.AFIFI")
                        .font(theme.scaledFont(size: 16, weight: .black))
                        .tracking(0.6)
                        .foregroundStyle(theme.onSurface)
                }

                Spacer(minLength: 6)

                HStack(spacing: 4) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11.5, weight: .bold))
                    Text(theme.t("about_developer_badge"))
                        .font(theme.scaledFont(size: 11, weight: .bold))
                }
                .foregroundStyle(devTint)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(devTint.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(devTint.opacity(0.26), lineWidth: 0.75))

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(devTint.opacity(0.85))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                LinearGradient(
                    colors: [devTint.opacity(theme.isDark ? 0.14 : 0.09), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .clipShape(shape)
            )
            .sirajCardSurface(cornerRadius: 22)
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.985))
    }

    // MARK: - Contributors

    private var contributorsCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.primary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(theme.primary.opacity(0.12)))

                Text(theme.t("about_contributors_title"))
                    .font(theme.scaledFont(size: 16, weight: .bold))
                    .foregroundStyle(theme.primary)

                Spacer()

                Text(theme.digits("2"))
                    .font(theme.scaledFont(size: 12, weight: .bold))
                    .foregroundStyle(theme.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(theme.primary.opacity(0.12)))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            Divider().padding(.leading, 16)

            contributorRow(
                icon: "paintbrush.pointed.fill",
                name: "S.H.AFIFI",
                role: theme.t("about_contributor_web_icons"),
                tint: designTint,
                url: shahdLinkedInURL
            )

            Divider().padding(.leading, 62)

            contributorRow(
                icon: "megaphone.fill",
                name: "Omar.H.Assi",
                role: theme.t("about_contributor_media"),
                tint: mediaTint,
                url: omarLinkedInURL
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .sirajCardSurface(cornerRadius: 22)
    }

    private func contributorRow(icon: String, name: String, role: String, tint: Color, url: URL) -> some View {
        Button {
            triggerHaptic()
            openURL(url)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(tint.opacity(0.13)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(theme.scaledFont(size: 15, weight: .bold))
                        .foregroundStyle(theme.onSurface)
                        .lineLimit(1)
                    Text(role)
                        .font(theme.scaledFont(size: 12))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    Text("LinkedIn")
                        .font(theme.scaledFont(size: 11, weight: .bold))
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10.5, weight: .bold))
                }
                .foregroundStyle(theme.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.primary.opacity(0.10)))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(ScalePressButtonStyle(scale: 0.985))
    }

    private func pillarRow(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(theme.primary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(theme.primary.opacity(0.12)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(theme.scaledFont(size: 14.5, weight: .bold))
                    .foregroundStyle(theme.onSurface)
                Text(desc)
                    .font(theme.scaledFont(size: 12.5))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private func triggerHaptic() {
        if appState.settings.isHapticEnabled {
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }
}
