import HarkCore
import SwiftUI

/// The model's answer as the panel shows it: `MarkdownBlocks` splits the text into blocks and the renderer maps
/// each one to SwiftUI — headings, lists, fenced code, tables, quotes, rules and paragraphs — with the inline
/// spans (`**bold**`, `*italic*`, `` `code` ``, links) read by Foundation's CommonMark parser. Read-only:
/// `AskView` binds the raw markdown to the editor behind the review's toggle, and the hidden height-measure copy
/// renders through this same view, so what shows and what measures can never drift. A span that fails to parse —
/// a half-open marker mid-stream — shows the words exactly as the model wrote them until it closes, and a shape
/// the parser does not know stays a paragraph, so no word is ever lost.
struct AskMarkdownView: View {
    let text: String

    var body: some View {
        MarkdownBlockList(blocks: MarkdownBlocks.parse(text), spacing: 8)
            // The person's request of 2026-12-14: the answer's text is selectable by mouse. One
            // modifier for the whole block list so every block's Text — heading, paragraph, list
            // item, table cell, quote, code fence — selects; the hidden height-measure copy
            // renders through this same view and selection changes no layout.
            .textSelection(.enabled)
    }
}

/// One level of blocks, top to bottom. The nesting — a list's children, a quote's blocks — recurses through this
/// concrete type, so no opaque `body` is ever inferred in terms of itself.
private struct MarkdownBlockList: View {
    let blocks: [MarkdownBlock]
    let spacing: CGFloat

    /// One nesting level of a list: the parser's own two spaces' worth of indent.
    private static let nestIndent: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .heading(let level, let text):
                    // The weight rides the font, not a trait: a markdown AttributedString's runs carry
                    // presentation intents over the environment font, so the base it inherits is what shows.
                    inlineText(text)
                        .font(headingFont(level).weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                case .paragraph(let text):
                    inlineText(text)
                        .fixedSize(horizontal: false, vertical: true)
                case .listItem(let marker, _, _, let text, let children):
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: marker)
                                .foregroundStyle(.secondary)
                            inlineText(text)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if !children.isEmpty {
                            // Children nest inside their parent, one level deeper each time.
                            MarkdownBlockList(blocks: children, spacing: 3)
                                .padding(.leading, Self.nestIndent)
                        }
                    }
                case .codeFence(_, let lines):
                    // Verbatim: the fence's lines are code, not prose, so no inline span is parsed in them.
                    Text(verbatim: lines.joined(separator: "\n"))
                        .font(.callout.monospaced())
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                case .table(let header, let alignments, let rows):
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 4) {
                        GridRow {
                            ForEach(Array(header.enumerated()), id: \.offset) { column, cell in
                                tableCell(cell, column: column, alignments: alignments, header: true)
                            }
                        }
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            GridRow {
                                ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                                    tableCell(cell, column: column, alignments: alignments, header: false)
                                }
                            }
                        }
                    }
                case .quote(let children):
                    HStack(alignment: .top, spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(.tertiary)
                            .frame(width: 3)
                        MarkdownBlockList(blocks: children, spacing: 8)
                            .foregroundStyle(.secondary)
                    }
                case .rule:
                    Divider()
                }
            }
        }
    }
}

/// One table cell: inline-rendered, bolded in the header row, and lined up by its column's colons. The weight
/// rides the font, as the heading's does, for the same reason.
private func tableCell(_ text: String, column: Int, alignments: [TableAlignment?], header: Bool) -> some View {
    inlineText(text)
        .font(header ? .body.weight(.bold) : .body)
        .gridCellAnchor(anchor(column < alignments.count ? alignments[column] : nil))
}

/// The heading's size by level: the semantic sizes, each level a step down from the one above.
private func headingFont(_ level: Int) -> Font {
    switch level {
    case 1: .title
    case 2: .title2
    case 3: .title3
    case 4: .headline
    case 5: .body
    default: .callout
    }
}

/// A column's alignment as the cell's anchor; a column the delimiter row left plain lines up leading.
private func anchor(_ alignment: TableAlignment?) -> UnitPoint {
    switch alignment {
    case .center: .center
    case .trailing: .trailing
    case .leading, nil: .leading
    }
}

/// One inline span as SwiftUI Text: Foundation's CommonMark parser reads the emphasis, code, links and
/// strikethrough, and preserves whitespace so a paragraph's lines keep their breaks. Text that fails to parse
/// stays exactly as the model wrote it — the honest rendering of an incomplete answer mid-stream.
private func inlineText(_ text: String) -> Text {
    guard
        let parsed = try? AttributedString(
            markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )
    else { return Text(verbatim: text) }
    return Text(parsed)
}
