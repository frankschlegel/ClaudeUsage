import Foundation

/// ANSI color helpers used for terminal output.
enum ANSIColor {
    private static let reset = "\u{001B}[0m"
    private static let yellow = "\u{001B}[33m"
    private static let red = "\u{001B}[31m"

    static func wrap(_ text: String, status: WindowStatus, enabled: Bool) -> String {
        guard enabled else {
            return text
        }

        switch status {
        case .warning:
            return "\(yellow)\(text)\(reset)"
        case .critical:
            return "\(red)\(text)\(reset)"
        case .normal, .unavailable:
            return text
        }
    }
}
