import Foundation

/// Selects how keychain reads are performed by ``DefaultOAuthTokenProvider``.
///
/// The default in this package is ``securityCLIThenFramework`` because frequent
/// CLI/status-line usage on macOS can trigger keychain access prompts when
/// reads are performed directly through `Security.framework` from a custom
/// binary identity. Using `/usr/bin/security` often reuses existing trust on
/// machines where that tool already has access to the relevant entries, which
/// reduces interactive prompts in practice.
///
/// This is not a keychain security bypass. It changes which process requests
/// access, and macOS keychain policy still applies.
public enum KeychainBackend: Sendable {
    /// Reads keychain entries directly through `Security.framework`.
    case securityFramework

    /// Reads keychain entries by spawning `/usr/bin/security`.
    case securityCLI

    /// Reads keychain entries via `/usr/bin/security` first and falls back to
    /// `Security.framework` per query when no value is returned.
    case securityCLIThenFramework
}
