import Foundation

/// Renders fixed-width Unicode bars using an 8-step fractional block ramp.
enum UnicodeBarRenderer {
    private static let fullBlock = "█"
    private static let emptyBlock = "░"
    private static let partialBlocks = ["", "▏", "▎", "▍", "▌", "▋", "▊", "▉"]

    static func bar(remainingPercent: Int, width: Int) -> String {
        let clampedPercent = min(100, max(0, remainingPercent))
        let totalUnits = width * 8

        // Quantize into eighth-block units so bars remain deterministic for tests.
        let filledUnits = Int((Double(clampedPercent) / 100.0 * Double(totalUnits)).rounded())

        let fullCount = filledUnits / 8
        let partialIndex = filledUnits % 8
        let hasPartial = partialIndex > 0
        let emptyCount = max(0, width - fullCount - (hasPartial ? 1 : 0))

        return String(repeating: fullBlock, count: fullCount)
            + (hasPartial ? partialBlocks[partialIndex] : "")
            + String(repeating: emptyBlock, count: emptyCount)
    }
}
