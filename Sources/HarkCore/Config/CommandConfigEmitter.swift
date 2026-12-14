import Foundation

/// The canonical text of a `CommandConfig`, the one the Settings UI writes.
///
/// Every string is double-quoted with JSON's escapes, which YAML reads the same way, so no phrase or target can be
/// mistaken for a number, a boolean, a comment or a key. Numbers are written in their shortest form.
enum CommandConfigEmitter {
    static func yaml(for config: CommandConfig) -> String {
        var lines = [
            "version: \(CommandConfig.supportedVersion)", "", "defaults:",
            "  threshold: \(number(config.defaults.threshold))",
        ]

        if !config.apps.isEmpty {
            lines += ["", "apps:"]
            for id in config.apps.keys.sorted() {
                lines += ["  \(quoted(id)):", "    insert: \(config.apps[id]?.insert.rawValue ?? "")"]
            }
        }
        for (key, lists) in [("open_verbs", config.openVerbs), ("fillers", config.fillers)] where !lists.isEmpty {
            lines += ["", "\(key):"]
            for language in lists.keys.sorted() {
                lines.append("  \(quoted(language)): \(list(lists[language] ?? []))")
            }
        }
        // Written as read: absent stays absent, and an empty table, which turns the endings off, stays one.
        if let endings = config.endings {
            lines += ["", endings.isEmpty ? "endings: {}" : "endings:"]
            for language in endings.keys.sorted() {
                lines.append("  \(quoted(language)): \(list(endings[language] ?? []))")
            }
        }

        lines.append("")
        if config.commands.isEmpty {
            lines.append("commands: []")
        } else {
            lines.append("commands:")
        }
        for (index, command) in config.commands.enumerated() {
            if index > 0 {
                lines.append("")
            }
            lines += [
                "  - id: \(quoted(command.id))", "    action: \(command.action.rawValue)",
                "    app: \(quoted(command.app))",
            ]
            if !command.aliases.isEmpty {
                lines.append("    aliases: \(list(command.aliases))")
            }
        }
        if let llm = config.llm {
            lines += [""] + self.llm(llm)
        }
        if let assistant = config.assistant {
            lines += [
                "", "assistant:", "  prefix: \(list(assistant.prefix))", "  greetings: \(list(assistant.greetings))",
            ]
        }
        return (lines + [""]).joined(separator: "\n")
    }

    /// Every field of every profile its dialect reads, profiles sorted by name, so that what the file says is what an
    /// ask does. `exact_math` only when it is off.
    private static func llm(_ llm: LLMConfig) -> [String] {
        var lines = ["llm:", "  provider: \(quoted(llm.provider))", "  profiles:"]
        for name in llm.profiles.keys.sorted() {
            guard let profile = llm.profiles[name] else { continue }
            let model =
                switch profile.model {
                case .auto: "auto"
                case .named(let id): quoted(id)
                }
            lines += ["    \(quoted(name)):", "      base_url: \(quoted(profile.baseURL.absoluteString))"]
            switch profile.api {
            case .openAI:
                lines += [
                    "      key: \(profile.key.rawValue)", "      model: \(model)",
                    "      temperature: \(number(profile.temperature))", "      max_tokens: \(profile.maxTokens)",
                    "      extra: \(flowMapping(profile.extra))",
                ]
            case .anthropic:
                // Only the keys this dialect reads: the parser refuses `temperature` and `extra` here.
                lines += [
                    "      api: \(profile.api.rawValue)", "      key: \(profile.key.rawValue)", "      model: \(model)",
                    "      max_tokens: \(profile.maxTokens)",
                ]
                if let effort = profile.effort { lines.append("      effort: \(effort.rawValue)") }
            }
        }
        lines.append("  max_selection_chars: \(llm.maxSelectionChars)")
        // On, the default, writes nothing, so a file stays byte for byte what it was before M13 until the user turns it
        // off: Hark 0.0.9 refuses a file with the key.
        if !llm.exactMath { lines.append("  exact_math: off") }
        return lines
    }

    /// `{"enable_thinking": false}`, keys sorted, or `{}`.
    private static func flowMapping(_ extra: [String: RequestValue]) -> String {
        let fields = extra.keys.sorted().compactMap { key in extra[key].map { "\(quoted(key)): \(scalar($0))" } }
        return "{" + fields.joined(separator: ", ") + "}"
    }

    /// A double keeps its `.0`, so that it reads back as a number and not as an integer.
    private static func scalar(_ value: RequestValue) -> String {
        switch value {
        case .bool(let flag): flag ? "true" : "false"
        case .int(let integer): String(integer)
        case .double(let double): double.description
        case .string(let text): quoted(text)
        }
    }

    /// A flow list of quoted strings: `["open", "launch"]`.
    private static func list(_ items: [String]) -> String {
        "[" + items.map(quoted).joined(separator: ", ") + "]"
    }

    /// A JSON string literal, which is also a valid YAML double-quoted scalar. Beyond what JSON requires, it escapes
    /// what YAML would not read back as written: DEL and the C1 controls, NEL and the Unicode line and paragraph
    /// separators (all line breaks to YAML 1.1), the BOM, the two noncharacters libyaml refuses, and a `&` that the
    /// parser's anchor scan would take for an anchor (`Ben &Jerry`).
    static func quoted(_ text: String) -> String {
        var output = "\""
        let scalars = Array(text.unicodeScalars)
        for (index, scalar) in scalars.enumerated() {
            switch scalar {
            case "\"": output += "\\\""
            case "\\": output += "\\\\"
            case "\n": output += "\\n"
            case "\r": output += "\\r"
            case "\t": output += "\\t"
            case "\u{08}": output += "\\b"
            case "\u{0C}": output += "\\f"
            case "&"
            where CommandConfigParser.readsAsAnchor(
                after: output.unicodeScalars.last, before: index + 1 < scalars.count ? scalars[index + 1] : nil):
                output += "\\u0026"
            default:
                switch scalar.value {
                case 0x00...0x1F, 0x7F...0x9F, 0x2028, 0x2029, 0xFEFF, 0xFFFE, 0xFFFF:
                    let hex = String(scalar.value, radix: 16, uppercase: true)
                    output += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
                default:
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        return output + "\""
    }

    /// Swift's shortest round-tripping form, without the `.0` of a whole number: 0.85, 1, 1e-05.
    static func number(_ value: Double) -> String {
        let text = value.description
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}
