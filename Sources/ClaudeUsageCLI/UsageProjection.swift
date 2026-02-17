import Foundation
import ClaudeUsage

/// Normalized per-window view model used by renderers.
struct ProjectedWindow: Sendable, Equatable {
    let id: UsageWindowID
    let compactLabel: String
    let available: Bool
    let utilizationPercent: Int?
    let usedPercent: Int?
    let remainingPercent: Int?
    let status: WindowStatus
    let resetsAt: Date?
}

/// Converts `UsageSnapshot` values into display-oriented window projections.
struct UsageProjector: Sendable {
    let thresholds: DisplayThresholds

    func project(snapshot: UsageSnapshot, windows: [UsageWindowID]) -> [ProjectedWindow] {
        windows.map { projectWindow(id: $0, snapshot: snapshot) }
    }

    private func projectWindow(id: UsageWindowID, snapshot: UsageSnapshot) -> ProjectedWindow {
        guard let usageWindow = usageWindow(for: id, in: snapshot),
              let utilization = usageWindow.utilization else {
            return ProjectedWindow(
                id: id,
                compactLabel: id.compactLabel,
                available: false,
                utilizationPercent: nil,
                usedPercent: nil,
                remainingPercent: nil,
                status: .unavailable,
                resetsAt: nil
            )
        }

        let clampedUtilization = clampToPercent(utilization)
        let usedPercent = Int(clampedUtilization.rounded())
        let remainingValue = clampToPercent(100 - clampedUtilization)
        let remainingPercent = Int(remainingValue.rounded())

        return ProjectedWindow(
            id: id,
            compactLabel: id.compactLabel,
            available: true,
            utilizationPercent: usedPercent,
            usedPercent: usedPercent,
            remainingPercent: remainingPercent,
            status: classifyStatus(remainingPercent: remainingPercent),
            resetsAt: usageWindow.resetsAt
        )
    }

    private func usageWindow(for id: UsageWindowID, in snapshot: UsageSnapshot) -> UsageWindow? {
        switch id {
        case .fiveHour:
            return snapshot.fiveHour
        case .sevenDay:
            return snapshot.sevenDay
        case .sevenDayCowork:
            return snapshot.sevenDayCowork
        case .sevenDaySonnet:
            return snapshot.sevenDaySonnet
        case .sevenDayOAuthApps:
            return snapshot.sevenDayOAuthApps
        case .sevenDayOpus:
            return snapshot.sevenDayOpus
        }
    }

    private func classifyStatus(remainingPercent: Int) -> WindowStatus {
        let remaining = Double(remainingPercent)

        if remaining < thresholds.critical {
            return .critical
        }
        if remaining < thresholds.warning {
            return .warning
        }
        return .normal
    }

    private func clampToPercent(_ value: Double) -> Double {
        min(100, max(0, value))
    }
}
