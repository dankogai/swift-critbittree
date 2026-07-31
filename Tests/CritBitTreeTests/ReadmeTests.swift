import Testing
@testable import CritBitTree

@Test func readmeSynopsis() async throws {
    var set: CBTSet<String> = ["swift", "critbit", "tree"]
    set.insert("banana")
    #expect(set.contains("swift"))
    #expect(Array(set) == ["banana", "critbit", "swift", "tree"])
    #expect(set.prefix("cr") == ["critbit"])

    let s: CBTSet<String> = ["app", "apple", "applesauce", "banana"]
    #expect(s.prefix("app") == ["app", "apple", "applesauce"])

    let d: CBTDictionary<String, Int> = ["app": 1, "apple": 2, "banana": 3]
    #expect(d.prefix("app") == ["app": 1, "apple": 2])

    var freq = CBTDictionary<Substring, Int>()
    for word in "to be or not to be".split(separator: " ") {
        freq[word, default: 0] += 1
    }
    #expect("\(freq)" == #"["be": 2, "not": 1, "or": 1, "to": 2]"#)
}
