import MileageCore
import SwiftUI

// Select the property wrapper explicitly. The macOS 27 SDK also exports a State macro
// whose compiler plugin isn't included with standalone Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>

extension View {
    func sheetHeading() -> some View {
        font(.system(size: 20, weight: .semibold)).padding(.bottom, 26)
    }

    func accountSheet() -> some View {
        font(.system(size: 14))
            .padding(.horizontal, 48)
            .padding(.top, 32)
            .padding(.bottom, 27)
            .frame(width: 494)
            .frame(minHeight: 382, alignment: .topLeading)
            .presentationBackground(.regularMaterial)
    }

    func accountField(height: CGFloat = 32) -> some View {
        textFieldStyle(.roundedBorder)
            .controlSize(.large)
            .frame(minHeight: height)
    }
}

struct AccountFields: View {
    @Binding var name: String
    @Binding var key: String
    let defaultKey: String
    let provider: ProviderID

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Account name (optional)").fontWeight(.medium).padding(.bottom, 8)
            TextField("Account name", text: $name, prompt: Text("Work"))
                .accountField()
                .padding(.bottom, 18)
            Text("Menu bar key").fontWeight(.medium).padding(.bottom, 8)
            HStack(spacing: 12) {
                TextField("Menu bar key", text: $key, prompt: Text(defaultKey))
                    .accountField(height: 36)
                    .frame(width: 114)
                    .onChange(of: key) { _, value in key = Preferences.normalizedGlyph(value) }
                    .help("Use up to three characters. Leave blank for \(defaultKey).")
                Spacer()
                Text("Example").font(.callout).foregroundStyle(.secondary)
                MenuBarExample(values: "\(key.isEmpty ? defaultKey : key) \(provider.usesAPIKey ? "$12" : "55%")")
            }
        }
        .padding(.bottom, 21)
    }
}
