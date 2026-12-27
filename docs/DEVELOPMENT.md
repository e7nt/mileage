# Development

Mileage is a Swift package for macOS 14 and later. Use Xcode 16 or later, or a
Swift 6 toolchain with the macOS SDK. There are no third-party package dependencies.

## Build and test

```sh
git clone https://github.com/e7nt/mileage.git
cd mileage
swift test
make app
```

`make app` builds `Mileage.app` with a local ad-hoc signature. To launch it:

```sh
open Mileage.app
```

`make run` builds and launches the app in one step. It quits any running Mileage
process first. `make stop` quits it without rebuilding.

`make lint` requires [SwiftFormat](https://github.com/nicklockwood/SwiftFormat)
and [SwiftLint](https://github.com/realm/SwiftLint) on your PATH.

## Find the code

| Path | Responsibility |
| --- | --- |
| `Sources/Mileage/main.swift` | Choose a command-line action or start the app |
| `Sources/Mileage/AppDelegate.swift` | Start the menu-bar UI and usage store; stop polling on exit |
| `Sources/Mileage/CommandLineSupport.swift` | Print usage once; run the hosted installer |
| `Sources/Mileage/StatusItemController.swift` | Draw the menu-bar label and open the popover |
| `Sources/Mileage/PopoverView.swift` | Show quota windows, balances, freshness and errors |
| `Sources/Mileage/AccountsWindow.swift` | Keep account management in a window that survives browser sign-in |
| `Sources/Mileage/Accounts/` | Account list, rename/remove row, sign-in state and sign-in form |
| `Sources/Mileage/UsageStore.swift` | Poll accounts, retain readings and prepare menu-bar summaries |
| `Sources/MileageCore/` | Account storage, credentials, providers, preferences and formatting |
| `Tests/MileageCoreTests/` | Parsing, storage, authentication, formatting and preference tests |
| `site/` | Download page and install/upgrade/uninstall script |

The UI calls `UsageStore`. The store reads account metadata, resolves each account's
credentials and asks its provider for a reading. Views display that state; the menu
bar reduces it according to the selected display mode.

Keep credential rules in `MileageCore`, outside the views. Accounts imported from a
CLI remain read-only. Mileage may refresh only the sign-ins it owns. See
[Security](../SECURITY.md).

## Provider data

| Provider | Usage endpoint | Normal interval per account |
| --- | --- | --- |
| Claude Code | `api.anthropic.com/api/oauth/usage` | 5 minutes |
| Codex | `chatgpt.com/backend-api/wham/usage` | 3 minutes |
| Antigravity | `~/.local/bin/agy usage --json` | 5 minutes |
| Grok Bot | `api2.cursor.sh/aiserver.v1.DashboardService/GetSandUsageStatus`, compatible Grok CLI billing or desktop cache | 5 minutes |
| DeepSeek | `api.deepseek.com/user/balance` | 15 minutes |
| OpenRouter | `openrouter.ai/api/v1/credits` | 15 minutes |

### Banked resets

- Codex reports the banked count in `rate_limit_reset_credits.available_count`.
  `applicable_available_count` can be zero while the user still owns a reset.
  When the count is positive, Mileage reads `GET /backend-api/wham/rate-limit-reset-credits`
  on the same account. Only available rows contribute expiry dates. Missing details
  leave the count visible.
- Claude requests `/api/oauth/usage?at_wall=1`. When an eligible `cedar_ember`
  program is present, each active reset grant supplies `resets_left` and optionally
  `ends_at`. Recurring benefits and scheduled window renewals are separate.
  A null or missing program supplies no banked balance.
- Grok Bot uses the matching agent CLI access token to read a personal weekly
  percentage and window end. When the status omits the count or reports a
  positive count, read `ListSandBankedResets` for individual expiry dates.
  An explicit zero skips the extra request. If details fail, retain any known
  count. Reject mismatched subjects and discard results after an account switch.
  Try personal Grok CLI billing only for the same subject or a standalone CLI login.
  For the desktop cache fallback, check the signed-in
  status, account slot, team, cache expiry and window end before displaying it.
  Grok Bot 1.15.0 uses both legacy `.blob` and keyed `.kblob` files.
  A compatible personal Grok CLI login uses the billing proxy and a separate
  `grok.com/prod_mc_billing.ConsumerUiSvc/GetRemainingResets` query. Each distinct
  unexpired grant counts once. The UI distinguishes a successful empty inventory
  from a missing or failed response. Tests for this RPC use synthetic binary frames.
- The app filters expired grants on the minute tick. No reset inventory is
  persisted. Credentials follow the same rules as a usage request.
- Antigravity CLI 1.6.1 returned scheduled quota buckets under
  `command.data.groups[].buckets` from `agy usage --json`. Its `reset_time`
  describes a quota window. Each remaining fraction becomes a separate gauge by group and window.
  The subprocess has a 30-second timeout and runs from `/` with closed input. No banked inventory was present in that response.
  DeepSeek and OpenRouter supply account balances only in the APIs used here.

### Polling

Claude, Codex and Grok use internal endpoints that can change without notice. DeepSeek
and OpenRouter use their balance/credit APIs. Provider tests use captured responses
with identifying data replaced. Update a fixture when a response format changes,
then check the parser against it.

Except for Grok Bot, poll intervals vary by up to 20% to spread requests out. Temporary failures use
exponential backoff, normally capped at an hour; a longer provider `Retry-After`
value takes precedence. Manual refresh is limited to once per account per 30 seconds.

## Diagnose a local account

```sh
./Mileage.app/Contents/MacOS/Mileage --once
```

This contacts providers with your configured accounts, prints one set of readings,
then exits. Output includes account names and can include email addresses. Remove
those before sharing it. `--version` prints the bundle version without polling.

Most tests use in-memory secrets and canned HTTP responses. The Keychain adapter
suite uses disposable test items and skips itself when Keychain writes are unavailable.

## App artwork

The signed app uses `Resources/Mileage.icns` for Finder and Spotlight. The SwiftPM
bundle holds the light and dark wordmarks, the template menu bar symbol and the
setup icon in `Sources/Mileage/Brand`. Keep the monochrome symbol transparent
so macOS can recolor it. Check the installed app as well as the SwiftPM build
because their resource bundle locations differ.

## Update screenshots

```sh
python3 scripts/screenshots/render.py
```

This renders the current SwiftUI views with sample accounts into `docs/images/`.
It builds a temporary package, uses an in-memory credential store, and does not
open the installed app or contact providers. It requires macOS and Swift.

The light and dark previews show first-time setup and connected accounts.
The screenshot tool supplies the title bar and a sample backdrop, and uses
standard buttons because offscreen bitmaps cannot capture live Liquid Glass.
For an on-device check, position the setup window over a colorful background.
Check the full title bar, the provider list and the footer in both appearances.
The usage popover uses the system backdrop. Its meters should stay aligned and
its numbers should remain readable when the underlying window changes.

## Build a release

```sh
make release VERSION=0.2.0
```

This builds a universal Apple silicon/Intel ZIP and checksum in `dist/`. The bundle
version must match the release version. Local builds otherwise report `dev`.

To publish, push a version tag such as `v0.2.0`. The **Release** workflow runs tests,
builds the ZIP, checks its version and publishes a GitHub Release. The **Site**
workflow then deploys the website with `latest.txt` set to that release version.
Changes under `site/` also deploy when merged to `main`.

Current releases are ad-hoc signed. Developer ID signing, notarization, DMG packaging
and a Homebrew cask are still pending. Do not advertise those install paths until
the artifacts are published and verified.
