//
//  CritBitTests.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//
import Testing
@testable import CritBitTree

@Test func critbitInt() async throws {
    #expect(Int.critbitAt(0, 0) == nil)
    #expect(Int.critbitAt(42, 42) == nil)
    // bit 0 is the most significant bit (the sign bit for Int)
    #expect(Int.critbitAt(0, Int.min) == 0)
    #expect(Int.critbitAt(-1, 1) == 0)
    // bit 63 is the least significant bit
    #expect(Int.critbitAt(0, 1) == 63)
    #expect(Int.critbitAt(2, 3) == 63)
    // 1 ^ 2 == 0b11 -> first difference at bit 62
    #expect(Int.critbitAt(1, 2) == 62)
    // symmetric
    #expect(Int.critbitAt(1, 2) == Int.critbitAt(2, 1))
}

@Test func critbitString() async throws {
    #expect(String.critbitAt("", "") == nil)
    #expect(String.critbitAt("abc", "abc") == nil)
    // "a" == 0x61, "b" == 0x62 : xor == 0x03 -> bit 6 of byte 0
    #expect(String.critbitAt("a", "b") == 6)
    // "c" == 0x63, "d" == 0x64 : xor == 0x07 -> bit 5 of byte 2
    #expect(String.critbitAt("abc", "abd") == 2 * 8 + 5)
    // proper prefix: critical bit is in the longer string's first extra byte
    // "b" == 0x62 == 0b0110_0010 -> bit 1 of byte 1
    #expect(String.critbitAt("ab", "a") == 1 * 8 + 1)
    #expect(String.critbitAt("", "a") == 1)
    // multi-byte UTF-8 ("é" == 0xC3 0xA9) vs "e" (0x65): 0xC3 ^ 0x65 == 0xA6 -> bit 0
    #expect(String.critbitAt("é", "e") == 0)
    // symmetric
    #expect(String.critbitAt("ab", "a") == String.critbitAt("a", "ab"))
}

@Test func critbitFixedWidthIntegers() async throws {
    // widths other than 64 bits
    #expect(UInt8.critbitAt(0x80, 0) == 0)
    #expect(UInt8.critbitAt(0, 1) == 7)
    #expect(Int8.critbitAt(-1, 0) == 0)     // sign bit
    #expect(Int16.critbitAt(0, 1) == 15)
    #expect(UInt32.critbitAt(0, 1) == 31)
    #expect(UInt64.critbitAt(0, 1) == 63)
    #expect(UInt.critbitAt(3, 3) == nil)
}

@Test func critbitBitAccess() async throws {
    // "a" == 0x61 == 0b0110_0001
    #expect("a".critbit(at: 0) == false)
    #expect("a".critbit(at: 1) == true)
    #expect("a".critbit(at: 7) == true)
    #expect("a".critbit(at: 8) == false)    // past the end: zero padding
    #expect(UInt8(0x80).critbit(at: 0) == true)
    #expect(UInt8(1).critbit(at: 7) == true)
    #expect((-1).critbit(at: 0) == true)    // sign bit of Int
    // the two values must actually differ at their critical bit
    let (x, y) = ("apple", "app")
    let cb = String.critbitAt(x, y)!
    #expect(x.critbit(at: cb) != y.critbit(at: cb))
}

@Test func critbitSubstring() async throws {
    let l = "xabc".dropFirst(), r = "xabd".dropFirst()
    #expect(Substring.critbitAt(l, l) == nil)
    // a Substring must agree with the equivalent String
    #expect(Substring.critbitAt(l, r) == String.critbitAt("abc", "abd"))
    #expect(Substring.critbitAt("ab", "a") == String.critbitAt("ab", "a"))
}
