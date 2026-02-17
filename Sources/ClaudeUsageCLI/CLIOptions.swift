import Foundation
import ArgumentParser

/// Output format emitted by the `claude-usage` command.
enum OutputFormat: String, CaseIterable, ExpressibleByArgument {
    case text
    case percent
    case bar
    case json
}

/// Controls how multiple windows are laid out in text-based formats.
enum OutputLayout: String, CaseIterable, ExpressibleByArgument {
    case conjoined
    case separate
}

/// Supported usage windows exposed by CLI selection flags.
enum UsageWindowID: String, CaseIterable, ExpressibleByArgument, Codable, Sendable {
    case fiveHour = "five-hour"
    case sevenDay = "seven-day"
    case sevenDayCowork = "seven-day-cowork"
    case sevenDaySonnet = "seven-day-sonnet"
    case sevenDayOAuthApps = "seven-day-oauth-apps"
    case sevenDayOpus = "seven-day-opus"

    /// Short label used for compact status-line output.
    var compactLabel: String {
        switch self {
        case .fiveHour:
            return "5h"
        case .sevenDay:
            return "7d"
        case .sevenDayCowork:
            return "7d-cw"
        case .sevenDaySonnet:
            return "7d-so"
        case .sevenDayOAuthApps:
            return "7d-app"
        case .sevenDayOpus:
            return "7d-op"
        }
    }
}

/// Remaining-percentage thresholds used for status classification.
struct DisplayThresholds: Sendable, Equatable {
    let warning: Double
    let critical: Double

    static let `default` = DisplayThresholds(warning: 20, critical: 5)
}

/// Severity derived from remaining percentage after threshold evaluation.
enum WindowStatus: String, Codable, Sendable {
    case normal
    case warning
    case critical
    case unavailable
}

/// Resolves selected windows, applying defaults and removing duplicates while preserving order.
func resolvedWindows(from selected: [UsageWindowID]) -> [UsageWindowID] {
    let resolved = selected.isEmpty ? [UsageWindowID.fiveHour, UsageWindowID.sevenDay] : selected
    return resolved.deduplicatedPreservingOrder()
}

/// Validates command options that require cross-field constraints.
func validateCLIOptions(
    warningThreshold: Double,
    criticalThreshold: Double,
    barWidth: Int
) throws {
    guard (0 ... 100).contains(warningThreshold) else {
        throw ValidationError("--warning-threshold must be between 0 and 100.")
    }

    guard (0 ... 100).contains(criticalThreshold) else {
        throw ValidationError("--critical-threshold must be between 0 and 100.")
    }

    guard criticalThreshold <= warningThreshold else {
        throw ValidationError("--critical-threshold must be less than or equal to --warning-threshold.")
    }

    guard barWidth >= 1 else {
        throw ValidationError("--bar-width must be at least 1.")
    }
}

private extension Array where Element: Hashable {
    func deduplicatedPreservingOrder() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
