import Testing

@testable import HarkCore

/// The stripper: what Insert, Copy and the folded rows send. Exhaustive per CLAUDE.md — every
/// marker the panel can render, the shapes that must keep their characters, and the no-op.
@Suite("Markdown plain")
struct MarkdownPlainTests {

    @Test("Inline markers lose their stars and backticks")
    func inline() {
        #expect(MarkdownPlain.strip("**bold** and *italics*") == "bold and italics")
        #expect(MarkdownPlain.strip("**Marché total :** 26,0 Md€") == "Marché total : 26,0 Md€")
        #expect(MarkdownPlain.strip("use `copy` here") == "use copy here")
        #expect(MarkdownPlain.strip("~~struck~~") == "struck")
    }

    @Test("A heading loses its hashes")
    func heading() {
        #expect(MarkdownPlain.strip("## Titre") == "Titre")
        #expect(MarkdownPlain.strip("# Un\n\ndepuis") == "Un\n\ndepuis")
    }

    @Test("Lists keep their markers, one per line")
    func lists() {
        #expect(MarkdownPlain.strip("- **a:** 1\n- **b:** 2") == "- a: 1\n- b: 2")
        #expect(MarkdownPlain.strip("1. **a**\n2. b") == "1. a\n2. b")
        #expect(MarkdownPlain.strip("- a\n  - **b**\n- c") == "- a\n  - b\n- c")
    }

    @Test("A continuation line stays in its item")
    func continuation() {
        #expect(MarkdownPlain.strip("- un\n  qui **continue**") == "- un\nqui continue")
    }

    @Test("A fence keeps its lines, markers inside untouched")
    func fence() {
        #expect(MarkdownPlain.strip("```swift\nlet x = **1**\n```") == "let x = **1**")
    }

    @Test("A table becomes rows with cells joined by a pipe")
    func table() {
        #expect(MarkdownPlain.strip("| a | b |\n| - | - |\n| **1** | 2 |") == "a | b\n1 | 2")
    }

    @Test("A quote keeps its words, a rule goes")
    func quoteAndRule() {
        #expect(MarkdownPlain.strip("> **cited**") == "cited")
        #expect(MarkdownPlain.strip("a\n\n---\n\nb") == "a\n\nb")
    }

    @Test("Clean text is untouched")
    func noOp() {
        #expect(
            MarkdownPlain.strip("Oui, cette image est très complémentaire. 26,0 Md€ en 2026.")
                == "Oui, cette image est très complémentaire. 26,0 Md€ en 2026.")
        #expect(MarkdownPlain.strip("") == "")
    }

    @Test("Words that hold stars or underscores keep them")
    func literal() {
        #expect(MarkdownPlain.strip("snake_case_name and 2*3 stay") == "snake_case_name and 2*3 stay")
        #expect(MarkdownPlain.strip("**unclosed mid-stream") == "**unclosed mid-stream")
    }

    @Test("Carriage returns are normalised")
    func crlf() {
        #expect(MarkdownPlain.strip("- a\r\n- **b**") == "- a\n- b")
    }

    @Test("The defect turn strips to the words the panel rendered")
    func defectShape() {
        let text = """
            %% L'utilisateur demande les chiffres clés du marché.

            Voici les éléments clés à utiliser :

            - **Marché total :** 26,0 Md€ en 2026, atteignant 30,8 Md€ en 2030.
            - **CAGR global :** +4,3 % (croissance annuelle composée).
            """
        // The `%%` restatement line is IntentSplit's to take apart, not the stripper's: it stays.
        #expect(
            MarkdownPlain.strip(text)
                == """
                %% L'utilisateur demande les chiffres clés du marché.

                Voici les éléments clés à utiliser :

                - Marché total : 26,0 Md€ en 2026, atteignant 30,8 Md€ en 2030.
                - CAGR global : +4,3 % (croissance annuelle composée).
                """)
    }
}
