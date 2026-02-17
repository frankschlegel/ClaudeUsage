import XCTest
import ClaudeUsage
@testable import ClaudeUsageCLI

final class UsageProjectionTests: XCTestCase {
    func testProjectionComputesRemainingAndStatus() {
        let reset = Date(timeIntervalSince1970: 1_739_747_600)
        let snapshot = UsageSnapshot(
            fiveHour: UsageWindow(utilization: 25, resetsAt: reset),
            sevenDayCowork: nil,
            sevenDay: UsageWindow(utilization: 11, resetsAt: nil),
            extraUsage: nil,
            sevenDaySonnet: nil,
            sevenDayOAuthApps: nil,
            sevenDayOpus: nil
        )

        let projected = UsageProjector(thresholds: .default).project(
            snapshot: snapshot,
            windows: [.fiveHour, .sevenDay, .sevenDayOpus]
        )

        XCTAssertEqual(projected.count, 3)

        XCTAssertEqual(projected[0].id, .fiveHour)
        XCTAssertTrue(projected[0].available)
        XCTAssertEqual(projected[0].usedPercent, 25)
        XCTAssertEqual(projected[0].remainingPercent, 75)
        XCTAssertEqual(projected[0].status, .normal)
        XCTAssertEqual(projected[0].resetsAt, reset)

        XCTAssertEqual(projected[1].id, .sevenDay)
        XCTAssertTrue(projected[1].available)
        XCTAssertEqual(projected[1].usedPercent, 11)
        XCTAssertEqual(projected[1].remainingPercent, 89)
        XCTAssertEqual(projected[1].status, .normal)

        XCTAssertEqual(projected[2].id, .sevenDayOpus)
        XCTAssertFalse(projected[2].available)
        XCTAssertNil(projected[2].remainingPercent)
        XCTAssertEqual(projected[2].status, .unavailable)
    }

    func testThresholdClassificationUsesStrictLessThan() {
        let snapshot = UsageSnapshot(
            fiveHour: UsageWindow(utilization: 80, resetsAt: nil),
            sevenDayCowork: nil,
            sevenDay: UsageWindow(utilization: 81, resetsAt: nil),
            extraUsage: nil,
            sevenDaySonnet: UsageWindow(utilization: 96, resetsAt: nil),
            sevenDayOAuthApps: nil,
            sevenDayOpus: nil
        )

        let projected = UsageProjector(
            thresholds: DisplayThresholds(warning: 20, critical: 5)
        ).project(
            snapshot: snapshot,
            windows: [.fiveHour, .sevenDay, .sevenDaySonnet]
        )

        XCTAssertEqual(projected[0].remainingPercent, 20)
        XCTAssertEqual(projected[0].status, .normal)

        XCTAssertEqual(projected[1].remainingPercent, 19)
        XCTAssertEqual(projected[1].status, .warning)

        XCTAssertEqual(projected[2].remainingPercent, 4)
        XCTAssertEqual(projected[2].status, .critical)
    }

    func testProjectionClampsOutOfRangeUtilization() {
        let snapshot = UsageSnapshot(
            fiveHour: UsageWindow(utilization: -5, resetsAt: nil),
            sevenDayCowork: nil,
            sevenDay: UsageWindow(utilization: 120, resetsAt: nil),
            extraUsage: nil,
            sevenDaySonnet: nil,
            sevenDayOAuthApps: nil,
            sevenDayOpus: nil
        )

        let projected = UsageProjector(thresholds: .default).project(
            snapshot: snapshot,
            windows: [.fiveHour, .sevenDay]
        )

        XCTAssertEqual(projected[0].usedPercent, 0)
        XCTAssertEqual(projected[0].remainingPercent, 100)

        XCTAssertEqual(projected[1].usedPercent, 100)
        XCTAssertEqual(projected[1].remainingPercent, 0)
    }
}
