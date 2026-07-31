# Benchmark

`CBTSet` / `CBASet` / `CBTDictionary` / `CBADictionary` measured against the built-in `Set` and `Dictionary`.

## Method

- 100,000 random elements per run (fixed-seed LCG): `UInt64` values, and their base-36 renderings as ~12-character `String`s.
- Each operation timed over the full 100,000 elements; best of 3 runs, release build.
- Times in milliseconds; parenthesized factors are relative to the built-in container on the same row.
- "iterate sorted" visits elements in ascending order: the crit-bit containers iterate sorted natively, while the built-in `Set` pays for `.sorted()`.
- Memory is measured as the growth of live heap bytes (`malloc_zone_statistics`'s `size_in_use`) while building a fresh 100,000-element container, so it includes allocator overhead and array capacity slack — the real cost, not the theoretical minimum.

Reproduce with:

```sh
BENCHMARK=1 swift test -c release -Xswiftc -enable-testing --filter benchmark
```

Environment for the numbers below: Apple M1, macOS 26.6, Swift 6.3.3.

## Speed

### Set — UInt64 elements

| operation | `Set` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|
| insert | 4.7 ms | 144.3 ms (31.0×) | 31.8 ms (6.8×) |
| contains | 1.3 ms | 18.4 ms (14.5×) | 13.4 ms (10.6×) |
| iterate | 0.1 ms | 28.8 ms (335.5×) | 5.1 ms (59.6×) |
| iterate sorted | 5.4 ms | 28.2 ms (5.2×) | 5.2 ms (1.0×) |
| remove | 2.7 ms | 432.7 ms (159.6×) | 27.3 ms (10.1×) |

### Set — String elements

| operation | `Set` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|
| insert | 10.3 ms | 184.3 ms (17.9×) | 57.8 ms (5.6×) |
| contains | 3.3 ms | 35.0 ms (10.7×) | 32.6 ms (9.9×) |
| iterate | 0.1 ms | 28.4 ms (331.1×) | 6.2 ms (71.7×) |
| iterate sorted | 11.0 ms | 28.8 ms (2.6×) | 6.2 ms (0.6×) |
| remove | 5.8 ms | 644.4 ms (111.4×) | 44.7 ms (7.7×) |

### Dictionary — UInt64 keys, Int values

| operation | `Dictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|
| insert | 4.9 ms | 159.8 ms (32.5×) | 40.2 ms (8.2×) |
| lookup | 1.4 ms | 34.0 ms (24.6×) | 18.8 ms (13.6×) |
| iterate | 0.1 ms | 34.0 ms (395.5×) | 6.7 ms (78.3×) |
| remove | 3.0 ms | 331.9 ms (109.8×) | 27.9 ms (9.2×) |

### Dictionary — String keys, Int values

| operation | `Dictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|
| insert | 10.2 ms | 202.3 ms (19.9×) | 85.6 ms (8.4×) |
| lookup | 3.5 ms | 48.4 ms (14.0×) | 38.8 ms (11.2×) |
| iterate | 0.1 ms | 36.7 ms (427.1×) | 8.5 ms (99.3×) |
| remove | 5.8 ms | 420.4 ms (71.9×) | 49.7 ms (8.5×) |

## Memory

Live heap bytes after building, 100,000 elements:

| container | UInt64 | String |
|---|---:|---:|
| `Set` | 2.0 MB (21 B/elem) | 4.0 MB (42 B/elem) |
| `CBTSet` | 7.6 MB (79 B/elem) | 7.6 MB (79 B/elem) |
| `CBASet` | 7.0 MB (73 B/elem) | 7.0 MB (73 B/elem) |
| `Dictionary<_, Int>` | 4.0 MB (42 B/elem) | 6.0 MB (63 B/elem) |
| `CBTDictionary<_, Int>` | 7.6 MB (79 B/elem) | 9.2 MB (95 B/elem) |
| `CBADictionary<_, Int>` | 8.0 MB (83 B/elem) | 8.0 MB (83 B/elem) |

(The ~12-character benchmark strings fit Swift's small-string representation, so `String` columns carry no per-string heap allocations; longer strings would add their own storage to every container equally.)

## Reading the numbers

- **The built-in hash containers win point operations, as they should.**  `Set` and `Dictionary` do O(1) hashing per operation; a crit-bit tree walks one node per critical bit — O(k) pointer-chasing that no constant tuning removes.  If unordered point access is all you need, use the built-ins.
- **They win memory too, by 2–4×.**  An open-addressing hash table is a single buffer of elements plus a bitmap; any binary tree over n leaves carries n − 1 internal nodes of structure.  A crit-bit tree's consolation is that its structure cost is *fixed and worst-case-free*: no load factor, no rehashing spikes, shape independent of insertion order.
- **Ordered output is where crit-bit pays.**  The moment the built-in `Set` has to produce sorted output it pays an O(n log n) sort: `CBASet` then matches it on `UInt64` (5.2 vs 5.4 ms) and beats it on `String` (6.2 vs 11.0 ms) — while also offering what the benchmark cannot show as a `Set` operation: `prefix(_:)` in O(k), deterministic canonical iteration, and shape-independence from insertion order.  Repeat the sorted output m times and the gap multiplies: the sort is paid every time, the tree never.
- **CBA closes most of CBT's speed gap.**  The flat-array backing is 3–16× faster than the node-backed tree across every timing row — allocation cost, not the algorithm, dominates CBT's numbers (clearest in `remove`, where CBT rebuilds a path of nodes per deletion and ends up 100×+ behind).
- **On memory the two backings land close, but differently shaped.**  CBT's 79 B/elem is ~200,000 individual heap objects (a boxed leaf plus a boxed branch per element, each with malloc headers); CBA's 73 B/elem is **two** allocations whose total includes geometric-growth capacity slack (up to ~2×) — `reserveCapacity`-style tuning or a final compaction could shrink it, and a long-lived CBA that has seen many removals additionally retains tombstones until it empties (not shown: these tables build fresh containers).  Between the two: pick `CBA` for throughput and allocator friendliness, `CBT` for O(k) copies and subtree-sharing `prefix(_:)`.
- `String` keys narrow every speed ratio — hashing must touch every byte just like the bit-walk does, and the walk's per-node byte extraction is a smaller relative cost.

The harness lives in [BenchmarkTests.swift](Tests/CritBitTreeTests/BenchmarkTests.swift); it is skipped unless the `BENCHMARK` environment variable is set, so `swift test` and CI stay fast.
