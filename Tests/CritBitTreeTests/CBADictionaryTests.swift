//
//  CBADictionaryTests.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

import Foundation
import Testing
@testable import CritBitTree

@Test func cbadictionaryBasicOperations() async throws {
    var d = CBADictionary<String, Int>()
    #expect(d.isEmpty)
    #expect(d["apple"] == nil)
    d["apple"] = 1
    #expect(d["apple"] == 1)
    d["apple"] = 10
    #expect(d["apple"] == 10)
    #expect(d.count == 1)
    #expect(d.updateValue(2, forKey: "banana") == nil)
    #expect(d.updateValue(20, forKey: "banana") == 2)
    #expect(d.removeValue(forKey: "banana") == 20)
    #expect(d.removeValue(forKey: "banana") == nil)
    d["apple"] = nil
    #expect(d.isEmpty)
    #expect(d.entries.isEmpty && d.nodes.isEmpty)   // arrays reset
}

@Test func cbadictionarySubscriptDefault() async throws {
    var freq = CBADictionary<Substring, Int>()
    for word in "to be or not to be".split(separator: " ") {
        freq[word, default: 0] += 1
    }
    #expect(freq["be"] == 2)
    #expect(freq["to"] == 2)
    #expect(freq["or"] == 1)
    #expect(freq["x", default: 42] == 42)
    #expect(freq["x"] == nil)
}

@Test func cbadictionaryIteratesSortedByKey() async throws {
    let d: CBADictionary<String, Int> = ["banana": 2, "apple": 1, "cherry": 3, "app": 0]
    #expect(d.map(\.key) == ["app", "apple", "banana", "cherry"])
    #expect(Array(d.values) == [0, 1, 2, 3])
    #expect(d.first?.key == "app")
}

@Test func cbadictionaryMergeAndTransform() async throws {
    let d = CBADictionary(uniqueKeysWithValues: [("a", 1), ("b", 2), ("c", 3)])
    var m = d
    m.merge([("c", 30), ("d", 4)]) { old, new in old + new }
    #expect(m["c"] == 33 && m["d"] == 4)
    #expect(d.count == 3)

    let doubled = d.mapValues { $0 * 2 }
    #expect(Array(doubled.values) == [2, 4, 6])
    let evens = d.compactMapValues { $0 % 2 == 0 ? "\($0)" : nil }
    #expect(evens.count == 1 && evens["b"] == "2")
    #expect(d.filter { $0.value > 1 }.map(\.key) == ["b", "c"])

    // mapValues on a dictionary with tombstones keeps the shape
    var t = d
    t.removeValue(forKey: "b")
    let mapped = t.mapValues { $0 * 10 }
    #expect(mapped.map(\.key) == ["a", "c"])
    #expect(Array(mapped.values) == [10, 30])
}

@Test func cbadictionaryEquatableHashableValueSemantics() async throws {
    var a: CBADictionary<String, Int> = ["x": 1, "y": 2]
    let b: CBADictionary<String, Int> = ["y": 2, "x": 1]
    #expect(a == b)
    let copy = a
    a["z"] = 3
    a["x"] = nil
    #expect(copy == b)          // the copy is untouched
    #expect(a.map(\.key) == ["y", "z"])
    #expect(Set([copy, b]).count == 1)
}

@Test func cbadictionaryPrefix() async throws {
    let d: CBADictionary<String, Int> = [
        "app": 1, "apple": 2, "applesauce": 3, "banana": 4, "band": 5,
    ]
    let apps = d.prefix("app")
    #expect(apps.map(\.key) == ["app", "apple", "applesauce"])
    #expect(apps["apple"] == 2)
    #expect(d.prefix("") == d)
    #expect(d.prefix("z").isEmpty)
    var sub = d.prefix("app")
    sub["approve"] = 6
    #expect(d.count == 5 && d["approve"] == nil)
}

@Test func cbadictionaryCodableRoundtrip() async throws {
    let d: CBADictionary<String, Int> = ["a": 1, "b": 2, "c": 3]
    let data = try JSONEncoder().encode(d)
    let back = try JSONDecoder().decode(CBADictionary<String, Int>.self, from: data)
    #expect(back == d)
    // CBA and CBT share the same encoding
    let asCBT = try JSONDecoder().decode(CBTDictionary<String, Int>.self, from: data)
    #expect(asCBT.map(\.key) == d.map(\.key))
}

@Test func cbadictionaryInsertionOrder() async throws {
    var d = CBADictionary<String, Int>()
    d["banana"] = 1
    d["apple"] = 2
    d["cherry"] = 3
    #expect(d.insertionOrder().map(\.key) == ["banana", "apple", "cherry"])
    #expect(d.map(\.key) == ["apple", "banana", "cherry"])  // iteration stays sorted
    d["apple"] = 20                             // value update: keeps position
    #expect(d.insertionOrder().map(\.key) == ["banana", "apple", "cherry"])
    #expect(d.insertionOrder().map(\.value) == [1, 20, 3])
    d["banana"] = nil                           // tombstone is skipped
    #expect(d.insertionOrder().map(\.key) == ["apple", "cherry"])
    d["banana"] = 10                            // re-insert: moves to the end
    #expect(d.insertionOrder().map(\.key) == ["apple", "cherry", "banana"])
}

/// Randomized ops applied in lockstep to CBADictionary, CBTDictionary,
/// and Dictionary: all three must agree.  Fixed-seed LCG.
@Test func cbadictionaryMirrorsCBTDictionary() async throws {
    var state: UInt64 = 0xDEAD_10CC_8BAD_F00D
    func rand() -> UInt8 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return UInt8(truncatingIfNeeded: state >> 33)
    }
    var cba = CBADictionary<UInt8, Int>()
    var cbt = CBTDictionary<UInt8, Int>()
    var mirror = [UInt8: Int]()
    for i in 0..<2000 {
        let k = rand()
        switch rand() % 3 {
        case 0:
            cba[k] = i
            cbt[k] = i
            mirror[k] = i
        case 1:
            let r = mirror.updateValue(i, forKey: k)
            #expect(cba.updateValue(i, forKey: k) == r)
            #expect(cbt.updateValue(i, forKey: k) == r)
        default:
            let r = mirror.removeValue(forKey: k)
            #expect(cba.removeValue(forKey: k) == r)
            #expect(cbt.removeValue(forKey: k) == r)
        }
        #expect(cba.count == mirror.count)
    }
    for k in UInt8.min...UInt8.max {
        #expect(cba[k] == mirror[k])
    }
    #expect(cba.map(\.key) == cbt.map(\.key))
    #expect(Array(cba.values) == Array(cbt.values))
}
