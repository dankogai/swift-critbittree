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
import Testing
@testable import CritBitTree

private protocol BenchSet: Sequence {
    init()
    @discardableResult
    mutating func insert(_ newMember: Element) -> (inserted: Bool, memberAfterInsert: Element)
    func contains(_ member: Element) -> Bool
    @discardableResult
    mutating func remove(_ member: Element) -> Element?
}
extension Set: BenchSet {}
extension CBTSet: BenchSet {}
extension CBASet: BenchSet {}

private protocol BenchDictionary: Sequence {
    associatedtype Key
    associatedtype Value
    init()
    subscript(key: Key) -> Value? { get set }
    @discardableResult
    mutating func removeValue(forKey key: Key) -> Value?
}
extension Dictionary: BenchDictionary {}
extension CBTDictionary: BenchDictionary {}
extension CBADictionary: BenchDictionary {}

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

    let setOps = ["insert", "contains", "iterate", "iterate sorted", "remove"]
    let dictOps = ["insert", "lookup", "iterate", "remove"]

    table("Set — UInt64 elements", ops: setOps, ["`Set`", "`CBTSet`", "`CBASet`"], [
        benchSet({ Set<UInt64>() }, ints, sortIteration: true),
        benchSet({ CBTSet<UInt64>() }, ints, sortIteration: false),
        benchSet({ CBASet<UInt64>() }, ints, sortIteration: false),
    ])
    table("Set — String elements", ops: setOps, ["`Set`", "`CBTSet`", "`CBASet`"], [
        benchSet({ Set<String>() }, strs, sortIteration: true),
        benchSet({ CBTSet<String>() }, strs, sortIteration: false),
        benchSet({ CBASet<String>() }, strs, sortIteration: false),
    ])
    table("Dictionary — UInt64 keys, Int values", ops: dictOps,
          ["`Dictionary`", "`CBTDictionary`", "`CBADictionary`"], [
        benchDict({ [UInt64: Int]() }, ints),
        benchDict({ CBTDictionary<UInt64, Int>() }, ints),
        benchDict({ CBADictionary<UInt64, Int>() }, ints),
    ])
    table("Dictionary — String keys, Int values", ops: dictOps,
          ["`Dictionary`", "`CBTDictionary`", "`CBADictionary`"], [
        benchDict({ [String: Int]() }, strs),
        benchDict({ CBTDictionary<String, Int>() }, strs),
        benchDict({ CBADictionary<String, Int>() }, strs),
    ])
    #expect(check > 0)
}
