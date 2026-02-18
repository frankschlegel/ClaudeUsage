import XCTest
@testable import ClaudeUsage

private struct MockFrameworkReader: KeychainReading {
    let responses: [KeychainQuery: String]

    func password(service: String, account: String?) -> String? {
        responses[KeychainQuery(service: service, account: account)]
    }
}

private struct MockCommandRunner: SecurityCommandRunning {
    let runImpl: @Sendable ([String]) -> String?

    func run(arguments: [String]) -> String? {
        runImpl(arguments)
    }
}

private final class CountingCommandRunner: SecurityCommandRunning, @unchecked Sendable {
    private(set) var callCount = 0
    private let response: String?

    init(response: String?) {
        self.response = response
    }

    func run(arguments: [String]) -> String? {
        callCount += 1
        return response
    }
}

private struct KeychainQuery: Hashable, Sendable {
    let service: String
    let account: String?
}

final class KeychainBackendTests: XCTestCase {
    func testSecurityCLIReaderBuildsAccountScopedArguments() {
        let expected = ["find-generic-password", "-w", "-s", "service-name", "-a", "account-name"]
        let reader = SecurityCLIKeychainReader(
            commandRunner: MockCommandRunner { arguments in
                arguments == expected ? "  account-token  " : nil
            }
        )

        XCTAssertEqual(reader.password(service: "service-name", account: "account-name"), "account-token")
    }

    func testSecurityCLIReaderBuildsServiceOnlyArguments() {
        let expected = ["find-generic-password", "-w", "-s", "service-name"]
        let reader = SecurityCLIKeychainReader(
            commandRunner: MockCommandRunner { arguments in
                arguments == expected ? "service-token" : nil
            }
        )

        XCTAssertEqual(reader.password(service: "service-name", account: nil), "service-token")
    }

    func testSecurityCLIReaderReturnsNilForMissingOrBlankOutput() {
        let failingReader = SecurityCLIKeychainReader(
            commandRunner: MockCommandRunner { _ in nil }
        )
        XCTAssertNil(failingReader.password(service: "service-name", account: nil))

        let blankReader = SecurityCLIKeychainReader(
            commandRunner: MockCommandRunner { _ in "   \n\t" }
        )
        XCTAssertNil(blankReader.password(service: "service-name", account: nil))
    }

    func testFallbackReaderRetriesSameQuery() {
        let primary = MockFrameworkReader(responses: [:])
        let fallback = MockFrameworkReader(
            responses: [KeychainQuery(service: "svc", account: "acct"): "fallback-token"]
        )

        let reader = FallbackKeychainReader(primary: primary, fallback: fallback)

        XCTAssertEqual(reader.password(service: "svc", account: "acct"), "fallback-token")
    }

    func testSecurityCLIThenFrameworkBackendFallsBackToFrameworkReader() {
        let reader = makeKeychainReader(
            backend: .securityCLIThenFramework,
            securityCommandRunner: MockCommandRunner { _ in nil },
            securityFrameworkReader: MockFrameworkReader(
                responses: [KeychainQuery(service: "svc", account: nil): "framework-token"]
            )
        )

        XCTAssertEqual(reader.password(service: "svc", account: nil), "framework-token")
    }

    func testSecurityCLIBackendDoesNotUseFrameworkFallback() {
        let reader = makeKeychainReader(
            backend: .securityCLI,
            securityCommandRunner: MockCommandRunner { _ in nil },
            securityFrameworkReader: MockFrameworkReader(
                responses: [KeychainQuery(service: "svc", account: nil): "framework-token"]
            )
        )

        XCTAssertNil(reader.password(service: "svc", account: nil))
    }

    func testSecurityFrameworkBackendDoesNotInvokeSubprocessRunner() {
        let runner = CountingCommandRunner(response: "cli-token")
        let reader = makeKeychainReader(
            backend: .securityFramework,
            securityCommandRunner: runner,
            securityFrameworkReader: MockFrameworkReader(
                responses: [KeychainQuery(service: "svc", account: nil): "framework-token"]
            )
        )

        XCTAssertEqual(reader.password(service: "svc", account: nil), "framework-token")
        XCTAssertEqual(runner.callCount, 0)
    }
}

