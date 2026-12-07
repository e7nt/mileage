# mileage

See how much of your AI coding quota is left, right from the macOS menu bar.

**Claude Code · Codex · DeepSeek · OpenRouter**

macOS 14 or later · Apple silicon and Intel

<img src="docs/images/usage.png" alt="Mileage showing remaining quotas for two Claude accounts, Codex, DeepSeek and OpenRouter" width="380">

Track several accounts per provider. Click the menu bar to see each quota window,
its reset time and the last update.

## Install

Run this in Terminal:

```sh
curl -fsSL https://mileage.e7nt.com/install.sh | sh
```

The installer adds Mileage to Applications, creates a `mileage` command and opens
it. **Look in the menu bar, not the Dock.** If you have no accounts yet, the menu-bar
label is `mileage`.

Current releases are ad-hoc signed and are not notarized. macOS may ask for
Keychain access again after an update. DMG and Homebrew installation are planned
but are not available yet. [Read the installer](site/install.sh).

## Connect your accounts

If you already use Claude Code or Codex on this Mac, Mileage detects their existing
sign-ins. macOS may ask permission to read Claude Code's saved credential.

To connect directly or add another account, click **Accounts…**, then **Add account…**
or **Add key…** beside a provider. You do not need the coding CLIs for direct sign-in.

| Provider | How to connect |
| --- | --- |
| Claude Code | Open Anthropic sign-in, then paste the `code#state` value back into Mileage. Give each account a name so you can tell them apart. |
| Codex | Choose **Sign in with ChatGPT…**. Your browser returns to Mileage automatically. Close any running `codex login` first. |
| DeepSeek | Paste a key from [DeepSeek](https://platform.deepseek.com/api_keys). |
| OpenRouter | Paste a key from [OpenRouter](https://openrouter.ai/settings/keys) that can read your credits. |

Keys are checked before saving. Accounts you add can be renamed or removed in
**Accounts…**.

<details>
<summary>See the account and sign-in screens</summary>

<p><img src="docs/images/accounts.png" alt="Accounts view with display settings, named accounts, and Add, Rename and Remove controls" width="400"></p>
<p><img src="docs/images/connect-claude.png" alt="Claude sign-in form with an account name field and a field for the returned code" width="420"></p>

</details>

*Screenshots render the current SwiftUI views with sample accounts and values.
The Accounts capture expands the scroll area to show every provider.*

## Read the menu bar

```text
C 4%·   X 43%   D $18   OR $12
```

- Percentages show **what is left**. DeepSeek and OpenRouter show available credit.
- By default, each provider shows its tightest quota across all accounts and windows.
- A `·` means the provider has more than one account.
- Providers with no accounts stay out of the menu bar.

In **Accounts…**, choose how much to show:

| Mode | Menu-bar detail |
| --- | --- |
| **Tightest limit** (default) | One number per provider |
| **One per account** | Each account's tightest limit |
| **Every window** | Every account and quota window |

You can also change each provider's letters. Clear a field to restore its default.
The popover always shows the full breakdown, whichever mode you choose.

## Update or uninstall

```sh
mileage --upgrade
mileage --version
mileage --uninstall
```

Uninstalling removes the app and its command. Saved accounts remain for a later
reinstall; remove them in **Accounts…** first if you want their stored secrets deleted.

## Privacy and troubleshooting

Mileage has no telemetry or analytics. Tokens and keys for accounts added in Mileage
are stored in macOS Keychain. Account names and provider-reported email addresses are
saved locally. Imported CLI credentials remain read-only. [Security details](SECURITY.md).

If a CLI sign-in expires, use that coding tool once to refresh it. For an account
added directly to Mileage, remove it and sign in again. Offline and rate-limited
accounts keep their last successful reading; check its update time.

Claude and Codex use internal provider endpoints that can change without notice.
[Report a problem](https://github.com/e7nt/mileage/issues) with your Mileage version,
macOS version and the error text. Leave out credentials and account identifiers.

## Build or contribute

See the [developer guide](docs/DEVELOPMENT.md) for build commands, the code map,
provider behaviour, screenshots and releases.

[MIT license](LICENSE) · [Website](https://mileage.e7nt.com) · [Releases](https://github.com/e7nt/mileage/releases)
