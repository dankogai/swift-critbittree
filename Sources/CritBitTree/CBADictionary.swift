//
//  CBADictionary.swift
//  CritBitTree
//
//  Created by Dan Kogai on 2026-07-31.
//

/// A dictionary backed by a crit-bit tree stored in flat arrays.
///
/// Same semantics as ``CBTDictionary`` — sorted deterministic
/// iteration, bitwise key identity — with ``CBASet``'s storage scheme:
/// entries live in one contiguous array and branches in adaptive
/// ``CBANodes`` storage whose pointer and critbit widths start at
/// 8 bits and widen independently as the dictionary grows or keys
/// lengthen.  Removal tombstones the entry and unlinks its branch, and
/// value semantics come from `Array`'s copy-on-write.
public struct CBADictionary<Key: CritBitAvailable, Value> {
    public typealias Element = (key: Key, value: Value)
    /// Tree pointers: `p >= 0` is an index into `nodes`; `p < 0` is a
    /// leaf, the entry at `entries[~p]`.
    var entries: [Element?] = []
    var nodes = CBANodes()
    var root: Int = 0   // meaningless while count == 0
    public private(set) var count: Int = 0
    public init() {}
}

extension CBADictionary {
    /// The entry index of the leaf reached by walking `key`'s bits.
    /// Only valid while the dictionary is non-empty.
    func nearestLeafIndex(to key: Key) -> Int {
        nodes.nearestLeaf(key: key, root: root)
    }
    /// The leftmost leaf under `p`: the subtree's minimum entry.
    func firstLeaf(under p: Int) -> Element {
        var p = p
        while p >= 0 { p = nodes.left(p) }
        return entries[~p]!
    }
    /// Hangs a new branch with critbit `cb` just above the first node
    /// whose critbit exceeds `cb`, adopting `leaf` on `key`'s side.
    private mutating func splice(_ leaf: Int, at cb: Int, of key: Key) {
        let (parent, side, below) = nodes.spliceWalk(key: key, root: root, bound: cb)
        let branch = key.critbit(at: cb)
            ? nodes.append(critbit: cb, left: below, right: leaf)
            : nodes.append(critbit: cb, left: leaf, right: below)
        if parent < 0 { root = branch }
        else if side { nodes.setRight(parent, to: branch) }
        else { nodes.setLeft(parent, to: branch) }
    }
}

extension CBADictionary: Sequence {
    public struct Iterator: IteratorProtocol {
        let entries: [Element?]
        let nodes: CBANodes
        var stack: [Int]
        public mutating func next() -> Element? {
            while let p = stack.popLast() {
                guard p >= 0 else { return entries[~p]! }
                stack.append(nodes.right(p))
                stack.append(nodes.left(p))
            }
            return nil
        }
    }
    public func makeIterator() -> Iterator {
        Iterator(entries: entries, nodes: nodes, stack: count > 0 ? [root] : [])
    }
    public var underestimatedCount: Int { count }
}

