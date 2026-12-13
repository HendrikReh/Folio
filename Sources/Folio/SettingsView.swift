import FolioCore
import SwiftUI

/// The settings window (⌘,). So far it only holds the language.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        // Reading the language here makes the label follow the choice at once.
        let _ = model.language

        Form {
            Picker(L10n.text("Sprache", en: "Language"), selection: $model.language) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
            .pickerStyle(.radioGroup)
        }
        .padding(20)
        .frame(width: 300)
    }
}
