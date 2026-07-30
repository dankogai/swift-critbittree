import Testing
@testable import CritBitTree

@Test func readmeSynopsis() async throws {
    var set: CBTSet<String> = ["swift", "critbit", "tree"]
    set.insert("banana")
    #expect(set.contains("swift"))
    #expect(Array(set) == ["banana", "critbit", "swift", "tree"])

    var freq = CBTDictionary<Substring, Int>()
    for word in "to be or not to be".split(separator: " ") {
        freq[word, default: 0] += 1
    }
    #expect("\(freq)" == #"["be": 2, "not": 1, "or": 1, "to": 2]"#)
}
