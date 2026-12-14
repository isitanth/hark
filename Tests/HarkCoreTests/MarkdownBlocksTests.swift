import Testing

@testable import HarkCore

/// The block parser: the formats models actually produce, and the shapes that must not be
/// mistaken for them. Exhaustive per CLAUDE.md — every block type, the nesting, the tables with
/// their alignments, the fences with and without a language, and the fallbacks.
@Suite("Markdown blocks")
struct MarkdownBlocksTests {

    @Test("An empty answer has no blocks")
    func empty() {
        #expect(MarkdownBlocks.parse("").isEmpty)
        #expect(MarkdownBlocks.parse("\n\n  \n").isEmpty)
    }

    @Test("Plain words stay one paragraph, lines joined")
    func paragraph() {
        #expect(
            MarkdownBlocks.parse("Oui, cette image est très complémentaire.\nElle fournit le contexte.")
                == [.paragraph("Oui, cette image est très complémentaire.\nElle fournit le contexte.")])
    }

    @Test("A blank line splits paragraphs")
    func paragraphs() {
        #expect(MarkdownBlocks.parse("one\n\ntwo") == [.paragraph("one"), .paragraph("two")])
    }

    @Test("Headings of every level, a bare one and closing hashes")
    func headings() {
        #expect(MarkdownBlocks.parse("# Titre") == [.heading(level: 1, text: "Titre")])
        #expect(MarkdownBlocks.parse("###### six") == [.heading(level: 6, text: "six")])
        #expect(MarkdownBlocks.parse("##") == [.heading(level: 2, text: "")])
        #expect(MarkdownBlocks.parse("## Tit##") == [.heading(level: 2, text: "Tit")])
        #expect(MarkdownBlocks.parse("####### seven") == [.paragraph("####### seven")])
        #expect(MarkdownBlocks.parse("#No space") == [.paragraph("#No space")])
    }

    @Test("Unordered markers - * + and ordered 1. 1)")
    func lists() {
        #expect(
            MarkdownBlocks.parse("- un\n- deux")
                == [
                    .listItem(marker: "-", ordered: false, indent: 0, text: "un", children: []),
                    .listItem(marker: "-", ordered: false, indent: 0, text: "deux", children: []),
                ])
        #expect(
            MarkdownBlocks.parse("* un\n+ deux")
                == [
                    .listItem(marker: "*", ordered: false, indent: 0, text: "un", children: []),
                    .listItem(marker: "+", ordered: false, indent: 0, text: "deux", children: []),
                ])
        #expect(
            MarkdownBlocks.parse("1. un\n2) deux")
                == [
                    .listItem(marker: "1.", ordered: true, indent: 0, text: "un", children: []),
                    .listItem(marker: "2)", ordered: true, indent: 0, text: "deux", children: []),
                ])
        #expect(
            MarkdownBlocks.parse("-") == [.listItem(marker: "-", ordered: false, indent: 0, text: "", children: [])])
    }

    @Test("A line starting with a year and a dot is an ordered marker, as CommonMark says")
    func yearMarker() {
        #expect(
            MarkdownBlocks.parse("2026. was a year")
                == [.listItem(marker: "2026.", ordered: true, indent: 0, text: "was a year", children: [])])
    }

    @Test("An indented continuation line stays in its item")
    func continuation() {
        #expect(
            MarkdownBlocks.parse("- un\n  qui continue\n- deux")
                == [
                    .listItem(marker: "-", ordered: false, indent: 0, text: "un\nqui continue", children: []),
                    .listItem(marker: "-", ordered: false, indent: 0, text: "deux", children: []),
                ])
    }

    @Test("A deeper marker run nests under its parent")
    func nested() {
        #expect(
            MarkdownBlocks.parse("- parent\n  - child\n    - grandchild\n- sibling")
                == [
                    .listItem(
                        marker: "-", ordered: false, indent: 0, text: "parent",
                        children: [
                            .listItem(
                                marker: "-", ordered: false, indent: 2, text: "child",
                                children: [
                                    .listItem(marker: "-", ordered: false, indent: 4, text: "grandchild", children: [])
                                ])
                        ]),
                    .listItem(marker: "-", ordered: false, indent: 0, text: "sibling", children: []),
                ])
    }

    @Test("A fence with a language, a fence without, and an unterminated one")
    func fences() {
        #expect(
            MarkdownBlocks.parse("```swift\nlet x = 1\n```")
                == [.codeFence(language: "swift", lines: ["let x = 1"])])
        #expect(MarkdownBlocks.parse("```\ncode\n```") == [.codeFence(language: nil, lines: ["code"])])
        #expect(MarkdownBlocks.parse("~~~\ncode\n~~~") == [.codeFence(language: nil, lines: ["code"])])
        #expect(MarkdownBlocks.parse("```\nunclosed") == [.codeFence(language: nil, lines: ["unclosed"])])
        #expect(MarkdownBlocks.parse("a `not a fence` b") == [.paragraph("a `not a fence` b")])
    }

    @Test("A table with alignments, and a header whose columns do not match")
    func tables() {
        #expect(
            MarkdownBlocks.parse("| a | b |\n|:--|--:|\n| 1 | 2 |")
                == [
                    .table(
                        header: ["a", "b"], alignments: [.leading, .trailing], rows: [["1", "2"]])
                ])
        #expect(
            MarkdownBlocks.parse("a | b\n- | -")
                == [.table(header: ["a", "b"], alignments: [nil, nil], rows: [])])
        #expect(MarkdownBlocks.parse("| a | b |\n| --- |") == [.paragraph("| a | b |\n| --- |")])
        #expect(MarkdownBlocks.parse("no pipes here") == [.paragraph("no pipes here")])
    }

    @Test("A table row with an escaped pipe keeps it")
    func escapedPipe() {
        #expect(
            MarkdownBlocks.parse("a | b\n- |-|\n1 \\| 2 | 3")
                == [.table(header: ["a", "b"], alignments: [nil, nil], rows: [["1 \\| 2", "3"]])])
    }

    @Test("Quotes strip their marker and nest")
    func quotes() {
        #expect(
            MarkdownBlocks.parse("> cited\n> more")
                == [.quote(children: [.paragraph("cited\nmore")])])
        #expect(
            MarkdownBlocks.parse("> > deep") == [.quote(children: [.quote(children: [.paragraph("deep")])])])
        #expect(
            MarkdownBlocks.parse("> lazy\ncontinues") == [.quote(children: [.paragraph("lazy\ncontinues")])])
    }

    @Test("Rules of -, * and _ are rules, and so is - - -")
    func rules() {
        #expect(MarkdownBlocks.parse("---") == [.rule])
        #expect(MarkdownBlocks.parse("***") == [.rule])
        #expect(MarkdownBlocks.parse("___") == [.rule])
        #expect(MarkdownBlocks.parse("- - -") == [.rule])
        #expect(MarkdownBlocks.parse("- item") != [.rule])
        #expect(MarkdownBlocks.parse("--") == [.paragraph("--")])
    }

    @Test("Carriage returns are normalised")
    func crlf() {
        #expect(MarkdownBlocks.parse("- un\r\n- deux") == MarkdownBlocks.parse("- un\n- deux"))
    }

    @Test("The shape of the defect turn: restatement, blank, bullets with bold markers")
    func defectShape() {
        let text = """
            %% L'utilisateur demande les chiffres clés du marché.

            Voici les éléments clés à utiliser :

            - **Marché total :** 26,0 Md€ en 2026, atteignant 30,8 Md€ en 2030.
            - **CAGR global :** +4,3 % (croissance annuelle composée).
            """
        #expect(
            MarkdownBlocks.parse(text)
                == [
                    .paragraph("%% L'utilisateur demande les chiffres clés du marché."),
                    .paragraph("Voici les éléments clés à utiliser :"),
                    .listItem(
                        marker: "-", ordered: false, indent: 0,
                        text: "**Marché total :** 26,0 Md€ en 2026, atteignant 30,8 Md€ en 2030.", children: []),
                    .listItem(
                        marker: "-", ordered: false, indent: 0,
                        text: "**CAGR global :** +4,3 % (croissance annuelle composée).", children: []),
                ])
    }

    @Test("Setext headings and indented code are not recognised, on purpose")
    func undocumented() {
        // A title over a dash line is a paragraph then a rule, not a level-2 heading.
        #expect(MarkdownBlocks.parse("Titre\n---") == [.paragraph("Titre"), .rule])
        #expect(MarkdownBlocks.parse("    indented code") == [.paragraph("    indented code")])
    }
}
