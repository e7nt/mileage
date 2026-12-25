# Mileage walkthrough

The walkthrough used the installed macOS app with four locally detected providers. The README screenshots use sample accounts. No reset was redeemed.

## Walkthrough checklist

- **Identify the menu bar value.** Hover over Mileage. The tooltip names the display mode and lists the selected keys, providers, accounts and windows in menu bar order. Compare the value with the lowest remaining quota in the default mode.
- **Check a saved reset.** The badge includes any known usage restriction. Open the badge for expiry dates. An aggregate usable count applies to the original inventory only. Once a grant expires, Mileage stops using that aggregate until the next refresh.
- **Distinguish an unknown balance from zero.** Click the information button next to **Reset count unknown** for a provider-specific explanation. **No resets left** requires a confirmed inventory with no active grants.
- **Check the age of Grok usage.** A desktop reading is labelled **cached**. After 15 minutes, follow the instructions to open **Settings → Usage** in Grok Bot, then click **Refresh** in Mileage. Live CLI readings use the normal update time.
- **Read missing renewal times.** Hover over the dash in a quota row. It means the provider omitted the time. Monetary balances have no placeholder.
- **Add a provider.** Click **Add…** in an empty card and confirm the matching form opens. Cancel and try another provider. **Manage Accounts…** opens the full list. If a form is already open, close it to continue to the requested provider.

## Window behavior

- Reopening Mileage brings its popover or existing setup window forward.
- Quota windows say “renews in” to distinguish scheduled renewals from one-time resets.
- The same column widths apply to all providers, including longer Antigravity group names.
- The popover measures current readings on open. Large account lists scroll above the footer.
- Claude Code’s Keychain permission prompt can remain open while the other providers load.
