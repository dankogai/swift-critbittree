//
//  CBTSetTests.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

import Testing
@testable import CritBitTree

@Test func cbtsetBasicOperations() async throws {
    var s = CBTSet<String>()
    #expect(s.isEmpty)
    #expect(s.count == 0)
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
    #expect(s.update(with: "date") == nil)      // absent: inserted
    #expect(s.update(with: "date") == "date")   // present: replaced
    #expect(s.count == 3)
}

@Test func cbtsetIteratesSorted() async throws {
    let words = ["banana", "apple", "cherry", "app", "applesauce", "fig", "date"]
    let s = CBTSet(words)
    #expect(Array(s) == words.sorted())
    #expect(s.first == "app")
    // duplicates in the source collapse
    let t = CBTSet([3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5])
    #expect(t.count == 7)
    #expect(Array(t) == [1, 2, 3, 4, 5, 6, 9])
}

@Test func cbtsetAlgebra() async throws {
    let odds: CBTSet<Int> = [1, 3, 5, 7, 9]
    let primes: CBTSet<Int> = [2, 3, 5, 7]
    #expect(Array(odds.union(primes)) == [1, 2, 3, 5, 7, 9])
    #expect(Array(odds.intersection(primes)) == [3, 5, 7])
    #expect(Array(odds.symmetricDifference(primes)) == [1, 2, 9])
    #expect(Array(odds.subtracting(primes)) == [1, 9])
    #expect(CBTSet([3, 5]).isSubset(of: odds))
    #expect(odds.isSuperset(of: [3, 5]))
    #expect(odds.isStrictSubset(of: [1, 3, 5, 7, 9, 11]))
    #expect(odds.isDisjoint(with: [2, 4]))
    #expect(!odds.isDisjoint(with: primes))
}

@Test func cbtsetEquatableHashable() async throws {
    var a: CBTSet<String> = ["x", "y", "z"]
    let b: CBTSet<String> = ["z", "y", "x"]
    #expect(a == b)
    a.remove("y")
    #expect(a != b)
    #expect(Set([b, ["x", "y", "z"]]).count == 1)
}

@Test func cbtsetValueSemantics() async throws {
    var a: CBTSet<Int> = [1, 2, 3]
    let b = a
    a.insert(4)
    a.remove(1)
    #expect(Array(a) == [2, 3, 4])
    #expect(Array(b) == [1, 2, 3])
}

@Test func cbtsetSignedIntegers() async throws {
    let s: CBTSet<Int> = [-2, 1, -1, 0]
    #expect(s.count == 4)
    #expect(s.contains(-2) && s.contains(1))
    // numeric order: the sign bit is stored flipped (excess encoding)
    #expect(Array(s) == [-2, -1, 0, 1])
}

@Test func cbtsetPrefix() async throws {
    let s: CBTSet<String> = [
        "app", "apple", "applesauce", "apply", "banana", "band", "bandana",
    ]
    #expect(Array(s.prefix("app")) == ["app", "apple", "applesauce", "apply"])
    #expect(Array(s.prefix("appl")) == ["apple", "applesauce", "apply"])
    #expect(Array(s.prefix("apple")) == ["apple", "applesauce"])
    #expect(s.prefix("banana") == ["banana"])       // exact member
    #expect(s.prefix("band").count == 2)
    #expect(s.prefix("") == s)                      // empty prefix: everything
    #expect(s.prefix("z").isEmpty)                  // no such subtree
    #expect(s.prefix("apples").count == 1)          // longer than some members
    #expect(s.prefix("bananana").isEmpty)           // longer than every member
    #expect(s.prefix("ap").prefix("appl").count == 3)   // composes
    #expect(CBTSet<String>().prefix("a").isEmpty)   // empty set

    // the result shares the subtree but is an independent value
    var sub = s.prefix("app")
    sub.insert("approve")
    sub.remove("app")
    #expect(s.count == 7)
    #expect(s.contains("app") && !s.contains("approve"))
}

