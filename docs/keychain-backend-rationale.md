# Keychain Backend Rationale

## Decision

`DefaultOAuthTokenProvider` defaults to `KeychainBackend.securityCLIThenFramework`.

That means keychain lookup order for each `(service, account)` query is:

1. `/usr/bin/security` subprocess (`find-generic-password -w ...`)
2. `Security.framework` (`SecItemCopyMatching`) fallback when subprocess lookup returns no value

## Why this default

This package is used heavily via the `claude-usage` CLI, often in status-line refresh loops.

On macOS, keychain authorization is tied to the requesting process identity.
When reads are performed directly through `Security.framework`, the requesting
identity is the custom CLI binary, which can trigger interactive keychain
permission prompts.

Using `/usr/bin/security` changes the requesting process identity to Apple's
`security` tool. In many existing user setups, that process already has access
to the relevant keychain items, so prompts are reduced or avoided in practice.

## Security note

This is **not** a keychain security bypass.

macOS keychain policy still applies. If the `security` process is not allowed
for a specific item, the read can still fail or prompt according to system
policy.

## Why keep framework fallback

The fallback preserves compatibility if subprocess lookup fails due to machine-
specific keychain behavior, tool availability, or item ACL differences.

Per-query fallback keeps behavior resilient while preserving token discovery
order and source labeling semantics.
