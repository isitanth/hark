import Foundation
import Yams
import os

/// Bytes to a composed YAML document, then to `CommandConfig`. Everything that is not the schema lives here: the size
/// cap, the BOM, strict UTF-8, line endings, the translation of libyaml's errors, and the stack the parse runs on.
enum CommandConfigParser {
    /// Yams composes a node per nesting level by recursion, and libyaml lets the text nest about 1,000 levels: 380
    /// nested sequences quit the release build on a cooperative thread's 512 KiB, and 1,000 take about 1.4 MB. The
    /// parse runs on a thread of its own with room to spare; only the pages it touches are used. No alias can make the
    /// tree deeper than the text: anchors are refused before Yams reads anything (`firstAnchor`).
    static let stackSize = 32 << 20

    static func parse(_ data: Data) throws(ConfigError) -> CommandConfig {
        try onOwnStack { () throws(ConfigError) -> CommandConfig in try parseHere(data) }
    }

    /// Runs `body` on a thread with `stackSize` of stack, at the caller's quality of service, and waits for it. The
    /// parse is short, and the thread is not one of the cooperative pool's, so the wait cannot hold up the work it
    /// waits for. A semaphore lends no priority, hence the quality of service passed on by hand.
    private static func onOwnStack<T: Sendable>(
        _ body: @escaping @Sendable () throws(ConfigError) -> T
    ) throws(ConfigError) -> T {
        let outcome = OSAllocatedUnfairLock<Result<T, ConfigError>?>(initialState: nil)
        let done = DispatchSemaphore(value: 0)
        let thread = Thread {
            let result = Result { () throws(ConfigError) -> T in try body() }
            outcome.withLock { $0 = result }
            done.signal()
        }
        thread.stackSize = stackSize
        thread.qualityOfService = QualityOfService(rawValue: Int(qos_class_self().rawValue)) ?? .default
        thread.start()
        done.wait()
        // The thread stores its result before it signals.
        return try outcome.withLock { $0 }!.get()
    }

    private static func parseHere(_ data: Data) throws(ConfigError) -> CommandConfig {
        let text = try decode(data)
        if let anchor = firstAnchor(in: text) { throw ConfigError(.anchorsNotSupported, at: anchor) }
        let parser: Parser
        let root: Node?
        do {
            parser = try Parser(yaml: text, encoding: .utf8)
            root = try parser.singleRoot()
        } catch let error as YamlError {
            throw configError(from: error)
        } catch {
            throw ConfigError(.syntax(String(describing: error)))
        }
        // Yams holds each node's anchor weakly and the parser owns the anchors: once the parser is gone, every anchor
        // reads nil and the walker could no longer refuse them.
        defer { withExtendedLifetime(parser) {} }
        guard let root, !ConfigNodes.isNull(root) else { throw ConfigError(.empty) }
        return try CommandConfigSchema.read(root)
    }

    /// Size, BOM, strict UTF-8, CRLF and lone CR to LF, then the characters libyaml's reader refuses.
    ///
    /// libyaml counts CRLF and CR as one line break each, so the rewrite leaves every line and column where it was;
    /// it only means nothing downstream has to know about CR. The character check duplicates libyaml's reader on
    /// purpose: the reader reports a byte offset with no line, and it reads ahead, so its error would not point at the
    /// character.
    static func decode(_ data: Data) throws(ConfigError) -> String {
        guard data.count <= CommandConfig.maximumFileSize else { throw ConfigError(.tooLarge(bytes: data.count)) }
        var bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
            bytes.removeFirst(3)
        }
        let decoded = String(decoding: bytes, as: UTF8.self)
        guard decoded.utf8.elementsEqual(bytes) else { throw ConfigError(.notUTF8) }

