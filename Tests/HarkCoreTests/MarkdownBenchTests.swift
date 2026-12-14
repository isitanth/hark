import Foundation
import HarkCore
import Testing

/// The 0.2.3 format bench: replay the ask templates against a configured profile — twelve turns
/// each — and check, of every reply, what the panel will render and what the document will receive.
/// Gated like the other live tests: HARK_TEST_LLM_URL and HARK_TEST_LLM_KEY; the key goes into a
/// fake store, never the Keychain. Replies stay in memory, as every ask's does.
@Suite(
    .enabled(
        if: ProcessInfo.processInfo.environment["HARK_TEST_LLM_URL"] != nil
            && ProcessInfo.processInfo.environment["HARK_TEST_LLM_KEY"] != nil),
    .serialized)
struct MarkdownBenchTests {

    /// N≥10 per template shape, as the plan's bench requires.
    static let turns = 12

    private static let environment = ProcessInfo.processInfo.environment

    /// One pixel, enough for the server to accept a frame; the bench is about the words, not the pixels.
    private static let onePixelPNG = Data(
        base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
            .data(using: .utf8)!)!

    private func client() -> LLMClient {
        LLMClient(
            transport: URLSessionLLMTransport(),
            secrets: FakeSecretStore(["live-test": Self.environment["HARK_TEST_LLM_KEY"] ?? ""]))
    }

    private func profile() throws -> ProviderProfile {
        let url = try #require(URL(string: Self.environment["HARK_TEST_LLM_URL"] ?? ""))
        return ProviderProfile(name: "live-test", baseURL: url, extra: ["enable_thinking": .bool(false)])
    }

    private func modelID(_ client: LLMClient, _ profile: ProviderProfile) async throws -> String {
        let result = await LLMProbe(client: client).check(profile)
        guard case .connected(let model) = result else {
            Issue.record("probe failed: \(String(describing: result))")
            return ""
        }
        return model
    }

    /// The three shapes a turn takes: a selection ask, an assistant ask, a framed ask.
    private func messages(shape: Int) -> [ChatMessage] {
        switch shape {
        case 0:
            return AskPrompt(
                instruction: "Résume la sélection en deux points clés.",
                selection: "La réunion du comité budgétaire de jeudi a validé le plan de migration du réseau vers la "
                    + "plateforme unique. Le budget restant est de 120 000 euros pour le trimestre."
            ).messages
        case 1:
            return AskPrompt(
                request: "Donne moi les trois chiffres clés d'un marché belge des dépenses IT en 2026."
            ).messages
        default:
            return AskPrompt(
                instruction: "Donne les chiffres clés du tableau.",
                selection: nil,
                image: ImagePart(data: Self.onePixelPNG)
            ).messages
        }
    }

    /// The answer with its code taken out: fenced blocks and inline spans, so the strip's markers can
    /// be checked where they matter — in prose — without code's verbatim characters tripping the check.
    private func stripCode(_ text: String) -> String {
        var out: [String] = []
        var inFence = false
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
                continue
            }
            if inFence { continue }
            var current = ""
            var inSpan = false
            for character in line {
                if character == "`" {
                    inSpan.toggle()
                    continue
                }
                if !inSpan { current.append(character) }
            }
            out.append(current)
        }
        return out.joined(separator: "\n")
    }

    /// Every inline span of a block, nested blocks included.
    private func inlineSpans(of block: MarkdownBlock) -> [String] {
        switch block {
        case .heading(_, let text), .paragraph(let text): return [text]
        case .listItem(_, _, _, let text, let children): return [text] + children.flatMap(inlineSpans(of:))
        case .quote(let children): return children.flatMap(inlineSpans(of:))
        case .table(let header, _, let rows):
            return ([header] + rows).flatMap { $0 }
        case .codeFence: return []
        case .rule: return []
        }
    }

    @Test(arguments: [0, 1, 2])
    func everyReplyRendersAndStripsWithoutMarkers(_ shape: Int) async throws {
        let client = client()
        let profile = try profile()
        let model = try await modelID(client, profile)
        guard !model.isEmpty else { return }
        for turn in 0..<Self.turns {
            var events: [LLMEvent] = []
            for await event in client.complete(
                messages(shape: shape), model: model, profile: profile
            ) { events.append(event) }
            let reply = events.texts.joined()
            guard !reply.isEmpty else {
                Issue.record("shape \(shape) turn \(turn): empty reply")
                continue
            }
            // The panel: every block parses, and every inline span parses — a fallback would show raw markers.
            for block in MarkdownBlocks.parse(reply) {
                for span in inlineSpans(of: block) where span.contains(where: { "*_`~".contains($0) }) {
                    guard
                        (try? AttributedString(
                            markdown: span, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
                        )) != nil
                    else {
                        Issue.record("shape \(shape) turn \(turn): inline span fell back: \(span)")
                        continue
                    }
                }
            }
            // The document: what Insert and Copy send holds no marker outside code. Code is verbatim by
            // design — a fence's lines and an inline span's content keep every character — so the check
            // reads the answer with its code taken out first.
            let prose = MarkdownPlain.strip(stripCode(reply))
            for marker in ["**", "__", "`"] {
                #expect(!prose.contains(marker), "shape \(shape) turn \(turn): \(marker) survived the strip")
            }
            #expect(
                !prose.split(separator: "\n").contains { $0.hasPrefix("# ") },
                "shape \(shape) turn \(turn): a heading hash survived the strip")
        }
    }
}
