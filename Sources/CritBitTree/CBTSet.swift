//
//  CBTSet.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

/// A set backed by a crit-bit tree.
///
/// `CBTSet` offers the same API as `Set` via `SetAlgebra` and `Sequence`,
/// with two behavioral differences:
///
/// - Iteration order is deterministic and sorted: strings by UTF-8
///   byte order, integers and floating-point values numerically
///   (signed integers store their sign bit flipped, floats use the
///   IEEE `totalOrder` mapping, so negatives come first as expected).
/// - Member identity is bitwise — two elements are the same member iff
///   `Element.critbitAt` finds no differing bit.  For `String` this is
///   UTF-8 byte equality, which is finer-grained than `==` (canonically
///   equivalent but differently composed strings are distinct members).
public struct CBTSet<Element: CritBitAvailable> {
    indirect enum Node {
        case leaf(Element)
        /// critbit position, subtree with that bit clear, subtree with it set
        case branch(Int, Node, Node)
    }
    var root: Node? = nil
    public private(set) var count: Int = 0
    public init() {}
}

extension CBTSet.Node {
    /// The leaf reached by choosing the direction of `key`'s bit at every
    /// branch.  If `key` is a member, this finds it; the walk never
    /// compares whole keys, only single bits.
    func nearestLeaf(to key: Element) -> Element {
        switch self {
        case .leaf(let e): return e
        case .branch(let c, let l, let r):
            return (key.critbit(at: c) ? r : l).nearestLeaf(to: key)
        }
    }
    /// The leftmost leaf: the minimum element of the subtree.
    var firstLeaf: Element {
        switch self {
        case .leaf(let e): return e
        case .branch(_, let l, _): return l.firstLeaf
        }
    }
    /// Splices a new leaf for `key` into the tree, where `cb` is the
    /// critical bit between `key` and its nearest leaf.  Because critbit
    /// positions strictly increase along any root-to-leaf path, the new
    /// branch belongs just above the first node whose critbit exceeds `cb`.
    func inserting(_ key: Element, at cb: Int) -> Self {
        switch self {
        case .branch(let c, let l, let r) where c < cb:
            return key.critbit(at: c)
                ? .branch(c, l, r.inserting(key, at: cb))
                : .branch(c, l.inserting(key, at: cb), r)
        default:
            return key.critbit(at: cb)
                ? .branch(cb, self, .leaf(key))
                : .branch(cb, .leaf(key), self)
        }
    }
    /// Replaces the nearest leaf to `key` with `key`.  Only valid when
    /// that leaf is already known to be a bitwise match.
    func replacingNearestLeaf(with key: Element) -> Self {
        switch self {
        case .leaf: return .leaf(key)
        case .branch(let c, let l, let r):
            return key.critbit(at: c)
                ? .branch(c, l, r.replacingNearestLeaf(with: key))
                : .branch(c, l.replacingNearestLeaf(with: key), r)
        }
    }
    /// Removes `key` if present.  A branch whose child collapses is
    /// replaced by its other child, so no single-child branches remain.
    func removing(_ key: Element) -> (node: Self?, removed: Element?) {
        switch self {
        case .leaf(let e):
            return Element.critbitAt(e, key) == nil ? (nil, e) : (self, nil)
        case .branch(let c, let l, let r):
            if key.critbit(at: c) {
                let (node, removed) = r.removing(key)
                guard removed != nil else { return (self, nil) }
                return (node.map { .branch(c, l, $0) } ?? l, removed)
            } else {
                let (node, removed) = l.removing(key)
                guard removed != nil else { return (self, nil) }
                return (node.map { .branch(c, $0, r) } ?? r, removed)
            }
        }
    }
}

extension CBTSet.Node {
    /// The number of elements in the subtree.
    var leafCount: Int {
        switch self {
        case .leaf: return 1
        case .branch(_, let l, let r): return l.leafCount + r.leafCount
        }
    }
}

