import Foundation
import ArgumentParser
import ClaudeUsage

/// CLI entry point for fetching and printing Claude usage information.
@main
struct ClaudeUsageCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "claude-usage",
        abstract: "Fetch Claude usage and render status-line friendly output."
    )

    @Option(
        name: .long,
        help: ArgumentHelp("Output format.", valueName: "text|percent|bar|json")
    )
    var format: OutputFormat = .text

    @Option(
        name: .long,
        help: ArgumentHelp(
            "Usage window to include. Repeat the flag to select multiple windows.",
            valueName: "five-hour|seven-day|seven-day-cowork|seven-day-sonnet|seven-day-oauth-apps|seven-day-opus"
        )
    )
    var window: [UsageWindowID] = []

    @Option(
        name: .long,
        help: ArgumentHelp("Layout for multi-window text outputs.", valueName: "conjoined|separate")
    )
    var layout: OutputLayout = .conjoined

    @Flag(name: .long, help: "Disable ANSI color output for text and bar formats.")
    var noColor = false

    @Option(name: .long, help: "Remaining-percent warning threshold.")
    var warningThreshold: Double = DisplayThresholds.default.warning

    @Option(name: .long, help: "Remaining-percent critical threshold.")
    var criticalThreshold: Double = DisplayThresholds.default.critical

    @Option(name: .long, help: "Bar width in characters when --format bar is used.")
    var barWidth: Int = 10

    @Flag(name: .long, help: "Show reset timestamps in text, percent, and bar formats.")
    var showReset = false

    mutating func run() async throws {
        try validateCLIOptions(
            warningThreshold: warningThreshold,
            criticalThreshold: criticalThreshold,
            barWidth: barWidth
        )

        let thresholds = DisplayThresholds(warning: warningThreshold, critical: criticalThreshold)
        let selectedWindows = resolvedWindows(from: window)

        let snapshot: UsageSnapshot
        do {
            snapshot = try await ClaudeUsageClient().fetchUsage()
        } catch let usageError as ClaudeUsageError {
            throw CLIExecutionError(message: describeUsageError(usageError))
        } catch {
            throw CLIExecutionError(message: "Unexpected error: \(error.localizedDescription)")
        }

        let projected = UsageProjector(thresholds: thresholds).project(snapshot: snapshot, windows: selectedWindows)
        let renderer = UsageRenderer(
            format: format,
            layout: layout,
            showReset: showReset,
            useColor: !noColor,
            barWidth: barWidth,
            thresholds: thresholds
        )

        let output = try renderer.render(windows: projected)
        print(output)
    }
}

/// Error type used to surface clean user-facing CLI failures.
struct CLIExecutionError: Error, CustomStringConvertible {
    let message: String

    var description: String {
        message
    }
}

/// Maps library errors to concise CLI diagnostics.
func describeUsageError(_ error: ClaudeUsageError) -> String {
    switch error {
    case .noTokenCandidates:
        return "No OAuth token candidates were found in environment, config files, or keychain."
    case .invalidHTTPResponse:
        return "Usage endpoint returned an invalid HTTP response."
    case .requestFailed(let source, let statusCode):
        return "Usage request failed from token source '\(source)' with HTTP \(statusCode)."
    case .allCandidatesRejected(let attempts):
        if attempts.isEmpty {
            return "All discovered token candidates were rejected by the usage endpoint."
        }

        let summary = attempts
            .map { "\($0.source):\($0.statusCode)" }
            .joined(separator: ", ")
        return "All discovered token candidates were rejected: \(summary)."
    case .networkFailure:
        return "Network failure while calling the usage endpoint."
    case .decodeFailure:
        return "Failed to decode usage payload from the server response."
    }
}
