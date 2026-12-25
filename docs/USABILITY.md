# Mileage walkthrough

The walkthrough used the installed macOS app with four locally detected providers. The README screenshots use sample accounts. No reset was redeemed.

## Points of confusion

- **What does the menu bar number represent?** The shortest label for each provider is a letter and a percentage. It takes opening the popover to learn that this is the lowest remaining quota. Show the limiting window in the menu bar tooltip.
- **Can I use a saved reset now?** A reset can be banked but temporarily unusable. The badge shows the count, while the restriction is inside the details. Show the restriction beside the count when known.
- **Does “Free resets unavailable” mean I have none?** The desktop Grok reading and the Antigravity CLI report quota windows without a reset inventory. Use “Balance unknown” with a provider-specific explanation. Reserve “No resets left” for a successful empty inventory.
- **Why is Grok still showing an old reading?** The desktop app owns the cache. Refreshing Mileage can show exactly the same timestamp. Explain how to refresh the source in Grok Bot when the reading is old.
- **Why do some rows have no renewal time?** Antigravity can return times for one group only. An em dash with a short explanation would distinguish an omitted time from a loading state.
- **Why does Add open another provider list?** The popover already knows which provider was selected. Go directly to that provider’s setup instead of asking the user to choose it twice.

## Changes made during the walkthrough

- Reopening Mileage brings its popover or existing setup window forward.
- Scheduled quota windows say “renews in” so that the word “reset” refers to the one-time benefit.
- The same column widths apply to all providers, including longer Antigravity group names.
- The popover measures current readings on open. Large account lists still scroll above the footer.
