import Foundation

// The formula language (M13, b2 §5). S1 implements this.

/// A formula over cell IDs, as the model writes it in its plan: `SUM(C7, C11) - ABS(C15)`.
public indirect enum Formula: Sendable, Equatable {
    case cell(CellID)
    case constant(Decimal)
    case negate(Formula)
    /// A postfix `%`: the value divided by 100.
    case rate(Formula)
    case binary(BinaryOperator, Formula, Formula)
    /// SUM, AVG, MIN, MAX, ABS.
    case call(FormulaFunction, [Formula])
    /// COUNT takes cells only.
    case count([CellID])
    case round(Formula, digits: Int)
    /// ARGMIN, ARGMAX: the winning arm's value, its label naming the row.
    case pick(Pick, [PickArm])
    /// `RES1`… (M14): a result the conversation keeps, by its number, evaluated from its exact `Decimal` and unit.
    /// Never inside COUNT, never a pick label.
    case result(Int)

    /// The formula language of b2 §5.1, by recursive descent: `harness.parse_formula`'s rules and limits.
    public static func parse(_ text: String) -> Result<Formula, PlanDefect> {
        parseKeepingLiterals(text).map(\.formula)
    }

    /// The tree, and its literals as the model wrote them, in the order of `constants`.
    static func parseKeepingLiterals(_ text: String) -> Result<(formula: Formula, literals: [String]), PlanDefect> {
        if text.allSatisfy(\.isWhitespace) { return .failure(.noFormula) }
        if text.count > FormulaLimits.characters { return .failure(.syntax) }
        if hasDecimalComma(text) { return .failure(.syntax) }
        let tokens: [FormulaToken]
        switch FormulaToken.lex(text) {
        case .success(let lexed): tokens = lexed
        case .failure(let defect): return .failure(defect)
        }
        let cellCount = tokens.count {
            switch $0 {
            case .cell, .result: true
            default: false
            }
        }
        if cellCount > FormulaLimits.cells { return .failure(.syntax) }
        var parser = FormulaParser(tokens: tokens)
        guard let parsed = parser.expression(depth: 0), parser.atEnd, !parser.failed else {
            return .failure(parser.tooTall ? .tooLong : .syntax)
        }
        return .success((parsed.formula, parser.literals))
    }

    /// A digit, a comma and a digit with no space: a decimal comma, which would silently split an argument. A number
    /// glued after a letter (`C1,2`) is an ID, not a decimal.
    static func hasDecimalComma(_ text: String) -> Bool {
        let characters = Array(text)
        let isDigit = { (character: Character) in character.isASCII && character.isNumber }
        var position = 0
        while position < characters.count {
            guard isDigit(characters[position]) else {
                position += 1
                continue
            }
            let previous: Character? = position > 0 ? characters[position - 1] : nil
            var end = position
            while end < characters.count, isDigit(characters[end]) { end += 1 }
            if end + 1 < characters.count, characters[end] == ".", isDigit(characters[end + 1]) {
                end += 1
                while end < characters.count, isDigit(characters[end]) { end += 1 }
            }
            let free = previous.map { !($0.isLetter || isDigit($0) || $0 == ".") } ?? true
            if free, end + 1 < characters.count, characters[end] == ",", isDigit(characters[end + 1]) { return true }
            position = end
        }
        return false
    }

    /// Every cell the formula names, in order, with repeats, labels included.
    public var cells: [CellID] {
        switch self {
        case .cell(let id): [id]
        case .constant: []
        case .negate(let inner), .rate(let inner), .round(let inner, _): inner.cells
        case .binary(_, let left, let right): left.cells + right.cells
        case .call(_, let arguments): arguments.flatMap(\.cells)
        case .count(let ids): ids
        case .pick(_, let arms): arms.flatMap { $0.value.cells + [$0.label] }
        case .result: []
        }
    }

    /// Every result the formula names (M14), in order, with repeats.
    public var results: [Int] {
        switch self {
        case .result(let number): [number]
        case .cell, .constant, .count: []
        case .negate(let inner), .rate(let inner), .round(let inner, _): inner.results
        case .binary(_, let left, let right): left.results + right.results
        case .call(_, let arguments): arguments.flatMap(\.results)
        case .pick(_, let arms): arms.flatMap(\.value.results)
        }
    }

    /// Every literal the formula holds, in order; ROUND's digit count is not one.
    public var constants: [Decimal] {
        switch self {
        case .cell, .count, .result: []
        case .constant(let value): [value]
        case .negate(let inner), .rate(let inner), .round(let inner, _): inner.constants
        case .binary(_, let left, let right): left.constants + right.constants
        case .call(_, let arguments): arguments.flatMap(\.constants)
        case .pick(_, let arms): arms.flatMap(\.value.constants)
        }
    }
}

