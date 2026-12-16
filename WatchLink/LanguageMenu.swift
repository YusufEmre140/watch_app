import SwiftUI

struct LanguageMenu: View {
    var body: some View {
        @Bindable var language = AppLanguage.shared
        Menu {
            Picker(L("Language"), selection: $language.code) {
                ForEach(AppLanguage.options, id: \.code) { Text($0.name).tag($0.code) }
            }
            .pickerStyle(.inline)
        } label: {
            Label(L("Language"), systemImage: "globe")
        }
    }
}
