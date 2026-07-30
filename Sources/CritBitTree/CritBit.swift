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
