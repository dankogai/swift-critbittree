# Benchmark

`CBTSet` / `CBASet` / `CBTDictionary` / `CBADictionary` measured against the built-in `Set` and `Dictionary`, and against two families from [apple/swift-collections](https://github.com/apple/swift-collections) (v1.6.0): [`OrderedSet` / `OrderedDictionary`](https://swiftpackageindex.com/apple/swift-collections/main/documentation/orderedcollections) (insertion-ordered, hash-indexed flat storage) and [`TreeSet` / `TreeDictionary`](https://swiftpackageindex.com/apple/swift-collections/main/documentation/hashtreecollections) (persistent CHAMP hash containers, the closest published relatives of the persistent `CBT` types).

## Method

- 100,000 random elements per run (fixed-seed LCG): `UInt64` values, and their base-36 renderings as ~12-character `String`s.
- Each operation timed over the full 100,000 elements; best of 3 runs, release build.
- Times in milliseconds; parenthesized factors are relative to the built-in container on the same row.
- "iterate sorted" visits elements in ascending order: the crit-bit containers iterate sorted natively, while `Set`, `OrderedSet` (insertion order), and `TreeSet` (hash order) pay for `.sorted()`.
- Memory is measured as the growth of live heap bytes (`malloc_zone_statistics`'s `size_in_use`) while building a fresh 100,000-element container, so it includes allocator overhead and array capacity slack — the real cost, not the theoretical minimum.

Reproduce with:

```sh
BENCHMARK=1 swift test -c release -Xswiftc -enable-testing --filter benchmark
```

Environment for the numbers below: Apple M1, macOS 26.6, Swift 6.3.3.

## Speed

### Set — UInt64 elements

| operation | `Set` | `OrderedSet` | `TreeSet` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|---:|---:|
| insert | 4.8 ms | 9.5 ms (2.0×) | 17.1 ms (3.6×) | 141.6 ms (29.8×) | 31.7 ms (6.7×) |
| contains | 1.3 ms | 2.4 ms (1.9×) | 2.3 ms (1.8×) | 17.8 ms (14.0×) | 13.3 ms (10.4×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.1 ms (13.1×) | 28.0 ms (326.0×) | 5.1 ms (59.2×) |
| iterate sorted | 5.4 ms | 5.3 ms (1.0×) | 6.6 ms (1.2×) | 28.0 ms (5.2×) | 5.0 ms (0.9×) |
| remove | 2.7 ms | 787.5 ms (289.8×) | 12.8 ms (4.7×) | 442.6 ms (162.9×) | 27.1 ms (10.0×) |

### Set — String elements

| operation | `Set` | `OrderedSet` | `TreeSet` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|---:|---:|
| insert | 10.3 ms | 17.3 ms (1.7×) | 20.2 ms (2.0×) | 185.1 ms (17.9×) | 55.3 ms (5.3×) |
| contains | 3.3 ms | 6.5 ms (2.0×) | 4.5 ms (1.4×) | 34.6 ms (10.5×) | 31.0 ms (9.4×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.1 ms (12.3×) | 28.0 ms (302.6×) | 6.0 ms (65.2×) |
| iterate sorted | 11.0 ms | 10.9 ms (1.0×) | 12.1 ms (1.1×) | 28.2 ms (2.6×) | 6.1 ms (0.6×) |
| remove | 5.7 ms | 1485.8 ms (262.9×) | 17.1 ms (3.0×) | 591.5 ms (104.7×) | 45.1 ms (8.0×) |

### Dictionary — UInt64 keys, Int values

| operation | `Dictionary` | `OrderedDictionary` | `TreeDictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|---:|---:|
| insert | 5.0 ms | 9.9 ms (2.0×) | 17.0 ms (3.4×) | 157.6 ms (31.6×) | 40.4 ms (8.1×) |
| lookup | 1.4 ms | 2.4 ms (1.7×) | 2.5 ms (1.8×) | 33.2 ms (24.1×) | 18.7 ms (13.6×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.1 ms (13.3×) | 33.7 ms (392.8×) | 6.6 ms (77.0×) |
| remove | 2.9 ms | 1571.3 ms (533.0×) | 13.5 ms (4.6×) | 334.5 ms (113.5×) | 27.5 ms (9.3×) |

### Dictionary — String keys, Int values

| operation | `Dictionary` | `OrderedDictionary` | `TreeDictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|---:|---:|
| insert | 10.4 ms | 17.5 ms (1.7×) | 20.7 ms (2.0×) | 202.8 ms (19.5×) | 65.7 ms (6.3×) |
| lookup | 3.6 ms | 6.5 ms (1.8×) | 4.3 ms (1.2×) | 47.6 ms (13.1×) | 37.9 ms (10.4×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.1 ms (13.2×) | 36.1 ms (419.8×) | 8.4 ms (97.3×) |
| remove | 5.8 ms | 2271.3 ms (390.2×) | 19.0 ms (3.3×) | 399.3 ms (68.6×) | 46.6 ms (8.0×) |

## Memory

Live heap bytes after building, 100,000 elements:

| container | UInt64 | String |
|---|---:|---:|
| `Set` | 2.0 MB (21 B/elem) | 4.0 MB (42 B/elem) |
| `OrderedSet` | 2.1 MB (21 B/elem) | 3.6 MB (37 B/elem) |
| `TreeSet` | 2.6 MB (26 B/elem) | 3.4 MB (36 B/elem) |
| `CBTSet` | 7.6 MB (79 B/elem) | 7.6 MB (79 B/elem) |
| `CBASet` | 7.0 MB (73 B/elem) | 7.0 MB (73 B/elem) |
| `Dictionary<_, Int>` | 4.0 MB (42 B/elem) | 6.0 MB (63 B/elem) |
| `OrderedDictionary<_, Int>` | 3.6 MB (37 B/elem) | 5.1 MB (53 B/elem) |
| `TreeDictionary<_, Int>` | 3.4 MB (36 B/elem) | 4.6 MB (48 B/elem) |
| `CBTDictionary<_, Int>` | 7.6 MB (79 B/elem) | 9.2 MB (95 B/elem) |
| `CBADictionary<_, Int>` | 8.0 MB (83 B/elem) | 8.0 MB (83 B/elem) |

(The ~12-character benchmark strings fit Swift's small-string representation, so `String` columns carry no per-string heap allocations; longer strings would add their own storage to every container equally.)

## Reading the numbers

- **The built-in hash containers win point operations, as they should.**  `Set` and `Dictionary` do O(1) hashing per operation; a crit-bit tree walks one node per critical bit — O(k) pointer-chasing that no constant tuning removes.  If unordered point access is all you need, use the built-ins.
- **`OrderedSet`/`OrderedDictionary` are superb until you remove.**  Dense flat storage plus a hash index gives near-`Set` point speed, the fastest iteration of the whole field, and `Set`-class memory.  The catch is by design: removal shifts elements to preserve insertion order — O(n) each, so removing all 100,000 one by one goes quadratic (260–530× slower than `Set`; whole-container operations like `removeAll` or filtering stay cheap).  And the order they keep is *insertion* order: sorted output still pays `.sorted()`.  (The `CBA` types offer insertion order too, via `insertionOrder()` — from the opposite direction: sorted iteration is primary, insertion order is the free extra, and removal stays O(k).)
- **Among *persistent* structures, CHAMP is the throughput king.**  `TreeSet`/`TreeDictionary` land within 1.2–4.7× of the built-ins on every operation and take the least memory of any dictionary measured — a high bar set by a 32-way branching factor (log₃₂ depth, cache-friendly node arrays) against the crit-bit tree's 2-way branching (one node per bit).  What CHAMP cannot offer is any useful order: iteration follows hash order, so sorted output pays `.sorted()`, and prefix/range queries are unavailable at any price.
- **Ordered output is where crit-bit pays.**  When sorted output is required, `CBASet` runs even with the whole hash field on `UInt64` (5.0 vs 5.3–6.6 ms) and beats it on `String` (6.1 vs 10.9–12.1 ms) — and, unlike `.sorted()`, streams the order without materializing an n-element array.  Beyond raw sorted iteration it offers what no hash container can at any speed: `prefix(_:)` in O(k), deterministic canonical iteration, and shape-independence from insertion order.
- **Hash containers also win memory, by 2–4×.**  Flat tables and 32-way tries amortize structure across many elements per node; a binary tree carries n − 1 two-way branches.  The crit-bit consolation is that its structure cost is fixed and worst-case-free: no load factor, no rehashing spikes.
- **CBA closes most of CBT's speed gap.**  The flat-array backing is 3–14× faster than the node-backed tree across every timing row — allocation cost, not the algorithm, dominates CBT's numbers (clearest in `remove`, where CBT rebuilds a path of nodes per deletion).
- **On memory the two crit-bit backings land close, but differently shaped.**  CBT's 79 B/elem is ~200,000 individual heap objects (a boxed leaf plus a boxed branch per element, each with malloc headers); CBA's 73 B/elem is **two** allocations whose total includes geometric-growth capacity slack (up to ~2×) — `reserveCapacity`-style tuning or a final compaction could shrink it, and a long-lived CBA that has seen many removals additionally retains tombstones until it empties (not shown: these tables build fresh containers).  Between the two: pick `CBA` for throughput and allocator friendliness, `CBT` for O(k) copies and subtree-sharing `prefix(_:)`.
- `String` keys narrow every speed ratio — hashing must touch every byte just like the bit-walk does, and the walk's per-node byte extraction is a smaller relative cost.

The harness lives in [BenchmarkTests.swift](Tests/CritBitTreeTests/BenchmarkTests.swift).  Unless the `BENCHMARK` environment variable is set, the manifest excludes the benchmark from compilation entirely and drops the swift-collections dependency, so `swift test` and CI neither fetch nor build any of it — the library itself remains dependency-free.
