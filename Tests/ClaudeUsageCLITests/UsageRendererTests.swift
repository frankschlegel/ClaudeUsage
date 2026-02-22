import Foundation
import XCTest
@testable import ClaudeUsageCLI

final class UsageRendererTests: XCTestCase {
    func testDefaultTextConjoinedOutput() throws {
        let renderer = UsageRenderer(
            format: .text,
            layout: .conjoined,
            showReset: false,
            useColor: true,
            barWidth: 10,
            thresholds: .default
        )

        let output = try renderer.render(windows: [
            projectedWindow(id: .fiveHour, remaining: 75, status: .normal),
            projectedWindow(id: .sevenDay, remaining: 89, status: .normal)
        ])

        XCTAssertEqual(output, "5h 75% | 7d 89%")
    }

    func testTextOutputShowsNAForUnavailableWindows() throws {
        let renderer = UsageRenderer(
            format: .text,
            layout: .conjoined,
            showReset: false,
            useColor: false,
            barWidth: 10,
            thresholds: .default
        )

        let output = try renderer.render(windows: [
            projectedWindow(id: .fiveHour, remaining: nil, status: .unavailable, available: false)
        ])

        XCTAssertEqual(output, "5h n/a")
    }

    func testPercentFormatConjoinedAndSeparate() throws {
        let conjoinedRenderer = UsageRenderer(
            format: .percent,
            layout: .conjoined,
            showReset: false,
            useColor: true,
            barWidth: 10,
            thresholds: .default
        )

        let separateRenderer = UsageRenderer(
            format: .percent,
            layout: .separate,
            showReset: false,
            useColor: true,
            barWidth: 10,
            thresholds: .default
        )

        let windows = [
            projectedWindow(id: .fiveHour, remaining: 75, status: .warning),
            projectedWindow(id: .sevenDay, remaining: 89, status: .normal)
        ]

        XCTAssertEqual(try conjoinedRenderer.render(windows: windows), "five-hour=75 seven-day=89")
        XCTAssertEqual(try separateRenderer.render(windows: windows), "five-hour=75\nseven-day=89")
    }

    func testUnicodeBarRendererQuantization() {
        XCTAssertEqual(UnicodeBarRenderer.bar(remainingPercent: 75, width: 10), "███████▌░░")
        XCTAssertEqual(UnicodeBarRenderer.bar(remainingPercent: 0, width: 5), "░░░░░")
        XCTAssertEqual(UnicodeBarRenderer.bar(remainingPercent: 100, width: 5), "█████")
    }

    func testBarFormatUsesUnicodeAndLayout() throws {
        let renderer = UsageRenderer(
            format: .bar,
            layout: .separate,
            showReset: false,
            useColor: false,
            barWidth: 10,
            thresholds: .default
        )

        let output = try renderer.render(windows: [
            projectedWindow(id: .fiveHour, remaining: 75, status: .normal),
            projectedWindow(id: .sevenDay, remaining: 89, status: .normal)
        ])

        XCTAssertEqual(output, "5h ███████▌░░ 75%\n7d ████████▉░ 89%")
    }

    func testColorAppliesToTextAndBarOnly() throws {
        let warningWindow = projectedWindow(id: .fiveHour, remaining: 19, status: .warning)
        let criticalWindow = projectedWindow(id: .sevenDay, remaining: 3, status: .critical)

        let textRenderer = UsageRenderer(
            format: .text,
            layout: .conjoined,
            showReset: false,
            useColor: true,
            barWidth: 10,
            thresholds: .default
        )

        let barRenderer = UsageRenderer(
            format: .bar,
            layout: .conjoined,
            showReset: false,
            useColor: true,
            barWidth: 10,
            thresholds: .default
        )

        let percentRenderer = UsageRenderer(
            format: .percent,
            layout: .conjoined,
            showReset: false,
            useColor: true,
            barWidth: 10,
            thresholds: .default
        )

        let textOutput = try textRenderer.render(windows: [warningWindow, criticalWindow])
        let barOutput = try barRenderer.render(windows: [warningWindow])
        let percentOutput = try percentRenderer.render(windows: [warningWindow])

        XCTAssertTrue(textOutput.contains("\u{001B}[33m"))
        XCTAssertTrue(textOutput.contains("\u{001B}[31m"))
        XCTAssertTrue(barOutput.contains("\u{001B}[33m"))
        XCTAssertFalse(percentOutput.contains("\u{001B}["))
    }

