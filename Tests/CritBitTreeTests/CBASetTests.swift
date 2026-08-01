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

@Test func collectionConformance() async throws {
    // all four containers, driven through the same generic algorithm
    func check<C: Collection>(_ c: C, sorted: [C.Element]) where C.Element: Equatable {
        #expect(c.count == sorted.count)
        #expect(c.distance(from: c.startIndex, to: c.endIndex) == sorted.count)
        var i = c.startIndex
        for expected in sorted {
            #expect(c[i] == expected)
            i = c.index(after: i)
        }
        #expect(i == c.endIndex)
        #expect(Array(c.indices.map { c[$0] }) == sorted)
        if sorted.count >= 2 {
            let second = c.index(after: c.startIndex)
            #expect(c.startIndex < second && second < c.endIndex)
            #expect(Array(c[second...]) == Array(sorted.dropFirst()))   // slicing
            #expect(c.prefix(2).count == 2)
        }
    }
    let words = ["banana", "apple", "cherry", "date"]
    check(CBTSet(words), sorted: words.sorted())
    check(CBASet(words), sorted: words.sorted())
    #expect(CBTSet<Int>().startIndex == CBTSet<Int>().endIndex)
    #expect(CBASet<Int>().startIndex == CBASet<Int>().endIndex)

    // firstIndex(of:) and Collection algorithms come for free
    let s: CBTSet<String> = ["a", "b", "c"]
    #expect(s[s.firstIndex(of: "b")!] == "b")
    let a: CBASet<Int> = [3, 1, 4, 1, 5]
    #expect(a.firstIndex(of: 4).map { a[$0] } == 4)
    #expect(a.firstIndex(of: 9) == nil)

    // dictionaries: element is the (key, value) tuple
    let d: CBTDictionary<String, Int> = ["b": 2, "a": 1, "c": 3]
    let e: CBADictionary<String, Int> = ["b": 2, "a": 1, "c": 3]
    #expect(d[d.startIndex].key == "a" && d[d.startIndex].value == 1)
    #expect(e[e.startIndex].key == "a" && e[e.startIndex].value == 1)
    #expect(d.map(\.key) == ["a", "b", "c"])
    #expect(d.distance(from: d.startIndex, to: d.endIndex) == 3)
    #expect(e.index(after: e.startIndex) < e.endIndex)
    #expect(Array(e[e.index(after: e.startIndex)...].map(\.key)) == ["b", "c"])
}

@Test func builtinAPIParity() async throws {
    // filter returns Self, like Set.filter
    let odds: CBTSet<Int> = [1, 2, 3, 4, 5]
    let f1: CBTSet<Int> = odds.filter { $0 % 2 == 1 }
    #expect(Array(f1) == [1, 3, 5])
    let f2: CBASet<Int> = CBASet([1, 2, 3, 4]).filter { $0 > 2 }
    #expect(Array(f2) == [3, 4])

    // remove(at:), popFirst, removeFirst
    var s: CBTSet<String> = ["b", "a", "c"]
    #expect(s.remove(at: s.firstIndex(of: "b")!) == "b")
    #expect(s.popFirst() == "a")
    #expect(s.removeFirst() == "c")
    #expect(s.popFirst() == nil)
    var a: CBASet<Int> = [3, 1, 2]
    #expect(a.remove(at: a.firstIndex(of: 2)!) == 2)
    #expect(a.popFirst() == 1 && a.removeFirst() == 3 && a.popFirst() == nil)

    // index(forKey:) and remove(at:) on dictionaries
    var d: CBTDictionary<String, Int> = ["b": 2, "a": 1, "c": 3]
    let bi = d.index(forKey: "b")!
    #expect(d[bi] == ("b", 2))
    #expect(Array(d[bi...].map(\.key)) == ["b", "c"])   // index iterates onward
    #expect(d.index(forKey: "x") == nil)
    #expect(d.remove(at: bi) == ("b", 2))
    #expect(d.popFirst()! == ("a", 1))
    var e: CBADictionary<String, Int> = ["b": 2, "a": 1, "c": 3]
    #expect(e.remove(at: e.index(forKey: "b")!) == ("b", 2))
    #expect(e.popFirst()! == ("a", 1) && e.count == 1)

    // Keys/Values views: Collection, fast contains, in-place mutation
    let k: CBTDictionary<String, Int> = ["b": 2, "a": 1]
    #expect(Array(k.keys) == ["a", "b"])
    #expect(k.keys.contains("a") && !k.keys.contains("z"))
    #expect(Array(k.values) == [1, 2])
    var m: CBTDictionary<String, Int> = ["x": 1, "y": 2]
    m.values[m.index(forKey: "y")!] += 40
    #expect(m["y"] == 42)
    var n: CBADictionary<String, Int> = ["x": 1, "y": 2]
    n.values[n.index(forKey: "y")!] += 40
    #expect(n["y"] == 42 && Array(n.values) == [1, 42])
    #expect(n.keys.contains("x"))

    // Dictionary(grouping:by:)
    let g = CBTDictionary<String, [Int]>(grouping: 1...6) { $0 % 2 == 0 ? "even" : "odd" }
    #expect(g["even"] == [2, 4, 6] && g["odd"] == [1, 3, 5])
    let h = CBADictionary<String, [Int]>(grouping: 1...4) { $0 <= 2 ? "lo" : "hi" }
    #expect(h["lo"] == [1, 2] && h["hi"] == [3, 4])

    // capacity parity
    var p = CBASet<Int>(minimumCapacity: 1000)
    #expect(p.nodes.pointerBytes == 2)
    p.reserveCapacity(40_000)
    #expect(p.nodes.pointerBytes == 4)
    let q = CBTSet<Int>(minimumCapacity: 10)     // no-op, but present
    #expect(q.capacity == 0 && q.isEmpty)
    _ = CBADictionary<String, Int>(minimumCapacity: 5)
}

@Test func sendableAndReflectable() async throws {
    // compile-time proof of conditional Sendable
    func requiresSendable<T: Sendable>(_: T.Type) {}
    requiresSendable(CBTSet<String>.self)
    requiresSendable(CBASet<Int>.self)
    requiresSendable(CBTDictionary<String, Int>.self)
    requiresSendable(CBADictionary<UInt8, [String]>.self)

    // Mirrors display as set/dictionary, like the built-ins
    let s: CBTSet<Int> = [2, 1, 3]
    let m = Mirror(reflecting: s)
    #expect(m.displayStyle == .set)
    #expect(m.children.count == 3)
    #expect(Mirror(reflecting: CBASet(["a", "b"])).displayStyle == .set)
    let d: CBADictionary<String, Int> = ["a": 1, "b": 2]
    let dm = Mirror(reflecting: d)
    #expect(dm.displayStyle == .dictionary)
    #expect(dm.children.count == 2)
    #expect(Mirror(reflecting: ["a": 1] as CBTDictionary<String, Int>).displayStyle == .dictionary)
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