@Test func cbtsetArrayElements() async throws {
    var s = CBTSet<[String]>()
    s.insert(["a", "b"])
    s.insert(["ab"])            // distinct from ["a", "b"]
    s.insert(["a"])
    s.insert(["a", ""])         // distinct from ["a"]
    s.insert([])
    #expect(s.count == 5)
    #expect(s.contains(["ab"]) && s.contains(["a", "b"]))
    #expect(s.insert(["a", "b"]) == (false, ["a", "b"]))
    // shortlex order: by count first, then bit-lexicographic
    #expect(Array(s) == [[], ["a"], ["ab"], ["a", ""], ["a", "b"]])

    var d = CBTDictionary<[UInt8], String>()
    d[[1, 2]] = "one-two"
    d[[1, 2, 0]] = "one-two-zero"
    #expect(d.count == 2)
    #expect(d[[1, 2]] == "one-two")
    #expect(d[[1, 2, 0]] == "one-two-zero")

    // nested arrays conform recursively
    var nested = CBTSet<[[Int]]>()
    nested.insert([[1], [2]])
    nested.insert([[1, 2]])
    #expect(nested.count == 2)
    #expect(nested.contains([[1], [2]]))
}

/// Randomized ops on CBTSet<[UInt8]> mirrored against Set<[UInt8]>,
/// with short arrays over a tiny alphabet to force collisions, prefixes,
/// and zero-valued elements.
@Test func cbtsetArrayMirrorsSet() async throws {
    var state: UInt64 = 0x0123_4567_89AB_CDEF
    func rand() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
    var cbt = CBTSet<[UInt8]>()
    var mirror = Set<[UInt8]>()
    for _ in 0..<1000 {
        let v = (0..<(rand() % 4)).map { _ in UInt8(rand() % 3) }
        if rand() & 1 == 0 {
            #expect(cbt.insert(v).inserted == mirror.insert(v).inserted)
        } else {
            #expect(cbt.remove(v) == mirror.remove(v))
        }
        #expect(cbt.count == mirror.count)
    }
    for v in mirror {
        #expect(cbt.contains(v))
    }
    #expect(Set(cbt) == mirror)
}

/// Randomized union-by-merge checks against Set, over varying overlap.
@Test func cbtsetUnionMerged() async throws {
    var state: UInt64 = 0xABCD_EF01_2345_6789
    func rand() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
    for trial in 0..<30 {
        let width = UInt64(1) << (trial % 11 + 2)    // varies the overlap
        var a = CBTSet<UInt64>(), b = CBTSet<UInt64>()
        var ma = Set<UInt64>(), mb = Set<UInt64>()
        for _ in 0..<(trial * 7 % 100) { let v = rand() % width; a.insert(v); ma.insert(v) }
        for _ in 0..<(trial * 11 % 100) { let v = rand() % width; b.insert(v); mb.insert(v) }
        let u = a.union(b)
        #expect(u.count == ma.union(mb).count, "trial \(trial)")
        #expect(Array(u) == ma.union(mb).sorted(), "trial \(trial)")
        // the merged tree must remain fully operational
        var v = u
        for e in ma { #expect(v.remove(e) == e) }
        #expect(v.count == mb.subtracting(ma).count)
        // operands untouched, empty/self edge cases
        #expect(Array(a) == ma.sorted() && Array(b) == mb.sorted())
        #expect(a.union(CBTSet()) == a && CBTSet().union(a) == a)
        #expect(a.union(a) == a)
    }
    let words: CBTSet<String> = ["app", "apple", "banana"]
    let more: CBTSet<String> = ["apple", "band", "cherry", ""]
    #expect(Array(words.union(more)) == ["", "app", "apple", "banana", "band", "cherry"])
}

/// Randomized ops on CBTSet<UInt8> mirrored against Set<UInt8>.
/// The narrow element type forces plenty of collisions, exercising both
/// the "already present" and deep-removal paths.  The generator is a
/// fixed-seed LCG so the test is deterministic.
@Test func cbtsetMirrorsSet() async throws {
    var state: UInt64 = 0x2545_F491_4F6C_DD1D
    func rand() -> UInt8 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return UInt8(truncatingIfNeeded: state >> 33)
    }
    var cbt = CBTSet<UInt8>()
    var mirror = Set<UInt8>()
    for _ in 0..<2000 {
        let v = rand()
        if rand() & 1 == 0 {
            let (inserted, member) = cbt.insert(v)
            let (expected, expectedMember) = mirror.insert(v)
            #expect(inserted == expected && member == expectedMember)
        } else {
            #expect(cbt.remove(v) == mirror.remove(v))
        }
        #expect(cbt.count == mirror.count)
    }
    #expect(Array(cbt) == mirror.sorted())
    #expect(cbt == CBTSet(mirror))
}
