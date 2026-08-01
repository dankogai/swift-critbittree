//
//  CBANodes.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-08-01.
//

/// Adaptive branch-node storage for the CBA containers.
///
/// Nodes are kept as two parallel arrays — critbit positions and
/// `(left, right)` pointer pairs — each starting at 8-bit width and
/// widening independently (8 → 16 → 32 → 64) exactly when a value
/// would no longer fit: pointers widen as indices grow, critbits widen
/// as keys lengthen.  An upgrade copies the old contents into the
/// wider representation and never reverses, so small containers with
/// short keys stay tiny: a set of ≤127 short strings spends 3 bytes
/// per node (1 critbit + 2 pointer) instead of a fixed-width 12, and a
/// 12-character key's critbits fit 8 bits at *any* size.
///
/// Pointers are encoded as in the containers: `p >= 0` is a node
/// index, `p < 0` is a leaf, the element at index `~p`.  A width holds
/// indices up to its `max` (127, 32767, …); appends check and widen
/// first, so conversions can only trap on a genuine > 2⁶³ overflow.
struct CBANodes {
    enum Critbits {
        case i8([Int8]), i16([Int16]), i32([Int32]), i64([Int])
    }
    enum Pointers {
        case i8([(left: Int8, right: Int8)])
        case i16([(left: Int16, right: Int16)])
        case i32([(left: Int32, right: Int32)])
        case i64([(left: Int, right: Int)])
    }
    var critbits: Critbits = .i8([])
    var pointers: Pointers = .i8([])
}

extension CBANodes {
    var count: Int {
        switch critbits {
        case .i8(let a): return a.count
        case .i16(let a): return a.count
        case .i32(let a): return a.count
        case .i64(let a): return a.count
        }
    }
    var isEmpty: Bool { count == 0 }
    /// The current widths in bytes — mainly for tests and diagnostics.
    var critbitBytes: Int {
        switch critbits {
        case .i8: return 1
        case .i16: return 2
        case .i32: return 4
        case .i64: return 8
        }
    }
    var pointerBytes: Int {
        switch pointers {
        case .i8: return 1
        case .i16: return 2
        case .i32: return 4
        case .i64: return 8
        }
    }

    func critbit(_ i: Int) -> Int {
        switch critbits {
        case .i8(let a): return Int(a[i])
        case .i16(let a): return Int(a[i])
        case .i32(let a): return Int(a[i])
        case .i64(let a): return a[i]
        }
    }
    func left(_ i: Int) -> Int {
        switch pointers {
        case .i8(let a): return Int(a[i].left)
        case .i16(let a): return Int(a[i].left)
        case .i32(let a): return Int(a[i].left)
        case .i64(let a): return a[i].left
        }
    }
    func right(_ i: Int) -> Int {
        switch pointers {
        case .i8(let a): return Int(a[i].right)
        case .i16(let a): return Int(a[i].right)
        case .i32(let a): return Int(a[i].right)
        case .i64(let a): return a[i].right
        }
    }

    var critbitMax: Int {
        switch critbits {
        case .i8: return Int(Int8.max)
        case .i16: return Int(Int16.max)
        case .i32: return Int(Int32.max)
        case .i64: return Int.max
        }
    }
    var pointerMax: Int {
        switch pointers {
        case .i8: return Int(Int8.max)
        case .i16: return Int(Int16.max)
        case .i32: return Int(Int32.max)
        case .i64: return Int.max
        }
    }
    /// Presets the pointer width so indices up to `capacity - 1` fit,
    /// and reserves array capacity — skipping the incremental upgrades
    /// when the eventual size is known in advance.
    mutating func preset(capacity: Int) {
        while capacity - 1 > pointerMax { widenPointers() }
        reserveCapacity(capacity)
    }
    /// Presets the critbit width so positions up to `maxCritbit` fit.
    mutating func preset(maxCritbit: Int) {
        while maxCritbit > critbitMax { widenCritbits() }
    }
    private mutating func widenCritbits() {
        switch critbits {
        case .i8(let a): critbits = .i16(a.map(Int16.init))
        case .i16(let a): critbits = .i32(a.map(Int32.init))
        case .i32(let a): critbits = .i64(a.map(Int.init))
        case .i64: break
        }
    }
    private mutating func widenPointers() {
        switch pointers {
        case .i8(let a): pointers = .i16(a.map { (Int16($0.left), Int16($0.right)) })
        case .i16(let a): pointers = .i32(a.map { (Int32($0.left), Int32($0.right)) })
        case .i32(let a): pointers = .i64(a.map { (Int($0.left), Int($0.right)) })
        case .i64: break
        }
    }
    /// The largest index a pointer must encode: the node index itself,
    /// or a leaf's element index `~p`.
    private static func indexDemand(_ p: Int) -> Int { p >= 0 ? p : ~p }

