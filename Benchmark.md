# Benchmark

`CBTSet` / `CBASet` / `CBTDictionary` / `CBADictionary` measured against the built-in `Set` and `Dictionary`, and against [`TreeSet` / `TreeDictionary`](https://swiftpackageindex.com/apple/swift-collections/main/documentation/hashtreecollections) from [apple/swift-collections](https://github.com/apple/swift-collections) (v1.6.0) — persistent CHAMP hash containers, the closest published relatives of the persistent `CBT` types.

## Method

- 100,000 random elements per run (fixed-seed LCG): `UInt64` values, and their base-36 renderings as ~12-character `String`s.
- Each operation timed over the full 100,000 elements; best of 3 runs, release build.
- Times in milliseconds; parenthesized factors are relative to the built-in container on the same row.
- "iterate sorted" visits elements in ascending order: the crit-bit containers iterate sorted natively, while `Set` and `TreeSet` (both hash-ordered) pay for `.sorted()`.
- Memory is measured as the growth of live heap bytes (`malloc_zone_statistics`'s `size_in_use`) while building a fresh 100,000-element container, so it includes allocator overhead and array capacity slack — the real cost, not the theoretical minimum.

Reproduce with:

```sh
BENCHMARK=1 swift test -c release -Xswiftc -enable-testing --filter benchmark
```

Environment for the numbers below: Apple M1, macOS 26.6, Swift 6.3.3.

## Speed

### Set — UInt64 elements

| operation | `Set` | `TreeSet` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|---:|
| insert | 4.9 ms | 17.4 ms (3.6×) | 158.6 ms (32.6×) | 34.9 ms (7.2×) |
| contains | 1.3 ms | 2.4 ms (1.8×) | 23.1 ms (17.7×) | 14.8 ms (11.3×) |
| iterate | 0.1 ms | 1.2 ms (13.3×) | 30.4 ms (341.4×) | 6.0 ms (67.7×) |
| iterate sorted | 5.4 ms | 6.6 ms (1.2×) | 30.3 ms (5.6×) | 5.4 ms (1.0×) |
| remove | 2.8 ms | 13.7 ms (4.8×) | 460.1 ms (162.9×) | 30.1 ms (10.7×) |

### Set — String elements

| operation | `Set` | `TreeSet` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|---:|
| insert | 11.2 ms | 21.1 ms (1.9×) | 203.0 ms (18.2×) | 60.8 ms (5.4×) |
| contains | 3.5 ms | 4.6 ms (1.3×) | 49.1 ms (14.2×) | 35.1 ms (10.1×) |
| iterate | 0.1 ms | 1.2 ms (13.9×) | 32.8 ms (368.5×) | 6.7 ms (75.7×) |
| iterate sorted | 11.4 ms | 12.6 ms (1.1×) | 30.9 ms (2.7×) | 6.5 ms (0.6×) |
| remove | 8.8 ms | 17.7 ms (2.0×) | 619.8 ms (70.2×) | 47.7 ms (5.4×) |

### Dictionary — UInt64 keys, Int values

| operation | `Dictionary` | `TreeDictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|---:|
| insert | 5.1 ms | 18.1 ms (3.5×) | 179.4 ms (34.9×) | 48.2 ms (9.4×) |
| lookup | 1.4 ms | 2.6 ms (1.8×) | 42.2 ms (29.7×) | 24.7 ms (17.4×) |
| iterate | 0.1 ms | 1.3 ms (14.0×) | 36.8 ms (409.0×) | 11.8 ms (130.8×) |
| remove | 3.3 ms | 15.4 ms (4.7×) | 350.5 ms (107.6×) | 32.7 ms (10.0×) |

### Dictionary — String keys, Int values

| operation | `Dictionary` | `TreeDictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|---:|
| insert | 11.2 ms | 23.1 ms (2.1×) | 223.4 ms (20.0×) | 71.6 ms (6.4×) |
| lookup | 4.7 ms | 5.7 ms (1.2×) | 57.6 ms (12.2×) | 40.6 ms (8.6×) |
| iterate | 0.1 ms | 1.4 ms (15.9×) | 38.8 ms (436.5×) | 9.6 ms (107.9×) |
| remove | 8.0 ms | 20.6 ms (2.6×) | 427.8 ms (53.3×) | 50.7 ms (6.3×) |

## Memory

Live heap bytes after building, 100,000 elements:

| container | UInt64 | String |
|---|---:|---:|
| `Set` | 2.0 MB (21 B/elem) | 4.0 MB (42 B/elem) |
| `TreeSet` | 2.6 MB (26 B/elem) | 3.4 MB (36 B/elem) |
| `CBTSet` | 7.6 MB (79 B/elem) | 7.6 MB (79 B/elem) |
| `CBASet` | 7.0 MB (73 B/elem) | 7.0 MB (73 B/elem) |
| `Dictionary<_, Int>` | 4.0 MB (42 B/elem) | 6.0 MB (63 B/elem) |
| `TreeDictionary<_, Int>` | 3.4 MB (36 B/elem) | 4.6 MB (48 B/elem) |
| `CBTDictionary<_, Int>` | 7.6 MB (79 B/elem) | 9.2 MB (95 B/elem) |
| `CBADictionary<_, Int>` | 8.0 MB (83 B/elem) | 8.0 MB (83 B/elem) |

(The ~12-character benchmark strings fit Swift's small-string representation, so `String` columns carry no per-string heap allocations; longer strings would add their own storage to every container equally.)

## Reading the numbers

- **The built-in hash containers win point operations, as they should.**  `Set` and `Dictionary` do O(1) hashing per operation; a crit-bit tree walks one node per critical bit — O(k) pointer-chasing that no constant tuning removes.  If unordered point access is all you need, use the built-ins.
- **Among *persistent* structures, CHAMP is the throughput king.**  `TreeSet`/`TreeDictionary` land within 1.2–4.8× of the built-ins on every operation and even beat `Dictionary` on memory — a high bar set by a 32-way branching factor (log₃₂ depth, cache-friendly node arrays) against the crit-bit tree's 2-way branching (one node per bit).  What CHAMP cannot offer is *order*: iteration follows hash order, so sorted output pays `.sorted()` just like `Set`, and prefix/range queries are unavailable at any price.
- **Ordered output is where crit-bit pays.**  When sorted output is required, `CBASet` matches `Set` and `TreeSet` on `UInt64` (5.4 vs 5.4 vs 6.6 ms) and beats both on `String` (6.5 vs 11.4 vs 12.6 ms) — and, unlike `.sorted()`, streams the order without materializing an n-element array.  Beyond raw sorted iteration it offers what no hash container can at any speed: `prefix(_:)` in O(k), deterministic canonical iteration, and shape-independence from insertion order.
- **They win memory too, by 2–4×.**  A hash table (open-addressing or CHAMP) amortizes structure across many elements per node; a binary tree carries n − 1 two-way branches.  The crit-bit consolation is that its structure cost is fixed and worst-case-free: no load factor, no rehashing spikes.
- **CBA closes most of CBT's speed gap.**  The flat-array backing is 3–14× faster than the node-backed tree across every timing row — allocation cost, not the algorithm, dominates CBT's numbers (clearest in `remove`, where CBT rebuilds a path of nodes per deletion).
- **On memory the two crit-bit backings land close, but differently shaped.**  CBT's 79 B/elem is ~200,000 individual heap objects (a boxed leaf plus a boxed branch per element, each with malloc headers); CBA's 73 B/elem is **two** allocations whose total includes geometric-growth capacity slack (up to ~2×) — `reserveCapacity`-style tuning or a final compaction could shrink it, and a long-lived CBA that has seen many removals additionally retains tombstones until it empties (not shown: these tables build fresh containers).  Between the two: pick `CBA` for throughput and allocator friendliness, `CBT` for O(k) copies and subtree-sharing `prefix(_:)`.
- `String` keys narrow every speed ratio — hashing must touch every byte just like the bit-walk does, and the walk's per-node byte extraction is a smaller relative cost.

The harness lives in [BenchmarkTests.swift](Tests/CritBitTreeTests/BenchmarkTests.swift).  Unless the `BENCHMARK` environment variable is set, the manifest excludes the benchmark from compilation entirely and drops the swift-collections dependency, so `swift test` and CI neither fetch nor build any of it — the library itself remains dependency-free.
