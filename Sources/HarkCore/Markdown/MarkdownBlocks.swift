import Foundation

/// How a table column lines up, from the colons of its delimiter row.
public enum TableAlignment: Sendable, Equatable {
    case leading
    case center
    case trailing
}

/// One block of a model's answer, as the panel's read-only renderer maps it to views. Inline
/// markers stay inside the text: the renderer parses them with Foundation's
/// `AttributedString(markdown:)`, and `MarkdownPlain` strips them for the clipboard and Insert.
public enum MarkdownBlock: Sendable, Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case listItem(marker: String, ordered: Bool, indent: Int, text: String, children: [MarkdownBlock])
    case codeFence(language: String?, lines: [String])
    case table(header: [String], alignments: [TableAlignment?], rows: [[String]])
    case quote(children: [MarkdownBlock])
    case rule
}

/// Splits a markdown answer into the blocks the panel renders: a pragmatic CommonMark subset,
/// the formats models actually produce. Anything not recognised stays a paragraph, so no word is
/// ever lost. Setext headings (a title over a `---` line) and four-space indented code are not
/// recognised on purpose: a model's answer does not need them, and a misread heading costs less
/// than a misread paragraph.
public enum MarkdownBlocks {

    /// The blocks of `text`, top to bottom.
    public static func parse(_ text: String) -> [MarkdownBlock] {
        let lines = normalized(text)
        var index = 0
        return blocks(lines: lines, from: 0, to: lines.count, into: &index, indent: 0)
    }

    private struct Marker {
        let text: String
        let ordered: Bool
        let content: String
    }

    private struct Item {
        let next: Int
        let text: String
        let children: [MarkdownBlock]
    }

    private struct Region {
        let block: MarkdownBlock
        let next: Int
    }

    private static func normalized(_ text: String) -> [String] {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
    }

