import AppKit
import SwiftUI

/// One material spans the transparent setup window. NSPopover supplies its own
/// material, including the arrow and rounded edges. Offscreen bitmap captures
/// have no WindowServer backdrop, so they use the standard control styles.
struct SetupBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        #if compiler(>=6.2) && !MILEAGE_OFFSCREEN
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = 16
            return glass
        }
        #endif
        #if MILEAGE_OFFSCREEN
        return NSView()
        #else
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        return view
        #endif
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

extension View {
    /// Keep focus, pressed state, accessibility settings and accent colour system-owned.
    @ViewBuilder
    func windowButton(primary: Bool = false) -> some View {
        #if compiler(>=6.2) && !MILEAGE_OFFSCREEN
        if #available(macOS 26, *) {
            if primary {
                buttonStyle(.glassProminent).buttonBorderShape(.capsule)
            } else {
                buttonStyle(.glass).buttonBorderShape(.capsule)
            }
        } else {
            standardWindowButton(primary: primary)
        }
        #else
        standardWindowButton(primary: primary)
        #endif
    }

    @ViewBuilder
    private func standardWindowButton(primary: Bool) -> some View {
        if primary {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }
}
