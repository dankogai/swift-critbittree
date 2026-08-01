//
//  CBASet.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

/// A set backed by a crit-bit tree stored in flat arrays.
///
/// Same semantics as ``CBTSet`` — sorted deterministic iteration,
/// bitwise member identity — but the tree lives in contiguous arrays
/// instead of individually allocated nodes, so insertion and removal
/// never allocate beyond array growth.  Branch storage is *adaptive*
/// (``CBANodes``): pointer and critbit widths start at 8 bits and
/// widen independently only when the set grows or keys lengthen, so
/// small sets of short keys are tiny.
///
/// Storage is append-only and in insertion order: removal tombstones
/// the element (`nil`) and unlinks its branch, trading a little memory
/// for never paying per-node (de)allocation.  Removing the last member
/// resets the arrays, reclaiming tombstones.  Value semantics come from
/// `Array`'s copy-on-write: copies share storage until mutated.
public struct CBASet<Element: CritBitAvailable> {
    /// Tree pointers: `p >= 0` is an index into `nodes`; `p < 0` is a
    /// leaf, the element at `elements[~p]`.
    var elements: [Element?] = []
    var nodes = CBANodes()
    var root: Int = 0   // meaningless while count == 0
    public private(set) var count: Int = 0
    public init() {}
}

extension CBASet {
    /// The element index of the leaf reached by walking `member`'s bits.
    /// Only valid while the set is non-empty.
    func nearestLeafIndex(to member: Element) -> Int {
        nodes.nearestLeaf(key: member, root: root)
    }
    /// The leftmost leaf under `p`: the subtree's minimum element.
    func firstLeaf(under p: Int) -> Element {
        var p = p
        while p >= 0 { p = nodes.left(p) }
        return elements[~p]!
    }
    /// Compacts the subtree at `p` into `result`'s arrays, returning the
    /// encoded pointer of the copy.
    func copySubtree(_ p: Int, into result: inout CBASet) -> Int {
        guard p >= 0 else {
            result.elements.append(elements[~p]!)
            return ~(result.elements.count - 1)
        }
        let left = copySubtree(nodes.left(p), into: &result)
        let right = copySubtree(nodes.right(p), into: &result)
        return result.nodes.append(critbit: nodes.critbit(p), left: left, right: right)
    }
    /// Merges two valid trees into `result`, preferring `a`'s element on
    /// bitwise collisions (which `dup` counts).  `la`/`lb` are the
    /// subtrees' leftmost leaves, standing in for their prefixes; where
    /// the key ranges are disjoint, whole subtrees are block-copied via
    /// `copySubtree` with no per-element walking.
    static func merge(
        _ a: CBASet, _ pa: Int, _ la: Element,
        _ b: CBASet, _ pb: Int, _ lb: Element,
        into result: inout CBASet, _ dup: inout Int
    ) -> Int {
        let ca = pa >= 0 ? a.nodes.critbit(pa) : Int.max
        let cb = pb >= 0 ? b.nodes.critbit(pb) : Int.max
        let d = Element.critbitAt(la, lb) ?? Int.max
        if d == .max, pa < 0, pb < 0 {
            // two bitwise-equal leaves: collision, keep a's
            dup += 1
            result.elements.append(a.elements[~pa]!)
            return ~(result.elements.count - 1)
        }
        if d < ca, d < cb {
            // the trees diverge before either branches: block-copy both
            let na = a.copySubtree(pa, into: &result)
            let nb = b.copySubtree(pb, into: &result)
            return la.critbit(at: d)
                ? result.nodes.append(critbit: d, left: nb, right: na)
                : result.nodes.append(critbit: d, left: na, right: nb)
        }
        if ca == cb {
            // same prefix, same branch point: merge sides pairwise
            let (al, ar) = (a.nodes.left(pa), a.nodes.right(pa))
            let (bl, br) = (b.nodes.left(pb), b.nodes.right(pb))
            let left = merge(a, al, la, b, bl, lb, into: &result, &dup)
            let right = merge(a, ar, a.firstLeaf(under: ar),
                              b, br, b.firstLeaf(under: br), into: &result, &dup)
            return result.nodes.append(critbit: ca, left: left, right: right)
        }
        if ca < cb {
            // b's whole range fits on one side of a's branch
            let (al, ar) = (a.nodes.left(pa), a.nodes.right(pa))
            let left: Int, right: Int
            if lb.critbit(at: ca) {
                left = a.copySubtree(al, into: &result)
                right = merge(a, ar, a.firstLeaf(under: ar), b, pb, lb,
                              into: &result, &dup)
            } else {
                left = merge(a, al, la, b, pb, lb, into: &result, &dup)
                right = a.copySubtree(ar, into: &result)
            }
            return result.nodes.append(critbit: ca, left: left, right: right)
        }
        // a's whole range fits on one side of b's branch
        let (bl, br) = (b.nodes.left(pb), b.nodes.right(pb))
        let left: Int, right: Int
        if la.critbit(at: cb) {
            left = b.copySubtree(bl, into: &result)
            right = merge(a, pa, la, b, br, b.firstLeaf(under: br),
                          into: &result, &dup)
        } else {
            left = merge(a, pa, la, b, bl, lb, into: &result, &dup)
            right = b.copySubtree(br, into: &result)
        }
        return result.nodes.append(critbit: cb, left: left, right: right)
    }
}

