//
//  CBASet.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

/// A set backed by a crit-bit tree stored in flat arrays.
///
/// Same semantics as ``CBTSet`` — sorted deterministic iteration,
/// bitwise member identity — but the tree lives in two contiguous
/// arrays instead of individually allocated nodes: an n-element set
/// owns one struct (two array buffers) instead of 2n − 1 heap nodes,
/// so insertion and removal never allocate beyond array growth.
///
/// Storage is append-only and in insertion order: removal tombstones
/// the element (`nil`) and unlinks its branch, trading a little memory
/// for never paying per-node (de)allocation.  Removing the last member
/// resets the arrays, reclaiming tombstones.  Value semantics come from
/// `Array`'s copy-on-write: copies share storage until mutated.
public struct CBASet<Element: CritBitAvailable> {
    /// Tree pointers are encoded in `Int32`: `p >= 0` is an index into
    /// `nodes`; `p < 0` is a leaf, the element at `elements[~p]`.
    /// The 32-bit packing keeps a node at 12 bytes — twice the walk
    /// density per cache line of an `Int` triple — and caps capacity at
    /// ~2 billion elements (enforced by trapping conversions).
    var elements: [Element?] = []
    var nodes: [(critbit: Int32, left: Int32, right: Int32)] = []
    var root: Int32 = 0   // meaningless while count == 0
    public private(set) var count: Int = 0
    public init() {}
}

extension CBASet {
    /// The element index of the leaf reached by walking `member`'s bits.
    /// Only valid while the set is non-empty.
    func nearestLeafIndex(to member: Element) -> Int {
        nodes.withUnsafeBufferPointer { buf in
            var p = root
            while p >= 0 {
                let node = buf[Int(p)]
                p = member.critbit(at: Int(node.critbit)) ? node.right : node.left
            }
            return Int(~p)
        }
    }
    /// The leftmost leaf under `p`: the subtree's minimum element.
    func firstLeaf(under p: Int32) -> Element {
        var p = p
        while p >= 0 { p = nodes[Int(p)].left }
        return elements[Int(~p)]!
    }
    /// Compacts the subtree at `p` into `result`'s arrays, returning the
    /// encoded pointer of the copy.
    func copySubtree(_ p: Int32, into result: inout CBASet) -> Int32 {
        guard p >= 0 else {
            result.elements.append(elements[Int(~p)]!)
            return ~Int32(result.elements.count - 1)
        }
        let node = nodes[Int(p)]
        let left = copySubtree(node.left, into: &result)
        let right = copySubtree(node.right, into: &result)
        result.nodes.append((critbit: node.critbit, left: left, right: right))
        return Int32(result.nodes.count - 1)
    }
    /// Merges two valid trees into `result`, preferring `a`'s element on
    /// bitwise collisions (which `dup` counts).  `la`/`lb` are the
    /// subtrees' leftmost leaves, standing in for their prefixes; where
    /// the key ranges are disjoint, whole subtrees are block-copied via
    /// `copySubtree` with no per-element walking.
    static func merge(
        _ a: CBASet, _ pa: Int32, _ la: Element,
        _ b: CBASet, _ pb: Int32, _ lb: Element,
        into result: inout CBASet, _ dup: inout Int
    ) -> Int32 {
        let ca = pa >= 0 ? Int(a.nodes[Int(pa)].critbit) : Int.max
        let cb = pb >= 0 ? Int(b.nodes[Int(pb)].critbit) : Int.max
        let d = Element.critbitAt(la, lb) ?? Int.max
        if d == .max, pa < 0, pb < 0 {
            // two bitwise-equal leaves: collision, keep a's
            dup += 1
            result.elements.append(a.elements[Int(~pa)]!)
            return ~Int32(result.elements.count - 1)
        }
        if d < ca, d < cb {
            // the trees diverge before either branches: block-copy both
            let na = a.copySubtree(pa, into: &result)
            let nb = b.copySubtree(pb, into: &result)
            result.nodes.append(la.critbit(at: d)
                ? (critbit: Int32(d), left: nb, right: na)
                : (critbit: Int32(d), left: na, right: nb))
            return Int32(result.nodes.count - 1)
        }
        if ca == cb {
            // same prefix, same branch point: merge sides pairwise
            let an = a.nodes[Int(pa)], bn = b.nodes[Int(pb)]
            let left = merge(a, an.left, la, b, bn.left, lb,
                             into: &result, &dup)
            let right = merge(a, an.right, a.firstLeaf(under: an.right),
                              b, bn.right, b.firstLeaf(under: bn.right),
                              into: &result, &dup)
            result.nodes.append((critbit: an.critbit, left: left, right: right))
            return Int32(result.nodes.count - 1)
        }
        if ca < cb {
            // b's whole range fits on one side of a's branch
            let an = a.nodes[Int(pa)]
            let left: Int32, right: Int32
            if lb.critbit(at: ca) {
                left = a.copySubtree(an.left, into: &result)
                right = merge(a, an.right, a.firstLeaf(under: an.right),
                              b, pb, lb, into: &result, &dup)
            } else {
                left = merge(a, an.left, la, b, pb, lb, into: &result, &dup)
                right = a.copySubtree(an.right, into: &result)
            }
            result.nodes.append((critbit: an.critbit, left: left, right: right))
            return Int32(result.nodes.count - 1)
        }
        // a's whole range fits on one side of b's branch
        let bn = b.nodes[Int(pb)]
        let left: Int32, right: Int32
        if la.critbit(at: cb) {
            left = b.copySubtree(bn.left, into: &result)
            right = merge(a, pa, la, b, bn.right, b.firstLeaf(under: bn.right),
                          into: &result, &dup)
        } else {
            left = merge(a, pa, la, b, bn.left, lb, into: &result, &dup)
            right = b.copySubtree(bn.right, into: &result)
        }
        result.nodes.append((critbit: bn.critbit, left: left, right: right))
        return Int32(result.nodes.count - 1)
    }
}