public enum BinaryOperator: Sendable, Equatable {
    case add
    case subtract
    case multiply
    case divide
}

public enum FormulaFunction: String, Sendable, CaseIterable {
    case sum = "SUM"
    case avg = "AVG"
    case min = "MIN"
    case max = "MAX"
    case abs = "ABS"
}

public enum Pick: String, Sendable, CaseIterable {
    case argmin = "ARGMIN"
    case argmax = "ARGMAX"
}

/// One arm of a pick: `value @ label`.
public struct PickArm: Sendable, Equatable {
    public let value: Formula
    public let label: CellID

    public init(value: Formula, label: CellID) {
        self.value = value
        self.label = label
    }
}

/// b2 §5.3: the parser is recursive and its input untrusted.
enum FormulaLimits {
    static let characters = 4000
    static let cells = 500
    static let depth = 32
    /// The most nodes on any path from the root to a leaf. A chain of `+ - * /` adds a level per operator, and the
    /// evaluator and every walk recurse along that path on a cooperative thread's 512 KiB: about 1.1 KB a level in
    /// the release build, where a chain of 415 terms quit the app, and 160 levels use about 246 KB. A debug build
    /// spends about 11 KB a level: the evaluator alone overflows from about 44 levels, a plan through the reducer from
    /// about 36. Only the tests run debug code (check.sh builds a debug app but never runs it), and the one that
    /// evaluates formulas at this limit runs them on a thread with a larger stack.
    static let height = 160
}

enum FormulaToken: Equatable {
    case cell(CellID)
    /// `RES<n>` (M14): read before the letter run, so `RESULT` stays an unknown function.
    case result(Int)
    case number(String)
    case name(String)
    case symbol(Character)

    static let names: Set<String> = [
        "SUM", "AVG", "AVERAGE", "MIN", "MAX", "COUNT", "ROUND", "ABS", "ARGMIN", "ARGMAX",
    ]

    /// `−`, `×` and `÷` read as `-`, `*` and `/`; nothing else is mapped.
    static func lex(_ text: String) -> Result<[FormulaToken], PlanDefect> {
        let characters = Array(
            text.map { character -> Character in
                switch character {
                case "\u{2212}": "-"
                case "\u{00D7}": "*"
                case "\u{00F7}": "/"
                default: character
                }
            })
        var tokens: [FormulaToken] = []
        var position = 0
        let isASCIILetter = { (character: Character) in character.isASCII && character.isLetter }
        let isASCIIDigit = { (character: Character) in character.isASCII && character.isNumber }
        while position < characters.count {
            let character = characters[position]
            if character.isWhitespace {
                position += 1
                continue
            }
            if character == "C" || character == "c", position + 1 < characters.count,
                isASCIIDigit(characters[position + 1]), characters[position + 1] != "0"
            {
                var end = position + 1
                while end < characters.count, isASCIIDigit(characters[end]) { end += 1 }
                let glued = end < characters.count && (isASCIILetter(characters[end]) || isASCIIDigit(characters[end]))
                if !glued, let id = CellID("C" + String(characters[(position + 1)..<end])) {
                    tokens.append(.cell(id))
                    position = end
                    continue
                }
            }
            if let (number, end) = result(characters, at: position) {
                tokens.append(.result(number))
                position = end
                continue
            }
            if isASCIIDigit(character) {
                var end = position
                while end < characters.count, isASCIIDigit(characters[end]) { end += 1 }
                if end + 1 < characters.count, characters[end] == ".", isASCIIDigit(characters[end + 1]) {
                    end += 1
                    while end < characters.count, isASCIIDigit(characters[end]) { end += 1 }
                }
                tokens.append(.number(String(characters[position..<end])))
                position = end
                continue
            }
            if isASCIILetter(character) {
                var end = position
                while end < characters.count, isASCIILetter(characters[end]) { end += 1 }
                let name = String(characters[position..<end]).uppercased()
                guard names.contains(name) else { return .failure(.unknownFunction) }
                tokens.append(.name(name))
                position = end
                continue
            }
            guard "+-*/(),%@".contains(character) else { return .failure(.syntax) }
            tokens.append(.symbol(character))
            position += 1
        }
        return .success(tokens)
    }