extension CBASet: Sequence {
    public struct Iterator: IteratorProtocol {
        let elements: [Element?]
        let nodes: CBANodes
        var stack: [Int]
        public mutating func next() -> Element? {
            while let p = stack.popLast() {
                guard p >= 0 else { return elements[~p]! }
                stack.append(nodes.right(p))
                stack.append(nodes.left(p))
            }
            return nil
        }
    }
    public func makeIterator() -> Iterator {
        Iterator(elements: elements, nodes: nodes, stack: count > 0 ? [root] : [])
    }
    public var underestimatedCount: Int { count }
}

extension CBASet: Collection {
    /// A position: the element's storage index and value plus the
    /// traversal stack poised after it.  Indices compare by their
    /// elements' bit order — O(k), no stored ordinal — so an index can
    /// be built directly for a key.
    public struct Index: Comparable {
        var stack: [Int]
        var entry: Int          // element storage index; -1 past the end
        var element: Element?   // nil marks endIndex, which sorts greatest
        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.element, rhs.element) {
            case (nil, nil): return true
            case (let a?, let b?): return Element.critbitAt(a, b) == nil
            default: return false
            }
        }
        public static func < (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.element, rhs.element) {
            case (nil, _): return false
            case (_?, nil): return true
            case (let a?, let b?):
                guard let cb = Element.critbitAt(a, b) else { return false }
                return b.critbit(at: cb)    // a clear, b set ⇒ a < b
            }
        }
    }
    /// Descends to the next leaf, leaving the stack poised after it.
    private func settle(_ stack: inout [Int]) -> Int {
        while let p = stack.popLast() {
            guard p >= 0 else { return ~p }
            stack.append(nodes.right(p))
            stack.append(nodes.left(p))
        }
        return -1
    }
    private func makeIndex(_ stack: [Int], _ entry: Int) -> Index {
        Index(stack: stack, entry: entry, element: entry >= 0 ? elements[entry] : nil)
    }
    public var startIndex: Index {
        var stack = count > 0 ? [root] : []
        let entry = settle(&stack)
        return makeIndex(stack, entry)
    }
    public var endIndex: Index { Index(stack: [], entry: -1, element: nil) }
    public subscript(position: Index) -> Element { elements[position.entry]! }
    public func index(after i: Index) -> Index {
        var stack = i.stack
        let entry = settle(&stack)
        return makeIndex(stack, entry)
    }
    /// The position of `member`, built by a single O(k) walk — pushing
    /// the right subtree whenever the walk goes left, so the resulting
    /// index iterates onward correctly.
    public func firstIndex(of member: Element) -> Index? {
        guard count > 0 else { return nil }
        var stack: [Int] = []
        var p = root
        while p >= 0 {
            if member.critbit(at: nodes.critbit(p)) {
                p = nodes.right(p)
            } else {
                stack.append(nodes.right(p))
                p = nodes.left(p)
            }
        }
        let entry = ~p
        guard let found = elements[entry], Element.critbitAt(found, member) == nil else {
            return nil
        }
        return Index(stack: stack, entry: entry, element: found)
    }
}