extension CBASet: Sequence {
    public struct Iterator: IteratorProtocol {
        let elements: [Element?]
        let nodes: [(critbit: Int32, left: Int32, right: Int32)]
        var stack: [Int32]
        public mutating func next() -> Element? {
            while let p = stack.popLast() {
                guard p >= 0 else { return elements[Int(~p)]! }
                let node = nodes[Int(p)]
                stack.append(node.right)
                stack.append(node.left)
            }
            return nil
        }
    }
    public func makeIterator() -> Iterator {
        Iterator(elements: elements, nodes: nodes, stack: count > 0 ? [root] : [])
    }
    public var underestimatedCount: Int { count }
}

extension CBASet: SetAlgebra {
    public var isEmpty: Bool { count == 0 }
    /// The minimum element (in bit-lexicographic order), or `nil` if empty.
    public var first: Element? { count > 0 ? firstLeaf(under: root) : nil }

    public func contains(_ member: Element) -> Bool {
        guard count > 0 else { return false }
        return Element.critbitAt(member, elements[nearestLeafIndex(to: member)]!) == nil
    }
    @discardableResult
    public mutating func insert(_ newMember: Element) -> (inserted: Bool, memberAfterInsert: Element) {
        guard count > 0 else {
            elements.append(newMember)
            root = ~Int32(elements.count - 1)
            count = 1
            return (true, newMember)
        }
        let nearest = elements[nearestLeafIndex(to: newMember)]!
        guard let cb = Element.critbitAt(newMember, nearest) else {
            return (false, nearest)
        }
        elements.append(newMember)
        let leaf = ~Int32(elements.count - 1)
        splice(leaf, at: cb, of: newMember)
        count += 1
        return (true, newMember)
    }
    @discardableResult
    public mutating func update(with newMember: Element) -> Element? {
        guard count > 0 else {
            insert(newMember)
            return nil
        }
        let i = nearestLeafIndex(to: newMember)
        guard let cb = Element.critbitAt(newMember, elements[i]!) else {
            let old = elements[i]
            elements[i] = newMember
            return old
        }
        elements.append(newMember)
        splice(~Int32(elements.count - 1), at: cb, of: newMember)
        count += 1
        return nil
    }
    /// Hangs a new branch with critbit `cb` just above the first node
    /// whose critbit exceeds `cb` (positions strictly increase along any
    /// root-to-leaf path), adopting `leaf` on `member`'s side.
    private mutating func splice(_ leaf: Int32, at cb: Int, of member: Element) {
        var parent: Int32 = -1
        var side = false
        var p = root
        nodes.withUnsafeBufferPointer { buf in
            while p >= 0, Int(buf[Int(p)].critbit) < cb {
                parent = p
                side = member.critbit(at: Int(buf[Int(p)].critbit))
                p = side ? buf[Int(p)].right : buf[Int(p)].left
            }
        }
        let branch = Int32(nodes.count)
        nodes.append(member.critbit(at: cb)
            ? (critbit: Int32(cb), left: p, right: leaf)
            : (critbit: Int32(cb), left: leaf, right: p))
        if parent < 0 { root = branch }
        else if side { nodes[Int(parent)].right = branch }
        else { nodes[Int(parent)].left = branch }
    }
    @discardableResult
    public mutating func remove(_ member: Element) -> Element? {
        guard count > 0 else { return nil }
        // walk to the leaf remembering the two links above it
        var grand: Int32 = -1
        var grandSide = false
        var parent: Int32 = -1
        var parentSide = false
        var p = root
        nodes.withUnsafeBufferPointer { buf in
            while p >= 0 {
                (grand, grandSide) = (parent, parentSide)
                parent = p
                parentSide = member.critbit(at: Int(buf[Int(p)].critbit))
                p = parentSide ? buf[Int(p)].right : buf[Int(p)].left
            }
        }
        guard let found = elements[Int(~p)], Element.critbitAt(found, member) == nil else {
            return nil
        }
        elements[Int(~p)] = nil // tombstone; the branch above becomes unreachable
        count -= 1
        if count == 0 {         // reclaim tombstones wholesale
            elements.removeAll(keepingCapacity: true)
            nodes.removeAll(keepingCapacity: true)
        } else {
            let sibling = parentSide ? nodes[Int(parent)].left : nodes[Int(parent)].right
            if grand < 0 { root = sibling }
            else if grandSide { nodes[Int(grand)].right = sibling }
            else { nodes[Int(grand)].left = sibling }
        }
        return found
    }

