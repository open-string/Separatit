import SwiftUI

struct SettingsView: View {
    let setMenuBarVisible: (Bool) -> Void

    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system
    @AppStorage(MenuBar.key) private var showInMenuBar = true
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english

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
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle(strings.settings)
        .onChange(of: appearance) { _, appearance in appearance.apply() }
        .onChange(of: showInMenuBar) { _, visible in setMenuBarVisible(visible) }
        .onChange(of: language) { _, language in language.applyToSystemMenus() }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