extension CBADictionary: Collection {
    /// A position: the entry's storage index and key plus the traversal
    /// stack poised after it.  Indices compare by their keys' bit order
    /// — O(k), no stored ordinal — so an index can be built directly
    /// for a key.
    public struct Index: Comparable {
        var stack: [Int]
        var entry: Int      // entry storage index; -1 past the end
        var key: Key?       // nil marks endIndex, which sorts greatest
        public static func == (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.key, rhs.key) {
            case (nil, nil): return true
            case (let a?, let b?): return Key.critbitAt(a, b) == nil
            default: return false
            }
        }
        public static func < (lhs: Self, rhs: Self) -> Bool {
            switch (lhs.key, rhs.key) {
            case (nil, _): return false
            case (_?, nil): return true
            case (let a?, let b?):
                guard let cb = Key.critbitAt(a, b) else { return false }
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
        Index(stack: stack, entry: entry, key: entry >= 0 ? entries[entry]!.key : nil)
    }
    public var startIndex: Index {
        var stack = count > 0 ? [root] : []
        let entry = settle(&stack)
        return makeIndex(stack, entry)
    }
    public var endIndex: Index { Index(stack: [], entry: -1, key: nil) }
    public subscript(position: Index) -> Element { entries[position.entry]! }
    public func index(after i: Index) -> Index {
        var stack = i.stack
        let entry = settle(&stack)
        return makeIndex(stack, entry)
    }
    /// The position of `key`'s entry, built by a single O(k) walk —
    /// pushing the right subtree whenever the walk goes left, so the
    /// resulting index iterates onward correctly.
    public func index(forKey key: Key) -> Index? {
        guard count > 0 else { return nil }
        var stack: [Int] = []
        var p = root
        while p >= 0 {
            if key.critbit(at: nodes.critbit(p)) {
                p = nodes.right(p)
            } else {
                stack.append(nodes.right(p))
                p = nodes.left(p)
            }
        }
        let entry = ~p
        guard let found = entries[entry], Key.critbitAt(found.key, key) == nil else {
            return nil
        }
        return Index(stack: stack, entry: entry, key: found.key)
    }
    /// Removes and returns the entry at `position`.
    @discardableResult
    public mutating func remove(at position: Index) -> Element {
        let entry = entries[position.entry]!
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

extension CBADictionary {
    public var isEmpty: Bool { count == 0 }
    /// The entry with the minimum key (in bit-lexicographic order).
    public var first: Element? { count > 0 ? firstLeaf(under: root) : nil }
    /// A view of the keys, in ascending bit-lexicographic order, with
    /// O(k) membership testing — like `Dictionary.Keys`.
    public struct Keys: Collection {
        let base: CBADictionary
        public typealias Index = CBADictionary.Index
        public var startIndex: Index { base.startIndex }
        public var endIndex: Index { base.endIndex }
        public func index(after i: Index) -> Index { base.index(after: i) }
        public subscript(position: Index) -> Key { base[position].key }
        public func contains(_ key: Key) -> Bool { base[key] != nil }
    }
    /// A mutable view of the values, in ascending key order — like
    /// `Dictionary.Values`, `d.values[i] += 1` mutates in place.
    public struct Values: MutableCollection {
        var base: CBADictionary
        public typealias Index = CBADictionary.Index
        public var startIndex: Index { base.startIndex }
        public var endIndex: Index { base.endIndex }
        public func index(after i: Index) -> Index { base.index(after: i) }
        public subscript(position: Index) -> Value {
            get { base.entries[position.entry]!.value }
            set {
                let key = base.entries[position.entry]!.key
                base.entries[position.entry] = (key, newValue)
            }
        }
    }
    public var keys: Keys { Keys(base: self) }
    public var values: Values {
        get { Values(base: self) }
        _modify {
            var view = Values(base: self)
            self = CBADictionary()  // keep the storage uniquely referenced
            defer { self = view.base }
            yield &view
        }
    }

    public subscript(key: Key) -> Value? {
        get {
            guard count > 0 else { return nil }
            let nearest = entries[nearestLeafIndex(to: key)]!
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
        guard count > 0 else {
            entries.append((key, value))
            root = ~(entries.count - 1)
            count = 1
            return nil
        }
        let i = nearestLeafIndex(to: key)
        let nearest = entries[i]!
        guard let cb = Key.critbitAt(key, nearest.key) else {
            entries[i] = (nearest.key, value)   // keep the stored key
            return nearest.value
        }
        entries.append((key, value))
        splice(~(entries.count - 1), at: cb, of: key)
        count += 1
        return nil
    }
    @discardableResult
    public mutating func removeValue(forKey key: Key) -> Value? {
        guard count > 0 else { return nil }
        let w = nodes.removeWalk(key: key, root: root)
        guard let found = entries[w.element], Key.critbitAt(found.key, key) == nil else {
            return nil
        }
        entries[w.element] = nil    // tombstone; the branch above becomes unreachable
        count -= 1
        if count == 0 {             // reclaim tombstones wholesale
            entries.removeAll(keepingCapacity: true)
            nodes.removeAll(keepingCapacity: true)
        } else {
            let sibling = w.parentSide ? nodes.left(w.parent) : nodes.right(w.parent)
            if w.grand < 0 { root = sibling }
            else if w.grandSide { nodes.setRight(w.grand, to: sibling) }
            else { nodes.setLeft(w.grand, to: sibling) }
        }
        return found.value
    }
    public mutating func removeAll() {
        entries.removeAll(keepingCapacity: true)
        nodes.removeAll(keepingCapacity: true)
        count = 0
    }

    /// The number of entries the dictionary can hold without
    /// reallocating.  Setting it reserves storage *and* presets the
    /// adaptive pointer width for that many entries, so a dictionary
    /// whose size is known in advance skips the intermediate width
    /// upgrades.  Storage never shrinks.
    public var capacity: Int {
        get { entries.capacity }
        set {
            entries.reserveCapacity(newValue)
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

    public init(minimumCapacity: Int) {
        self.init()
        capacity = minimumCapacity
    }
    public mutating func reserveCapacity(_ minimumCapacity: Int) {
        capacity = minimumCapacity
    }

    public init<S: Sequence>(uniqueKeysWithValues keysAndValues: S) where S.Element == (Key, Value) {
        self.init()
        capacity = keysAndValues.underestimatedCount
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
        capacity = keysAndValues.underestimatedCount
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
        _ other: CBADictionary, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows {
        try merge(other.lazy.map { ($0.key, $0.value) }, uniquingKeysWith: combine)
    }
    public func merging<S: Sequence>(
        _ other: S, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows -> CBADictionary where S.Element == (Key, Value) {
        var result = self
        try result.merge(other, uniquingKeysWith: combine)
        return result
    }
    public func merging(
        _ other: CBADictionary, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows -> CBADictionary {
        var result = self
        try result.merge(other, uniquingKeysWith: combine)
        return result
    }

    /// Transforms every value; the flat layout makes this a plain array
    /// map that reuses the node storage as-is.
    public func mapValues<T>(_ transform: (Value) throws -> T) rethrows -> CBADictionary<Key, T> {
        var result = CBADictionary<Key, T>()
        result.entries = try entries.map { entry in
            try entry.map { ($0.key, try transform($0.value)) }
        }
        result.nodes = nodes
        result.root = root
        result.count = count
        return result
    }
    public func compactMapValues<T>(_ transform: (Value) throws -> T?) rethrows -> CBADictionary<Key, T> {
        var result = CBADictionary<Key, T>()
        for (k, v) in self {
            if let t = try transform(v) { result[k] = t }
        }
        return result
    }
    public func filter(_ isIncluded: (Element) throws -> Bool) rethrows -> CBADictionary {
        var result = CBADictionary()
        for element in self where try isIncluded(element) {
            result[element.key] = element.value
        }
        return result
    }
}

extension CBADictionary where Key: StringProtocol {
    /// Returns the sub-dictionary of entries whose keys begin with
    /// `prefix`.  Locating the subtree costs O(k) in the prefix length;
    /// the subtree is copied — O(m) in the result size, tombstone-free.
    public func prefix(_ prefix: Key) -> CBADictionary {
        guard count > 0, !prefix.isEmpty else {
            return prefix.isEmpty ? self : CBADictionary()
        }
        let prefixBits = prefix.critbitWidth
        var p = root
        while p >= 0, nodes.critbit(p) < prefixBits {
            p = prefix.critbit(at: nodes.critbit(p)) ? nodes.right(p) : nodes.left(p)
        }
        if let cb = Key.critbitAt(firstLeaf(under: p).key, prefix), cb < prefixBits {
            return CBADictionary()
        }
        var result = CBADictionary()
        result.root = copySubtree(p, into: &result)
        result.count = result.entries.count
        return result
    }
    /// Compacts the subtree at `p` into `result`'s arrays, returning the
    /// encoded pointer of the copy.
    private func copySubtree(_ p: Int, into result: inout CBADictionary) -> Int {
        guard p >= 0 else {
            result.entries.append(entries[~p]!)
            return ~(result.entries.count - 1)
        }
        let left = copySubtree(nodes.left(p), into: &result)
        let right = copySubtree(nodes.right(p), into: &result)
        return result.nodes.append(critbit: nodes.critbit(p), left: left, right: right)
    }
}

extension CBADictionary {
    /// Returns the entries in insertion order — a free by-product of the
    /// append-only storage, O(1) to obtain and skipping tombstones lazily.
    ///
    /// "Insertion" means the append that created the entry: assigning a
    /// new value to an existing key keeps the original position, while
    /// remove-then-insert moves the entry to the end.  Removing the last
    /// entry resets the storage, so the order restarts.
    public func insertionOrder() -> some Sequence<Element> {
        entries.lazy.compactMap { $0 }
    }
}

extension CBADictionary: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (Key, Value)...) {
        self.init(uniqueKeysWithValues: elements)
    }
}

extension CBADictionary: Equatable where Value: Equatable {
    /// Canonical tree shape: equal dictionaries traverse in the same
    /// order and compare entry by entry.
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count
            && zip(lhs, rhs).allSatisfy {
                Key.critbitAt($0.key, $1.key) == nil && $0.value == $1.value
            }
    }
}

extension CBADictionary: Sendable where Key: Sendable, Value: Sendable {}

extension CBADictionary: CustomReflectable {
    public var customMirror: Mirror {
        Mirror(self, unlabeledChildren: self.map { (key: $0.key, value: $0.value) },
               displayStyle: .dictionary)
    }
}

extension CBADictionary: Hashable where Key: Hashable, Value: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(count)
        for (k, v) in self {
            hasher.combine(k)
            hasher.combine(v)
        }
    }
}

extension CBADictionary: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String {
        isEmpty ? "[:]" : "[" + map {
            "\(String(reflecting: $0.key)): \(String(reflecting: $0.value))"
        }.joined(separator: ", ") + "]"
    }
    public var debugDescription: String { "CBADictionary(\(description))" }
}

extension CBADictionary: Encodable where Key: Encodable, Value: Encodable {
    /// Alternating keys and values, like ``CBTDictionary``.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        for (k, v) in self {
            try container.encode(k)
            try container.encode(v)
        }
    }
}

extension CBADictionary: Decodable where Key: Decodable, Value: Decodable {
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
