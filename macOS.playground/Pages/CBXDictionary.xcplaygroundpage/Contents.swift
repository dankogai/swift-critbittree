//: [Previous](@previous)

import CritBitTree

/*:
 `CBTDictionary` and `CBADictionary` share their API but not a common
 protocol, so give them a local one and demo both through the same
 generic function.
 */
protocol CBXDictionary: ExpressibleByDictionaryLiteral, CustomStringConvertible {
    subscript(key: Key) -> Value? { get set }
    mutating func merge<S: Sequence>(
        _ other: S, uniquingKeysWith combine: (Value, Value) throws -> Value
    ) rethrows where S.Element == (Key, Value)
}
extension CBTDictionary: CBXDictionary {}
extension CBADictionary: CBXDictionary {}

func demo<D: CBXDictionary>(_: D.Type) where D.Key == String, D.Value == Int {
    var cbxd: D = ["zero": 0, "one": 1]
    cbxd["two"] = 2
    print(cbxd)
    cbxd["one"] = -1
    print(cbxd)
    cbxd.merge([("three", 3), ("four", 4)]) { old, new in new }
    print(cbxd)
}
demo(CBTDictionary<String, Int>.self)
demo(CBADictionary<String, Int>.self)

func demoIntKeys<D: CBXDictionary>(_: D.Type) where D.Key == Int, D.Value == String {
    var cbxd: D = [0: "zero"]
    cbxd[1] = "one"
    print(cbxd)
    cbxd[1] = "壱"
    print(cbxd)
}
demoIntKeys(CBTDictionary<Int, String>.self)
demoIntKeys(CBADictionary<Int, String>.self)

//: [Next](@next)
