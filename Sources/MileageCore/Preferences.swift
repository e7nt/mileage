import Foundation

/// User-facing display settings. Deliberately not @Observable: these are read by the AppKit
/// status item, which needs an explicit redraw signal rather than SwiftUI observation.
@MainActor
public final class Preferences {
    /// Fired whenever a setting changes, so the menu bar can redraw immediately.
    public var onChange: (() -> Void)?

    /// Longer than this and one provider starts crowding the others out of the bar.
    public nonisolated static let maxGlyphLength = 3

    public nonisolated static func normalizedGlyph(_ glyph: String) -> String {
        String(glyph.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxGlyphLength))
    }

    /// How much the menu bar shows. Every level shows the same underlying data — the popover
    /// always has all of it — this only decides how much is worth the width.
    public enum BarDetail: String, CaseIterable, Sendable {
        /// One number per provider: whatever is closest to running out, across every account
        /// and every window.
        case tightest
        /// One number per account: that account's tightest window.
        case perAccount
        /// Every window of every account.
        case everything
        /// Keep the detailed tooltip available in the smallest menu bar footprint.
        case iconOnly

        public var displayName: String {
            switch self {
            case .tightest: "Tightest limit"
            case .perAccount: "One per account"
            case .everything: "Every window"
            case .iconOnly: "Icon only"
            }
        }

        public var explanation: String {
            switch self {
            case .tightest: "Shows the lowest remaining quota or balance for each provider. Hover over the menu bar to see which account and window it comes from."
            case .perAccount: "Shows the lowest remaining quota or balance for each account."
            case .everything: "Shows all quota windows for each account, separated by a vertical bar."
            case .iconOnly: "Hover over the Mileage icon for each provider’s lowest remaining quota or balance."
            }
        }
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var barDetail: BarDetail {
        get { BarDetail(rawValue: defaults.string(forKey: "barDetail") ?? "") ?? .tightest }
        set {
            defaults.set(newValue.rawValue, forKey: "barDetail")
            onChange?()
        }
    }

    private func key(_ provider: ProviderID) -> String {
        "barGlyph.\(provider.rawValue)"
    }

    /// What the menu bar should draw for this provider — the user's choice when they have made
    /// one, otherwise the built-in default.
    public func barGlyph(for provider: ProviderID) -> String {
        let stored = customBarGlyph(for: provider).trimmingCharacters(in: .whitespacesAndNewlines)
        return stored.isEmpty ? provider.defaultBarGlyph : stored
    }

    /// What the settings field shows: empty when the user has not overridden the default, so
    /// clearing the field is an obvious way back to it.
    public func customBarGlyph(for provider: ProviderID) -> String {
        defaults.string(forKey: key(provider)) ?? ""
    }

    public func setBarGlyph(_ glyph: String, for provider: ProviderID) {
        // Count in Characters, not scalars, so a multi-scalar emoji counts as one.
        let trimmed = Self.normalizedGlyph(glyph)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: key(provider))
        } else {
            defaults.set(trimmed, forKey: key(provider))
        }
        onChange?()
    }
}
