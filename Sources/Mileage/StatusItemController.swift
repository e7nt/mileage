import AppKit
import MileageCore
import SwiftUI

/// Owns the menu bar item and the popover hanging off it.
///
/// This is AppKit rather than SwiftUI's `MenuBarExtra` on purpose: `MenuBarExtra` renders its
/// label as a template image, which discards the per-provider colour that carries the warning.
/// An `NSAttributedString` title keeps full colour control and exact width behaviour.
@MainActor
final class StatusItemController {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let store: UsageStore
    private let preferences: Preferences
    private let accountsWindow: AccountsWindowController

    init(store: UsageStore, preferences: Preferences) {
        self.store = store
        self.preferences = preferences
        accountsWindow = AccountsWindowController(store: store, preferences: preferences)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        popover.behavior = .transient
        statusItem.button?.image = MileageBrand.menuIcon
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)

        store.onChange = { [weak self] in self?.render() }
        // Editing a glyph in Settings should show up in the bar immediately, not at the next poll.
        preferences.onChange = { [weak self] in self?.render() }
        render()

        if store.accountStore.loadState == .noFileYet, store.states.isEmpty,
           store.storeProblem == nil, !UserDefaults.standard.bool(forKey: "hasShownSetup") {
            accountsWindow.show()
            UserDefaults.standard.set(true, forKey: "hasShownSetup")
        }
    }

    // MARK: - Rendering

    private func render() {
        guard let button = statusItem.button else { return }
        let segments = store.barSegments(detail: preferences.barDetail)
        let compact = segments.isEmpty || preferences.barDetail == .iconOnly
        let iconOnly = compact && button.image != nil
        button.imagePosition = iconOnly ? .imageOnly : .imageLeading
        button.attributedTitle = iconOnly ? NSAttributedString(string: "") : barTitle(segments)
        button.toolTip = tooltip(segments)
        button.setAccessibilityLabel(button.toolTip)
    }

    /// Renders however much detail the user asked for: accounts separated by a space, windows
    /// within an account by "|", providers by a double space. Each number is coloured by its
    /// own severity, so one bad window is visible even beside healthy ones.
    private func barTitle(_ segments: [UsageStore.BarSegment]) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        let result = NSMutableAttributedString()

        func append(_ string: String, _ color: NSColor) {
            result.append(NSAttributedString(
                string: string,
                attributes: [.font: font, .foregroundColor: color]
            ))
        }

        for segment in segments {
            if result.length > 0 { append("  ", .labelColor) }
            let providerKey = preferences.barGlyph(for: segment.provider)
            let hasAccountKeys = segment.groups.contains { $0.key != nil }

            for (groupIndex, group) in segment.groups.enumerated() {
                if groupIndex > 0 { append(" ", .labelColor) }

                if groupIndex == 0 || hasAccountKeys {
                    append("\(group.key ?? providerKey) ", .secondaryLabelColor)
                }
                for (gaugeIndex, gauge) in group.gauges.enumerated() {
                    if gaugeIndex > 0 { append("|", .tertiaryLabelColor) }
                    guard let gauge else {
                        append("–", .disabledControlTextColor)
                        continue
                    }
                    append(gauge.compactDisplay, color(for: gauge.severity()))
                }
            }

            // A dot marks "there are more accounts behind this number".
            if segment.showsMoreIndicator {
                append("·", .tertiaryLabelColor)
            }
        }

        if result.length == 0 {
            return NSAttributedString(string: "Mileage", attributes: [.font: font])
        }
        return result
    }

    /// Healthy uses `labelColor` rather than green so the bar stays quiet until something is
    /// actually wrong — the same way the battery icon only turns red when it matters. The other
    /// two come from the shared palette, which is contrast-checked; `systemOrange` and
    /// `systemRed` are not legible enough at this size on a light menu bar.
    private func color(for severity: Formatting.Severity) -> NSColor {
        switch severity {
        case .healthy: .labelColor
        case .warning, .critical: severity.nsColor
        }
    }

    /// Explain the exact groups and gauges that were drawn, including custom account keys.
    private func tooltip(_ segments: [UsageStore.BarSegment]) -> String {
        guard !segments.isEmpty else { return "Mileage · Click to connect an account" }
        let heading = switch preferences.barDetail {
        case .tightest, .iconOnly: "Lowest remaining quota or balance per provider"
        case .perAccount: "Lowest remaining quota or balance per account"
        case .everything: "Remaining quotas and balances in menu bar order"
        }
        let lines = segments.flatMap { segment in
            segment.groups.map { group in
                let key = group.key ?? preferences.barGlyph(for: segment.provider)
                let header = "\(key) · \(segment.provider.displayName) · \(group.account.displayName)"
                let parts = group.gauges.map { gauge -> String in
                    guard let gauge else {
                        return store.states.first { $0.id == group.account.id }?.errorText ?? "Waiting for usage"
                    }
                    return gauge.menuBarDescription
                }
                return header + " — " + parts.joined(separator: " | ")
            }
        }
        return (["Mileage · " + heading] + lines).joined(separator: "\n")
    }

    // MARK: - Interaction

    func reopen() {
        if accountsWindow.isOpen || statusItem.button?.window?.isVisible != true {
            accountsWindow.show()
        } else if !popover.isShown {
            togglePopover()
        }
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        // The first poll can add several quota rows. Measure the current rows on open
        // and keep AppKit informed if a provider finishes while the popover is visible.
        let host = NSHostingController(
            rootView: PopoverView(
                store: store,
                openAccounts: { [weak self] provider in
                    self?.popover.performClose(nil)
                    self?.accountsWindow.show(provider: provider)
                }
            )
        )
        host.sizingOptions = [.standardBounds, .preferredContentSize]
        popover.contentViewController = host
        popover.contentSize = host.view.fittingSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Without this the popover opens behind other apps' windows.
        popover.contentViewController?.view.window?.makeKey()
    }
}
