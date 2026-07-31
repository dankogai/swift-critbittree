//
//  CritBit.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

public protocol CritBitAvailable : Equatable {
    /// Returns the position of the critical bit — the first bit at which
    /// `lhs` and `rhs` differ, counting from the most significant bit
    /// (position 0) — or `nil` if the two values are equal.
    static func critbitAt(_ lhs:Self, _ rhs:Self)->Int?
    /// Returns `true` if the bit at `position` is set, using the same
    /// MSB-first numbering as `critbitAt`.  Positions beyond the value's
    /// width read as `false` (zero padding).
    func critbit(at position: Int) -> Bool
    /// The number of bits in the value's representation — the width
    /// beyond which `critbit(at:)` reads as zero padding.
    var critbitWidth: Int { get }
}

extension CritBitAvailable where Self: StringProtocol {
    /// Compares the UTF-8 byte sequences of the two strings.
    /// The critical bit of byte `i`, bit `b` (MSB-first) is `i * 8 + b`.
    /// When one string is a proper prefix of the other, the shorter string
    /// is treated as if padded with zero bytes, so the critical bit is the
    /// highest set bit of the longer string's first extra byte — the same
    /// convention as djb's NUL-terminated C strings.  (Consequently keys
    /// containing U+0000 are not distinguishable from their truncations.)
    public static func critbitAt(_ lhs: Self, _ rhs: Self) -> Int? {
        let l = lhs.utf8, r = rhs.utf8
        for (i, (lb, rb)) in zip(l, r).enumerated() {
            let diff = lb ^ rb
            if diff != 0 { return i * 8 + diff.leadingZeroBitCount }
        }
        let (lc, rc) = (l.count, r.count)
        if lc == rc { return nil }
        let (longer, n) = lc > rc ? (l, rc) : (r, lc)
        return n * 8 + longer.dropFirst(n).first!.leadingZeroBitCount
    }
    /// Bit `position & 7` (MSB-first) of UTF-8 byte `position >> 3`;
    /// `false` past the end of the string.
    public func critbit(at position: Int) -> Bool {
        guard let byte = utf8.dropFirst(position >> 3).first else { return false }
        return byte & (0x80 >> UInt8(position & 7)) != 0
    }
    public var critbitWidth: Int { utf8.count * 8 }
}

extension String    : CritBitAvailable {}
extension Substring : CritBitAvailable {}

extension CritBitAvailable where Self: FixedWidthInteger {
    /// The critical bit is the first differing bit of the two's-complement
    /// representations, MSB-first — for signed types bit 0 is the sign bit.
    /// (`FixedWidthInteger` rather than `BinaryInteger`: an MSB-relative
    /// position is only well-defined when the type has a fixed bit width.)
    public static func critbitAt(_ lhs: Self, _ rhs: Self) -> Int? {
        let diff = lhs ^ rhs
        return diff == 0 ? nil : diff.leadingZeroBitCount
    }
    public func critbit(at position: Int) -> Bool {
        // guard against Swift's "smart shift": an out-of-range position
        // would otherwise turn the right shift into a left shift
        guard position < Self.bitWidth else { return false }
        return (self >> (Self.bitWidth - 1 - position)) & 1 != 0
    }
    public var critbitWidth: Int { Self.bitWidth }
}

/// An array of `CritBitAvailable` elements is itself `CritBitAvailable`
/// (recursively — `[[Int]]` works too).
///
/// The array's bit string is a 64-bit element count followed by each
/// element's bits and an 8-bit zero separator (djb's NUL separator,
/// generalized).  The count prefix keeps the encoding injective where
/// plain concatenation would be ambiguous: `[1, 2]` vs `[1, 2, 0]` and
/// `["a"]` vs `["a", ""]` differ in the count field, and
/// `["ab", "c"]` vs `["a", "bc"]` differ across the separator.
///
/// Consequently arrays order *shortlex*: all shorter arrays precede all
/// longer ones, and same-length arrays order bit-lexicographically by
/// their elements.  Elements whose own representations contain zero
/// bytes (strings with embedded `U+0000`) inherit the string caveat.
extension Array: CritBitAvailable where Element: CritBitAvailable {
    public static func critbitAt(_ lhs: Self, _ rhs: Self) -> Int? {
        if let cb = UInt64.critbitAt(UInt64(lhs.count), UInt64(rhs.count)) {
            return cb
        }
        var offset = 64
        for (l, r) in zip(lhs, rhs) {
            // a difference past the shorter element's end falls in the
            // zero separator, which zero padding models exactly, so the
            // element-level critbit is also the array-level one
            if let cb = Element.critbitAt(l, r) { return offset + cb }
            offset += l.critbitWidth + 8
        }
        return nil  // equal counts, equal elements
    }
    public func critbit(at position: Int) -> Bool {
        guard position >= 64 else { return UInt64(count).critbit(at: position) }
        var p = position - 64
        for element in self {
            let width = element.critbitWidth
            if p < width { return element.critbit(at: p) }
            p -= width + 8
            if p < 0 { return false }   // inside the separator
        }
        return false                    // past the end: zero padding
    }
    public var critbitWidth: Int {
        reduce(64) { $0 + $1.critbitWidth + 8 }
    }
}

extension Int    : CritBitAvailable {}
extension Int8   : CritBitAvailable {}
extension Int16  : CritBitAvailable {}
extension Int32  : CritBitAvailable {}
extension Int64  : CritBitAvailable {}
extension UInt   : CritBitAvailable {}
extension UInt8  : CritBitAvailable {}
extension UInt16 : CritBitAvailable {}
extension UInt32 : CritBitAvailable {}
extension UInt64 : CritBitAvailable {}