    /// `RES<n>` at `position`, any case, no leading zero, glued to no letter or digit on either side: its number (an
    /// overflowing one is `Int.max`, a result no conversation keeps) and where it ends.
    static func result(_ characters: [Character], at position: Int) -> (Int, Int)? {
        let isASCIIAlphanumeric = { (character: Character) in
            character.isASCII && (character.isLetter || character.isNumber)
        }
        let isASCIIDigit = { (character: Character) in character.isASCII && character.isNumber }
        guard position + 3 < characters.count, String(characters[position..<(position + 3)]).uppercased() == "RES",
            isASCIIDigit(characters[position + 3]), characters[position + 3] != "0",
            position == 0 || !isASCIIAlphanumeric(characters[position - 1])
        else { return nil }
        var end = position + 3
        while end < characters.count, isASCIIDigit(characters[end]) { end += 1 }
        if end < characters.count, isASCIIAlphanumeric(characters[end]) { return nil }
        return (Int(String(characters[(position + 3)..<end])) ?? Int.max, end)
    }
}

/// Recursive descent over the tokens: `*` `/` over `+` `-`, left to right; unary minus tighter than `*`; postfix `%`
/// tighter than unary minus. Every subtree comes with its height, held to `FormulaLimits.height` as the tree grows.
struct FormulaParser {
    /// A subtree and the number of nodes on its longest path to a leaf.
    typealias Parsed = (formula: Formula, height: Int)

    let tokens: [FormulaToken]
    var position = 0
    var failed = false
    /// A node was refused for its height: the plan is `tooLong`, not `syntax`.
    var tooTall = false
    var literals: [String] = []

    init(tokens: [FormulaToken]) {
        self.tokens = tokens
    }

    var atEnd: Bool { position == tokens.count }

    var peek: FormulaToken? { position < tokens.count ? tokens[position] : nil }

    mutating func take(_ symbol: Character) -> Bool {
        guard peek == .symbol(symbol) else { return false }
        position += 1
        return true
    }

    mutating func expression(depth: Int) -> Parsed? {
        guard depth <= FormulaLimits.depth, var value = term(depth: depth) else { return nil }
        while true {
            let operation: BinaryOperator
            if take("+") {
                operation = .add
            } else if take("-") {
                operation = .subtract
            } else {
                return value
            }
            guard let right = term(depth: depth), let joined = binary(operation, value, right) else {
                return nil
            }
            value = joined
        }
    }

    mutating func term(depth: Int) -> Parsed? {
        guard var value = unary(depth: depth) else { return nil }
        while true {
            let operation: BinaryOperator
            if take("*") {
                operation = .multiply
            } else if take("/") {
                operation = .divide
            } else {
                return value
            }
            guard let right = unary(depth: depth), let joined = binary(operation, value, right) else {
                return nil
            }
            value = joined
        }
    }