    /// Union by tree merge: disjoint key ranges are block-copied whole,
    /// so this beats inserting `other`'s elements one by one, and the
    /// result is freshly compacted (no tombstones).  Existing members
    /// win collisions, as with `Set`.  The result's `insertionOrder()`
    /// reflects merge traversal order, not the operands' orders.
    public func union(_ other: Self) -> Self {
        guard count > 0 else { return other }
        guard other.count > 0 else { return self }
        var result = Self()
        result.elements.reserveCapacity(count + other.count)
        result.nodes.reserveCapacity(count + other.count)
        var dup = 0
        result.root = Self.merge(
            self, root, firstLeaf(under: root),
            other, other.root, other.firstLeaf(under: other.root),
            into: &result, &dup)
        result.count = count + other.count - dup
        return result
    }
    public mutating func formUnion(_ other: Self) {
        self = union(other)
    }
    public func intersection(_ other: Self) -> Self {
        var result = Self()
        for e in self where other.contains(e) { result.insert(e) }
        return result
    }
    public mutating func formIntersection(_ other: Self) {
        self = intersection(other)
    }
    public func symmetricDifference(_ other: Self) -> Self {
        var result = Self()
        for e in self where !other.contains(e) { result.insert(e) }
        for e in other where !self.contains(e) { result.insert(e) }
        return result
    }
    public mutating func formSymmetricDifference(_ other: Self) {
        self = symmetricDifference(other)
    }

    /// Two sets are equal iff they contain the same members; canonical
    /// tree shape makes both traversals comparable element by element.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count
            && zip(lhs, rhs).allSatisfy { Element.critbitAt($0, $1) == nil }
    }
}

extension CBASet where Element: StringProtocol {
    /// Returns the subset of elements that begin with `prefix`.
    ///
    /// Locating the subtree costs O(k) in the prefix length; unlike
    /// ``CBTSet/prefix(_:)`` the result cannot share storage, so its
    /// subtree is copied — O(m) in the result size, tombstone-free.
    public func prefix(_ prefix: Element) -> CBASet {
        guard count > 0, !prefix.isEmpty else {
            return prefix.isEmpty ? self : CBASet()
        }
        let prefixBits = prefix.critbitWidth
        var p = root
        while p >= 0, Int(nodes[Int(p)].critbit) < prefixBits {
            let node = nodes[Int(p)]
            p = prefix.critbit(at: Int(node.critbit)) ? node.right : node.left
        }
        if let cb = Element.critbitAt(firstLeaf(under: p), prefix), cb < prefixBits {
            return CBASet()
        }
        var result = CBASet()
        result.root = copySubtree(p, into: &result)
        result.count = result.elements.count
        return result
    }
}

extension CBASet {
    /// Returns the elements in insertion order — a free by-product of the
    /// append-only storage, O(1) to obtain and skipping tombstones lazily.
    ///
    /// "Insertion" means the append that made the element a member:
    /// `update(with:)` replaces in place and keeps the original position,
    /// while remove-then-insert moves the element to the end.  Removing
    /// the last member resets the storage, so the order restarts.
    public func insertionOrder() -> some Sequence<Element> {
        elements.lazy.compactMap { $0 }
    }
}

extension CBASet: Hashable where Element: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(count)
        for e in self { hasher.combine(e) }
    }
}

extension CBASet: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        "[" + self.map { String(reflecting: $0) }.joined(separator: ", ") + "]"
    }
    public var debugDescription: String { "CBASet(\(description))" }
}

extension CBASet: Encodable where Element: Encodable {
    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        for e in self { try container.encode(e) }
    }
}

extension CBASet: Decodable where Element: Decodable {
    public init(from decoder: Decoder) throws {
        self.init()
        var container = try decoder.unkeyedContainer()
        while !container.isAtEnd {
            insert(try container.decode(Element.self))
        }
    }
}
