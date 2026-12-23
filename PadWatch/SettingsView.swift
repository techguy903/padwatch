import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var tokenDraft = ""
    @State private var catalogDraft = ""
    @FocusState private var focused: SettingsFocus?

    private enum SettingsFocus: Hashable {
        case token
        case save
        case remove
        case catalog
        case saveCatalog
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            HorizonGlow()
                .ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("About")
                        .font(.system(size: 48, weight: .bold))
                        .foregroundStyle(Theme.primaryText)
                    Text(LegalCopy.unofficialDisclaimer)
                        .font(.title3)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("settings.disclaimer")

                    VStack(alignment: .leading, spacing: 12) {
                        Text("X API bearer token")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Theme.primaryText)
                        Text(model.tokenSaved ? "A token is stored in the Keychain on this Apple TV." : "No token stored.")
                            .foregroundStyle(Theme.muted)
                            .accessibilityIdentifier("settings.tokenStatus")
                        SecureField("Bearer token", text: $tokenDraft)
                            .focused($focused, equals: .token)
                            .accessibilityIdentifier("settings.tokenField")
                        HStack(spacing: 20) {
                            Button("Save Token") {
                                model.saveToken(tokenDraft)
                                tokenDraft = ""
                            }
                            .liquidGlassProminentButton()
                            .accessibilityIdentifier("settings.saveToken")
                            .focused($focused, equals: .save)
                            Button("Remove Token") {
                                tokenDraft = ""
                                model.deleteToken()
                            }
                            .liquidGlassSecondaryButton()
                            .accessibilityIdentifier("settings.removeToken")
                            .focused($focused, equals: .remove)
                        }
                        .padding(.vertical, 8)
                    }
                    .padding(22)
                    .liquidGlassCard()

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Stream catalog URL")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Theme.primaryText)
                        Text("Optional https JSON feed. Leave this empty to use the built-in direct HLS catalog.")
                            .foregroundStyle(Theme.muted)
                        TextField("https://example.com/streams.json", text: $catalogDraft)
                            .focused($focused, equals: .catalog)
                            .accessibilityIdentifier("settings.catalogField")
                            .onAppear { catalogDraft = model.catalogURL }
                        Button("Save Catalog URL") {
                            model.saveCatalogURL(catalogDraft)
                        }
                        .liquidGlassProminentButton()
                        .focused($focused, equals: .saveCatalog)
                        .accessibilityIdentifier("settings.saveCatalog")
                        .padding(.vertical, 8)
                    }
                    .padding(22)
                    .liquidGlassCard()

                    if let statusMessage = model.statusMessage {
                        Text(statusMessage)
                            .font(.title3)
                            .foregroundStyle(Theme.accent)
                            .accessibilityIdentifier("settings.status")
                    }
                }
                .padding(.horizontal, TVOverscan.horizontal)
                .padding(.vertical, TVOverscan.vertical)
            }
            .ignoresSafeArea()
        }
        .focusSection()
    }
}
