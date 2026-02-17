import Foundation

/// Parsed usage payload returned by Claude's OAuth usage endpoint.
public struct UsageSnapshot: Decodable, Sendable {
    /// Rolling five-hour utilization window.
    public let fiveHour: UsageWindow?
    /// Rolling seven-day utilization window for cowork contexts.
    public let sevenDayCowork: UsageWindow?
    /// Rolling seven-day utilization window.
    public let sevenDay: UsageWindow?
    /// Extra usage/credit state.
    public let extraUsage: ExtraUsage?
    /// Rolling seven-day utilization window for Sonnet usage.
    public let sevenDaySonnet: UsageWindow?
    /// Rolling seven-day utilization window for OAuth apps usage.
    public let sevenDayOAuthApps: UsageWindow?
    /// Rolling seven-day utilization window for Opus usage.
    public let sevenDayOpus: UsageWindow?
    /// Unknown top-level fields preserved for forward compatibility.
    ///
    /// Keys are stored in `snake_case` to match backend payload naming.
    public let unknownFields: [String: JSONValue]

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case fiveHour
        case sevenDayCowork
        case sevenDay
        case extraUsage
        case sevenDaySonnet
        case sevenDayOauthApps
        case sevenDayOpus
    }

    /// Creates a usage snapshot.
    ///
    /// - Parameters:
    ///   - fiveHour: Five-hour usage window.
    ///   - sevenDayCowork: Seven-day cowork window.
    ///   - sevenDay: Seven-day general window.
    ///   - extraUsage: Extra usage block.
    ///   - sevenDaySonnet: Seven-day Sonnet window.
    ///   - sevenDayOAuthApps: Seven-day OAuth apps window.
    ///   - sevenDayOpus: Seven-day Opus window.
    ///   - unknownFields: Preserved unknown top-level fields.
    public init(
        fiveHour: UsageWindow?,
        sevenDayCowork: UsageWindow?,
        sevenDay: UsageWindow?,
        extraUsage: ExtraUsage?,
        sevenDaySonnet: UsageWindow?,
        sevenDayOAuthApps: UsageWindow?,
        sevenDayOpus: UsageWindow?,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.fiveHour = fiveHour
        self.sevenDayCowork = sevenDayCowork
        self.sevenDay = sevenDay
        self.extraUsage = extraUsage
        self.sevenDaySonnet = sevenDaySonnet
        self.sevenDayOAuthApps = sevenDayOAuthApps
        self.sevenDayOpus = sevenDayOpus
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        fiveHour = try container.decodeIfPresent(UsageWindow.self, forKey: .fiveHour)
        sevenDayCowork = try container.decodeIfPresent(UsageWindow.self, forKey: .sevenDayCowork)
        sevenDay = try container.decodeIfPresent(UsageWindow.self, forKey: .sevenDay)
        extraUsage = try container.decodeIfPresent(ExtraUsage.self, forKey: .extraUsage)
        sevenDaySonnet = try container.decodeIfPresent(UsageWindow.self, forKey: .sevenDaySonnet)
        sevenDayOAuthApps = try container.decodeIfPresent(UsageWindow.self, forKey: .sevenDayOauthApps)
        sevenDayOpus = try container.decodeIfPresent(UsageWindow.self, forKey: .sevenDayOpus)

        let dynamicContainer = try decoder.container(keyedBy: AnyCodingKey.self)
        let knownKeys = Set(CodingKeys.allCases.map(\.stringValue))
        var unknown: [String: JSONValue] = [:]

        // `convertFromSnakeCase` presents dynamic keys as camelCase in decoding
        // contexts, so convert them back to snake_case for stable passthrough.
        for key in dynamicContainer.allKeys where !knownKeys.contains(key.stringValue) {
            unknown[snakeCaseKey(from: key.stringValue)] = try dynamicContainer.decode(JSONValue.self, forKey: key)
        }

        unknownFields = unknown
    }
}

/// A usage window with current utilization and reset time.
public struct UsageWindow: Decodable, Sendable {
    /// Utilization percentage/value reported by the backend.
    public let utilization: Double?
    /// Next reset timestamp for the window.
    public let resetsAt: Date?

    /// Creates a usage window.
    ///
    /// - Parameters:
    ///   - utilization: Window utilization value.
    ///   - resetsAt: Reset timestamp.
    public init(utilization: Double?, resetsAt: Date?) {
        self.utilization = utilization
        self.resetsAt = resetsAt
    }
}

/// Extra usage/credit information returned by the backend.
public struct ExtraUsage: Decodable, Sendable {
    /// Utilization within the extra-usage context.
    public let utilization: Double?
    /// Monthly credit limit for extra usage.
    public let monthlyLimit: Double?
    /// Credits consumed in the extra-usage bucket.
    public let usedCredits: Double?
    /// Whether extra usage is enabled for the account.
    public let isEnabled: Bool?
    /// Unknown nested fields preserved for forward compatibility.
    ///
    /// Keys are stored in `snake_case` to match backend payload naming.
    public let unknownFields: [String: JSONValue]

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case utilization
        case monthlyLimit
        case usedCredits
        case isEnabled
    }

    /// Creates an extra-usage model.
    ///
    /// - Parameters:
    ///   - utilization: Extra-usage utilization.
    ///   - monthlyLimit: Extra-usage monthly limit.
    ///   - usedCredits: Extra-usage consumed credits.
    ///   - isEnabled: Extra-usage enabled state.
    ///   - unknownFields: Preserved unknown fields under `extra_usage`.
    public init(
        utilization: Double?,
        monthlyLimit: Double?,
        usedCredits: Double?,
        isEnabled: Bool?,
        unknownFields: [String: JSONValue] = [:]
    ) {
        self.utilization = utilization
        self.monthlyLimit = monthlyLimit
        self.usedCredits = usedCredits
        self.isEnabled = isEnabled
        self.unknownFields = unknownFields
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        utilization = try container.decodeIfPresent(Double.self, forKey: .utilization)
        monthlyLimit = try container.decodeIfPresent(Double.self, forKey: .monthlyLimit)
        usedCredits = try container.decodeIfPresent(Double.self, forKey: .usedCredits)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled)

        let dynamicContainer = try decoder.container(keyedBy: AnyCodingKey.self)
        let knownKeys = Set(CodingKeys.allCases.map(\.stringValue))
        var unknown: [String: JSONValue] = [:]

        // Preserve unknown payload keys in backend naming style.
        for key in dynamicContainer.allKeys where !knownKeys.contains(key.stringValue) {
            unknown[snakeCaseKey(from: key.stringValue)] = try dynamicContainer.decode(JSONValue.self, forKey: key)
        }

        unknownFields = unknown
    }
}

internal struct AnyCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }
}

internal func snakeCaseKey(from key: String) -> String {
    guard !key.isEmpty else {
        return key
    }

    var output = ""
    for scalar in key.unicodeScalars {
        if CharacterSet.uppercaseLetters.contains(scalar) {
            if !output.isEmpty {
                output.append("_")
            }
            output.append(String(scalar).lowercased())
        } else {
            output.append(String(scalar))
        }
    }
    return output
}
