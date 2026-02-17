import XCTest
@testable import ClaudeUsage

private struct MockFileReader: TextFileReading {
    let files: [String: String]

    func readTextFile(atPath path: String) -> String? {
        files[path]
    }
}

private struct KeychainQuery: Hashable, Sendable {
    let service: String
    let account: String?
}

private struct MockKeychainReader: KeychainReading {
    let responses: [KeychainQuery: String]

    func password(service: String, account: String?) -> String? {
        responses[KeychainQuery(service: service, account: account)]
    }
}

final class DefaultOAuthTokenProviderTests: XCTestCase {
    func testTokenSourcePrecedenceOrder() async throws {
        let config = "/tmp/custom/.claude/"
        let normalized = normalizePath(config)
        let derivedService = credentialServiceName(for: normalized)

        let env: [String: String] = [
            "CLAUDE_CODE_OAUTH_TOKEN": "env-token",
            "CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR": "9"
        ]

        let files: [String: String] = [
            "/dev/fd/9": "fd-token",
            "\(normalized)/.claude.json": "{\"oauth\":{\"access_token\":\"claude-json-token\"}}",
            "\(normalized)/.credentials.json": "{\"credentials\":{\"token\":\"credentials-token\"}}"
        ]

        let keychainResponses: [KeychainQuery: String] = [
            KeychainQuery(service: derivedService, account: "tester"): "keychain-derived-token",
            KeychainQuery(service: "Claude Code-credentials", account: "tester"): "keychain-legacy-token"
        ]

        let provider = DefaultOAuthTokenProvider(
            configDirectory: config,
            environment: env,
            homeDirectory: "/Users/tester",
            currentUserName: "tester",
            fileReader: MockFileReader(files: files),
            keychainReader: MockKeychainReader(responses: keychainResponses)
        )

        let candidates = try await provider.tokenCandidates()

        XCTAssertEqual(
            candidates.map(\.token),
            [
                "env-token",
                "fd-token",
                "claude-json-token",
                "credentials-token",
                "keychain-derived-token",
                "keychain-legacy-token"
            ]
        )

        XCTAssertEqual(candidates[0].source, "env:CLAUDE_CODE_OAUTH_TOKEN")
        XCTAssertEqual(candidates[1].source, "fd:CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR")
        XCTAssertEqual(candidates[2].source, "file:\(normalized)/.claude.json")
        XCTAssertEqual(candidates[3].source, "file:\(normalized)/.credentials.json")
    }

    func testDeduplicationKeepsEarliestSource() async throws {
        let config = "/tmp/custom/.claude"

        let env: [String: String] = [
            "CLAUDE_CODE_OAUTH_TOKEN": "shared-token",
            "CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR": "9"
        ]

        let files: [String: String] = [
            "/dev/fd/9": "shared-token",
            "\(config)/.claude.json": "{\"access_token\":\"unique-claude-json-token\"}"
        ]

        let provider = DefaultOAuthTokenProvider(
            configDirectory: config,
            environment: env,
            homeDirectory: "/Users/tester",
            currentUserName: "tester",
            fileReader: MockFileReader(files: files),
            keychainReader: MockKeychainReader(responses: [:])
        )

        let candidates = try await provider.tokenCandidates()

        XCTAssertEqual(candidates.map(\.token), ["shared-token", "unique-claude-json-token"])
        XCTAssertEqual(candidates.map(\.source), [
            "env:CLAUDE_CODE_OAUTH_TOKEN",
            "file:\(config)/.claude.json"
        ])
        XCTAssertFalse(candidates.contains { $0.source == "fd:CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR" })
    }

    func testTokenExtractionFindsNestedSupportedKeys() {
        let nestedJSON = """
        {
          "auth": {
            "tokens": [
              { "oauth_token": "nested-token" }
            ]
          }
        }
        """

        XCTAssertEqual(tokenFromRawSecret(nestedJSON), "nested-token")
        XCTAssertEqual(tokenFromRawSecret("plain-token"), "plain-token")
        XCTAssertEqual(tokenFromRawSecret("  \n\t "), nil)
    }

    func testNormalizePathAndDerivedServiceHash() {
        XCTAssertEqual(normalizePath("/Users/frank/.claude/"), "/Users/frank/.claude")
        XCTAssertEqual(credentialServiceName(for: "/Users/frank/.claude"), "Claude Code-credentials-69035c7c")
    }

    func testKeychainReaderIntegrationViaMock() async throws {
        let config = "/tmp/mock/.claude"

        let keychainResponses: [KeychainQuery: String] = [
            KeychainQuery(service: "claude.ai", account: nil): "keychain-only-token"
        ]

        let provider = DefaultOAuthTokenProvider(
            configDirectory: config,
            environment: [:],
            homeDirectory: "/Users/tester",
            currentUserName: "tester",
            fileReader: MockFileReader(files: [:]),
            keychainReader: MockKeychainReader(responses: keychainResponses)
        )

        let candidates = try await provider.tokenCandidates()

        XCTAssertEqual(candidates.map(\.token), ["keychain-only-token"])
        XCTAssertEqual(candidates.map(\.source), ["keychain:claude.ai"])
    }
}
