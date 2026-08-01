//
//  CBASetTests.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

import Testing
@testable import CritBitTree

@Test func cbasetBasicOperations() async throws {
    var s = CBASet<String>()
    #expect(s.isEmpty)
    #expect(!s.contains("apple"))
    #expect(s.insert("apple") == (true, "apple"))
    #expect(s.insert("apple") == (false, "apple"))
    s.insert("banana")
    s.insert("cherry")
    #expect(s.count == 3)
    #expect(s.contains("banana"))
    #expect(s.remove("banana") == "banana")
    #expect(s.remove("banana") == nil)
    #expect(!s.contains("banana"))
    #expect(s.count == 2)
    #expect(s.update(with: "date") == nil)
    #expect(s.update(with: "date") == "date")
    #expect(s.count == 3)
}

@Test func cbasetIteratesSorted() async throws {
    let words = ["banana", "apple", "cherry", "app", "applesauce", "fig", "date"]
    let s = CBASet(words)
    #expect(Array(s) == words.sorted())
    #expect(s.first == "app")
    let t = CBASet([3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5])
    #expect(t.count == 7)
    #expect(Array(t) == [1, 2, 3, 4, 5, 6, 9])
}

@Test func cbasetAlgebra() async throws {
    let odds: CBASet<Int> = [1, 3, 5, 7, 9]
    let primes: CBASet<Int> = [2, 3, 5, 7]
    #expect(Array(odds.union(primes)) == [1, 2, 3, 5, 7, 9])
    #expect(Array(odds.intersection(primes)) == [3, 5, 7])
    #expect(Array(odds.symmetricDifference(primes)) == [1, 2, 9])
    #expect(Array(odds.subtracting(primes)) == [1, 9])
    #expect(CBASet([3, 5]).isSubset(of: odds))
    #expect(odds.isDisjoint(with: [2, 4]))
}

@Test func cbasetTombstones() async throws {
    // removal tombstones, re-insertion appends; behavior must be unaffected
    var s = CBASet<String>()
    for round in 0..<3 {
        for w in ["a", "b", "c", "d"] { s.insert(w) }
        #expect(s.count == 4, "round \(round)")
        #expect(Array(s) == ["a", "b", "c", "d"])
        for w in ["b", "d"] { s.remove(w) }
        #expect(Array(s) == ["a", "c"])
        s.insert("b")
        #expect(Array(s) == ["a", "b", "c"])
        for w in ["a", "b", "c"] { s.remove(w) }
        #expect(s.isEmpty)
        // removing the last member resets the arrays
        #expect(s.elements.isEmpty && s.nodes.isEmpty)
    }
}

@Test func cbasetValueSemantics() async throws {
    var a: CBASet<Int> = [1, 2, 3]
    let b = a
    a.insert(4)
    a.remove(1)
    #expect(Array(a) == [2, 3, 4])
    #expect(Array(b) == [1, 2, 3])
}

@Test func cbasetEquatableHashable() async throws {
    var a: CBASet<String> = ["x", "y", "z"]
    let b: CBASet<String> = ["z", "y", "x"]
    #expect(a == b)     // insertion order and tombstones do not matter
    a.remove("y")
    #expect(a != b)
    a.insert("y")
    #expect(a == b)     // even though a's arrays now differ from b's
    #expect(Set([a, b]).count == 1)
}

@Test func cbasetPrefix() async throws {
    let s: CBASet<String> = [
        "app", "apple", "applesauce", "apply", "banana", "band", "bandana",
    ]
    #expect(Array(s.prefix("app")) == ["app", "apple", "applesauce", "apply"])
    #expect(s.prefix("banana") == ["banana"])
    #expect(s.prefix("") == s)
    #expect(s.prefix("z").isEmpty)
    #expect(s.prefix("bananana").isEmpty)
    #expect(s.prefix("ap").prefix("appl").count == 3)
    #expect(CBASet<String>().prefix("a").isEmpty)
    // the copy is independent
    var sub = s.prefix("app")
    sub.insert("approve")
    sub.remove("app")
    #expect(s.count == 7)
    #expect(s.contains("app") && !s.contains("approve"))
}

@Test func cbasetInsertionOrder() async throws {
    var s = CBASet<String>()
    for w in ["banana", "apple", "cherry"] { s.insert(w) }
    #expect(Array(s.insertionOrder()) == ["banana", "apple", "cherry"])
    #expect(Array(s) == ["apple", "banana", "cherry"])  // iteration stays sorted
    s.insert("banana")                          // already present: no change
    #expect(Array(s.insertionOrder()) == ["banana", "apple", "cherry"])
    s.update(with: "apple")                     // in-place: keeps position
    #expect(Array(s.insertionOrder()) == ["banana", "apple", "cherry"])
    s.remove("banana")                          // tombstone is skipped
    #expect(Array(s.insertionOrder()) == ["apple", "cherry"])
    s.insert("banana")                          // re-insert: moves to the end
    #expect(Array(s.insertionOrder()) == ["apple", "cherry", "banana"])
    for w in s { s.remove(w) }                  // drained: storage resets
    #expect(Array(s.insertionOrder()).isEmpty)
    s.insert("date")
    #expect(Array(s.insertionOrder()) == ["date"])
}

