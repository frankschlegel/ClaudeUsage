import XCTest
import ClaudeUsage
@testable import ClaudeUsageCLI

final class CLIOptionsTests: XCTestCase {
    func testCommandParsingDefaults() throws {
        let parsed = try ClaudeUsageCommand.parseAsRoot([])
        let command = try XCTUnwrap(parsed as? ClaudeUsageCommand)

        XCTAssertEqual(command.format, .text)
        XCTAssertEqual(command.layout, .conjoined)
        XCTAssertFalse(command.noColor)
        XCTAssertEqual(command.warningThreshold, 20)
        XCTAssertEqual(command.criticalThreshold, 5)
        XCTAssertEqual(command.barWidth, 10)
        XCTAssertFalse(command.showReset)
        XCTAssertEqual(resolvedWindows(from: command.window), [.fiveHour, .sevenDay])
    }

    func testCommandParsingRepeatableWindows() throws {
        let parsed = try ClaudeUsageCommand.parseAsRoot([
            "--window", "five-hour",
            "--window", "seven-day-opus",
            "--window", "five-hour"
        ])
        let command = try XCTUnwrap(parsed as? ClaudeUsageCommand)

        XCTAssertEqual(resolvedWindows(from: command.window), [.fiveHour, .sevenDayOpus])
    }

    func testCommandParsingExplicitFormatAndLayout() throws {
        let parsed = try ClaudeUsageCommand.parseAsRoot([
            "--format", "bar",
            "--layout", "separate",
            "--no-color",
            "--show-reset"
        ])
        let command = try XCTUnwrap(parsed as? ClaudeUsageCommand)

        XCTAssertEqual(command.format, .bar)
        XCTAssertEqual(command.layout, .separate)
        XCTAssertTrue(command.noColor)
        XCTAssertTrue(command.showReset)
    }

    func testValidationRejectsOutOfRangeThresholds() {
        XCTAssertThrowsError(
            try validateCLIOptions(
                warningThreshold: 101,
                criticalThreshold: 5,
                barWidth: 10
            )
        )

        XCTAssertThrowsError(
            try validateCLIOptions(
                warningThreshold: 20,
                criticalThreshold: -1,
                barWidth: 10
            )
        )
    }

    func testValidationRejectsCriticalHigherThanWarning() {
        XCTAssertThrowsError(
            try validateCLIOptions(
                warningThreshold: 10,
                criticalThreshold: 11,
                barWidth: 10
            )
        )
    }

    func testValidationRejectsInvalidBarWidth() {
        XCTAssertThrowsError(
            try validateCLIOptions(
                warningThreshold: 20,
                criticalThreshold: 5,
                barWidth: 0
            )
        )
    }

    func testDescribeUsageErrorProvidesReadableDiagnostics() {
        XCTAssertEqual(
            describeUsageError(.requestFailed(source: "keychain:service", statusCode: 500)),
            "Usage request failed from token source 'keychain:service' with HTTP 500."
        )

        XCTAssertTrue(
            describeUsageError(
                .allCandidatesRejected(
                    attempts: [
                        TokenAttempt(source: "source-a", statusCode: 401),
                        TokenAttempt(source: "source-b", statusCode: 401)
                    ]
                )
            ).contains("source-a:401")
        )
    }
}
