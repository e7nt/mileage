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
            .background(Color.adaptive(0xFFFFFF, 0x333335))
    }

    func accountField(height: CGFloat = 32) -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 12)
            .frame(height: height)
            .background(Color.adaptive(0xF4F4F5, 0x414144), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct AccountFields: View {
    @Binding var name: String
    @Binding var key: String
    let defaultKey: String
    let provider: ProviderID

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Account name (optional)").padding(.bottom, 14)
            TextField("Account name", text: $name, prompt: Text("Work"))
                .accountField()
                .padding(.bottom, 25)
            Text("Menu bar key").padding(.bottom, 14)
            HStack(spacing: 33) {
                TextField("Menu bar key", text: $key, prompt: Text(defaultKey))
                    .accountField(height: 36)
                    .frame(width: 114)
                    .onChange(of: key) { _, value in key = Preferences.normalizedGlyph(value) }
                    .help("Use up to three characters. Leave blank for \(defaultKey).")
                Text("Preview: \(key.isEmpty ? defaultKey : key) \(provider.usesAPIKey ? "$12" : "55%")")
            }
        }
        .padding(.bottom, 21)
    }
}
