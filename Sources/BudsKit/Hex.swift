import Foundation

public enum Hex {
    /// Hex digits after removing whitespace and common separators.
    public static func digits(_ text: String) -> String {
        text.filter { !$0.isWhitespace && $0 != ":" && $0 != "-" && $0 != "," }
    }

    /// Reject anything that isn't an ASCII hex digit or an allowed separator.
    public static func isValid(_ text: String) -> Bool {
        digits(text).allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    public static func isValidID(_ text: String) -> Bool {
        isValid(text) && (1...2).contains(digits(text).count)
    }

    public static func bytes(_ text: String) -> [UInt8] {
        let digits = Array(digits(text))
        guard isComplete(text) else { return [] }
        return stride(from: 0, to: digits.count, by: 2).compactMap {
            UInt8(String(digits[$0...$0 + 1]), radix: 16)
        }
    }

    /// True when the text is valid hex with complete bytes (an even digit count).
    public static func isComplete(_ text: String) -> Bool {
        isValid(text) && digits(text).count % 2 == 0
    }
}
