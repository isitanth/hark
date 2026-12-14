import Foundation
import Testing

@testable import HarkCore

/// `CommandConfigParser.firstAnchor`: every place libyaml can start an anchor, and `&` that starts none.
@Suite struct FirstAnchorTests {
    @Test(
        arguments: [
            ("&a x", 1, 1), ("x:\t&a y", 1, 4), ("a:\n&b x", 2, 1), ("a\u{85}&b", 2, 1), ("a\u{2028}&b", 2, 1),
            ("a\u{2029}&b", 2, 1), ("[x,&a y]", 1, 4), ("[&a y]", 1, 2), ("[x]&a", 1, 4), ("{&a y}", 1, 2),
            ("{x}&a", 1, 4), ("{x:&a y}", 1, 4), ("[?&a y]", 1, 3), ("\u{FEFF}&a", 1, 2), ("x\n\u{FEFF}&a y", 2, 2),
            ("&9", 1, 1), ("&_", 1, 1), ("&-x", 1, 1), ("é: &a x", 1, 4),
        ] as [(String, Int, Int)])
    func findsAnAnchor(_ text: String, _ line: Int, _ column: Int) {
        #expect(CommandConfigParser.firstAnchor(in: text) == ConfigLocation(line: line, column: column))
    }

    @Test(arguments: ["R&D", "a & b", "\"&q\"", "'&q'", "&", "& x", "&.x", "a&&b", "x\n&"])
    func findsNoAnchor(_ text: String) {
        #expect(CommandConfigParser.firstAnchor(in: text) == nil)
    }

    /// A second BOM is no longer the file's: libyaml skips it at the start of the line, before the anchor.
    @Test func findsAnAnchorBehindASecondBOM() throws {
        let error = #expect(throws: ConfigError.self) {
            try CommandConfig.parse(Data("\u{FEFF}\u{FEFF}&root\nversion: 2\n".utf8))
        }
        #expect(error == ConfigError(.anchorsNotSupported, at: ConfigLocation(line: 1, column: 2)))
    }
}
