import Foundation

/// The answer as plain text: what Insert and Copy put where the user asked, and what the folded
/// transcript rows, the restatement chip and the tooltips quote. The block structure comes from
/// `MarkdownBlocks`, so what the panel renders and what lands in the document can never drift:
/// markers are removed here and nowhere else.
public enum MarkdownPlain {

    /// `text` without its markdown: headings lose their hashes, lists keep their markers and
    /// indentation, tables become one row per line with cells joined by " | ", fences keep their
    /// lines, rules and quote markers go. Inline spans go through Foundation's CommonMark parser,
    /// so `**bold**` loses its stars while `snake_case` and a lone `*` keep theirs.
    public static func strip(_ text: String) -> String {
        render(MarkdownBlocks.parse(text), depth: 0, top: true)
    }

    private static func render(_ blocks: [MarkdownBlock], depth: Int, top: Bool) -> String {
        var pieces: [(String, listish: Bool)] = []
        for block in blocks {
            switch block {
            case .heading(_, let text):
                pieces.append((inline(text), listish: false))
            case .paragraph(let text):
                pieces.append((inline(text), listish: false))
            case .listItem(let marker, _, _, let text, let children):
                let pad = String(repeating: "  ", count: depth)
                var line = pad + marker + " " + inline(text)
                if !children.isEmpty {
                    let nested = render(children, depth: depth + 1, top: false)
                    if !nested.isEmpty { line += "\n" + nested }
                }
                pieces.append((line, listish: true))
            case .codeFence(_, let lines):
                pieces.append((lines.joined(separator: "\n"), listish: false))
            case .table(let header, _, let rows):
                let lines = ([header] + rows).map { $0.map(inline).joined(separator: " | ") }
                pieces.append((lines.joined(separator: "\n"), listish: false))
            case .quote(let children):
                let nested = render(children, depth: depth, top: false)
                if !nested.isEmpty { pieces.append((nested, listish: false)) }
            case .rule:
                break
            }
        }
        var out = ""
        for (index, piece) in pieces.enumerated() {
            if index > 0 {
                let previous = pieces[index - 1].listish
                out += previous && piece.listish ? "\n" : "\n\n"
            }
            out += piece.0
        }
        return top ? out : out
    }

    /// One inline span as plain text: Foundation's CommonMark parser removes the markers and keeps
    /// the words. Text it cannot parse — a half-open marker mid-stream, an odd star — stays
    /// exactly as the model wrote it, which is the honest rendering of an incomplete answer.
    private static func inline(_ text: String) -> String {
        guard text.contains(where: { "*_`~".contains($0) }) else { return text }
        guard
            let parsed = try? AttributedString(
                markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        else { return text }
        return String(parsed.characters)
    }
}
