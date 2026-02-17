import Foundation

/// Renders projected usage windows into the selected output format.
struct UsageRenderer: Sendable {
    let format: OutputFormat
    let layout: OutputLayout
    let showReset: Bool
    let useColor: Bool
    let barWidth: Int
    let thresholds: DisplayThresholds

    func render(windows: [ProjectedWindow]) throws -> String {
        switch format {
        case .text:
            return renderText(windows)
        case .percent:
            return renderPercent(windows)
        case .bar:
            return renderBar(windows)
        case .json:
            return try renderJSON(windows)
        }
    }

    private func renderText(_ windows: [ProjectedWindow]) -> String {
        let tokens = windows.map { window in
            guard let remaining = window.remainingPercent else {
                return "\(window.compactLabel) n/a"
            }

            var token = "\(window.compactLabel) \(remaining)%"
            if showReset {
                token += resetSuffix(for: window)
            }

            return ANSIColor.wrap(token, status: window.status, enabled: useColor)
        }

        return join(tokens: tokens, conjoinedSeparator: " | ")
    }

    private func renderPercent(_ windows: [ProjectedWindow]) -> String {
        let tokens = windows.map { window in
            guard let remaining = window.remainingPercent else {
                return "\(window.id.rawValue)=n/a"
            }

            var token = "\(window.id.rawValue)=\(remaining)"
            if showReset {
                token += resetSuffix(for: window, prefix: "(reset=", suffix: ")")
            }
            return token
        }

        return join(tokens: tokens, conjoinedSeparator: " ")
    }

    private func renderBar(_ windows: [ProjectedWindow]) -> String {
        let tokens = windows.map { window in
            guard let remaining = window.remainingPercent else {
                return "\(window.compactLabel) n/a"
            }

            let bar = UnicodeBarRenderer.bar(remainingPercent: remaining, width: barWidth)
            var token = "\(window.compactLabel) \(bar) \(remaining)%"
            if showReset {
                token += resetSuffix(for: window)
            }

            return ANSIColor.wrap(token, status: window.status, enabled: useColor)
        }

        return join(tokens: tokens, conjoinedSeparator: " | ")
    }

    private func renderJSON(_ windows: [ProjectedWindow]) throws -> String {
        let payload = JSONSummary(
            thresholds: JSONThresholds(warning: thresholds.warning, critical: thresholds.critical),
            windows: windows.map { window in
                JSONWindow(
                    id: window.id.rawValue,
                    label: window.compactLabel,
                    available: window.available,
                    utilizationPercent: window.utilizationPercent,
                    usedPercent: window.usedPercent,
                    remainingPercent: window.remainingPercent,
                    status: window.status.rawValue,
                    resetsAt: window.resetsAt.map(Self.iso8601String(from:))
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(payload)

        guard let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    private func join(tokens: [String], conjoinedSeparator: String) -> String {
        switch layout {
        case .conjoined:
            return tokens.joined(separator: conjoinedSeparator)
        case .separate:
            return tokens.joined(separator: "\n")
        }
    }

    private func resetSuffix(for window: ProjectedWindow, prefix: String = " (reset ", suffix: String = ")") -> String {
        guard let resetsAt = window.resetsAt else {
            return ""
        }
        return "\(prefix)\(Self.iso8601String(from: resetsAt))\(suffix)"
    }

    private static func iso8601String(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}

private struct JSONSummary: Encodable {
    let thresholds: JSONThresholds
    let windows: [JSONWindow]
}

private struct JSONThresholds: Encodable {
    let warning: Double
    let critical: Double
}

private struct JSONWindow: Encodable {
    let id: String
    let label: String
    let available: Bool
    let utilizationPercent: Int?
    let usedPercent: Int?
    let remainingPercent: Int?
    let status: String
    let resetsAt: String?
}
