import Foundation
import XCTest
@testable import ClaudeUsage

private struct StubTokenProvider: OAuthTokenProvider {
    let candidates: [OAuthTokenCandidate]

    func tokenCandidates() async throws -> [OAuthTokenCandidate] {
        candidates
    }
}

private actor QueueTransport: UsageTransport {
    private var responses: [HTTPResponse]
    private var sentRequests = 0

    init(responses: [HTTPResponse]) {
        self.responses = responses
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        sentRequests += 1

        guard !responses.isEmpty else {
            throw ClaudeUsageError.networkFailure
        }

        return responses.removeFirst()
    }

    func requestCount() -> Int {
        sentRequests
    }
}

final class ClaudeUsageClientTests: XCTestCase {
    func testFallsBackOnTokenExpiredThenSucceeds() async throws {
        let expired = try FixtureLoader.data(named: "error_token_expired")
        let success = try FixtureLoader.data(named: "usage_success")

        let provider = StubTokenProvider(candidates: [
            OAuthTokenCandidate(token: "expired-token", source: "first-source"),
            OAuthTokenCandidate(token: "valid-token", source: "second-source")
        ])

        let transport = QueueTransport(responses: [
            HTTPResponse(statusCode: 401, body: expired),
            HTTPResponse(statusCode: 200, body: success)
        ])

        let client = ClaudeUsageClient(tokenProvider: provider, transport: transport)
        let snapshot = try await client.fetchUsage()
        let requestCount = await transport.requestCount()

        XCTAssertEqual(snapshot.fiveHour?.utilization, 25.0)
        XCTAssertEqual(requestCount, 2)
    }

    func testNonRetryable401FailsImmediately() async throws {
        let nonRetryable = try FixtureLoader.data(named: "error_401_non_retryable")
        let success = try FixtureLoader.data(named: "usage_success")

        let provider = StubTokenProvider(candidates: [
            OAuthTokenCandidate(token: "first-token", source: "first-source"),
            OAuthTokenCandidate(token: "second-token", source: "second-source")
        ])

        let transport = QueueTransport(responses: [
            HTTPResponse(statusCode: 401, body: nonRetryable),
            HTTPResponse(statusCode: 200, body: success)
        ])

        let client = ClaudeUsageClient(tokenProvider: provider, transport: transport)

        do {
            _ = try await client.fetchUsage()
            XCTFail("Expected requestFailed error")
        } catch let error as ClaudeUsageError {
            XCTAssertEqual(error, .requestFailed(source: "first-source", statusCode: 401))
        }

        let requestCount = await transport.requestCount()
        XCTAssertEqual(requestCount, 1)
    }

    func test500FailsWithoutFallback() async throws {
        let success = try FixtureLoader.data(named: "usage_success")

        let provider = StubTokenProvider(candidates: [
            OAuthTokenCandidate(token: "first-token", source: "first-source"),
            OAuthTokenCandidate(token: "second-token", source: "second-source")
        ])

        let transport = QueueTransport(responses: [
            HTTPResponse(statusCode: 500, body: Data("server error".utf8)),
            HTTPResponse(statusCode: 200, body: success)
        ])

        let client = ClaudeUsageClient(tokenProvider: provider, transport: transport)

        do {
            _ = try await client.fetchUsage()
            XCTFail("Expected requestFailed error")
        } catch let error as ClaudeUsageError {
            XCTAssertEqual(error, .requestFailed(source: "first-source", statusCode: 500))
        }

        let requestCount = await transport.requestCount()
        XCTAssertEqual(requestCount, 1)
    }

    func testNoTokenCandidatesThrowsSpecificError() async {
        let provider = StubTokenProvider(candidates: [])
        let transport = QueueTransport(responses: [])
        let client = ClaudeUsageClient(tokenProvider: provider, transport: transport)

        do {
            _ = try await client.fetchUsage()
            XCTFail("Expected noTokenCandidates error")
        } catch let error as ClaudeUsageError {
            XCTAssertEqual(error, .noTokenCandidates)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testAllRetryableFailuresReturnSourceMetadataOnly() async throws {
        let expired = try FixtureLoader.data(named: "error_token_expired")

        let provider = StubTokenProvider(candidates: [
            OAuthTokenCandidate(token: "token-one", source: "source-one"),
            OAuthTokenCandidate(token: "token-two", source: "source-two")
        ])

        let transport = QueueTransport(responses: [
            HTTPResponse(statusCode: 401, body: expired),
            HTTPResponse(statusCode: 401, body: expired)
        ])

        let client = ClaudeUsageClient(tokenProvider: provider, transport: transport)

        do {
            _ = try await client.fetchUsage()
            XCTFail("Expected allCandidatesRejected")
        } catch let error as ClaudeUsageError {
            guard case .allCandidatesRejected(let attempts) = error else {
                XCTFail("Unexpected error: \(error)")
                return
            }

            XCTAssertEqual(attempts, [
                TokenAttempt(source: "source-one", statusCode: 401),
                TokenAttempt(source: "source-two", statusCode: 401)
            ])
            XCTAssertFalse(attempts.map(\.source).contains("token-one"))
            XCTAssertFalse(attempts.map(\.source).contains("token-two"))
        }
    }
}
