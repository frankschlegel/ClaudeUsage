import XCTest
@testable import ClaudeUsage

final class UsageDecodingTests: XCTestCase {
    func testUsagePayloadDecodesKnownAndUnknownFields() throws {
        let data = try FixtureLoader.data(named: "usage_success")
        let snapshot = try makeUsageJSONDecoder().decode(UsageSnapshot.self, from: data)

        XCTAssertEqual(snapshot.fiveHour?.utilization, 25.0)
        XCTAssertEqual(snapshot.sevenDay?.utilization, 11.0)
        XCTAssertEqual(snapshot.extraUsage?.isEnabled, false)
        XCTAssertNil(snapshot.extraUsage?.utilization)
        XCTAssertEqual(snapshot.unknownFields["iguana_necktie"], .null)
        XCTAssertNotNil(snapshot.fiveHour?.resetsAt)
        XCTAssertNotNil(snapshot.sevenDay?.resetsAt)
    }

    func testFractionalISO8601DatesDecode() throws {
        let data = try FixtureLoader.data(named: "usage_success")
        let snapshot = try makeUsageJSONDecoder().decode(UsageSnapshot.self, from: data)

        let expected = try XCTUnwrap(parseUsageDate("2026-02-17T00:00:00.481692+00:00"))
        let actual = try XCTUnwrap(snapshot.fiveHour?.resetsAt)

        XCTAssertLessThan(abs(actual.timeIntervalSince(expected)), 0.000_001)
    }

    func testIntegerUtilizationDecodesIntoDouble() throws {
        let data = try FixtureLoader.data(named: "usage_success")
        let snapshot = try makeUsageJSONDecoder().decode(UsageSnapshot.self, from: data)

        let utilization = try XCTUnwrap(snapshot.fiveHour?.utilization)
        XCTAssertEqual(utilization, 25.0)
    }
}