extension CBTSet.Node {
    /// The branch's critbit, or `Int.max` for a leaf (a leaf "branches"
    /// past every bit).
    var critbitOrMax: Int {
        switch self {
        case .leaf: return Int.max
        case .branch(let c, _, _): return c
        }
    }
    /// Merges two valid crit-bit trees into one, preferring `a`'s
    /// element on bitwise collisions (which `dup` counts).
    ///
    /// `la`/`lb` are the trees' leftmost leaves, standing in for their
    /// prefixes: every leaf under a node agrees on all bits before the
    /// node's critbit.  Where the trees' key ranges are disjoint, whole
    /// subtrees are linked in as-is — no recursion, full sharing.
    static func merged(
        _ a: Self, _ la: Element, _ b: Self, _ lb: Element, _ dup: inout Int
    ) -> Self {
        let ca = a.critbitOrMax
        let cb = b.critbitOrMax
        let d = Element.critbitAt(la, lb) ?? Int.max
        if d == .max, ca == .max, cb == .max {
            // two bitwise-equal leaves: collision, keep a's
            dup += 1
            return a
        }
        if d < ca, d < cb {
            // the trees diverge before either branches, so every a-leaf
            // first differs from every b-leaf at d: link, don't recurse
            return la.critbit(at: d) ? .branch(d, b, a) : .branch(d, a, b)
        }
        if ca == cb, case .branch(_, let al, let ar) = a,
                     case .branch(_, let bl, let br) = b {
            // same prefix, same branch point: merge sides pairwise
            return .branch(ca,
                merged(al, la, bl, lb, &dup),
                merged(ar, ar.firstLeaf, br, br.firstLeaf, &dup))
        }
        if ca < cb, case .branch(_, let al, let ar) = a {
            // b's whole range fits on one side of a's branch
            return lb.critbit(at: ca)
                ? .branch(ca, al, merged(ar, ar.firstLeaf, b, lb, &dup))
                : .branch(ca, merged(al, la, b, lb, &dup), ar)
        }
        guard case .branch(_, let bl, let br) = b else {
            fatalError("unreachable: at least one side must be a branch")
        }
        // a's whole range fits on one side of b's branch
        return la.critbit(at: cb)
            ? .branch(cb, bl, merged(a, la, br, br.firstLeaf, &dup))
            : .branch(cb, merged(a, la, bl, lb, &dup), br)
    }
}

extension CBTSet where Element: StringProtocol {
    /// Returns the subset of elements that begin with `prefix`.
    ///
    /// All elements sharing a prefix occupy one contiguous subtree, so
    /// locating it costs O(k) in the length of the prefix — independent
    /// of the number of elements — and the result *shares* that subtree
    /// with `self` (counting its elements is O(m) in the result size).
    /// The empty prefix returns the whole set.
    public func prefix(_ prefix: Element) -> CBTSet {
        guard let root, !prefix.isEmpty else {
            return prefix.isEmpty ? self : CBTSet()
        }
        let prefixBits = prefix.critbitWidth
        // walk by the prefix's bits until every leaf below agrees on
        // all of the prefix's bit positions
        var node = root
        while case .branch(let c, let l, let r) = node, c < prefixBits {
            node = prefix.critbit(at: c) ? r : l
        }
        // the subtree's leaves are bit-identical up to prefixBits, so
        // checking one of them against the prefix checks them all
        if let cb = Element.critbitAt(node.firstLeaf, prefix), cb < prefixBits {
            return CBTSet()
        }
        var result = CBTSet()
        result.root = node
        result.count = node.leafCount
        return result
    }
}

extension CBTSet: Sequence {
    public struct Iterator: IteratorProtocol {
        var stack: [CBTSet.Node]
        public mutating func next() -> Element? {
            while let node = stack.popLast() {
                switch node {
                case .leaf(let e): return e
                case .branch(_, let l, let r):
                    stack.append(r)
                    stack.append(l)
                }
            }
            return nil
        }
    }
    public func makeIterator() -> Iterator {
        Iterator(stack: root.map { [$0] } ?? [])
    }
    public var underestimatedCount: Int { count }
}

extension CBTSet: Collection {
    /// A position: the element there plus the traversal stack poised
    /// after it.  Indices compare by their elements' bit order — O(k),
    /// no stored ordinal — so an index can be built directly for a key.
    public struct Index: Comparable {
        var stack: [CBTSet.Node]
        var current: Element?   // nil marks endIndex, which sorts greatest
        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.current, rhs.current) {
            case (nil, nil): return true
            case (let a?, let b?): return Element.critbitAt(a, b) == nil
            default: return false
            }
        }
        public static func < (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.current, rhs.current) {
            case (nil, _): return false
            case (_?, nil): return true
            case (let a?, let b?):
                guard let cb = Element.critbitAt(a, b) else { return false }
                return b.critbit(at: cb)    // a clear, b set ⇒ a < b
            }
        }
    }
    /// Descends to the next leaf, leaving the stack poised after it.
    private static func settle(_ stack: inout [Node]) -> Element? {
        while let node = stack.popLast() {
            switch node {
            case .leaf(let e): return e
            case .branch(_, let l, let r):
                stack.append(r)
                stack.append(l)
            }
        }
        return nil
    }
    public var startIndex: Index {
        var stack = root.map { [$0] } ?? []
        let current = Self.settle(&stack)
        return Index(stack: stack, current: current)
    }
    public var endIndex: Index { Index(stack: [], current: nil) }
    public subscript(position: Index) -> Element { position.current! }
    public func index(after i: Index) -> Index {
        var stack = i.stack
        let current = Self.settle(&stack)
        return Index(stack: stack, current: current)
    }
    /// The position of `member`, built by a single O(k) walk — pushing
    /// the right subtree whenever the walk goes left, so the resulting
    /// index iterates onward correctly.
    public func firstIndex(of member: Element) -> Index? {
        guard let root else { return nil }
        var stack: [Node] = []
        var node = root
        while true {
            switch node {
            case .leaf(let e):
                guard Element.critbitAt(e, member) == nil else { return nil }
                return Index(stack: stack, current: e)
            case .branch(let c, let l, let r):
                if member.critbit(at: c) {
                    node = r
                } else {
                    stack.append(r)
                    node = l
                }
            }
        }
    }
}