    /// The sign limit holds before each sign, so a run of signs never recurses past it.
    mutating func unary(depth: Int) -> Parsed? {
        guard depth <= FormulaLimits.depth * 4 else { return nil }
        if take("-") {
            guard let inner = unary(depth: depth + 1) else { return nil }
            return node(.negate(inner.formula), over: [inner])
        }
        if take("+") { return unary(depth: depth + 1) }
        guard let value = primary(depth: depth) else { return nil }
        return take("%") ? node(.rate(value.formula), over: [value]) : value
    }

    mutating func primary(depth: Int) -> Parsed? {
        switch peek {
        case .number(let text):
            position += 1
            literals.append(text)
            return literal(text).map { Self.leaf(.constant($0)) }
        case .cell(let id):
            position += 1
            return Self.leaf(.cell(id))
        case .result(let number):
            position += 1
            return Self.leaf(.result(number))
        case .name(let name):
            position += 1
            guard take("(") else { return nil }
            return call(name, depth: depth)
        case .symbol("("):
            position += 1
            guard let inner = expression(depth: depth + 1), take(")") else { return nil }
            return inner
        default:
            return nil
        }
    }

    mutating func call(_ name: String, depth: Int) -> Parsed? {
        if let pick = Pick(rawValue: name) {
            var arms: [PickArm] = []
            var values: [Parsed] = []
            repeat {
                guard let value = expression(depth: depth + 1), take("@"), case .cell(let label) = peek else {
                    return nil
                }
                position += 1
                arms.append(PickArm(value: value.formula, label: label))
                values.append(value)
            } while take(",")
            guard take(")"), arms.count >= 2 else { return nil }
            return node(.pick(pick, arms), over: values)
        }
        var arguments: [Parsed] = []
        var lastLiteral: String?
        repeat {
            let before = literals.count
            guard let argument = expression(depth: depth + 1) else { return nil }
            lastLiteral = literals.count == before + 1 ? literals.last : nil
            arguments.append(argument)
        } while take(",")
        guard take(")") else { return nil }
        let formulas = arguments.map(\.formula)
        switch name {
        case "COUNT":
            let ids = formulas.compactMap { argument -> CellID? in
                if case .cell(let id) = argument { return id }
                return nil
            }
            return ids.count == formulas.count ? Self.leaf(.count(ids)) : nil
        case "ABS":
            return arguments.count == 1 ? node(.call(.abs, formulas), over: arguments) : nil
        case "ROUND":
            guard arguments.count <= 2, let value = arguments.first else { return nil }
            guard arguments.count == 2 else { return node(.round(value.formula, digits: 0), over: [value]) }
            guard case .constant = formulas[1], let text = lastLiteral, text.count == 1,
                let digits = text.first?.wholeNumberValue, digits <= 6
            else { return nil }
            literals.removeLast()
            return node(.round(value.formula, digits: digits), over: [value])
        case "AVG", "AVERAGE":
            return node(.call(.avg, formulas), over: arguments)
        default:
            guard let function = FormulaFunction(rawValue: name) else { return nil }
            return node(.call(function, formulas), over: arguments)
        }
    }

    static func leaf(_ formula: Formula) -> Parsed {
        (formula: formula, height: 1)
    }

    /// `formula` over `children`, or nil once its height would pass `FormulaLimits.height`.
    mutating func node(_ formula: Formula, over children: [Parsed]) -> Parsed? {
        let height = (children.map(\.height).max() ?? 0) + 1
        guard height <= FormulaLimits.height else {
            tooTall = true
            return nil
        }
        return (formula: formula, height: height)
    }

    mutating func binary(_ operation: BinaryOperator, _ left: Parsed, _ right: Parsed) -> Parsed? {
        node(.binary(operation, left.formula, right.formula), over: [left, right])
    }

    func literal(_ text: String) -> Decimal? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return DisplayedNumber.decimal(
            integer: String(parts.first ?? ""), fraction: parts.count > 1 ? String(parts[1]) : "", negative: false)
    }
}
