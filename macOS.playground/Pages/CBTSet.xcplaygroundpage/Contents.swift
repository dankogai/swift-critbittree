/*:
 # CBTSet

 A set backed by a [crit-bit tree](https://cr.yp.to/critbit.html):
 behaves like `Set`, but iterates in sorted order and supports
 prefix search.  Elements must conform to `CritBitAvailable` —
 `String`, `Substring`, all fixed-width integers, and arrays of any
 of those come ready-made.
 */
import CritBitTree

//: Create one from an array literal — duplicates collapse, and iteration is *always* in ascending order, no matter the insertion order:
var fruits: CBTSet<String> = ["banana", "cherry", "apple", "banana"]
fruits.count
Array(fruits)

//: `insert`, `contains`, and `remove` behave exactly like `Set`:
fruits.insert("date")
fruits.insert("apple").inserted     // false: already present
fruits.contains("banana")
fruits.remove("cherry")             // returns the removed element
fruits.remove("cherry")             // nil the second time
Array(fruits)

//: All of `SetAlgebra` is available:
let odds: CBTSet<Int> = [1, 3, 5, 7, 9]
let primes: CBTSet<Int> = [2, 3, 5, 7]
Array(odds.union(primes))
Array(odds.intersection(primes))
Array(odds.symmetricDifference(primes))
Array(odds.subtracting(primes))
odds.isSuperset(of: [3, 5])
odds.isDisjoint(with: [2, 4])

//: ## Prefix search — the crit-bit specialty
//: All elements sharing a prefix occupy one subtree, so `prefix(_:)` finds them in O(length of the prefix), and the result shares that subtree with the original:
let words: CBTSet<String> = ["app", "apple", "applesauce", "apply", "banana", "band"]
Array(words.prefix("app"))
Array(words.prefix("appl"))
words.prefix("ba").count
words.prefix("z").isEmpty

//: ## Beyond strings
//: Integers — signed or not — order numerically, and arrays of conforming elements are elements too, in shortlex order:
let ints: CBTSet<Int> = [42, -1, 7, 0]
Array(ints)                         // [-1, 0, 7, 42]
let lists: CBTSet<[Int]> = [[1, 2], [1], [2], [1, 2, 0]]
Array(lists)                        // shorter arrays first; [1, 2, 0] ≠ [1, 2]

//: ## Value semantics
//: Copies are independent values; the persistent tree shares structure until mutated, so copying is cheap:
let snapshot = fruits
fruits.insert("elderberry")
Array(snapshot)
Array(fruits)
//: [Next: CBTDictionary](@next)
