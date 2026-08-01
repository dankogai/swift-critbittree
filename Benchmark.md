# Benchmark

`CBTSet` / `CBASet` / `CBTDictionary` / `CBADictionary` measured against the built-in `Set` and `Dictionary`, and against two families from [apple/swift-collections](https://github.com/apple/swift-collections) (v1.6.0): [`OrderedSet` / `OrderedDictionary`](https://swiftpackageindex.com/apple/swift-collections/main/documentation/orderedcollections) (insertion-ordered, hash-indexed flat storage) and [`TreeSet` / `TreeDictionary`](https://swiftpackageindex.com/apple/swift-collections/main/documentation/hashtreecollections) (persistent CHAMP hash containers, the closest published relatives of the persistent `CBT` types).

## Method

- 100,000 random elements per run (fixed-seed LCG): `UInt64` values, and their base-36 renderings as ~12-character `String`s.
- Each operation timed over the full 100,000 elements; best of 3 runs, release build.
- Times in milliseconds; parenthesized factors are relative to the built-in container on the same row.
- "iterate sorted" visits elements in ascending order: the crit-bit containers iterate sorted natively, while `Set`, `OrderedSet` (insertion order), and `TreeSet` (hash order) pay for `.sorted()`.
- "union" merges two 50,000-element sets built from the two halves of the data.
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
| insert | 4.8 ms | 9.5 ms (2.0×) | 17.5 ms (3.6×) | 145.3 ms (30.2×) | 30.4 ms (6.3×) |
| contains | 1.3 ms | 2.4 ms (1.9×) | 2.3 ms (1.8×) | 18.3 ms (14.4×) | 10.6 ms (8.4×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.1 ms (13.1×) | 27.9 ms (323.7×) | 5.0 ms (57.6×) |
| iterate sorted | 5.4 ms | 5.3 ms (1.0×) | 6.6 ms (1.2×) | 28.5 ms (5.3×) | 5.0 ms (0.9×) |
| remove | 2.7 ms | 794.4 ms (295.0×) | 13.0 ms (4.8×) | 465.3 ms (172.8×) | 24.0 ms (8.9×) |
| union | 2.4 ms | 4.9 ms (2.0×) | 5.4 ms (2.2×) | 5.8 ms (2.4×) | 14.3 ms (5.9×) |

### Set — String elements

| operation | `Set` | `OrderedSet` | `TreeSet` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|---:|---:|
| insert | 10.6 ms | 17.3 ms (1.6×) | 20.4 ms (1.9×) | 187.1 ms (17.6×) | 51.7 ms (4.9×) |
| contains | 3.2 ms | 6.6 ms (2.0×) | 4.4 ms (1.4×) | 36.5 ms (11.3×) | 27.0 ms (8.4×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.2 ms (13.4×) | 28.4 ms (329.8×) | 5.9 ms (69.1×) |
| iterate sorted | 10.9 ms | 11.0 ms (1.0×) | 12.1 ms (1.1×) | 28.8 ms (2.6×) | 6.0 ms (0.5×) |
| remove | 5.7 ms | 1500.4 ms (263.0×) | 17.0 ms (3.0×) | 593.6 ms (104.1×) | 41.9 ms (7.3×) |
| union | 5.6 ms | 8.7 ms (1.6×) | 6.8 ms (1.2×) | 9.5 ms (1.7×) | 19.0 ms (3.4×) |

### Dictionary — UInt64 keys, Int values

| operation | `Dictionary` | `OrderedDictionary` | `TreeDictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|---:|---:|
| insert | 4.9 ms | 10.1 ms (2.1×) | 17.3 ms (3.5×) | 159.6 ms (32.4×) | 38.8 ms (7.9×) |
| lookup | 1.4 ms | 2.5 ms (1.8×) | 2.5 ms (1.8×) | 34.4 ms (24.9×) | 16.4 ms (11.9×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.2 ms (13.5×) | 34.1 ms (397.2×) | 6.5 ms (75.7×) |
| remove | 2.9 ms | 1585.2 ms (545.5×) | 14.3 ms (4.9×) | 348.2 ms (119.8×) | 24.3 ms (8.4×) |

### Dictionary — String keys, Int values

| operation | `Dictionary` | `OrderedDictionary` | `TreeDictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|---:|---:|
| insert | 10.9 ms | 17.7 ms (1.6×) | 21.4 ms (2.0×) | 208.2 ms (19.1×) | 62.0 ms (5.7×) |
| lookup | 3.4 ms | 6.2 ms (1.8×) | 4.3 ms (1.3×) | 49.3 ms (14.4×) | 33.6 ms (9.8×) |
| iterate | 0.1 ms | 0.0 ms (0.0×) | 1.2 ms (13.4×) | 36.9 ms (413.7×) | 7.7 ms (86.3×) |
| remove | 5.8 ms | 2288.9 ms (393.6×) | 19.6 ms (3.4×) | 408.1 ms (70.2×) | 43.3 ms (7.5×) |

## Memory

Live heap bytes after building, 100,000 elements:

| container | UInt64 | String |
|---|---:|---:|
| `Set` | 2.0 MB (21 B/elem) | 4.0 MB (42 B/elem) |
| `OrderedSet` | 2.1 MB (21 B/elem) | 3.6 MB (37 B/elem) |
| `TreeSet` | 2.6 MB (26 B/elem) | 3.4 MB (36 B/elem) |
| `CBTSet` | 7.6 MB (79 B/elem) | 7.6 MB (79 B/elem) |
| `CBASet` | 5.0 MB (52 B/elem) | 5.0 MB (52 B/elem) |
| `Dictionary<_, Int>` | 4.0 MB (42 B/elem) | 6.0 MB (63 B/elem) |
| `OrderedDictionary<_, Int>` | 3.6 MB (37 B/elem) | 5.1 MB (53 B/elem) |
| `TreeDictionary<_, Int>` | 3.4 MB (36 B/elem) | 4.6 MB (48 B/elem) |
| `CBTDictionary<_, Int>` | 7.6 MB (79 B/elem) | 9.2 MB (95 B/elem) |
| `CBADictionary<_, Int>` | 6.0 MB (62 B/elem) | 6.0 MB (62 B/elem) |

(The ~12-character benchmark strings fit Swift's small-string representation, so `String` columns carry no per-string heap allocations; longer strings would add their own storage to every container equally.)

## Reading the numbers

- **The built-in hash containers win point operations, as they should.**  `Set` and `Dictionary` do O(1) hashing per operation; a crit-bit tree walks one node per critical bit — O(k) pointer-chasing that no constant tuning removes.  If unordered point access is all you need, use the built-ins.
- **`OrderedSet`/`OrderedDictionary` are superb until you remove.**  Dense flat storage plus a hash index gives near-`Set` point speed, the fastest iteration of the whole field, and `Set`-class memory.  The catch is by design: removal shifts elements to preserve insertion order — O(n) each, so removing all 100,000 one by one goes quadratic (260–530× slower than `Set`; whole-container operations like `removeAll` or filtering stay cheap).  And the order they keep is *insertion* order: sorted output still pays `.sorted()`.  (The `CBA` types offer insertion order too, via `insertionOrder()` — from the opposite direction: sorted iteration is primary, insertion order is the free extra, and removal stays O(k).)
- **Among *persistent* structures, CHAMP is the throughput king.**  `TreeSet`/`TreeDictionary` land within 1.2–4.7× of the built-ins on every operation and take the least memory of any dictionary measured — a high bar set by a 32-way branching factor (log₃₂ depth, cache-friendly node arrays) against the crit-bit tree's 2-way branching (one node per bit).  What CHAMP cannot offer is any useful order: iteration follows hash order, so sorted output pays `.sorted()`, and prefix/range queries are unavailable at any price.
- **Ordered output is where crit-bit pays.**  When sorted output is required, `CBASet` runs even with the whole hash field on `UInt64` (5.0 vs 5.3–6.6 ms) and beats it on `String` (6.1 vs 10.9–12.1 ms) — and, unlike `.sorted()`, streams the order without materializing an n-element array.  Beyond raw sorted iteration it offers what no hash container can at any speed: `prefix(_:)` in O(k), deterministic canonical iteration, and shape-independence from insertion order.
- **Hash containers also win memory, by 2–4×.**  Flat tables and 32-way tries amortize structure across many elements per node; a binary tree carries n − 1 two-way branches.  The crit-bit consolation is that its structure cost is fixed and worst-case-free: no load factor, no rehashing spikes.
- **Union is tree-merged, not inserted.**  `union`/`formUnion` recursively merge the two trees, linking (CBT) or block-copying (CBA) whole subtrees wherever the operands' key ranges are disjoint — for fully disjoint ranges the CBT merge is O(1) regardless of size.  That puts `CBTSet.union` at 2.4× of `Set` (vs ~30× when it inserted elements one by one), on par with the persistent `TreeSet`, while sharing structure with both operands.
- **CBA closes most of CBT's speed gap.**  The flat-array backing is 3–14× faster than the node-backed tree across every timing row — allocation cost, not the algorithm, dominates CBT's numbers (clearest in `remove`, where CBT rebuilds a path of nodes per deletion).  Union is the exception: there CBT's structure sharing wins and CBA's fresh compacted copy costs more.
- **On memory, CBA now beats CBT outright.**  CBT's 79 B/elem is ~200,000 individual heap objects (a boxed leaf plus a boxed branch per element, each with malloc headers); CBA's 52 B/elem is **two** allocations — branch nodes are packed to 12 bytes (`Int32` triples, capping capacity at ~2 billion elements) — whose total still includes geometric-growth capacity slack (up to ~2×), and a long-lived CBA that has seen many removals additionally retains tombstones until it empties (not shown: these tables build fresh containers).  Between the two: pick `CBA` for throughput, memory, and allocator friendliness, `CBT` for O(k) copies and subtree-sharing `prefix(_:)`.
- `String` keys narrow every speed ratio — hashing must touch every byte just like the bit-walk does, and the walk's per-node byte extraction is a smaller relative cost.

The harness lives in [BenchmarkTests.swift](Tests/CritBitTreeTests/BenchmarkTests.swift).  Unless the `BENCHMARK` environment variable is set, the manifest excludes the benchmark from compilation entirely and drops the swift-collections dependency, so `swift test` and CI neither fetch nor build any of it — the library itself remains dependency-free.