extension CBASet {
    /// Removes and returns the element at `position`.
    @discardableResult
    public mutating func remove(at position: Index) -> Element {
        remove(position.element!)!
    }
    /// Removes and returns the minimum element, or `nil` if empty.
    public mutating func popFirst() -> Element? {
        guard let first else { return nil }
        return remove(first)
    }
    /// Removes and returns the minimum element; the set must not be empty.
    @discardableResult
    public mutating func removeFirst() -> Element {
        remove(first!)!
    }
    /// Returns a set with the elements that satisfy `isIncluded`,
    /// like `Set.filter`.
    public func filter(_ isIncluded: (Element) throws -> Bool) rethrows -> Self {
        var result = Self()
        for e in self where try isIncluded(e) { result.insert(e) }
        return result
    }
    public init(minimumCapacity: Int) {
        self.init()
        capacity = minimumCapacity
    }
    public mutating func reserveCapacity(_ minimumCapacity: Int) {
        capacity = minimumCapacity
    }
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
            root = ~(elements.count - 1)
            count = 1
            return (true, newMember)
        }
        let nearest = elements[nearestLeafIndex(to: newMember)]!
        guard let cb = Element.critbitAt(newMember, nearest) else {
            return (false, nearest)
        }
        elements.append(newMember)
        splice(~(elements.count - 1), at: cb, of: newMember)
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
        splice(~(elements.count - 1), at: cb, of: newMember)
        count += 1
        return nil
    }
    /// Hangs a new branch with critbit `cb` just above the first node
    /// whose critbit exceeds `cb` (positions strictly increase along any
    /// root-to-leaf path), adopting `leaf` on `member`'s side.
    private mutating func splice(_ leaf: Int, at cb: Int, of member: Element) {
        let (parent, side, below) = nodes.spliceWalk(key: member, root: root, bound: cb)
        let branch = member.critbit(at: cb)
            ? nodes.append(critbit: cb, left: below, right: leaf)
            : nodes.append(critbit: cb, left: leaf, right: below)
        if parent < 0 { root = branch }
        else if side { nodes.setRight(parent, to: branch) }
        else { nodes.setLeft(parent, to: branch) }
    }
    @discardableResult
    public mutating func remove(_ member: Element) -> Element? {
        guard count > 0 else { return nil }
        let w = nodes.removeWalk(key: member, root: root)
        guard let found = elements[w.element], Element.critbitAt(found, member) == nil else {
            return nil
        }
        elements[w.element] = nil   // tombstone; the branch above becomes unreachable
        count -= 1
        if count == 0 {             // reclaim tombstones wholesale
            elements.removeAll(keepingCapacity: true)
            nodes.removeAll(keepingCapacity: true)
        } else {
            let sibling = w.parentSide ? nodes.left(w.parent) : nodes.right(w.parent)
            if w.grand < 0 { root = sibling }
            else if w.grandSide { nodes.setRight(w.grand, to: sibling) }
            else { nodes.setLeft(w.grand, to: sibling) }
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
        result.capacity = count + other.count
        result.maxCritbit = Swift.max(maxCritbit, other.maxCritbit)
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
        while p >= 0, nodes.critbit(p) < prefixBits {
            p = prefix.critbit(at: nodes.critbit(p)) ? nodes.right(p) : nodes.left(p)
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
    /// The number of elements the set can hold without reallocating.
    /// Setting it reserves storage *and* presets the adaptive pointer
    /// width for that many elements, so a set whose size is known in
    /// advance skips the intermediate width upgrades.  Storage never
    /// shrinks: setting a smaller value has no effect.
    public var capacity: Int {
        get { elements.capacity }
        set {
            elements.reserveCapacity(newValue)
            nodes.preset(capacity: newValue)
        }
    }
    /// The largest critical-bit position representable without another
    /// width upgrade.  Setting it presets the critbit width when the
    /// longest key is known in advance — e.g. `maxCritbit = 8 * bytes`
    /// for string keys of at most `bytes` UTF-8 bytes.  Never shrinks.
    public var maxCritbit: Int {
        get { nodes.critbitMax }
        set { nodes.preset(maxCritbit: newValue) }
    }
    /// Creates a set from a sequence, presetting storage from the
    /// sequence's (underestimated) count.
    public init<S: Sequence>(_ sequence: S) where S.Element == Element {
        self.init()
        capacity = sequence.underestimatedCount
        for e in sequence { insert(e) }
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

extension CBASet: Sendable where Element: Sendable {}

extension CBASet: CustomReflectable {
    public var customMirror: Mirror {
        Mirror(self, unlabeledChildren: Array(self), displayStyle: .set)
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
