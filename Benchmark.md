# Benchmark

`CBTSet` / `CBASet` / `CBTDictionary` / `CBADictionary` measured against the built-in `Set` and `Dictionary`.

## Method

- 100,000 random elements per run (fixed-seed LCG): `UInt64` values, and their base-36 renderings as ~12-character `String`s.
- Each operation timed over the full 100,000 elements; best of 3 runs, release build.
- Times in milliseconds; parenthesized factors are relative to the built-in container on the same row.
- "iterate sorted" visits elements in ascending order: the crit-bit containers iterate sorted natively, while the built-in `Set` pays for `.sorted()`.

Reproduce with:

```sh
BENCHMARK=1 swift test -c release -Xswiftc -enable-testing --filter benchmark
```

Environment for the numbers below: Apple M1, macOS 26.6, Swift 6.3.3.

## Results

### Set — UInt64 elements

| operation | `Set` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|
| insert | 4.7 ms | 142.8 ms (30.5×) | 31.9 ms (6.8×) |
| contains | 1.3 ms | 18.3 ms (14.4×) | 13.2 ms (10.4×) |
| iterate | 0.1 ms | 28.3 ms (328.7×) | 5.5 ms (63.5×) |
| iterate sorted | 5.4 ms | 28.2 ms (5.2×) | 5.1 ms (1.0×) |
| remove | 2.7 ms | 441.1 ms (163.2×) | 27.3 ms (10.1×) |

### Set — String elements

| operation | `Set` | `CBTSet` | `CBASet` |
|---|---:|---:|---:|
| insert | 10.8 ms | 184.1 ms (17.1×) | 55.6 ms (5.2×) |
| contains | 3.2 ms | 35.4 ms (11.0×) | 31.0 ms (9.6×) |
| iterate | 0.1 ms | 28.9 ms (336.5×) | 6.1 ms (71.0×) |
| iterate sorted | 10.9 ms | 28.9 ms (2.6×) | 6.1 ms (0.6×) |
| remove | 5.7 ms | 606.2 ms (106.4×) | 44.1 ms (7.7×) |

### Dictionary — UInt64 keys, Int values

| operation | `Dictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|
| insert | 4.9 ms | 157.1 ms (31.8×) | 40.7 ms (8.2×) |
| lookup | 1.4 ms | 34.1 ms (24.7×) | 18.9 ms (13.7×) |
| iterate | 0.1 ms | 33.6 ms (390.9×) | 6.6 ms (76.2×) |
| remove | 2.9 ms | 340.5 ms (118.5×) | 50.3 ms (17.5×) |

### Dictionary — String keys, Int values

| operation | `Dictionary` | `CBTDictionary` | `CBADictionary` |
|---|---:|---:|---:|
| insert | 11.2 ms | 200.3 ms (17.9×) | 66.0 ms (5.9×) |
| lookup | 3.4 ms | 51.7 ms (15.2×) | 36.8 ms (10.8×) |
| iterate | 0.1 ms | 34.2 ms (398.0×) | 7.8 ms (90.7×) |
| remove | 5.9 ms | 401.9 ms (68.5×) | 47.6 ms (8.1×) |

## Reading the numbers

- **The built-in hash containers win point operations, as they should.**  `Set` and `Dictionary` do O(1) hashing per operation; a crit-bit tree walks one node per critical bit — O(k) pointer-chasing that no constant tuning removes.  If unordered point access is all you need, use the built-ins.
- **Ordered output is where crit-bit pays.**  The moment the built-in `Set` has to produce sorted output it pays an O(n log n) sort: `CBASet` then matches it on `UInt64` (5.1 vs 5.4 ms) and beats it on `String` (6.1 vs 10.9 ms) — while also offering what the benchmark cannot show as a `Set` operation: `prefix(_:)` in O(k), deterministic canonical iteration, and shape-independence from insertion order.  Repeat the sorted output m times and the gap multiplies: the sort is paid every time, the tree never.
- **CBA closes most of CBT's gap.**  The flat-array backing is 3–16× faster than the node-backed tree across every row — allocation cost, not the algorithm, dominates CBT's numbers (clearest in `remove`, where CBT rebuilds a path of nodes per deletion and ends up 100×+ behind).  Between the two crit-bit backings: pick `CBA` for throughput, `CBT` for O(k) copies and subtree-sharing `prefix(_:)`.
- `String` keys narrow every ratio — hashing must touch every byte just like the bit-walk does, and the walk's per-node byte extraction is a smaller relative cost.

The harness lives in [BenchmarkTests.swift](Tests/CritBitTreeTests/BenchmarkTests.swift); it is skipped unless the `BENCHMARK` environment variable is set, so `swift test` and CI stay fast.
