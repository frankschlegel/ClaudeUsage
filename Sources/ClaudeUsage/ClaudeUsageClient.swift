import Foundation

/// Captures a single token attempt that reached the usage endpoint but was rejected.
public struct TokenAttempt: Sendable, Equatable {
    /// Human-readable origin label for the token candidate.
    public let source: String
    /// HTTP status returned for this attempt.
    public let statusCode: Int

    /// Creates a token-attempt record.
    ///
    /// - Parameters:
    ///   - source: Source label from the token provider.
    ///   - statusCode: HTTP status observed for that token.
    public init(source: String, statusCode: Int) {
        self.source = source
        self.statusCode = statusCode
    }
}

/// Errors thrown while fetching and decoding Claude usage data.
public enum ClaudeUsageError: Error, Sendable, Equatable {
    /// The token provider returned no usable candidates.
    case noTokenCandidates
    /// Transport returned a non-HTTP response.
    case invalidHTTPResponse
    /// Request failed for a non-retryable status code.
    case requestFailed(source: String, statusCode: Int)
    /// All token candidates failed with retryable authentication-style responses.
    case allCandidatesRejected(attempts: [TokenAttempt])
    /// A network-layer failure occurred while sending the request.
    case networkFailure
    /// Response payload could not be decoded into ``UsageSnapshot``.
    case decodeFailure
}

/// Client for retrieving account usage from Claude's OAuth usage endpoint.
public actor ClaudeUsageClient {
    private let tokenProvider: any OAuthTokenProvider
    private let transport: any UsageTransport

    private let usageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    private let oauthBetaHeaderValue = "oauth-2025-04-20"

    /// Creates a client with a token provider.
    ///
    /// - Parameter tokenProvider: Source of OAuth token candidates. Defaults to
    ///   ``DefaultOAuthTokenProvider``.
    public init(tokenProvider: any OAuthTokenProvider = DefaultOAuthTokenProvider()) {
        self.tokenProvider = tokenProvider
        self.transport = URLSessionUsageTransport()
    }

    internal init(tokenProvider: any OAuthTokenProvider, transport: any UsageTransport) {
        self.tokenProvider = tokenProvider
        self.transport = transport
    }

    /// Fetches and decodes usage for the first token that authenticates successfully.
    ///
    /// The client retries with subsequent token candidates only for known
    /// authentication-expired style `401` responses.
    ///
    /// - Returns: Parsed usage snapshot.
    /// - Throws: ``ClaudeUsageError`` when request, authentication, or decoding fails.
    public func fetchUsage() async throws -> UsageSnapshot {
        let candidates = try await tokenProvider.tokenCandidates()
        guard !candidates.isEmpty else {
            throw ClaudeUsageError.noTokenCandidates
        }

        var attempts: [TokenAttempt] = []

        for candidate in candidates {
            let request = usageRequest(token: candidate.token)

            let response: HTTPResponse
            do {
                response = try await transport.send(request)
            } catch let error as ClaudeUsageError {
                throw error
            } catch {
                throw ClaudeUsageError.networkFailure
            }

            if (200 ... 299).contains(response.statusCode) {
                do {
                    return try makeUsageJSONDecoder().decode(UsageSnapshot.self, from: response.body)
                } catch {
                    throw ClaudeUsageError.decodeFailure
                }
            }

            // Only retry on recognized auth-expired responses to avoid masking
            // permission/configuration problems that should fail fast.
            if isRetryableAuthFailure(statusCode: response.statusCode, body: response.body) {
                attempts.append(TokenAttempt(source: candidate.source, statusCode: response.statusCode))
                continue
            }

            throw ClaudeUsageError.requestFailed(source: candidate.source, statusCode: response.statusCode)
        }

        throw ClaudeUsageError.allCandidatesRejected(attempts: attempts)
    }

    private func usageRequest(token: String) -> URLRequest {
        var request = URLRequest(url: usageURL)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(oauthBetaHeaderValue, forHTTPHeaderField: "anthropic-beta")
        request.setValue("claude-usage-swift-package/1.0", forHTTPHeaderField: "User-Agent")
        return request
    }
}

internal func makeUsageJSONDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    decoder.dateDecodingStrategy = .custom { decoder in
        let container = try decoder.singleValueContainer()
        let rawDate = try container.decode(String.self)
        // Backend timestamps can be emitted with or without fractional seconds.
        if let parsed = parseUsageDate(rawDate) {
            return parsed
        }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO8601 date: \(rawDate)")
    }
    return decoder
}

internal func isRetryableAuthFailure(statusCode: Int, body: Data) -> Bool {
    guard statusCode == 401,
          let bodyText = String(data: body, encoding: .utf8) else {
        return false
    }

    return bodyText.contains("\"authentication_error\"")
        || bodyText.contains("\"token_expired\"")
        || bodyText.contains("OAuth token has expired")
}

internal func parseUsageDate(_ value: String) -> Date? {
    let fractionalFormatter = ISO8601DateFormatter()
    fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

    if let date = fractionalFormatter.date(from: value) {
        return date
    }

    let defaultFormatter = ISO8601DateFormatter()
    defaultFormatter.formatOptions = [.withInternetDateTime]
    return defaultFormatter.date(from: value)
}
