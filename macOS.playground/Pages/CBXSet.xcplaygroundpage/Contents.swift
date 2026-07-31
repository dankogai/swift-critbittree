//: [Previous](@previous)

import CritBitTree

/*:
 `CBTSet` and `CBASet` both conform to `SetAlgebra`, so one generic
 demo covers both.
 */
func demo<S: SetAlgebra & CustomStringConvertible>(_: S.Type)
where S.Element == String, S.ArrayLiteralElement == String {
    var cbxs: S = ["zero"]
    cbxs.insert("one")
    print(cbxs)
    print(cbxs.contains("zero"))
    print(cbxs.contains("two"))
}
demo(CBTSet<String>.self)
demo(CBASet<String>.self)

//: [Next](@next)
