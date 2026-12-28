import SwiftUI

struct SettingsView: View {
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

                    VStack(alignment: .leading, spacing: 16) {
                        Text("Made for Apple TV")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Theme.primaryText)
                        Text(LegalCopy.aboutSummary)
                            .font(.title3)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("settings.aboutSummary")
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(LegalCopy.aboutHighlights, id: \.self) { line in
                                Text(line)
                                    .font(.title3)
                                    .foregroundStyle(Theme.primaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(22)
                    .liquidGlassCard()
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("settings.aboutCard")
                }
                .padding(.horizontal, TVOverscan.horizontal)
                .padding(.vertical, TVOverscan.vertical)
            }
            .ignoresSafeArea()
        }
        .focusSection()
    }
}
