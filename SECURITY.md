# Security

mileage reads OAuth tokens that grant access to paid AI accounts. This document states exactly
what it does with them.

## What mileage stores, and where

| Secret | Location |
|---|---|
| API keys and OAuth grants mileage obtained itself | macOS Keychain, service `com.e7nt.mileage`, one item (`secrets`) holding every account's secret by UUID |
| Claude Code OAuth token (imported account) | **Not stored.** Read from Claude Code's own Keychain item or `~/.claude/.credentials.json` at poll time |
| Codex OAuth token (imported account) | **Not stored.** Read from `~/.codex/auth.json` at poll time |
| Antigravity | Runs `~/.local/bin/agy usage --json`. The CLI handles its own sign-in and may refresh it. Mileage never reads its credentials. |
| Grok Bot desktop | Reads local sign-in status, active account slot and weekly usage cache. Mileage leaves the desktop secret store untouched. |
| Grok Bot live | Reads the agent CLI access token from macOS Keychain (service `cursor-access-token`, account `cursor-user`). No refresh token is read. |
| Grok CLI | Reads a personal OAuth access token from `~/.grok/auth.json` at poll time. Mileage never stores or refreshes it. |

Account metadata, including names and provider-reported email addresses, is plain JSON at
`~/Library/Application Support/Mileage/accounts.json`. Tokens and API keys are excluded from
that file. Display preferences are stored in UserDefaults.

Removing an account deletes its stored secret before removing its metadata. Imported CLI
credentials stay in their original store; removing their Mileage row does not delete them.
The app's uninstall command leaves account data and Keychain secrets available for a reinstall.

Mileage keeps its owned secrets in memory after reading the bundled Keychain item, so polling
does not repeatedly request access. Cached secrets can remain in memory for the app's lifetime.
The `--once` diagnostic prints account names and readings, which can include email addresses.

## OAuth scopes

Adding an account uses the CLIs' own public OAuth clients, so mileage must request the scope
sets those clients are registered for:

- **Claude** — `org:create_api_key user:profile user:inference`. mileage only ever calls the
  usage endpoint; it never creates an API key. The scope is present because the client rejects
  narrower requests, not because the app needs it. If you would rather not grant it, use the
  CLI-imported account instead, which mileage reads read-only.
- **Codex** — `openid profile email offline_access`. `offline_access` is what allows mileage to
  refresh its own grant; `email` is what lets it label your accounts.

During a Codex sign-in, mileage listens on `127.0.0.1:1455` — loopback only, never the local
network — for exactly one callback, then stops.

## What mileage will not do

**Mileage never writes to CLI credential files or refreshes imported tokens itself.**

This is the most important safety property. Anthropic and OpenAI both rotate refresh tokens: a
successful refresh can invalidate the token the CLI still holds. A status icon quietly signing
you out of Claude Code or Codex would be a far worse outcome than a stale reading, so mileage
declines to refresh credentials it does not own. Mileage checks for updated credentials as the CLI keeps them current through normal use.
An expired login may require signing in to the CLI again.

Accounts added directly to Mileage have independent OAuth grants that Mileage owns and may
refresh. Imported CLI accounts keep the read-only rule.

## Network

Usage requests go to `api.anthropic.com`, `chatgpt.com`, `api.deepseek.com` and `openrouter.ai`.
The Antigravity CLI manages its own provider requests and local state. Mileage supplies no prompt and ignores diagnostic logs.

For live Grok Bot usage, Mileage checks the agent token’s subject against the active
personal Grok Bot account slot. The server authenticates the token. Only
`api2.cursor.sh` receives it, for read-only `GetSandUsageStatus` and
`ListSandBankedResets` requests. Grok requests use an ephemeral session with
cookies and redirects disabled. The agent access token stays in memory while
Mileage runs. Each poll checks Keychain metadata for removal or replacement.
After access is denied, only a manual refresh or relaunch retries the permission request.

For a supported Grok CLI sign-in, Mileage reads usage from `cli-chat-proxy.grok.com`
and queries `GetRemainingResets` on `grok.com` with the same bearer. The read-only
query uses an empty gRPC-Web POST. It sends no browser cookies and discards reset IDs
after deduplication. A desktop cache fallback never incorporates reset data from another source.

Requests include the credentials needed to authenticate with the selected provider.
Mileage reads free reset grants with the Claude usage response. For Codex accounts
with banked resets, it also reads expiry details from the same account on
`chatgpt.com` using a GET request. Mileage never redeems resets or purchases credits.

Direct sign-in also uses `claude.ai` and `console.anthropic.com` for Claude, or
`auth.openai.com` for Codex. Browser sign-in can follow the provider's login redirects.

Explicit install, update and uninstall commands fetch the hosted script from
`mileage.e7nt.com`. Installation and upgrades also download release artifacts from GitHub
and its download hosts. There is no background update check.

Mileage has no telemetry, analytics or crash reporting. It does not upload usage readings
to a separate Mileage service.

## Undocumented endpoints

The Claude and Codex endpoints are internal APIs used with the CLIs' public OAuth client IDs.
They are not covered by any stability or access guarantee and may break or be withdrawn. mileage
only reads usage data those tools already display to you; it does not bypass limits, alter
quotas, or access anything a signed-in user cannot see.

## Reporting a vulnerability

Please open a private security advisory through GitHub rather than a public issue. Include the
version, macOS version, and reproduction steps. Reports about credential handling, Keychain
scope, or unexpected network destinations are especially welcome.
