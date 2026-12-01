import SwiftUI

struct SettingsView: View {
    @AppStorage(AppLanguage.key) private var language = AppLanguage.english

    var body: some View {
        let strings = language.strings
        Form {
            Section {
                Picker(strings.language, selection: $language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.name).tag(language)
                    }
                }
            } footer: {
                Text(strings.languageNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle(strings.settings)
        .onChange(of: language) { _, language in language.applyToSystemMenus() }
    }
}
