import AppKit
import SwiftUI

/// SwiftPM places resources beside the executable in development. The signed
/// application and the release ZIP put them inside Contents/Resources.
@MainActor
enum MileageBrand {
    private static let resources = Bundle.main.url(forResource: "Mileage_Mileage", withExtension: "bundle")
        .flatMap(Bundle.init(url:)) ?? .module

    static func image(_ name: String, extension ext: String = "svg") -> NSImage? {
        resources.url(forResource: name, withExtension: ext).flatMap(NSImage.init(contentsOf:))
    }

    static let wordmark = image("Mileage")
    static let reverse = image("Mileage-Reverse")
    static let appIcon = image("Mileage-Icon", extension: "png")
    static let menuIcon: NSImage? = {
        guard let image = image("Mileage-Mono") else { return nil }
        image.size = NSSize(width: 17, height: 15)
        image.isTemplate = true
        return image
    }()
}

struct MileageWordmark: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let image = scheme == .dark ? MileageBrand.reverse : MileageBrand.wordmark {
            Image(nsImage: image)
                .renderingMode(.original)
                .resizable()
                .scaledToFit()
                .frame(width: 108, height: 31)
                .accessibilityLabel("Mileage")
        } else {
            Text("Mileage").font(.title2.bold())
        }
    }
}

/// Preview values are illustrative. The template image is shared with NSStatusItem.
struct MenuBarExample: View {
    let values: String

    var body: some View {
        HStack(spacing: 7) {
            if let icon = MileageBrand.menuIcon {
                Image(nsImage: icon).renderingMode(.template)
            }
            if !values.isEmpty {
                Text(values)
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(values.isEmpty ? "Mileage icon" : "Mileage \(values)")
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
    }
}
