import AppKit
import MileageCore
import SwiftUI

extension Formatting.Severity {
    /// Resolved by the appearance in force at draw time rather than at construction, so a
    /// switch between light and dark repaints correctly without any redraw of our own.
    var nsColor: NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(SeverityPalette.color(for: self, in: isDark ? .dark : .light))
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}

extension NSColor {
    convenience init(_ rgb: SeverityPalette.RGB) {
        self.init(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }
}

extension Color {
    /// Figma's sRGB pairs, resolved with the enclosing window's appearance.
    static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(SeverityPalette.RGB(value >> 16, (value >> 8) & 255, value & 255))
        })
    }
}

extension Formatting.Severity {
    var meterFill: AnyShapeStyle {
        switch self {
        case .healthy:
            AnyShapeStyle(LinearGradient(colors: [.adaptive(0x008D87, 0x00B7B9), .adaptive(0x00C5A0, 0x62FFDF)],
                                         startPoint: .leading, endPoint: .trailing))
        case .warning:
            AnyShapeStyle(Color.orange)
        case .critical:
            AnyShapeStyle(Color.red)
        }
    }

    var valueColor: Color {
        switch self {
        case .healthy: .adaptive(0x00685D, 0x62FFDF)
        case .warning: .adaptive(0x8F4A00, 0xFFB454)
        case .critical: .adaptive(0xB8413C, 0xFF6961)
        }
    }
}
