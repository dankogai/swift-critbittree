//
//  BenchmarkTests.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//
//  Not run by default: set BENCHMARK=1 and use release mode, e.g.
//
//    BENCHMARK=1 swift test -c release -Xswiftc -enable-testing --filter benchmark
//
//  Prints the markdown tables recorded in Benchmark.md.
//

import Foundation
import HashTreeCollections
import OrderedCollections
import Testing
@testable import CritBitTree

private protocol BenchSet: Sequence {
    init()
    @discardableResult
    mutating func insert(_ newMember: Element) -> (inserted: Bool, memberAfterInsert: Element)
    func contains(_ member: Element) -> Bool
    @discardableResult
    mutating func remove(_ member: Element) -> Element?
    func union(_ other: Self) -> Self
}
extension Set: BenchSet {}
extension TreeSet: BenchSet {}
extension CBTSet: BenchSet {}
extension CBASet: BenchSet {}
extension OrderedSet: BenchSet {
    // OrderedSet's native insertion API is append(_:) -> (inserted, index)
    @discardableResult
    mutating func insert(_ newMember: Element) -> (inserted: Bool, memberAfterInsert: Element) {
        let (inserted, index) = append(newMember)
        return (inserted, self[index])
    }
}

private protocol BenchDictionary: Sequence {
    associatedtype Key
    associatedtype Value
    init()
    subscript(key: Key) -> Value? { get set }
    @discardableResult
    mutating func removeValue(forKey key: Key) -> Value?
}
extension Dictionary: BenchDictionary {}
extension TreeDictionary: BenchDictionary {}
extension CBTDictionary: BenchDictionary {}
extension CBADictionary: BenchDictionary {}
extension OrderedDictionary: BenchDictionary {}