    /// Appends a node, widening either array first if needed; returns
    /// the new node's index.
    mutating func append(critbit: Int, left: Int, right: Int) -> Int {
        while critbit > critbitMax { widenCritbits() }
        let demand = Swift.max(count,
                               Self.indexDemand(left), Self.indexDemand(right))
        while demand > pointerMax { widenPointers() }
        let index = count
        switch critbits {
        case .i8(var a): critbits = .i8([]); a.append(Int8(critbit)); critbits = .i8(a)
        case .i16(var a): critbits = .i16([]); a.append(Int16(critbit)); critbits = .i16(a)
        case .i32(var a): critbits = .i32([]); a.append(Int32(critbit)); critbits = .i32(a)
        case .i64(var a): critbits = .i64([]); a.append(critbit); critbits = .i64(a)
        }
        switch pointers {
        case .i8(var a): pointers = .i8([]); a.append((Int8(left), Int8(right))); pointers = .i8(a)
        case .i16(var a): pointers = .i16([]); a.append((Int16(left), Int16(right))); pointers = .i16(a)
        case .i32(var a): pointers = .i32([]); a.append((Int32(left), Int32(right))); pointers = .i32(a)
        case .i64(var a): pointers = .i64([]); a.append((left, right)); pointers = .i64(a)
        }
        return index
    }
    /// Redirects a link.  `to` is already encodable: widths never
    /// shrink, and every pointer was width-checked when it was created.
    mutating func setLeft(_ i: Int, to v: Int) {
        switch pointers {
        case .i8(var a): pointers = .i8([]); a[i].left = Int8(v); pointers = .i8(a)
        case .i16(var a): pointers = .i16([]); a[i].left = Int16(v); pointers = .i16(a)
        case .i32(var a): pointers = .i32([]); a[i].left = Int32(v); pointers = .i32(a)
        case .i64(var a): pointers = .i64([]); a[i].left = v; pointers = .i64(a)
        }
    }
    mutating func setRight(_ i: Int, to v: Int) {
        switch pointers {
        case .i8(var a): pointers = .i8([]); a[i].right = Int8(v); pointers = .i8(a)
        case .i16(var a): pointers = .i16([]); a[i].right = Int16(v); pointers = .i16(a)
        case .i32(var a): pointers = .i32([]); a[i].right = Int32(v); pointers = .i32(a)
        case .i64(var a): pointers = .i64([]); a[i].right = v; pointers = .i64(a)
        }
    }

    mutating func removeAll(keepingCapacity: Bool) {
        switch critbits {
        case .i8(var a): critbits = .i8([]); a.removeAll(keepingCapacity: keepingCapacity); critbits = .i8(a)
        case .i16(var a): critbits = .i16([]); a.removeAll(keepingCapacity: keepingCapacity); critbits = .i16(a)
        case .i32(var a): critbits = .i32([]); a.removeAll(keepingCapacity: keepingCapacity); critbits = .i32(a)
        case .i64(var a): critbits = .i64([]); a.removeAll(keepingCapacity: keepingCapacity); critbits = .i64(a)
        }
        switch pointers {
        case .i8(var a): pointers = .i8([]); a.removeAll(keepingCapacity: keepingCapacity); pointers = .i8(a)
        case .i16(var a): pointers = .i16([]); a.removeAll(keepingCapacity: keepingCapacity); pointers = .i16(a)
        case .i32(var a): pointers = .i32([]); a.removeAll(keepingCapacity: keepingCapacity); pointers = .i32(a)
        case .i64(var a): pointers = .i64([]); a.removeAll(keepingCapacity: keepingCapacity); pointers = .i64(a)
        }
    }
    mutating func reserveCapacity(_ n: Int) {
        switch critbits {
        case .i8(var a): critbits = .i8([]); a.reserveCapacity(n); critbits = .i8(a)
        case .i16(var a): critbits = .i16([]); a.reserveCapacity(n); critbits = .i16(a)
        case .i32(var a): critbits = .i32([]); a.reserveCapacity(n); critbits = .i32(a)
        case .i64(var a): critbits = .i64([]); a.reserveCapacity(n); critbits = .i64(a)
        }
        switch pointers {
        case .i8(var a): pointers = .i8([]); a.reserveCapacity(n); pointers = .i8(a)
        case .i16(var a): pointers = .i16([]); a.reserveCapacity(n); pointers = .i16(a)
        case .i32(var a): pointers = .i32([]); a.reserveCapacity(n); pointers = .i32(a)
        case .i64(var a): pointers = .i64([]); a.reserveCapacity(n); pointers = .i64(a)
        }
    }
}


