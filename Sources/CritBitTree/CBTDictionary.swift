//
//  CBTDictionary.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

/// A dictionary backed by a crit-bit tree.
///
/// `CBTDictionary` offers the same API as `Dictionary`, with the same
/// differences from the built-in type as ``CBTSet``:
///
/// - Iteration is deterministic, in ascending bit-lexicographic key order.
/// - Key identity is bitwise (`Key.critbitAt` finds no differing bit),
///   which for `String` keys is UTF-8 byte equality.
///
/// Only the key is constrained (to `CritBitAvailable`); values can be of
/// any type, just like `Dictionary`.
public struct CBTDictionary<Key: CritBitAvailable, Value> {
    public typealias Element = (key: Key, value: Value)
    indirect enum Node {
        case leaf(Key, Value)
        /// critbit position, subtree with that bit clear, subtree with it set
        case branch(Int, Node, Node)
    }
    var root: Node? = nil
    public private(set) var count: Int = 0
    public init() {}
}

extension CBTDictionary.Node {
    /// The leaf reached by choosing the direction of `key`'s bit at every
    /// branch.  If `key` is present, this finds its leaf.
    func nearestLeaf(to key: Key) -> CBTDictionary<Key, Value>.Element {
        switch self {
        case .leaf(let k, let v): return (k, v)
        case .branch(let c, let l, let r):
            return (key.critbit(at: c) ? r : l).nearestLeaf(to: key)
        }
    }
    /// The leftmost leaf: the entry with the minimum key.
    var firstLeaf: CBTDictionary<Key, Value>.Element {
        switch self {
        case .leaf(let k, let v): return (k, v)
        case .branch(_, let l, _): return l.firstLeaf
        }
    }
    /// Splices a new leaf into the tree; `cb` is the critical bit between
    /// `key` and its nearest leaf's key.  The new branch belongs just
    /// above the first node whose critbit exceeds `cb`.
    func inserting(_ key: Key, _ value: Value, at cb: Int) -> Self {
        switch self {
        case .branch(let c, let l, let r) where c < cb:
            return key.critbit(at: c)
                ? .branch(c, l, r.inserting(key, value, at: cb))
                : .branch(c, l.inserting(key, value, at: cb), r)
        default:
            return key.critbit(at: cb)
                ? .branch(cb, self, .leaf(key, value))
                : .branch(cb, .leaf(key, value), self)
        }
    }
    /// Replaces the value of the nearest leaf to `key`.  Only valid when
    /// that leaf's key is already known to be a bitwise match.
    func updatingNearestLeaf(to value: Value, for key: Key) -> Self {
        switch self {
        case .leaf(let k, _): return .leaf(k, value)
        case .branch(let c, let l, let r):
            return key.critbit(at: c)
                ? .branch(c, l, r.updatingNearestLeaf(to: value, for: key))
                : .branch(c, l.updatingNearestLeaf(to: value, for: key), r)
        }
    }
    /// Removes `key`'s leaf if present; a branch whose child collapses is
    /// replaced by its other child.
    func removing(_ key: Key) -> (node: Self?, removed: Value?) {
        switch self {
        case .leaf(let k, let v):
            return Key.critbitAt(k, key) == nil ? (nil, v) : (self, nil)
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
    /// Transforms every value while sharing the tree shape — the result
    /// has identical structure, so this is O(n) with no re-insertion.
    func mapValues<T>(_ transform: (Value) throws -> T) rethrows -> CBTDictionary<Key, T>.Node {
        switch self {
        case .leaf(let k, let v): return .leaf(k, try transform(v))
        case .branch(let c, let l, let r):
            return .branch(c, try l.mapValues(transform), try r.mapValues(transform))
        }
    }
}

extension CBTDictionary.Node {
    /// The number of entries in the subtree.
    var leafCount: Int {
        switch self {
        case .leaf: return 1
        case .branch(_, let l, let r): return l.leafCount + r.leafCount
        }
    }
}

extension CBTDictionary where Key: StringProtocol {
    /// Returns the sub-dictionary of entries whose keys begin with `prefix`.
    ///
    /// All keys sharing a prefix occupy one contiguous subtree, so
    /// locating it costs O(k) in the length of the prefix — independent
    /// of the number of entries — and the result *shares* that subtree
    /// with `self` (counting its entries is O(m) in the result size).
    /// The empty prefix returns the whole dictionary.
    public func prefix(_ prefix: Key) -> CBTDictionary {
        guard let root, !prefix.isEmpty else {
            return prefix.isEmpty ? self : CBTDictionary()
        }
        let prefixBits = prefix.critbitWidth
        // walk by the prefix's bits until every leaf below agrees on
        // all of the prefix's bit positions
        var node = root
        while case .branch(let c, let l, let r) = node, c < prefixBits {
            node = prefix.critbit(at: c) ? r : l
        }
        // the subtree's keys are bit-identical up to prefixBits, so
        // checking one of them against the prefix checks them all
        if let cb = Key.critbitAt(node.firstLeaf.key, prefix), cb < prefixBits {
            return CBTDictionary()
        }
        var result = CBTDictionary()
        result.root = node
        result.count = node.leafCount
        return result
    }
}

extension CBTDictionary: Sequence {
    public struct Iterator: IteratorProtocol {
        var stack: [CBTDictionary.Node]
        public mutating func next() -> Element? {
            while let node = stack.popLast() {
                switch node {
                case .leaf(let k, let v): return (k, v)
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

extension CBTDictionary: Collection {
    /// A position: the entry there plus the traversal stack poised
    /// after it.  Indices compare by their keys' bit order — O(k), no
    /// stored ordinal — so an index can be built directly for a key.
    public struct Index: Comparable {
        var stack: [CBTDictionary.Node]
        var current: Element?   // nil marks endIndex, which sorts greatest
        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.current, rhs.current) {
            case (nil, nil): return true
            case (let a?, let b?): return Key.critbitAt(a.key, b.key) == nil
            default: return false
            }
        }
        public static func < (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.current, rhs.current) {
            case (nil, _): return false
            case (_?, nil): return true
            case (let a?, let b?):
                guard let cb = Key.critbitAt(a.key, b.key) else { return false }
                return b.key.critbit(at: cb)    // a clear, b set ⇒ a < b
            }
        }
    }
    /// Descends to the next leaf, leaving the stack poised after it.
    private static func settle(_ stack: inout [Node]) -> Element? {
        while let node = stack.popLast() {
            switch node {
            case .leaf(let k, let v): return (k, v)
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
    /// The position of `key`'s entry, built by a single O(k) walk —
    /// pushing the right subtree whenever the walk goes left, so the
    /// resulting index iterates onward correctly.
    public func index(forKey key: Key) -> Index? {
        guard let root else { return nil }
        var stack: [Node] = []
        var node = root
        while true {
            switch node {
            case .leaf(let k, let v):
                guard Key.critbitAt(k, key) == nil else { return nil }
                return Index(stack: stack, current: (k, v))
            case .branch(let c, let l, let r):
                if key.critbit(at: c) {
                    node = r
                } else {
                    stack.append(r)
                    node = l
                }
            }
        }
    }
    /// Removes and returns the entry at `position`.
    @discardableResult
    public mutating func remove(at position: Index) -> Element {
        let entry = position.current!
        removeValue(forKey: entry.key)
        return entry
    }
    /// Removes and returns the entry with the minimum key, or `nil`.
    public mutating func popFirst() -> Element? {
        guard let first else { return nil }
        removeValue(forKey: first.key)
        return first
    }
}

extension CBTDictionary {
    public var isEmpty: Bool { root == nil }
    /// The entry with the minimum key (in bit-lexicographic order).
    public var first: Element? { root?.firstLeaf }
    /// A view of the keys, in ascending bit-lexicographic order, with
    /// O(k) membership testing — like `Dictionary.Keys`.
    public struct Keys: Collection {
        let base: CBTDictionary
        public typealias Index = CBTDictionary.Index
        public var startIndex: Index { base.startIndex }
        public var endIndex: Index { base.endIndex }
        public func index(after i: Index) -> Index { base.index(after: i) }
        public subscript(position: Index) -> Key { base[position].key }
        public func contains(_ key: Key) -> Bool { base[key] != nil }
    }
    /// A mutable view of the values, in ascending key order — like
    /// `Dictionary.Values`, `d.values[i] += 1` mutates in place.
    public struct Values: MutableCollection {
        var base: CBTDictionary
        public typealias Index = CBTDictionary.Index
        public var startIndex: Index { base.startIndex }
        public var endIndex: Index { base.endIndex }
        public func index(after i: Index) -> Index { base.index(after: i) }
        public subscript(position: Index) -> Value {
            get { base[position.current!.key]! }
            set { base.updateValue(newValue, forKey: position.current!.key) }
        }
    }
    public var keys: Keys { Keys(base: self) }
    public var values: Values {
        get { Values(base: self) }
        _modify {
            var view = Values(base: self)
            self = CBTDictionary()  // keep the storage uniquely referenced
            defer { self = view.base }
            yield &view
        }
    }

    public subscript(key: Key) -> Value? {
        get {
            guard let root else { return nil }
            let nearest = root.nearestLeaf(to: key)
            return Key.critbitAt(key, nearest.key) == nil ? nearest.value : nil
        }
        set {
            if let newValue {
                updateValue(newValue, forKey: key)
            } else {
                removeValue(forKey: key)
            }
        }
    }
    public subscript(key: Key, default defaultValue: @autoclosure () -> Value) -> Value {
        get { self[key] ?? defaultValue() }
        set { self[key] = newValue }
    }

    @discardableResult
    public mutating func updateValue(_ value: Value, forKey key: Key) -> Value? {
        guard let root else {
            self.root = .leaf(key, value)
            count = 1
            return nil
        }
        let nearest = root.nearestLeaf(to: key)
        guard let cb = Key.critbitAt(key, nearest.key) else {
            self.root = root.updatingNearestLeaf(to: value, for: key)
            return nearest.value
        }
        self.root = root.inserting(key, value, at: cb)
        count += 1
        return nil
    }
    @discardableResult
    public mutating func removeValue(forKey key: Key) -> Value? {
        guard let root else { return nil }
        let (node, removed) = root.removing(key)
        if removed != nil {
            self.root = node
            count -= 1
        }
        return removed
    }
    public mutating func removeAll() {
        root = nil
        count = 0
    }

    /// For API parity with `Dictionary`: the node tree allocates per
    /// entry, so capacity always equals `count` and reservation is a
    /// no-op.
    public var capacity: Int { count }
    public init(minimumCapacity: Int) { self.init() }
    public mutating func reserveCapacity(_ minimumCapacity: Int) {}

    public init<S: Sequence>(uniqueKeysWithValues keysAndValues: S) where S.Element == (Key, Value) {
        self.init()
        for (k, v) in keysAndValues {
            precondition(updateValue(v, forKey: k) == nil,
                         "Sequence contains duplicate keys")
        }
    }
    /// Groups a sequence into a dictionary of arrays keyed by
    /// `keyForValue`, like `Dictionary(grouping:by:)`.
    public init<S: Sequence>(
        grouping values: S, by keyForValue: (S.Element) throws -> Key
    ) rethrows where Value == [S.Element] {
        self.init()
        for v in values {
            self[try keyForValue(v), default: []].append(v)
        }
    }
    public init<S: Sequence>(
        _ keysAndValues: S, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows where S.Element == (Key, Value) {
        self.init()
        try merge(keysAndValues, uniquingKeysWith: combine)
    }

    public mutating func merge<S: Sequence>(
        _ other: S, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows where S.Element == (Key, Value) {
        for (k, v) in other {
            if let existing = self[k] {
                self[k] = try combine(existing, v)
            } else {
                self[k] = v
            }
        }
    }
    public mutating func merge(
        _ other: CBTDictionary, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows {
        try merge(other.lazy.map { ($0.key, $0.value) }, uniquingKeysWith: combine)
    }
    public func merging<S: Sequence>(
        _ other: S, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows -> CBTDictionary where S.Element == (Key, Value) {
        var result = self
        try result.merge(other, uniquingKeysWith: combine)
        return result
    }
    public func merging(
        _ other: CBTDictionary, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows -> CBTDictionary {
        var result = self
        try result.merge(other, uniquingKeysWith: combine)
        return result
    }

    public func mapValues<T>(_ transform: (Value) throws -> T) rethrows -> CBTDictionary<Key, T> {
        var result = CBTDictionary<Key, T>()
        result.root = try root?.mapValues(transform)
        result.count = count
        return result
    }
    public func compactMapValues<T>(_ transform: (Value) throws -> T?) rethrows -> CBTDictionary<Key, T> {
        var result = CBTDictionary<Key, T>()
        for (k, v) in self {
            if let t = try transform(v) { result[k] = t }
        }
        return result
    }
    public func filter(_ isIncluded: (Element) throws -> Bool) rethrows -> CBTDictionary {
        var result = CBTDictionary()
        for element in self where try isIncluded(element) {
            result[element.key] = element.value
        }
        return result
    }
}

extension CBTDictionary: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (Key, Value)...) {
        self.init(uniqueKeysWithValues: elements)
    }
}

extension CBTDictionary: Equatable where Value: Equatable {
    /// Tree shape is canonical for a key set, so equal dictionaries
    /// traverse in the same order and compare entry by entry.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count
            && zip(lhs, rhs).allSatisfy {
                Key.critbitAt($0.key, $1.key) == nil && $0.value == $1.value
            }
    }
}

extension CBTDictionary.Node: Sendable where Key: Sendable, Value: Sendable {}
extension CBTDictionary: Sendable where Key: Sendable, Value: Sendable {}

extension CBTDictionary: CustomReflectable {
    public var customMirror: Mirror {
        Mirror(self, unlabeledChildren: self.map { (key: $0.key, value: $0.value) },
               displayStyle: .dictionary)
    }
}

extension CBTDictionary: Hashable where Key: Hashable, Value: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(count)
        for (k, v) in self {
            hasher.combine(k)
            hasher.combine(v)
        }
    }
}

extension CBTDictionary: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        isEmpty ? "[:]" : "[" + map {
            "\(String(reflecting: $0.key)): \(String(reflecting: $0.value))"
        }.joined(separator: ", ") + "]"
    }
    public var debugDescription: String { "CBTDictionary(\(description))" }
}

extension CBTDictionary: Encodable where Key: Encodable, Value: Encodable {
    /// Encoded as an unkeyed container of alternating keys and values,
    /// the same shape `Dictionary` uses for non-`String`/`Int` keys.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        for (k, v) in self {
            try container.encode(k)
            try container.encode(v)
        }
    }
}

extension CBTDictionary: Decodable where Key: Decodable, Value: Decodable {
    public init(from decoder: Decoder) throws {
        self.init()
        var container = try decoder.unkeyedContainer()
        while !container.isAtEnd {
            let k = try container.decode(Key.self)
            guard !container.isAtEnd else {
                throw DecodingError.dataCorrupted(DecodingError.Context(
                    codingPath: container.codingPath,
                    debugDescription: "Odd number of elements: missing value for last key"
                ))
            }
            self[k] = try container.decode(Value.self)
        }
    }
}
