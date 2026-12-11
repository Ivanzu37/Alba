import Testing
@testable import AlbaKit

@Test("Newer versions", arguments: [
    ("1.1", "1.0", true),
    ("1.10", "1.9", true),
    ("v2.0", "1.9.9", true),
    ("1.0.1", "1.0", true),
    ("1.0", "1.0", false),
    ("1.0", "1.0.0", false),
    ("0.9", "1.0", false),
])
func newer(_ candidate: String, _ current: String, expected: Bool) {
    #expect(Version.isNewer(candidate, than: current) == expected)
}