@Test func cbasetAdaptiveWidths() async throws {
    // pointers widen with size while short keys keep 8-bit critbits
    var s = CBASet<Int>()
    #expect(s.nodes.critbitBytes == 1 && s.nodes.pointerBytes == 1)
    for i in 0..<100 { s.insert(i) }
    #expect(s.nodes.pointerBytes == 1)          // ≤127 fits Int8
    for i in 100..<1000 { s.insert(i) }
    #expect(s.nodes.pointerBytes == 2)          // Int8 → Int16
    #expect(s.nodes.critbitBytes == 1)          // Int critbits < 64 forever
    #expect(s.count == 1000 && s.contains(0) && s.contains(999))
    #expect(Array(s) == Array(0..<1000))

    // long keys widen critbits while few entries keep 8-bit pointers
    var t = CBASet<String>()
    let long = String(repeating: "x", count: 32)
    t.insert(long + "a")
    t.insert(long + "b")                        // critbit at byte 32: bit ≥ 256
    #expect(t.nodes.critbitBytes == 2)          // Int8 → Int16, independently
    #expect(t.nodes.pointerBytes == 1)          // 2 elements still fit Int8
    #expect(t.contains(long + "a") && t.count == 2)

    // once upgraded, widths persist (no downgrade), even across drain
    for e in Array(s) { s.remove(e) }
    #expect(s.isEmpty)
    #expect(s.nodes.pointerBytes == 2)
    s.insert(42)
    #expect(s.contains(42))
}

@Test func cbasetPresetCapacity() async throws {
    var s = CBASet<Int>()
    s.capacity = 1000
    #expect(s.capacity >= 1000)
    #expect(s.nodes.pointerBytes == 2)          // preset for 1000 entries
    #expect(s.nodes.critbitBytes == 1)          // critbits untouched
    s.capacity = 10                             // never shrinks
    #expect(s.nodes.pointerBytes == 2 && s.capacity >= 1000)
    s.maxCritbit = 300                          // keys up to ~37 bytes
    #expect(s.nodes.critbitBytes == 2)
    #expect(s.maxCritbit == Int(Int16.max))
    for i in 0..<1000 { s.insert(i) }
    #expect(s.count == 1000 && Array(s) == Array(0..<1000))

    // the sequence initializer presets from the argument's count
    let t = CBASet(Array(0..<1000))
    #expect(t.nodes.pointerBytes == 2)
    #expect(t.count == 1000 && t.contains(999))

    var d = CBADictionary<String, Int>()
    d.capacity = 200
    d.maxCritbit = 8 * 64
    #expect(d.nodes.pointerBytes == 2 && d.nodes.critbitBytes == 2)
    let e = CBADictionary(uniqueKeysWithValues: (0..<200).map { ("k\($0)", $0) })
    #expect(e.nodes.pointerBytes == 2 && e.count == 200)
}

/// Randomized union-by-merge checks against Set and CBTSet, over
/// varying overlap; also exercises merging sets that carry tombstones.
@Test func cbasetUnionMerged() async throws {
    var state: UInt64 = 0x1357_9BDF_0246_8ACE
    func rand() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
    for trial in 0..<30 {
        let width = UInt64(1) << (trial % 11 + 2)
        var a = CBASet<UInt64>(), b = CBASet<UInt64>()
        var ma = Set<UInt64>(), mb = Set<UInt64>()
        for _ in 0..<(trial * 7 % 100) { let v = rand() % width; a.insert(v); ma.insert(v) }
        for _ in 0..<(trial * 11 % 100) { let v = rand() % width; b.insert(v); mb.insert(v) }
        // introduce tombstones into both operands
        for _ in 0..<(trial % 5) {
            let v = rand() % width
            a.remove(v); ma.remove(v)
            b.remove(v); mb.remove(v)
        }
        let u = a.union(b)
        #expect(u.count == ma.union(mb).count, "trial \(trial)")
        #expect(Array(u) == ma.union(mb).sorted(), "trial \(trial)")
        var v = u
        for e in ma { #expect(v.remove(e) == e) }
        #expect(v.count == mb.subtracting(ma).count)
        #expect(Array(a) == ma.sorted() && Array(b) == mb.sorted())
        #expect(a.union(CBASet()) == a && CBASet().union(a) == a)
        #expect(a.union(a) == a)
    }
    let words: CBASet<String> = ["app", "apple", "banana"]
    let more: CBASet<String> = ["apple", "band", "cherry", ""]
    #expect(Array(words.union(more)) == ["", "app", "apple", "banana", "band", "cherry"])
}

/// Randomized ops applied in lockstep to CBASet and CBTSet: the two
/// implementations must agree exactly.  Fixed-seed LCG, narrow element
/// type for collisions and deep removals.
@Test func cbasetMirrorsCBTSet() async throws {
    var state: UInt64 = 0xFEED_FACE_CAFE_BEEF
    func rand() -> UInt8 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return UInt8(truncatingIfNeeded: state >> 33)
    }
    var cba = CBASet<UInt8>()
    var cbt = CBTSet<UInt8>()
    var mirror = Set<UInt8>()
    for _ in 0..<2000 {
        let v = rand()
        if rand() & 1 == 0 {
            #expect(cba.insert(v) == cbt.insert(v))
            mirror.insert(v)
        } else {
            #expect(cba.remove(v) == cbt.remove(v))
            mirror.remove(v)
        }
        #expect(cba.count == cbt.count)
    }
    #expect(Array(cba) == Array(cbt))
    #expect(Array(cba) == mirror.sorted())
}