// The hot walks read the arrays through raw pointers with the widths
// as runtime *values*: each load switches on the width, but the width
// never changes during a walk, so the branches predict perfectly.
// (Making the widths generic type parameters instead measured 5–8×
// slower — the optimizer does not reliably specialize them, and
// unspecialized generic integer arithmetic ran on every node.)
extension CBANodes {
    @inline(__always)
    private static func load(_ base: UnsafeRawPointer, _ width: Int, _ index: Int) -> Int {
        switch width {
        case 1: return Int(base.load(fromByteOffset: index, as: Int8.self))
        case 2: return Int(base.load(fromByteOffset: index &* 2, as: Int16.self))
        case 4: return Int(base.load(fromByteOffset: index &* 4, as: Int32.self))
        default: return base.load(fromByteOffset: index &* 8, as: Int.self)
        }
    }
    /// Calls `body` with raw bases and byte widths of both arrays.
    /// Only valid while the storage is non-empty.
    private func withRaw<R>(_ body: (UnsafeRawPointer, Int, UnsafeRawPointer, Int) -> R) -> R {
        func rawCritbits<T>(_ a: [T], _ then: (UnsafeRawPointer) -> R) -> R {
            a.withUnsafeBufferPointer { then(UnsafeRawPointer($0.baseAddress!)) }
        }
        func rawPointers<T>(_ a: [T], _ cb: UnsafeRawPointer, _ cw: Int) -> R {
            a.withUnsafeBufferPointer { body(cb, cw, UnsafeRawPointer($0.baseAddress!), MemoryLayout<T>.stride / 2) }
        }
        func dispatchPointers(_ cb: UnsafeRawPointer, _ cw: Int) -> R {
            switch pointers {
            case .i8(let a): return rawPointers(a, cb, cw)
            case .i16(let a): return rawPointers(a, cb, cw)
            case .i32(let a): return rawPointers(a, cb, cw)
            case .i64(let a): return rawPointers(a, cb, cw)
            }
        }
        switch critbits {
        case .i8(let a): return rawCritbits(a) { dispatchPointers($0, 1) }
        case .i16(let a): return rawCritbits(a) { dispatchPointers($0, 2) }
        case .i32(let a): return rawCritbits(a) { dispatchPointers($0, 4) }
        case .i64(let a): return rawCritbits(a) { dispatchPointers($0, 8) }
        }
    }

    /// The element index of the leaf reached by following `key`'s bit
    /// at every branch.  The dominant width combinations (8-bit
    /// critbits — any key under 16 bytes — with 8/16/32-bit pointers)
    /// run hand-monomorphized loops with no per-load dispatch.
    func nearestLeaf<K: CritBitAvailable>(key: K, root: Int) -> Int {
        guard root >= 0 else { return ~root }
        return withRaw { cb, cw, pt, pw in
            var p = root
            if cw == 1 {
                let c = cb.assumingMemoryBound(to: Int8.self)
                switch pw {
                case 1:
                    let t = pt.assumingMemoryBound(to: Int8.self)
                    while p >= 0 {
                        let side = key.critbit(at: Int(c[p]))
                        p = Int(t[p &* 2 &+ (side ? 1 : 0)])
                    }
                case 2:
                    let t = pt.assumingMemoryBound(to: Int16.self)
                    while p >= 0 {
                        let side = key.critbit(at: Int(c[p]))
                        p = Int(t[p &* 2 &+ (side ? 1 : 0)])
                    }
                case 4:
                    let t = pt.assumingMemoryBound(to: Int32.self)
                    while p >= 0 {
                        let side = key.critbit(at: Int(c[p]))
                        p = Int(t[p &* 2 &+ (side ? 1 : 0)])
                    }
                default:
                    let t = pt.assumingMemoryBound(to: Int.self)
                    while p >= 0 {
                        let side = key.critbit(at: Int(c[p]))
                        p = t[p &* 2 &+ (side ? 1 : 0)]
                    }
                }
            } else {
                while p >= 0 {
                    let side = key.critbit(at: Self.load(cb, cw, p))
                    p = Self.load(pt, pw, p &* 2 &+ (side ? 1 : 0))
                }
            }
            return ~p
        }
    }
    /// Walks toward the splice point for a new leaf whose critical bit
    /// is `bound`: stops at the first node whose critbit is not below
    /// it.  Returns the last link taken (`parent < 0` means the root
    /// link) and the pointer that link held.
    func spliceWalk<K: CritBitAvailable>(key: K, root: Int, bound: Int)
    -> (parent: Int, side: Bool, below: Int) {
        guard root >= 0 else { return (-1, false, root) }
        return withRaw { cb, cw, pt, pw in
            var parent = -1, side = false
            var p = root
            while p >= 0 {
                let c = Self.load(cb, cw, p)
                guard c < bound else { break }
                parent = p
                side = key.critbit(at: c)
                p = Self.load(pt, pw, p &* 2 &+ (side ? 1 : 0))
            }
            return (parent, side, p)
        }
    }
    /// Walks to the leaf like `nearestLeaf` while remembering the two
    /// links above it, as removal needs to re-link the grandparent.
    func removeWalk<K: CritBitAvailable>(key: K, root: Int)
    -> (grand: Int, grandSide: Bool, parent: Int, parentSide: Bool, element: Int) {
        guard root >= 0 else { return (-1, false, -1, false, ~root) }
        return withRaw { cb, cw, pt, pw in
            var grand = -1, grandSide = false
            var parent = -1, parentSide = false
            var p = root
            while p >= 0 {
                (grand, grandSide) = (parent, parentSide)
                parent = p
                parentSide = key.critbit(at: Self.load(cb, cw, p))
                p = Self.load(pt, pw, p &* 2 &+ (parentSide ? 1 : 0))
            }
            return (grand, grandSide, parent, parentSide, ~p)
        }
    }
}
