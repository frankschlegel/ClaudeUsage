import Foundation

/// Produces candidate OAuth tokens that can be used to call Claude usage APIs.
public protocol OAuthTokenProvider: Sendable {
    /// Returns token candidates in priority order.
    ///
    /// Implementations should order candidates from most to least preferred.
    /// The client may try them sequentially until one succeeds.
    func tokenCandidates() async throws -> [OAuthTokenCandidate]
}

/// A concrete OAuth token value plus source metadata.
public struct OAuthTokenCandidate: Sendable, Hashable {
    /// The bearer token value.
    public let token: String
    /// Human-readable identifier describing where the token came from.
    public let source: String

    /// Creates a token candidate.
    ///
    /// - Parameters:
    ///   - token: OAuth bearer token.
    ///   - source: Source label used for diagnostics.
    public init(token: String, source: String) {
        self.token = token
        self.source = source
    }
}

internal protocol TextFileReading: Sendable {
    func readTextFile(atPath path: String) -> String?
}

internal struct FoundationTextFileReader: TextFileReading {
    internal init() {}

    internal func readTextFile(atPath path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return text
    }
}

public struct DefaultOAuthTokenProvider: OAuthTokenProvider, Sendable {
    private let configDirectory: String
    private let environment: [String: String]
    private let homeDirectory: String
    private let currentUserName: String
    private let fileReader: any TextFileReading
    private let keychainReader: any KeychainReading

    /// Creates the default token provider.
    ///
    /// Discovery order is: explicit env token, file-descriptor token,
    /// `.claude.json`, `.credentials.json`, then keychain candidates.
    ///
    /// - Parameters:
    ///   - configDirectory: Claude config directory. If omitted, this provider uses
    ///     `CLAUDE_CONFIG_DIR` and then `~/.claude`.
    ///   - environment: Environment map used during discovery.
    ///   - keychainBackend: Keychain reader backend strategy. Defaults to
    ///     subprocess-first reads with `Security.framework` fallback. This
    ///     default is chosen for CLI ergonomics on macOS, where direct framework
    ///     reads from custom binaries can prompt for keychain access more often
    ///     than `/usr/bin/security`-based reads in existing user setups.
    public init(
        configDirectory: String? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        keychainBackend: KeychainBackend = .securityCLIThenFramework
    ) {
        let home = NSHomeDirectory()
        self.init(
            configDirectory: configDirectory,
            environment: environment,
            homeDirectory: home,
            currentUserName: NSUserName(),
            fileReader: FoundationTextFileReader(),
            keychainReader: makeKeychainReader(backend: keychainBackend)
        )
    }

    internal init(
        configDirectory: String?,
        environment: [String: String],
        homeDirectory: String,
        currentUserName: String,
        fileReader: any TextFileReading,
        keychainReader: any KeychainReading
    ) {
        let resolvedConfigDirectory = normalizePath(
            configDirectory
                ?? environment["CLAUDE_CONFIG_DIR"]
                ?? "\(homeDirectory)/.claude"
        )

        self.configDirectory = resolvedConfigDirectory
        self.environment = environment
        self.homeDirectory = homeDirectory
        self.currentUserName = currentUserName
        self.fileReader = fileReader
        self.keychainReader = keychainReader
    }

    /// Discovers OAuth tokens from configured local sources.
    ///
    /// Returned candidates are deduplicated by token value; the first source wins.
    public func tokenCandidates() async throws -> [OAuthTokenCandidate] {
        var candidates: [OAuthTokenCandidate] = []
        var seen = Set<String>()

        // Preserve source priority while deduplicating by token value.
        appendCandidate(
            token: tokenFromRawSecret(environment["CLAUDE_CODE_OAUTH_TOKEN"] ?? ""),
            source: "env:CLAUDE_CODE_OAUTH_TOKEN",
            candidates: &candidates,
            seen: &seen
        )

        appendCandidate(
            token: tokenFromFileDescriptor(),
            source: "fd:CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR",
            candidates: &candidates,
            seen: &seen
        )

        appendCandidate(
            token: tokenFromClaudeJSON(),
            source: "file:\(configDirectory)/.claude.json",
            candidates: &candidates,
            seen: &seen
        )

        appendCandidate(
            token: tokenFromCredentialsFile(),
            source: "file:\(configDirectory)/.credentials.json",
            candidates: &candidates,
            seen: &seen
        )

        for keychainCandidate in tokenCandidatesFromKeychain() {
            appendCandidate(
                token: keychainCandidate.token,
                source: keychainCandidate.source,
                candidates: &candidates,
                seen: &seen
            )
        }

        return candidates
    }

    private func tokenFromFileDescriptor() -> String? {
        guard let descriptorText = environment["CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR"],
              let descriptor = Int(descriptorText),
              descriptor >= 0 else {
            return nil
        }

        let path = "/dev/fd/\(descriptor)"
        guard let rawSecret = fileReader.readTextFile(atPath: path) else {
            return nil
        }

        return tokenFromRawSecret(rawSecret)
    }

    private func tokenFromClaudeJSON() -> String? {
        let paths = [
            "\(configDirectory)/.claude.json",
            "\(homeDirectory)/.claude.json"
        ]

        for path in paths {
            guard let raw = fileReader.readTextFile(atPath: path),
                  let json = parseJSON(raw),
                  let token = findToken(in: json) else {
                continue
            }
            return token
        }

        return nil
    }

    private func tokenFromCredentialsFile() -> String? {
        let path = "\(configDirectory)/.credentials.json"
        guard let raw = fileReader.readTextFile(atPath: path),
              let json = parseJSON(raw),
              let token = findToken(in: json) else {
            return nil
        }

        return token
    }

    private func tokenCandidatesFromKeychain() -> [OAuthTokenCandidate] {
        let derivedService = credentialServiceName(for: configDirectory)
        let serviceCandidates = [
            derivedService,
            "Claude Code-credentials",
            "claude.ai",
            "claudeAiOauth"
        ]

        var seenServices = Set<String>()
        let services = serviceCandidates.filter { seenServices.insert($0).inserted }

        var accounts = [currentUserName, "claude-code-user"].filter { !$0.isEmpty }
        var seenAccounts = Set<String>()
        accounts = accounts.filter { seenAccounts.insert($0).inserted }

        var keychainCandidates: [OAuthTokenCandidate] = []
        for service in services {
            // Query account-scoped entries first because they are usually the most
            // specific records for the active user.
            for account in accounts {
                if let raw = keychainReader.password(service: service, account: account),
                   let token = tokenFromRawSecret(raw) {
                    keychainCandidates.append(
                        OAuthTokenCandidate(
                            token: token,
                            source: "keychain:\(service):account=\(account)"
                        )
                    )
                }
            }

            // Then fall back to any account for compatibility with legacy entries.
            if let raw = keychainReader.password(service: service, account: nil),
               let token = tokenFromRawSecret(raw) {
                keychainCandidates.append(
                    OAuthTokenCandidate(
                        token: token,
                        source: "keychain:\(service)"
                    )
                )
            }
        }

        return keychainCandidates
    }

    private func appendCandidate(
        token: String?,
        source: String,
        candidates: inout [OAuthTokenCandidate],
        seen: inout Set<String>
    ) {
        guard let token else {
            return
        }

        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }

        guard seen.insert(trimmed).inserted else {
            return
        }

        candidates.append(OAuthTokenCandidate(token: trimmed, source: source))
    }
}
