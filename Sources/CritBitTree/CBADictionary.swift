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
/// entries and branch nodes live in two contiguous arrays, removal
/// tombstones the entry and unlinks its branch, and value semantics
/// come from `Array`'s copy-on-write.
public struct CBADictionary<Key: CritBitAvailable, Value> {
    public typealias Element = (key: Key, value: Value)
    /// Tree pointers are encoded in `Int32`: `p >= 0` is an index into
    /// `nodes`; `p < 0` is a leaf, the entry at `entries[~p]`.
    /// The 32-bit packing keeps a node at 12 bytes — twice the walk
    /// density per cache line of an `Int` triple — and caps capacity at
    /// ~2 billion entries (enforced by trapping conversions).
    var entries: [Element?] = []
    var nodes: [(critbit: Int32, left: Int32, right: Int32)] = []
    var root: Int32 = 0   // meaningless while count == 0
    public private(set) var count: Int = 0
    public init() {}
}

extension CBADictionary {
    /// The entry index of the leaf reached by walking `key`'s bits.
    /// Only valid while the dictionary is non-empty.
    func nearestLeafIndex(to key: Key) -> Int {
        nodes.withUnsafeBufferPointer { buf in
            var p = root
            while p >= 0 {
                let node = buf[Int(p)]
                p = key.critbit(at: Int(node.critbit)) ? node.right : node.left
            }
            return Int(~p)
        }
    }
    /// The leftmost leaf under `p`: the subtree's minimum entry.
    func firstLeaf(under p: Int32) -> Element {
        var p = p
        while p >= 0 { p = nodes[Int(p)].left }
        return entries[Int(~p)]!
    }
    /// Hangs a new branch with critbit `cb` just above the first node
    /// whose critbit exceeds `cb`, adopting `leaf` on `key`'s side.
    private mutating func splice(_ leaf: Int32, at cb: Int, of key: Key) {
        var parent: Int32 = -1
        var side = false
        var p = root
        nodes.withUnsafeBufferPointer { buf in
            while p >= 0, Int(buf[Int(p)].critbit) < cb {
                parent = p
                side = key.critbit(at: Int(buf[Int(p)].critbit))
                p = side ? buf[Int(p)].right : buf[Int(p)].left
            }
        }
        let branch = Int32(nodes.count)
        nodes.append(key.critbit(at: cb)
            ? (critbit: Int32(cb), left: p, right: leaf)
            : (critbit: Int32(cb), left: leaf, right: p))
        if parent < 0 { root = branch }
        else if side { nodes[Int(parent)].right = branch }
        else { nodes[Int(parent)].left = branch }
    }
}

extension CBADictionary: Sequence {
    public struct Iterator: IteratorProtocol {
        let entries: [Element?]
        let nodes: [(critbit: Int32, left: Int32, right: Int32)]
        var stack: [Int32]
        public mutating func next() -> Element? {
            while let p = stack.popLast() {
                guard p >= 0 else { return entries[Int(~p)]! }
                let node = nodes[Int(p)]
                stack.append(node.right)
                stack.append(node.left)
            }
            return nil
        }
    }
    public func makeIterator() -> Iterator {
        Iterator(entries: entries, nodes: nodes, stack: count > 0 ? [root] : [])
    }
    public var underestimatedCount: Int { count }
}

extension CBADictionary {
    public var isEmpty: Bool { count == 0 }
    /// The entry with the minimum key (in bit-lexicographic order).
    public var first: Element? { count > 0 ? firstLeaf(under: root) : nil }
    /// The keys, in ascending bit-lexicographic order.
    public var keys: some Sequence<Key> { lazy.map(\.key) }
    /// The values, in ascending bit-lexicographic order of their keys.
    public var values: some Sequence<Value> { lazy.map(\.value) }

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
            root = ~Int32(entries.count - 1)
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
        splice(~Int32(entries.count - 1), at: cb, of: key)
        count += 1
        return nil
    }
    @discardableResult
    public mutating func removeValue(forKey key: Key) -> Value? {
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
                parentSide = key.critbit(at: Int(buf[Int(p)].critbit))
                p = parentSide ? buf[Int(p)].right : buf[Int(p)].left
            }
        }
        guard let found = entries[Int(~p)], Key.critbitAt(found.key, key) == nil else {
            return nil
        }
        entries[Int(~p)] = nil  // tombstone; the branch above becomes unreachable
        count -= 1
        if count == 0 {         // reclaim tombstones wholesale
            entries.removeAll(keepingCapacity: true)
            nodes.removeAll(keepingCapacity: true)
        } else {
            let sibling = parentSide ? nodes[Int(parent)].left : nodes[Int(parent)].right
            if grand < 0 { root = sibling }
            else if grandSide { nodes[Int(grand)].right = sibling }
            else { nodes[Int(grand)].left = sibling }
        }
        return found.value
    }
    public mutating func removeAll() {
        entries.removeAll(keepingCapacity: true)
        nodes.removeAll(keepingCapacity: true)
        count = 0
    }

    public init<S: Sequence>(uniqueKeysWithValues keysAndValues: S) where S.Element == (Key, Value) {
        self.init()
        for (k, v) in keysAndValues {
            precondition(updateValue(v, forKey: k) == nil,
                         "Sequence contains duplicate keys")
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
    /// map that reuses the node array as-is.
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
        while p >= 0, Int(nodes[Int(p)].critbit) < prefixBits {
            let node = nodes[Int(p)]
            p = prefix.critbit(at: Int(node.critbit)) ? node.right : node.left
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
    private func copySubtree(_ p: Int32, into result: inout CBADictionary) -> Int32 {
        guard p >= 0 else {
            result.entries.append(entries[Int(~p)]!)
            return ~Int32(result.entries.count - 1)
        }
        let node = nodes[Int(p)]
        let left = copySubtree(node.left, into: &result)
        let right = copySubtree(node.right, into: &result)
        result.nodes.append((critbit: node.critbit, left: left, right: right))
        return Int32(result.nodes.count - 1)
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
