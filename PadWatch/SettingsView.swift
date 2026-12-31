import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

struct SettingsView: View {
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            HorizonGlow()
                .ignoresSafeArea()
            GeometryReader { geo in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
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
                        .padding(.top, TVOverscan.vertical)
                        .padding(.bottom, 28)

                        Spacer(minLength: 16)

                        AboutSupportFooter()
                    }
                    .frame(minHeight: geo.size.height, alignment: .top)
                }
            }
            .ignoresSafeArea()
        }
        .focusSection()
    }
}

/// Non-focusable About footer. tvOS has no Mail or browser for `mailto:` or tapped links.
private struct AboutSupportFooter: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)
                .accessibilityHidden(true)

            HStack(alignment: .center, spacing: 22) {
                SupportQRBadge()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Support & Feedback")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .accessibilityIdentifier("settings.supportTitle")
                    Text("Scan or visit liftoff.alexraybeard.com/support")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityIdentifier("settings.supportCaption")
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 20)
            .padding(.bottom, TVOverscan.vertical)
        }
        .padding(.horizontal, TVOverscan.horizontal)
        .focusable(false)
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.supportFooter")
    }
}

private struct SupportQRBadge: View {
    var body: some View {
        Group {
            if let image = SupportQRCode.image() {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .accessibilityIdentifier("settings.supportQR")
                    .accessibilityLabel("Support QR code")
            } else {
                Color.white
                    .frame(width: 96, height: 96)
                    .accessibilityIdentifier("settings.supportQR")
                    .accessibilityLabel("Support QR code")
            }
        }
        .padding(8)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

enum SupportQRCode {
    static let urlString = "https://liftoff.alexraybeard.com/support"

    static func image() -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(urlString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }

        let colored = output.applyingFilter(
            "CIFalseColor",
            parameters: [
                "inputColor0": CIColor.black,
                "inputColor1": CIColor.white
            ]
        )
        let scaled = colored.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext(options: [.useSoftwareRenderer: false])
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