        var text = String.UnicodeScalarView()
        var line = 1
        var column = 1
        var previousWasCR = false
        for scalar in decoded.unicodeScalars {
            defer { previousWasCR = scalar == "\r" }
            if scalar == "\n" && previousWasCR {
                continue
            }
            guard isReadable(scalar) else {
                throw ConfigError(.syntax("control characters are not allowed"), at: .init(line: line, column: column))
            }
            let normalized: Unicode.Scalar = scalar == "\r" ? "\n" : scalar
            text.append(normalized)
            if isLineBreak(normalized) {
                line += 1
                column = 1
            } else {
                column += 1
            }
        }
        return String(text)
    }

    /// libyaml's reader: tab, line feed, carriage return, NEL, and printable text outside the surrogates, U+FFFE and
    /// U+FFFF.
    private static func isReadable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09, 0x0A, 0x0D, 0x20...0x7E, 0x85, 0xA0...0xD7FF, 0xE000...0xFFFD, 0x10000...0x10FFFF: true
        default: false
        }
    }

    /// The breaks libyaml counts as a new line once CR is gone: LF, NEL, and the Unicode line and paragraph separators.
    private static func isLineBreak(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "\n" || scalar == "\u{85}" || scalar == "\u{2028}" || scalar == "\u{2029}"
    }

    /// Where the first anchor starts, found before Yams composes anything. Yams resolves an alias by copying its
    /// anchored node, so links of nested aliases build a tree far deeper than the text, about 130,000 levels at the size
    /// cap, whose release overflowed a 32 MiB stack; and a link that holds the previous one twice makes a key that Yams
    /// hashes along every path, a time that doubles with each link. Without an anchor no alias resolves. The schema
    /// refuses anchors anyway: the error now points at the `&`, where it pointed at the node's first property, the same
    /// place unless a tag comes before the anchor.
    ///
    /// An anchor is a `&` where libyaml can start a token (`readsAsAnchor`). A `&` there inside a string, a plain value
    /// or a comment is refused too, and is reported before any other problem of the file, earlier syntax errors
    /// included: a rare hand-written file is refused that libyaml would read, but no anchor gets through. The emitter
    /// escapes such a `&`, so what Settings writes reads back.
    static func firstAnchor(in text: String) -> ConfigLocation? {
        let scalars = Array(text.unicodeScalars)
        var line = 1
        var column = 1
        for (index, scalar) in scalars.enumerated() {
            if scalar == "&",
                readsAsAnchor(
                    after: index > 0 ? scalars[index - 1] : nil,
                    before: index + 1 < scalars.count ? scalars[index + 1] : nil)
            {
                return ConfigLocation(line: line, column: column)
            }
            if isLineBreak(scalar) {
                line += 1
                column = 1
            } else {
                column += 1
            }
        }
        return nil
    }

    /// Whether a `&` between these two characters starts an anchor for libyaml. It starts a token at the start of the
    /// text, after a blank, a line break, a BOM (libyaml skips one at the start of any line) or one of `, [ ] { } : ?`,
    /// and its name is ASCII letters and digits, `_` and `-`.
    static func readsAsAnchor(after previous: Unicode.Scalar?, before next: Unicode.Scalar?) -> Bool {
        guard let next, isAnchorCharacter(next) else { return false }
        guard let previous else { return true }
        return previous == " " || previous == "\t" || previous == "\u{FEFF}" || isLineBreak(previous)
            || ",[]{}:?".unicodeScalars.contains(previous)
    }

    private static func isAnchorCharacter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x5F, 0x2D: true
        default: false
        }
    }

    private static func configError(from error: YamlError) -> ConfigError {
        switch error {
        case .scanner(let context, let problem, let mark, _),
            .parser(let context, let problem, let mark, _),
            .composer(let context, let problem, let mark, _):
            let detail = context.map { "\(problem) (\($0.text) at \(ConfigNodes.location($0.mark)))" } ?? problem
            return ConfigError(.syntax(detail), at: ConfigNodes.location(mark))
        case .duplicatedKeysInMapping(let duplicates, let context):
            // Yams reports where the key first appears, not the mapping that holds it, so the path stays empty.
            return ConfigError(.duplicateKey(duplicates.first ?? "", path: ""), at: ConfigNodes.location(context.mark))
        case .reader(let problem, _, _, _):
            // `decode` already refused what the reader refuses; this is the backstop.
            return ConfigError(problem.localizedCaseInsensitiveContains("utf") ? .notUTF8 : .syntax(problem))
        default:
            return ConfigError(.syntax(error.description))
        }
    }
}