    func testNoColorDisablesEscapeSequences() throws {
        let renderer = UsageRenderer(
            format: .text,
            layout: .conjoined,
            showReset: false,
            useColor: false,
            barWidth: 10,
            thresholds: .default
        )

        let output = try renderer.render(windows: [
            projectedWindow(id: .fiveHour, remaining: 19, status: .warning)
        ])

        XCTAssertFalse(output.contains("\u{001B}["))
    }

    func testShowResetAffectsTextPercentAndBarFormats() throws {
        let resetDate = Date(timeIntervalSince1970: 1_739_747_600)
        let window = projectedWindow(id: .fiveHour, remaining: 75, status: .normal, resetsAt: resetDate)

        let text = try UsageRenderer(
            format: .text,
            layout: .conjoined,
            showReset: true,
            useColor: false,
            barWidth: 10,
            thresholds: .default
        ).render(windows: [window])

        let percent = try UsageRenderer(
            format: .percent,
            layout: .conjoined,
            showReset: true,
            useColor: false,
            barWidth: 10,
            thresholds: .default
        ).render(windows: [window])

        let bar = try UsageRenderer(
            format: .bar,
            layout: .conjoined,
            showReset: true,
            useColor: false,
            barWidth: 10,
            thresholds: .default
        ).render(windows: [window])

        XCTAssertTrue(text.contains("reset"))
        XCTAssertTrue(percent.contains("reset="))
        XCTAssertTrue(bar.contains("reset"))
    }

    func testJSONFormatOutputsDerivedSummary() throws {
        let resetDate = Date(timeIntervalSince1970: 1_739_747_600)
        let renderer = UsageRenderer(
            format: .json,
            layout: .conjoined,
            showReset: false,
            useColor: true,
            barWidth: 10,
            thresholds: DisplayThresholds(warning: 20, critical: 5)
        )

        let output = try renderer.render(windows: [
            projectedWindow(id: .fiveHour, remaining: 75, status: .normal, resetsAt: resetDate),
            projectedWindow(id: .sevenDayOpus, remaining: nil, status: .unavailable, available: false)
        ])

        XCTAssertFalse(output.contains("\u{001B}["))

        let payload = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any]
        )

        let windows = try XCTUnwrap(payload["windows"] as? [[String: Any]])
        XCTAssertEqual(windows.count, 2)

        XCTAssertEqual(windows[0]["id"] as? String, "five-hour")
        XCTAssertEqual(windows[0]["label"] as? String, "5h")
        XCTAssertEqual(windows[0]["available"] as? Bool, true)
        XCTAssertEqual(windows[0]["usedPercent"] as? Int, 25)
        XCTAssertEqual(windows[0]["remainingPercent"] as? Int, 75)
        XCTAssertEqual(windows[0]["status"] as? String, "normal")

        XCTAssertEqual(windows[1]["id"] as? String, "seven-day-opus")
        XCTAssertEqual(windows[1]["label"] as? String, "7d-op")
        XCTAssertEqual(windows[1]["available"] as? Bool, false)
        XCTAssertEqual(windows[1]["status"] as? String, "unavailable")
    }

    private func projectedWindow(
        id: UsageWindowID,
        remaining: Int?,
        status: WindowStatus,
        available: Bool = true,
        resetsAt: Date? = nil
    ) -> ProjectedWindow {
        let used = remaining.map { 100 - $0 }
        return ProjectedWindow(
            id: id,
            compactLabel: id.compactLabel,
            available: available,
            utilizationPercent: used,
            usedPercent: used,
            remainingPercent: remaining,
            status: status,
            resetsAt: resetsAt
        )
    }
}
