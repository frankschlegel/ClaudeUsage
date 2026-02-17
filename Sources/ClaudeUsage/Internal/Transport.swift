import Foundation

internal struct HTTPResponse: Sendable {
    let statusCode: Int
    let body: Data

    internal init(statusCode: Int, body: Data) {
        self.statusCode = statusCode
        self.body = body
    }
}

internal protocol UsageTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponse
}

internal struct URLSessionUsageTransport: UsageTransport {
    private let session: URLSession

    internal init(session: URLSession = .shared) {
        self.session = session
    }

    internal func send(_ request: URLRequest) async throws -> HTTPResponse {
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw ClaudeUsageError.invalidHTTPResponse
            }
            return HTTPResponse(statusCode: httpResponse.statusCode, body: data)
        } catch let error as ClaudeUsageError {
            throw error
        } catch {
            // Normalize URLSession errors into a stable public error surface.
            throw ClaudeUsageError.networkFailure
        }
    }
}
