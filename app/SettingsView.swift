import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: MixerModel
    let setMenuBarVisible: (Bool) -> Void
    let applyTier: () -> Void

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
                let device = VirtualAudioDevice.twoTrackOutput
                if model.outputs.contains(where: { $0.uid == device.uid }) {
                    let selected = model.selectedOutputUID == device.uid
                    Button {
                        model.selectOutput(device.uid)
                    } label: {
                        Label(device.name, systemImage: selected ? "checkmark" : "arrow.right.circle")
                    }
                    .disabled(selected)
                } else {
                    Button(action: model.addVirtualOutput) {
                        Label(language.practiceText("addVirtual"), systemImage: "plus")
                    }
                    .disabled(model.virtualStatus == .creating)
                }
            } header: {
                Text(language.practiceText("chooseOutput"))
            } footer: {
                if model.virtualStatus != .idle {
                    note(language.practiceText("virtual." + model.virtualStatus.rawValue))
                }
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
        .onChange(of: tier) { _, _ in applyTier() }
        .onChange(of: language) { _, language in language.applyToSystemMenus() }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