    private static func blocks(
        lines: [String], from start: Int, to end: Int, into index: inout Int, indent: Int
    ) -> [MarkdownBlock] {
        var out: [MarkdownBlock] = []
        var paragraph: [String] = []
        index = start
        func flush() {
            if !paragraph.isEmpty {
                out.append(.paragraph(paragraph.joined(separator: "\n")))
                paragraph = []
            }
        }
        while index < end {
            let line = lines[index]
            let leading = leadingSpaces(line)
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                flush()
                index += 1
                continue
            }
            if leading <= 3, let fence = fence(lines: lines, at: index, end: end) {
                flush()
                out.append(fence.block)
                index = fence.next
                continue
            }
            if leading <= 3, let heading = heading(line) {
                flush()
                out.append(.heading(level: heading.0, text: heading.1))
                index += 1
                continue
            }
            if leading <= 3, isRule(line) {
                flush()
                out.append(.rule)
                index += 1
                continue
            }
            if leading <= 3, isQuote(line) {
                flush()
                let quoteEnd = quoteEnd(lines: lines, from: index, end: end)
                let collected = (index..<quoteEnd).map { stripQuote(lines[$0]) }
                var inner = 0
                out.append(
                    .quote(children: blocks(lines: collected, from: 0, to: collected.count, into: &inner, indent: 0)))
                index = quoteEnd
                continue
            }
            if leading <= 3, let table = table(lines: lines, at: index, end: end) {
                flush()
                out.append(table.block)
                index = table.next
                continue
            }
            if leading <= 3, let marker = marker(line), leading >= indent {
                flush()
                let item = item(lines: lines, at: index, end: end, indent: leading, marker: marker)
                out.append(
                    .listItem(
                        marker: marker.text, ordered: marker.ordered, indent: leading, text: item.text,
                        children: item.children))
                index = item.next
                continue
            }
            paragraph.append(line)
            index += 1
        }
        flush()
        return out
    }

    /// One list item and everything under it: its continuation lines and its nested marker runs.
    private static func item(lines: [String], at start: Int, end: Int, indent: Int, marker: Marker) -> Item {
        var stop = start + 1
        while stop < end {
            let line = lines[stop]
            if line.trimmingCharacters(in: .whitespaces).isEmpty { break }
            if leadingSpaces(line) <= indent { break }
            stop += 1
        }
        var parts: [String] = [marker.content]
        var children: [MarkdownBlock] = []
        var i = start + 1
        while i < stop {
            let line = lines[i]
            let leading = leadingSpaces(line)
            if Self.marker(line) != nil, leading > indent {
                var j = i
                while j < stop {
                    let candidate = lines[j]
                    if candidate.trimmingCharacters(in: .whitespaces).isEmpty {
                        j += 1
                        continue
                    }
                    if leadingSpaces(candidate) < leading { break }
                    j += 1
                }
                children += listItems(lines: lines, from: i, to: j, indent: leading)
                i = j
            } else {
                parts.append(String(line.drop(while: { $0 == " " || $0 == "\t" })))
                i += 1
            }
        }
        return Item(next: stop, text: parts.joined(separator: "\n"), children: children)
    }

    private static func listItems(lines: [String], from start: Int, to end: Int, indent: Int) -> [MarkdownBlock] {
        var out: [MarkdownBlock] = []
        var i = start
        while i < end {
            let line = lines[i]
            guard let marker = marker(line), leadingSpaces(line) >= indent else {
                i += 1
                continue
            }
            let item = item(lines: lines, at: i, end: end, indent: leadingSpaces(line), marker: marker)
            out.append(
                .listItem(
                    marker: marker.text, ordered: marker.ordered, indent: leadingSpaces(line), text: item.text,
                    children: item.children))
            i = item.next
        }
        return out
    }

    private static func fence(lines: [String], at start: Int, end: Int) -> Region? {
        guard leadingSpaces(lines[start]) <= 3, let open = fenceOpen(lines[start]) else { return nil }
        var i = start + 1
        var body: [String] = []
        while i < end {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.count >= open.run.count, trimmed.allSatisfy({ $0 == open.character }) {
                return Region(block: .codeFence(language: open.language, lines: body), next: i + 1)
            }
            body.append(line)
            i += 1
        }
        return Region(block: .codeFence(language: open.language, lines: body), next: end)
    }

    private struct OpenFence {
        let run: String
        let character: Character
        let language: String?
    }

    private static func fenceOpen(_ line: String) -> OpenFence? {
        let leading = leadingSpaces(line)
        guard leading <= 3 else { return nil }
        let rest = line.dropFirst(leading)
        guard rest.hasPrefix("```") || rest.hasPrefix("~~~") else { return nil }
        let character = rest.first!
        let run = rest.prefix(while: { $0 == character })
        let info = rest.dropFirst(run.count).trimmingCharacters(in: .whitespaces)
        // A closing fence holds nothing but its own characters; an opening fence may carry a language.
        if info.contains(character) { return nil }
        return OpenFence(
            run: String(run), character: character,
            language: info.split(separator: " ").first.map(String.init))
    }

    private static func isFence(_ line: String) -> Bool {
        fenceOpen(line) != nil
    }

    private static func heading(_ line: String) -> (Int, String)? {
        let leading = leadingSpaces(line)
        guard leading <= 3 else { return nil }
        let rest = line.dropFirst(leading)
        let hashes = rest.prefix(while: { $0 == "#" })
        guard (1...6).contains(hashes.count) else { return nil }
        let after = rest.dropFirst(hashes.count)
        guard after.isEmpty || after.first == " " || after.first == "\t" else { return nil }
        var text = String(after).trimmingCharacters(in: .whitespaces)
        while text.hasSuffix("#") { text = String(text.dropLast()) }
        return (hashes.count, text.trimmingCharacters(in: .whitespaces))
    }

    private static func isRule(_ line: String) -> Bool {
        let leading = leadingSpaces(line)
        guard leading <= 3 else { return false }
        let rest = line.dropFirst(leading).filter { $0 != " " && $0 != "\t" }
        guard let first = rest.first, first == "-" || first == "*" || first == "_" else { return false }
        guard rest.count >= 3 else { return false }
        return rest.allSatisfy { $0 == first }
    }

    private static func isQuote(_ line: String) -> Bool {
        leadingSpaces(line) <= 3 && line.drop(while: { $0 == " " }).hasPrefix(">")
    }

    private static func stripQuote(_ line: String) -> String {
        var rest = line.drop(while: { $0 == " " })
        guard rest.hasPrefix(">") else { return String(line) }
        rest = rest.dropFirst()
        if rest.first == " " { rest = rest.dropFirst() }
        return String(rest)
    }

    private static func quoteEnd(lines: [String], from start: Int, end: Int) -> Int {
        var i = start
        while i < end {
            let line = lines[i]
            if isQuote(line) {
                i += 1
                continue
            }
            // A lazy continuation: a plain line keeps the quote's paragraph alive.
            if !line.trimmingCharacters(in: .whitespaces).isEmpty, i > start, !startsBlock(line) {
                i += 1
                continue
            }
            break
        }
        return i
    }

    private static func startsBlock(_ line: String) -> Bool {
        guard leadingSpaces(line) <= 3 else { return false }
        if isFence(line) { return true }
        if heading(line) != nil { return true }
        if isRule(line) { return true }
        if isQuote(line) { return true }
        if marker(line) != nil { return true }
        return false
    }

    private static func table(lines: [String], at start: Int, end: Int) -> Region? {
        guard start + 1 < end, lines[start].contains("|"), let delimiter = delimiter(lines[start + 1]) else {
            return nil
        }
        let header = row(lines[start])
        guard !header.isEmpty, header.count == delimiter.count else { return nil }
        var rows: [[String]] = []
        var i = start + 2
        while i < end {
            let line = lines[i]
            if line.trimmingCharacters(in: .whitespaces).isEmpty || !line.contains("|") || startsBlock(line) {
                break
            }
            let cells = row(line)
            guard !cells.isEmpty else { break }
            rows.append(cells)
            i += 1
        }
        return Region(block: .table(header: header, alignments: delimiter, rows: rows), next: i)
    }

    private static func delimiter(_ line: String) -> [TableAlignment?]? {
        let cells = row(line)
        guard !cells.isEmpty else { return nil }
        var out: [TableAlignment?] = []
        for cell in cells {
            let body = cell.filter { $0 != ":" && $0 != "-" }
            guard body.isEmpty, cell.allSatisfy({ $0 == ":" || $0 == "-" }), cell.contains("-") else { return nil }
            if cell.hasPrefix(":") && cell.hasSuffix(":") {
                out.append(.center)
            } else if cell.hasSuffix(":") {
                out.append(.trailing)
            } else if cell.hasPrefix(":") {
                out.append(.leading)
            } else {
                out.append(nil)
            }
        }
        return out
    }

    /// A table row's cells: the outer pipes dropped, split on the pipes that are not escaped.
    private static func row(_ line: String) -> [String] {
        var rest = line.trimmingCharacters(in: .whitespaces)
        if rest.hasPrefix("|") { rest = String(rest.dropFirst()) }
        if rest.hasSuffix("|"), !rest.hasSuffix("\\|") { rest = String(rest.dropLast()) }
        var cells: [String] = []
        var current = ""
        var escaped = false
        for character in rest {
            if escaped {
                current.append(character)
                escaped = false
                continue
            }
            if character == "\\" {
                escaped = true
                current.append(character)
                continue
            }
            if character == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
                continue
            }
            current.append(character)
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func marker(_ line: String) -> Marker? {
        let leading = leadingSpaces(line)
        guard leading <= 7 else { return nil }
        let rest = line.dropFirst(leading)
        var i = rest.startIndex
        var digits = ""
        while i < rest.endIndex, rest[i].isNumber, digits.count < 9 {
            digits.append(rest[i])
            i = rest.index(after: i)
        }
        guard i < rest.endIndex else { return nil }
        let symbol = rest[i]
        let ordered: Bool
        let text: String
        if !digits.isEmpty, symbol == "." || symbol == ")" {
            ordered = true
            text = digits + String(symbol)
            i = rest.index(after: i)
        } else if symbol == "-" || symbol == "*" || symbol == "+" {
            ordered = false
            text = String(symbol)
            i = rest.index(after: i)
        } else {
            return nil
        }
        guard i < rest.endIndex ? rest[i] == " " || rest[i] == "\t" : true else { return nil }
        while i < rest.endIndex, rest[i] == " " || rest[i] == "\t" {
            i = rest.index(after: i)
        }
        return Marker(text: text, ordered: ordered, content: String(rest[i...]).trimmingCharacters(in: .whitespaces))
    }

    private static func leadingSpaces(_ line: String) -> Int {
        var count = 0
        for character in line {
            if character == " " || character == "\t" { count += 1 } else { break }
        }
        return count
    }
}
