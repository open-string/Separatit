import SwiftUI

struct SettingsView: View {
    let setMenuBarVisible: (Bool) -> Void
    let applyTier: () -> Void
    let diagnostics: DiagnosticLog

    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system
    @AppStorage(MenuBar.key) private var showInMenuBar = true
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english
    @AppStorage(SeparationTier.key) private var tier = SeparationTier.powerSaving

    var body: some View {
        let strings = language.strings
        Form {
            Section {
                Picker(strings.appearance, selection: $appearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(strings.name(appearance)).tag(appearance)
                    }
                }
                .pickerStyle(.segmented)
            }
            Section {
                Picker(strings.performance, selection: $tier) {
                    ForEach(SeparationTier.allCases) { tier in
                        Text("\(strings.name(tier)) · \(strings.aboutMilliseconds(tier.milliseconds))").tag(tier)
                    }
                }
                .pickerStyle(.radioGroup)
            } footer: {
                note(strings.performanceNote)
            }
            Section {
                Toggle(strings.showInMenuBar, isOn: $showInMenuBar)
            } footer: {
                note(strings.menuBarNote)
            }
            Section {
                Picker(strings.language, selection: $language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.name).tag(language)
                    }
                }
            } footer: {
                note(strings.languageNote)
            }
            Section(strings.aboutUs) {
                LabeledContent("Separatit") {
                    if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                       let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
                        Text(verbatim: "\(version) (\(build))")
                            .foregroundStyle(.secondary)
                    }
                }
                Link("Openstring · openstring.fyi", destination: website)
                Link(strings.websiteUpdates, destination: website.appending(path: "download"))
                Link(language.practiceText("diagnostics.report"), destination: DiagnosticLog.issueURL)
                Button(language.practiceText("diagnostics.export")) { diagnostics.export(language: language) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle(strings.settings)
        .onChange(of: appearance) { _, appearance in appearance.apply() }
        .onChange(of: showInMenuBar) { _, visible in setMenuBarVisible(visible) }
        .onChange(of: tier) { _, _ in applyTier() }
        .onChange(of: language) { _, language in language.applyToSystemMenus() }
    }

    private var website: URL {
        switch language {
        case .simplifiedChinese, .traditionalChinese: URL(string: "https://openstring.fyi/zh/")!
        default: URL(string: "https://openstring.fyi/")!
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