@Test(.enabled(if: ProcessInfo.processInfo.environment["BENCHMARK"] != nil))
func benchmark() async throws {
    let n = 100_000
    let reps = 3
    var state: UInt64 = 0x1234_5678_9ABC_DEF0
    func rand() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 11
    }
    let ints = (0..<n).map { _ in rand() }
    let strs = ints.map { String($0, radix: 36) }
    let clock = ContinuousClock()
    var check = 0   // defeats dead-code elimination

    func best(_ body: () -> Void) -> Double {
        var best = Double.infinity
        for _ in 0..<reps {
            let d = clock.measure(body)
            best = Swift.min(best, Double(d.components.seconds)
                + Double(d.components.attoseconds) / 1e18)
        }
        return best * 1000  // ms
    }

    func benchSet<S: BenchSet>(_ make: @escaping () -> S, _ data: [S.Element], sortIteration: Bool)
    -> [Double] where S.Element: Comparable {
        var results: [Double] = []
        results.append(best { var s = make(); for v in data { s.insert(v) }; check += s.underestimatedCount })
        var s = make(); for v in data { s.insert(v) }
        results.append(best { var hits = 0; for v in data { if s.contains(v) { hits += 1 } }; check += hits })
        results.append(best { var c = 0; for _ in s { c += 1 }; check += c })
        results.append(best {
            var c = 0
            if sortIteration { for _ in s.sorted() { c += 1 } } else { for _ in s { c += 1 } }
            check += c
        })
        results.append(best { var t = s; for v in data { t.remove(v) }; check += t.underestimatedCount })
        let half = data.count / 2
        var u1 = make(); for v in data[..<half] { u1.insert(v) }
        var u2 = make(); for v in data[half...] { u2.insert(v) }
        results.append(best { check += u1.union(u2).underestimatedCount })
        return results
    }

    func benchDict<D: BenchDictionary>(_ make: @escaping () -> D, _ keys: [D.Key]) -> [Double]
    where D.Value == Int {
        var results: [Double] = []
        results.append(best { var d = make(); for (i, k) in keys.enumerated() { d[k] = i }; check += d.underestimatedCount })
        var d = make(); for (i, k) in keys.enumerated() { d[k] = i }
        results.append(best { var hits = 0; for k in keys { if d[k] != nil { hits += 1 } }; check += hits })
        results.append(best { var c = 0; for _ in d { c += 1 }; check += c })
        results.append(best { var t = d; for k in keys { t.removeValue(forKey: k) }; check += t.underestimatedCount })
        return results
    }

    func table(_ title: String, ops: [String], _ names: [String], _ columns: [[Double]]) {
        print("### \(title)\n")
        print("| operation | " + names.joined(separator: " | ") + " |")
        print("|---|" + String(repeating: "---:|", count: names.count))
        for (i, op) in ops.enumerated() {
            let base = columns[0][i]
            let cells = columns.enumerated().map { (j, col) in
                j == 0 ? String(format: "%.1f ms", col[i])
                       : String(format: "%.1f ms (%.1f×)", col[i], col[i] / base)
            }
            print("| \(op) | " + cells.joined(separator: " | ") + " |")
        }
        print("")
    }

    /// Live heap bytes across all malloc zones — unlike a process
    /// footprint delta, unaffected by freed-page reuse between runs.
    func heapInUse() -> Int {
        var stats = malloc_statistics_t()
        malloc_zone_statistics(nil, &stats)
        return stats.size_in_use
    }
    func memBytes<C>(_ build: () -> C) -> Int {
        let before = heapInUse()
        let c = build()
        let after = heapInUse()
        withExtendedLifetime(c) {}
        check += 1
        return after - before
    }
    func memoryTable(_ rows: [(String, Int, Int)]) {
        func fmt(_ bytes: Int) -> String {
            String(format: "%.1f MB (%d B/elem)",
                   Double(bytes) / 1048576, bytes / n)
        }
        print("### Memory — live heap bytes after building, 100,000 elements\n")
        print("| container | UInt64 | String |")
        print("|---|---:|---:|")
        for (name, intBytes, strBytes) in rows {
            print("| \(name) | \(fmt(intBytes)) | \(fmt(strBytes)) |")
        }
        print("")
    }

    let setOps = ["insert", "contains", "iterate", "iterate sorted", "remove", "union"]
    let dictOps = ["insert", "lookup", "iterate", "remove"]

    table("Set — UInt64 elements", ops: setOps,
          ["`Set`", "`OrderedSet`", "`TreeSet`", "`CBTSet`", "`CBASet`"], [
        benchSet({ Set<UInt64>() }, ints, sortIteration: true),
        benchSet({ OrderedSet<UInt64>() }, ints, sortIteration: true),
        benchSet({ TreeSet<UInt64>() }, ints, sortIteration: true),
        benchSet({ CBTSet<UInt64>() }, ints, sortIteration: false),
        benchSet({ CBASet<UInt64>() }, ints, sortIteration: false),
    ])
    table("Set — String elements", ops: setOps,
          ["`Set`", "`OrderedSet`", "`TreeSet`", "`CBTSet`", "`CBASet`"], [
        benchSet({ Set<String>() }, strs, sortIteration: true),
        benchSet({ OrderedSet<String>() }, strs, sortIteration: true),
        benchSet({ TreeSet<String>() }, strs, sortIteration: true),
        benchSet({ CBTSet<String>() }, strs, sortIteration: false),
        benchSet({ CBASet<String>() }, strs, sortIteration: false),
    ])
    table("Dictionary — UInt64 keys, Int values", ops: dictOps,
          ["`Dictionary`", "`OrderedDictionary`", "`TreeDictionary`", "`CBTDictionary`", "`CBADictionary`"], [
        benchDict({ [UInt64: Int]() }, ints),
        benchDict({ OrderedDictionary<UInt64, Int>() }, ints),
        benchDict({ TreeDictionary<UInt64, Int>() }, ints),
        benchDict({ CBTDictionary<UInt64, Int>() }, ints),
        benchDict({ CBADictionary<UInt64, Int>() }, ints),
    ])
    table("Dictionary — String keys, Int values", ops: dictOps,
          ["`Dictionary`", "`OrderedDictionary`", "`TreeDictionary`", "`CBTDictionary`", "`CBADictionary`"], [
        benchDict({ [String: Int]() }, strs),
        benchDict({ OrderedDictionary<String, Int>() }, strs),
        benchDict({ TreeDictionary<String, Int>() }, strs),
        benchDict({ CBTDictionary<String, Int>() }, strs),
        benchDict({ CBADictionary<String, Int>() }, strs),
    ])
    memoryTable([
        ("`Set`",
         memBytes { ints.reduce(into: Set<UInt64>()) { $0.insert($1) } },
         memBytes { strs.reduce(into: Set<String>()) { $0.insert($1) } }),
        ("`OrderedSet`",
         memBytes { ints.reduce(into: OrderedSet<UInt64>()) { $0.append($1) } },
         memBytes { strs.reduce(into: OrderedSet<String>()) { $0.append($1) } }),
        ("`TreeSet`",
         memBytes { ints.reduce(into: TreeSet<UInt64>()) { $0.insert($1) } },
         memBytes { strs.reduce(into: TreeSet<String>()) { $0.insert($1) } }),
        ("`CBTSet`",
         memBytes { ints.reduce(into: CBTSet<UInt64>()) { $0.insert($1) } },
         memBytes { strs.reduce(into: CBTSet<String>()) { $0.insert($1) } }),
        ("`CBASet`",
         memBytes { ints.reduce(into: CBASet<UInt64>()) { $0.insert($1) } },
         memBytes { strs.reduce(into: CBASet<String>()) { $0.insert($1) } }),
        ("`Dictionary<_, Int>`",
         memBytes { ints.reduce(into: [UInt64: Int]()) { $0[$1] = 0 } },
         memBytes { strs.reduce(into: [String: Int]()) { $0[$1] = 0 } }),
        ("`OrderedDictionary<_, Int>`",
         memBytes { ints.reduce(into: OrderedDictionary<UInt64, Int>()) { $0[$1] = 0 } },
         memBytes { strs.reduce(into: OrderedDictionary<String, Int>()) { $0[$1] = 0 } }),
        ("`TreeDictionary<_, Int>`",
         memBytes { ints.reduce(into: TreeDictionary<UInt64, Int>()) { $0[$1] = 0 } },
         memBytes { strs.reduce(into: TreeDictionary<String, Int>()) { $0[$1] = 0 } }),
        ("`CBTDictionary<_, Int>`",
         memBytes { ints.reduce(into: CBTDictionary<UInt64, Int>()) { $0[$1] = 0 } },
         memBytes { strs.reduce(into: CBTDictionary<String, Int>()) { $0[$1] = 0 } }),
        ("`CBADictionary<_, Int>`",
         memBytes { ints.reduce(into: CBADictionary<UInt64, Int>()) { $0[$1] = 0 } },
         memBytes { strs.reduce(into: CBADictionary<String, Int>()) { $0[$1] = 0 } }),
    ])
    #expect(check > 0)
}
