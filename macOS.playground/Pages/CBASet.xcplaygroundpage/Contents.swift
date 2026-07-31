//: [Previous: CBTDictionary](@previous)
/*:
 # CBASet

 The same crit-bit tree as `CBTSet`, stored in two flat arrays
 instead of allocated nodes — substantially faster in practice (see
 `Benchmark.md`), with the identical API and semantics: sorted
 iteration, `SetAlgebra`, prefix search.
 */
import CritBitTree

//: Everything from the `CBTSet` page works verbatim:
var fruits: CBASet<String> = ["banana", "cherry", "apple", "banana"]
Array(fruits)                       // sorted, duplicates collapsed
fruits.insert("date")
fruits.contains("banana")
fruits.remove("cherry")

let odds: CBASet<Int> = [1, 3, 5, 7, 9]
let primes: CBASet<Int> = [2, 3, 5, 7]
Array(odds.intersection(primes))
Array(odds.symmetricDifference(primes))

let words: CBASet<String> = ["app", "apple", "applesauce", "banana"]
Array(words.prefix("app"))

/*:
 ## The extra ability: `insertionOrder()`

 The backing arrays are append-only, so a `CBASet` remembers the
 order in which its members arrived — something neither `CBTSet`
 nor the standard `Set` can do.
 */
var log = CBASet<String>()
log.insert("charlie")
log.insert("alpha")
log.insert("bravo")
Array(log)                          // iteration: sorted
Array(log.insertionOrder())         // storage: insertion order

//: Updating an existing member keeps its position; remove-then-insert moves it to the end:
log.update(with: "alpha")
Array(log.insertionOrder())         // unchanged
log.remove("charlie")
log.insert("charlie")
Array(log.insertionOrder())         // charlie moved to the end

//: ## Value semantics, still
//: `Array`'s copy-on-write makes copies independent (a mutated copy pays one whole-array copy, unlike CBT's cheap path copy — the speed/sharing trade-off between the two backings):
let snapshot = fruits
fruits.insert("elderberry")
Array(snapshot)
Array(fruits)
//: [Next: CBADictionary](@next)
