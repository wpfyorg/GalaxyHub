import Testing
@testable import BudsKit

@Suite struct HexTests {
    @Test func digitsStripsWhitespaceAndSeparators() {
        #expect(Hex.digits("de ad:be-ef,01\t02\n") == "deadbeef0102")
        #expect(Hex.digits("") == "")
        #expect(Hex.digits(" : - , ") == "")
    }

    @Test func digitsKeepsCaseAndInvalidCharacters() {
        #expect(Hex.digits("AbCd") == "AbCd")
        #expect(Hex.digits("0x1F") == "0x1F")
    }

    @Test func isValidAcceptsHexWithSeparators() {
        #expect(Hex.isValid("00 ff"))
        #expect(Hex.isValid("AA:bb-Cc,dd"))
        #expect(Hex.isValid("abc")) // odd length is still valid hex
    }

    @Test func isValidRejectsNonHex() {
        #expect(!Hex.isValid("0x12"))
        #expect(!Hex.isValid("zz"))
        #expect(!Hex.isValid("12 g4"))
        #expect(!Hex.isValid("12.34"))
    }

    @Test func isValidRejectsNonASCIIDigits() {
        #expect(!Hex.isValid("１２")) // fullwidth digits are hex digits to Character but not ASCII
    }

    @Test func emptyInputIsValidAndComplete() {
        #expect(Hex.isValid(""))
        #expect(Hex.isComplete(""))
        #expect(Hex.isComplete("   "))
        #expect(Hex.bytes("").isEmpty)
    }

    @Test func isValidIDAllowsOneOrTwoDigits() {
        #expect(Hex.isValidID("a"))
        #expect(Hex.isValidID("A"))
        #expect(Hex.isValidID("61"))
        #expect(Hex.isValidID(" 6 1 "))
        #expect(Hex.isValidID("6:1"))
    }

    @Test func isValidIDRejectsEmptyLongOrInvalid() {
        #expect(!Hex.isValidID(""))
        #expect(!Hex.isValidID("  "))
        #expect(!Hex.isValidID("123"))
        #expect(!Hex.isValidID("0x1"))
        #expect(!Hex.isValidID("g1"))
        #expect(!Hex.isValidID("z"))
    }

    @Test func isCompleteRequiresEvenDigitCount() {
        #expect(Hex.isComplete("00"))
        #expect(Hex.isComplete("01 02 03 04"))
        #expect(Hex.isComplete("0102:0304"))
        #expect(!Hex.isComplete("0"))
        #expect(!Hex.isComplete("01 02 3"))
        #expect(!Hex.isComplete("zz"))
    }

    @Test func bytesParsesPairs() {
        #expect(Hex.bytes("01 02 ff") == [1, 2, 255])
        #expect(Hex.bytes("0102ff") == [1, 2, 255])
        #expect(Hex.bytes("DE:AD-be,EF") == [0xDE, 0xAD, 0xBE, 0xEF])
        #expect(Hex.bytes("  0a\n0B ") == [0x0A, 0x0B])
    }

    @Test func bytesRegroupsAcrossSpaces() {
        // Whitespace is dropped before pairing, so "1 2 3 4" is 0x12 0x34.
        #expect(Hex.bytes("1 2 3 4") == [0x12, 0x34])
    }

    @Test func bytesReturnsEmptyForOddLength() {
        #expect(Hex.bytes("123").isEmpty)
        #expect(Hex.bytes("a").isEmpty)
    }

    @Test func bytesReturnsEmptyForInvalidCharacters() {
        #expect(Hex.bytes("0x12").isEmpty)
        #expect(Hex.bytes("12 zz").isEmpty)
        #expect(Hex.bytes("0x").isEmpty)
    }
}