extension CBTSet: SetAlgebra {
    public var isEmpty: Bool { root == nil }
    /// The minimum element (in bit-lexicographic order), or `nil` if empty.
    public var first: Element? { root?.firstLeaf }

    public func contains(_ member: Element) -> Bool {
        guard let root else { return false }
        return Element.critbitAt(member, root.nearestLeaf(to: member)) == nil
    }
    @discardableResult
    public mutating func insert(_ newMember: Element) -> (inserted: Bool, memberAfterInsert: Element) {
        guard let root else {
            self.root = .leaf(newMember)
            count = 1
            return (true, newMember)
        }
        let nearest = root.nearestLeaf(to: newMember)
        guard let cb = Element.critbitAt(newMember, nearest) else {
            return (false, nearest)
        }
        self.root = root.inserting(newMember, at: cb)
        count += 1
        return (true, newMember)
    }
    @discardableResult
    public mutating func update(with newMember: Element) -> Element? {
        guard let root else {
            self.root = .leaf(newMember)
            count = 1
            return nil
        }
        let nearest = root.nearestLeaf(to: newMember)
        guard let cb = Element.critbitAt(newMember, nearest) else {
            self.root = root.replacingNearestLeaf(with: newMember)
            return nearest
        }
        self.root = root.inserting(newMember, at: cb)
        count += 1
        return nil
    }
    @discardableResult
    public mutating func remove(_ member: Element) -> Element? {
        guard let root else { return nil }
        let (node, removed) = root.removing(member)
        if removed != nil {
            self.root = node
            count -= 1
        }
        return removed
    }

    public func union(_ other: Self) -> Self {
        var result = self
        result.formUnion(other)
        return result
    }
    /// Union by tree merge: O(k) where the operands' key ranges are
    /// disjoint (whole subtrees are shared, not copied), degrading
    /// gracefully toward O(n + m) as they interleave — far cheaper than
    /// inserting `other`'s elements one by one.  Existing members win
    /// collisions, as with `Set`.
    public mutating func formUnion(_ other: Self) {
        guard let mine = root else {
            self = other
            return
        }
        guard let theirs = other.root else { return }
        var dup = 0
        root = .merged(mine, mine.firstLeaf, theirs, theirs.firstLeaf, &dup)
        count += other.count - dup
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

    /// Two sets are equal iff they contain the same members.  A crit-bit
    /// tree's shape is canonical for its key set, so both traversals are
    /// in the same order and can be compared element by element.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count
            && zip(lhs, rhs).allSatisfy { Element.critbitAt($0, $1) == nil }
    }
}

extension CBTSet {
    /// Removes and returns the element at `position`.
    @discardableResult
    public mutating func remove(at position: Index) -> Element {
        remove(position.current!)!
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
    /// For API parity with `Set`: a node tree allocates per element, so
    /// capacity always equals `count` and reservation is a no-op.
    public var capacity: Int { count }
    public init(minimumCapacity: Int) { self.init() }
    public mutating func reserveCapacity(_ minimumCapacity: Int) {}
}

extension CBTSet.Node: Sendable where Element: Sendable {}
extension CBTSet: Sendable where Element: Sendable {}

extension CBTSet: CustomReflectable {
    public var customMirror: Mirror {
        Mirror(self, unlabeledChildren: Array(self), displayStyle: .set)
    }
}

extension CBTSet: Hashable where Element: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(count)
        for e in self { hasher.combine(e) }
    }
}

extension CBTSet: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        "[" + self.map { String(reflecting: $0) }.joined(separator: ", ") + "]"
    }
    public var debugDescription: String { "CBTSet(\(description))" }
}

extension CBTSet: Encodable where Element: Encodable {
    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        for e in self { try container.encode(e) }
    }
}

extension CBTSet: Decodable where Element: Decodable {
    public init(from decoder: Decoder) throws {
        self.init()
        var container = try decoder.unkeyedContainer()
        while !container.isAtEnd {
            insert(try container.decode(Element.self))
        }
    }
}
