//: [Previous: CBASet](@previous)
/*:
 # CBADictionary

 The same crit-bit tree as `CBTDictionary`, stored in flat arrays —
 the fastest of the crit-bit containers, with the identical API:
 ascending-key iteration, `Dictionary`-style subscripts, prefix
 search on keys.
 */
import CritBitTree

//: Everything from the `CBTDictionary` page works verbatim:
var numbers: CBADictionary<String, Int> = ["one": 1, "three": 3, "two": 2]
numbers["two"]
numbers["four"] = 4
numbers["four"] = nil               // removes the entry
Array(numbers.keys)                 // always in ascending key order

var tally = CBADictionary<Substring, Int>()
for word in "to be or not to be".split(separator: " ") {
    tally[word, default: 0] += 1
}
print(tally)

let capitals: CBADictionary<String, String> = [
    "japan": "Tokyo", "jamaica": "Kingston", "jordan": "Amman", "france": "Paris",
]
print(capitals.prefix("ja"))

//: `mapValues` is especially at home here — the flat layout makes it a plain array map that reuses the node array as-is:
print(numbers.mapValues { $0 * 100 })

/*:
 ## The extra ability: `insertionOrder()`

 Like `CBASet`, the append-only storage remembers the order entries
 arrived — handy when a dictionary doubles as a log.
 */
var journal = CBADictionary<String, String>()
journal["lunch"] = "ramen"
journal["breakfast"] = "toast"
journal["dinner"] = "curry"
journal.map(\.key)                          // iteration: sorted
journal.insertionOrder().map(\.key)         // storage: insertion order

//: Assigning a new value keeps an entry's position; remove-then-insert moves it to the end:
journal["breakfast"] = "granola"
journal.insertionOrder().map(\.key)         // unchanged
journal["lunch"] = nil
journal["lunch"] = "soba"
journal.insertionOrder().map(\.key)         // lunch moved to the end
