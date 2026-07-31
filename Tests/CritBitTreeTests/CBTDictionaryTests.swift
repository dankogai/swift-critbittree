//
//  CBTDictionaryTests.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

import Foundation
import Testing
@testable import CritBitTree

@Test func cbtdictionaryBasicOperations() async throws {
    var d = CBTDictionary<String, Int>()
    #expect(d.isEmpty)
    #expect(d.count == 0)
    #expect(d["apple"] == nil)
    d["apple"] = 1
    #expect(d["apple"] == 1)
    d["apple"] = 10                                     // overwrite
    #expect(d["apple"] == 10)
    #expect(d.count == 1)
    #expect(d.updateValue(2, forKey: "banana") == nil)  // absent: inserted
    #expect(d.updateValue(20, forKey: "banana") == 2)   // present: old value back
    #expect(d.count == 2)
    #expect(d.removeValue(forKey: "banana") == 20)
    #expect(d.removeValue(forKey: "banana") == nil)
    d["apple"] = nil                                    // subscript removal
    #expect(d.isEmpty)
    d.removeAll()
    #expect(d.isEmpty)
}

@Test func cbtdictionarySubscriptDefault() async throws {
    var freq = CBTDictionary<String, Int>()
    for word in ["b", "a", "n", "a", "n", "a"] {
        freq[word, default: 0] += 1
    }
    #expect(freq["a"] == 3)
    #expect(freq["b"] == 1)
    #expect(freq["n"] == 2)
    #expect(freq["x", default: 42] == 42)
    #expect(freq["x"] == nil)   // reading with a default does not insert
}

@Test func cbtdictionaryIteratesSortedByKey() async throws {
    let d: CBTDictionary<String, Int> = ["banana": 2, "apple": 1, "cherry": 3, "app": 0]
    #expect(d.map(\.key) == ["app", "apple", "banana", "cherry"])
    #expect(Array(d.keys) == ["app", "apple", "banana", "cherry"])
    #expect(Array(d.values) == [0, 1, 2, 3])
    #expect(d.first?.key == "app")
}

@Test func cbtdictionaryInitializersAndMerge() async throws {
    let pairs = [("a", 1), ("b", 2), ("c", 3)]
    let d = CBTDictionary(uniqueKeysWithValues: pairs)
    #expect(d.count == 3)
    #expect(d["b"] == 2)

    let dup = CBTDictionary([("a", 1), ("b", 2), ("a", 3)]) { first, _ in first }
    #expect(dup["a"] == 1)
    let dup2 = CBTDictionary([("a", 1), ("b", 2), ("a", 3)]) { $1 }
    #expect(dup2["a"] == 3)

    var m = d
    m.merge([("c", 30), ("d", 4)]) { old, new in old + new }
    #expect(m["c"] == 33)
    #expect(m["d"] == 4)
    let merged = d.merging(["d": 4] as CBTDictionary<String, Int>) { old, _ in old }
    #expect(merged.count == 4)
    #expect(d.count == 3)       // merging leaves the original untouched
}

@Test func cbtdictionaryTransformations() async throws {
    let d: CBTDictionary<String, Int> = ["a": 1, "b": 2, "c": 3]
    let doubled = d.mapValues { $0 * 2 }
    #expect(Array(doubled.values) == [2, 4, 6])
    #expect(doubled.count == 3)
    let evens = d.compactMapValues { $0 % 2 == 0 ? "\($0)" : nil }
    #expect(evens.count == 1)
    #expect(evens["b"] == "2")
    let filtered = d.filter { $0.value > 1 }
    #expect(filtered.map(\.key) == ["b", "c"])
}

@Test func cbtdictionaryEquatableHashable() async throws {
    var a: CBTDictionary<String, Int> = ["x": 1, "y": 2]
    let b: CBTDictionary<String, Int> = ["y": 2, "x": 1]
    #expect(a == b)
    a["x"] = 99
    #expect(a != b)
    a["x"] = 1
    #expect(a == b)
    #expect(Set([a, b]).count == 1)
}

@Test func cbtdictionaryValueSemantics() async throws {
    var a: CBTDictionary<String, Int> = ["a": 1, "b": 2]
    let b = a
    a["c"] = 3
    a["a"] = nil
    #expect(a.map(\.key) == ["b", "c"])
    #expect(b.map(\.key) == ["a", "b"])
    #expect(b["a"] == 1)
}

@Test func cbtdictionaryDescription() async throws {
    #expect(CBTDictionary<String, Int>().description == "[:]")
    let d: CBTDictionary<String, Int> = ["b": 2, "a": 1]
    #expect(d.description == "[\"a\": 1, \"b\": 2]")
}

@Test func cbtdictionaryCodableRoundtrip() async throws {
    let d: CBTDictionary<String, Int> = ["a": 1, "b": 2, "c": 3]
    let data = try JSONEncoder().encode(d)
    let back = try JSONDecoder().decode(CBTDictionary<String, Int>.self, from: data)
    #expect(back == d)
}

@Test func cbtdictionaryPrefix() async throws {
    let d: CBTDictionary<String, Int> = [
        "app": 1, "apple": 2, "applesauce": 3, "banana": 4, "band": 5,
    ]
    let apps = d.prefix("app")
    #expect(apps.map(\.key) == ["app", "apple", "applesauce"])
    #expect(apps["apple"] == 2)
    #expect(apps.count == 3)
    #expect(d.prefix("") == d)
    #expect(d.prefix("banana").map(\.value) == [4])
    #expect(d.prefix("z").isEmpty)
    #expect(d.prefix("bananana").isEmpty)
    #expect(CBTDictionary<String, Int>().prefix("a").isEmpty)

    // the result shares the subtree but is an independent value
    var sub = d.prefix("app")
    sub["approve"] = 6
    sub["app"] = nil
    #expect(d.count == 5)
    #expect(d["app"] == 1 && d["approve"] == nil)
}

/// Randomized ops on CBTDictionary<UInt8, Int> mirrored against
/// Dictionary<UInt8, Int>, with a fixed-seed LCG for determinism.
@Test func cbtdictionaryMirrorsDictionary() async throws {
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15
    func rand() -> UInt8 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return UInt8(truncatingIfNeeded: state >> 33)
    }
    var cbt = CBTDictionary<UInt8, Int>()
    var mirror = [UInt8: Int]()
    for i in 0..<2000 {
        let k = rand()
        switch rand() % 3 {
        case 0:
            cbt[k] = i
            mirror[k] = i
        case 1:
            #expect(cbt.updateValue(i, forKey: k) == mirror.updateValue(i, forKey: k))
        default:
            #expect(cbt.removeValue(forKey: k) == mirror.removeValue(forKey: k))
        }
        #expect(cbt.count == mirror.count)
    }
    for k in UInt8.min...UInt8.max {
        #expect(cbt[k] == mirror[k])
    }
    let sortedMirror = mirror.sorted { $0.key < $1.key }
    #expect(cbt.map(\.key) == sortedMirror.map(\.key))
    #expect(Array(cbt.values) == sortedMirror.map(\.value))
}
