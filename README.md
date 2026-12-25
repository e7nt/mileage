# mileage

See how much of your AI coding quota is left, right from the macOS menu bar.

**Claude Code · Codex · Antigravity · Grok Bot · DeepSeek · OpenRouter**

macOS 14 or later · Apple silicon and Intel

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/usage-dark.png">
  <img src="docs/images/usage.png" alt="Mileage showing remaining quotas for two Claude accounts, Codex, Antigravity, Grok Bot, DeepSeek and OpenRouter" width="380">
</picture>

Track multiple accounts and local Antigravity and Grok sign-ins. Click the menu bar to see each quota window,
its scheduled refresh and the last update.

Mileage checks for **free resets** automatically when you connect a Claude Code,
Codex or compatible Grok CLI account and on each usage refresh. If the provider reports banked resets,
click the count to see expiry dates in your local time. A warning appears
within 48 hours of expiry. **Not usable now** means the provider still counts the reset but won’t apply it yet.

Click **Reset count unknown** to see why the provider could not supply a count.
**No resets left** means a reported inventory has no active resets. A dash in the
renewal column means the provider omitted that time. Mileage never redeems a reset.
Scheduled quota renewals and paid credits are tracked separately.

## Install

Run this in Terminal:

```sh
curl -fsSL https://mileage.e7nt.com/install.sh | sh
```

The installer adds Mileage to Applications, creates a `mileage` command and opens
it. **Look in the menu bar, not the Dock.** If you have no accounts yet, the menu-bar
label is `mileage`. Reopen Mileage from Applications or Spotlight to find its controls.

Current releases are ad-hoc signed and are not notarized. macOS may ask for
Keychain access again after an update. DMG and Homebrew installation are planned
but are not available yet. [Read the installer](site/install.sh).

## Connect your accounts

If you already use Claude Code, Codex, Antigravity or Grok Bot on this Mac, Mileage detects their existing
sign-ins. macOS may ask permission to read Claude Code's saved credential.

Mileage opens setup on first launch if it finds no accounts. You can reopen it
from **Manage Accounts…** in the popover. Click **Add…** on an empty provider card
to go straight to its setup form. For services that support multiple accounts,
choose **Manage → Add Account…** to add another.

| Provider | How to connect |
| --- | --- |
| Claude Code | Open Anthropic sign-in, then paste the `code#state` value back into Mileage. Give each account a name so you can tell them apart. |
| Codex | Choose **Sign In…** to open ChatGPT. Your browser returns to Mileage automatically. Close any running `codex login` first. |
| Antigravity | Sign in with `agy`. Mileage automatically reads the weekly and five-hour limits for each model group from `agy usage --json`. |
| Grok Bot | Sign in to Grok Bot for weekly usage. Mileage checks for a compatible personal [Grok CLI](https://docs.grok.com/build/overview) sign-in for reset details. |
| DeepSeek | Paste a key from [DeepSeek](https://platform.deepseek.com/api_keys). |
| OpenRouter | Paste a key from [OpenRouter](https://openrouter.ai/settings/keys) that can read your credits. |

Antigravity reports scheduled renewals for some windows. The CLI did not report a free reset inventory in testing.

Mileage follows one Grok sign-in on this Mac. A supported CLI login takes priority.
The desktop reading updates when Grok Bot refreshes its usage cache, including when
you open **Settings → Usage**. The timestamp shows the age of Grok Bot’s reading.
After 15 minutes, Mileage shows a reminder to open that screen and then click
**Refresh** in Mileage.

Mileage checks API keys before saving them. Choose **Manage** to edit an account
or select it for removal.

<details>
<summary>See the account and sign-in screens</summary>

<p><img src="docs/images/reset-expiry.png" alt="Free usage resets ordered by expiry date" width="303"></p>
<p><img src="docs/images/accounts.png" alt="Set up Mileage and add an account" width="560"></p>
<p><img src="docs/images/accounts-dark.png" alt="Manage connected Claude Code accounts in dark mode" width="560"></p>
<p><img src="docs/images/connect-claude.png" alt="Add a Claude Code account with a custom menu bar key" width="420"></p>
<p><img src="docs/images/manage-claude.png" alt="Select an account to edit or remove" width="420"></p>
<p><img src="docs/images/edit-claude.png" alt="Change an account name and preview its menu bar key" width="420"></p>

</details>

*Screenshots render the current SwiftUI views with sample accounts and values.*

## Read the menu bar

```text
W 4%·   X 30%   A 88%   G 86%   D $18   OR $12
```

- Percentages show **what is left**. DeepSeek and OpenRouter show available credit.
- By default, each provider shows its tightest quota across all accounts and windows.
- Hover over Mileage to see which account and window each number represents.
- A `·` means the provider has more than one account.
- Providers with no accounts stay out of the menu bar.

Choose a display mode in **Manage Accounts… → Menu Bar…**.

| Mode | Menu-bar detail |
| --- | --- |
| **Tightest limit** (default) | One number per provider |
| **One per account** | Each account's tightest limit |
| **Every window** | Every account and quota window |

You can change each provider’s default letters here. To override them for one
account, choose **Manage → Edit** and enter a menu bar key of up to three
characters. Clear the key to use the provider default. In **Tightest limit**
mode, the key identifies the account with the least quota left.
The popover always shows the full breakdown, whichever mode you choose.

## Update or uninstall

```sh
mileage --upgrade
mileage --version
mileage --uninstall
```

Uninstalling removes the app and its command. Saved accounts remain for a later
reinstall; remove them in **Manage Accounts…** first if you want their stored secrets deleted.

## Privacy and troubleshooting

Mileage has no telemetry or analytics. Tokens and keys for accounts added in Mileage
are stored in macOS Keychain. Account names and provider-reported email addresses are
saved locally. Imported CLI credentials remain read-only. [Security details](SECURITY.md).

If a CLI sign-in expires, use that coding tool once to refresh it. For an account
added directly to Mileage, remove it and sign in again. Offline and rate-limited
accounts keep their last successful reading; check its update time.

Claude, Codex and Grok use internal provider endpoints that can change without notice.
[Report a problem](https://github.com/e7nt/mileage/issues) with your Mileage version,
macOS version and the error text. Leave out credentials and account identifiers.

## Build or contribute

See the [developer guide](docs/DEVELOPMENT.md) for build commands, the code map,
provider behaviour, screenshots and releases.

[MIT license](LICENSE) · [Website](https://mileage.e7nt.com) · [Releases](https://github.com/e7nt/mileage/releases)
