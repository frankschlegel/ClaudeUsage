import Foundation
import CryptoKit

internal let tokenKeys = [
    "accessToken",
    "access_token",
    "oauthToken",
    "oauth_token",
    "token",
    "authToken",
    "bearerToken",
    "tokenValue",
    "idToken",
    "id_token"
]

internal func parseJSON(_ text: String) -> Any? {
    guard let data = text.data(using: .utf8) else {
        return nil
    }
    return try? JSONSerialization.jsonObject(with: data)
}

internal func findToken(in value: Any) -> String? {
    if let dictionary = value as? [String: Any] {
        for key in tokenKeys {
            if let token = dictionary[key] as? String {
                let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    return trimmed
                }
            }
        }

        for key in ["claudeAiOauth", "oauth", "credentials", "tokens", "auth"] {
            if let nested = dictionary[key], let token = findToken(in: nested) {
                return token
            }
        }

        // Fall back to a full recursive walk to handle unexpected nesting shapes.
        for nested in dictionary.values {
            if let token = findToken(in: nested) {
                return token
            }
        }
        return nil
    }

    if let array = value as? [Any] {
        for item in array {
            if let token = findToken(in: item) {
                return token
            }
        }
    }

    return nil
}

internal func tokenFromRawSecret(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        return nil
    }

    // Some sources store a JSON envelope; others store the raw token string.
    if let parsed = parseJSON(trimmed), let token = findToken(in: parsed) {
        return token
    }

    return trimmed
}

internal func normalizePath(_ rawPath: String) -> String {
    var path = (rawPath as NSString).expandingTildeInPath

    while path.count > 1 && path.hasSuffix("/") {
        path.removeLast()
    }

    return path
}

internal func sha256Hex(_ text: String) -> String {
    let digest = SHA256.hash(data: Data(text.utf8))
    return digest.map { String(format: "%02x", $0) }.joined()
}

internal func credentialServiceName(for configDirectory: String) -> String {
    // Match Claude's hashed keychain service naming convention.
    let suffix = String(sha256Hex(configDirectory).prefix(8))
    return "Claude Code-credentials-\(suffix)"
}
