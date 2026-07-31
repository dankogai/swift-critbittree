//: [Previous: CBTSet](@previous)
/*:
 # CBTDictionary

 A dictionary backed by a crit-bit tree: behaves like `Dictionary`,
 but iterates in ascending key order and supports prefix search on
 keys.  Only the key is constrained (to `CritBitAvailable`) — values
 can be of any type.
 */
import CritBitTree

//: Dictionary literals, subscripts, and nil-assignment removal, just like `Dictionary`:
var numbers: CBTDictionary<String, Int> = ["one": 1, "three": 3, "two": 2]
numbers["two"]
numbers["four"]                     // nil: not present
numbers["four"] = 4
numbers["four"]
numbers["four"] = nil               // removes the entry
numbers.count

//: Iteration is always in ascending key order:
for (key, value) in numbers {
    print("\(key): \(value)")
}
Array(numbers.keys)
Array(numbers.values)
numbers.first                       // the entry with the minimum key

//: `updateValue` returns the old value; the `default:` subscript makes counting a one-liner:
numbers.updateValue(11, forKey: "one")
var tally = CBTDictionary<Substring, Int>()
for word in "to be or not to be".split(separator: " ") {
    tally[word, default: 0] += 1
}
print(tally)

//: `merge`, `mapValues`, and `filter` work as with `Dictionary` — and `mapValues` reuses the tree shape outright:
numbers.merge([("five", 5), ("two", 22)]) { old, new in new }
print(numbers)
print(numbers.mapValues { $0 * 100 })
print(numbers.filter { $0.value % 2 == 0 })

//: ## Prefix search on keys
let capitals: CBTDictionary<String, String> = [
    "japan": "Tokyo", "jamaica": "Kingston", "jordan": "Amman", "france": "Paris",
]
print(capitals.prefix("ja"))
capitals.prefix("j").count
capitals.prefix("x").isEmpty
//: [Next: CBASet](@next)
