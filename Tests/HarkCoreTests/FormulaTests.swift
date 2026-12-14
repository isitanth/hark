import Foundation
import HarkCore
import Testing

private func c(_ index: Int) -> Formula { .cell(CellID(index)) }
private func n(_ text: String) -> Formula { .constant(Decimal(string: text) ?? .nan) }

private func parse(_ text: String) -> Formula? {
    try? Formula.parse(text).get()
}

private func defect(_ text: String) -> PlanDefect? {
    guard case .failure(let defect) = Formula.parse(text) else { return nil }
    return defect
}

@Suite struct FormulaTests {
    @Test(
        arguments: [
            ("C1", c(1)), ("c12", c(12)), ("12.5", n("12.5")), ("SUM(C1, C2)", .call(.sum, [c(1), c(2)])),
            ("sum(C1,C2)", .call(.sum, [c(1), c(2)])), ("AVG(C1, C2, C3)", .call(.avg, [c(1), c(2), c(3)])),
            ("AVERAGE(C1)", .call(.avg, [c(1)])), ("MIN(C1, C2)", .call(.min, [c(1), c(2)])),
            ("MAX(C1, -C2)", .call(.max, [c(1), .negate(c(2))])), ("ABS(C1)", .call(.abs, [c(1)])),
            ("COUNT(C1, C2, C9)", .count([CellID(1), CellID(2), CellID(9)])), ("ROUND(C1)", .round(c(1), digits: 0)),
            ("ROUND(C1, 2)", .round(c(1), digits: 2)), ("ROUND(C1, 6)", .round(c(1), digits: 6)),
            (
                "ARGMIN(C1 / C2 @ C3, C4 / C5 @ C6)",
                .pick(
                    .argmin,
                    [
                        PickArm(value: .binary(.divide, c(1), c(2)), label: CellID(3)),
                        PickArm(value: .binary(.divide, c(4), c(5)), label: CellID(6)),
                    ])
            ),
            (
                "argmax(C1 @ C2, C3 @ C4)",
                .pick(
                    .argmax,
                    [
                        PickArm(value: c(1), label: CellID(2)), PickArm(value: c(3), label: CellID(4)),
                    ])
            ),
            ("1 + 2 * 3", .binary(.add, n("1"), .binary(.multiply, n("2"), n("3")))),
            ("8 - 3 - 2", .binary(.subtract, .binary(.subtract, n("8"), n("3")), n("2"))),
            ("8 / 4 / 2", .binary(.divide, .binary(.divide, n("8"), n("4")), n("2"))),
            ("-C1", .negate(c(1))), ("--C1", .negate(.negate(c(1)))), ("+C1", c(1)),
            ("-(C1 + C2)", .negate(.binary(.add, c(1), c(2)))), ("C1 * -C2", .binary(.multiply, c(1), .negate(c(2)))),
            ("18%", .rate(n("18"))), ("C9%", .rate(c(9))), ("-18%", .negate(.rate(n("18")))),
            ("(C1 + C2)%", .rate(.binary(.add, c(1), c(2)))), ("C3 * C9%", .binary(.multiply, c(3), .rate(c(9)))),
            ("C1 − C2", .binary(.subtract, c(1), c(2))), ("C1 × C2", .binary(.multiply, c(1), c(2))),
            ("C1 ÷ C2", .binary(.divide, c(1), c(2))), ("SUM(\n\tC1,\r\n C2 )", .call(.sum, [c(1), c(2)])),
            ("SUM(C1,C2)", .call(.sum, [c(1), c(2)])),
        ] as [(String, Formula)])
    func parses(_ text: String, _ formula: Formula) {
        #expect(parse(text) == formula)
    }

    @Test(
        arguments: [
            ("", PlanDefect.noFormula), ("   ", .noFormula), ("C1 C2", .syntax), ("(C1", .syntax), ("C1)", .syntax),
            ("SUM()", .syntax), ("SUM(C1,)", .syntax), ("SUM(1,18)", .syntax), ("1,5", .syntax), ("C1 * 1,18", .syntax),
            ("1e5", .unknownFunction), ("C", .unknownFunction), ("C0", .unknownFunction),
            ("MEDIAN(C1)", .unknownFunction),
            ("FUNCTION(C1)", .unknownFunction), ("IF(C1)", .unknownFunction), ("\"C1\"", .syntax), ("C1 ^ 2", .syntax),
            ("C1 < C2", .syntax), ("ROUND(C1, 7)", .syntax), ("ROUND(C1, C2)", .syntax), ("ROUND(C1, 2.0)", .syntax),
            ("ROUND(C1, 2, 3)", .syntax), ("COUNT(C1 + C2)", .syntax), ("COUNT(3)", .syntax), ("ABS(C1, C2)", .syntax),
            ("ARGMIN(C1 @ C2)", .syntax), ("ARGMIN(C1, C2)", .syntax), ("ARGMIN(C1 @ 3, C2 @ C4)", .syntax),
            ("SUM(C1 @ C2)", .syntax), ("C1 + é", .syntax),
        ] as [(String, PlanDefect)])
    func refuses(_ text: String, _ expected: PlanDefect) {
        #expect(defect(text) == expected)
    }

    @Test func theLengthLimitIsFourThousandCharacters() {
        let base = "C1" + String(repeating: " ", count: 3998)
        #expect(base.count == 4000)
        #expect(parse(base) == c(1))
        #expect(defect(base + " ") == .syntax)
    }

    @Test func theCellLimitIsFiveHundred() {
        let ids = { (count: Int) in "SUM(" + (1...count).map { "C\($0)" }.joined(separator: ",") + ")" }
        #expect(parse(ids(500)) != nil)
        #expect(defect(ids(501)) == .syntax)
    }

    @Test func theDepthLimitIsThirtyTwo() {
        let nested = { (depth: Int) in
            String(repeating: "(", count: depth) + "C1" + String(repeating: ")", count: depth)
        }
        #expect(parse(nested(32)) == c(1))
        #expect(defect(nested(33)) == .syntax)
    }

    /// A chain of `+ - * /` adds a level per operator, so a long one is refused before anything walks it: 415 terms
    /// quit the release build in the evaluator, and far fewer a debug one.
    @Test(arguments: ["+", "-", "*", "/"])
    func theHeightLimitIsOneHundredSixty(_ symbol: String) {
        let chain = { (terms: Int) in "C1" + String(repeating: symbol + "C1", count: terms - 1) }
        #expect(parse(chain(160)) != nil)
        #expect(defect(chain(161)) == .tooLong)
        #expect(defect("1" + String(repeating: symbol + "1", count: 999)) == .tooLong)
    }

    /// A function, a minus, a % or a pick around a chain is one more level.
    @Test(
        arguments: [
            ("ROUND(", ", 2)"), ("ROUND(", ")"), ("ABS(", ")"), ("SUM(", ")"), ("AVG(", ")"), ("MAX(", ", C2)"),
            ("-(", ")"), ("(", ")%"), ("ARGMAX(", " @ C2, C3 @ C4)"),
        ] as [(String, String)])
    func aWrapperIsOneMoreLevel(_ open: String, _ close: String) {
        let chain = { (terms: Int) in "C1" + String(repeating: "+C1", count: terms - 1) }
        #expect(parse(open + chain(159) + close) != nil)
        #expect(defect(open + chain(160) + close) == .tooLong)
    }

    /// The sign limit holds before each sign, so a long run is refused without recursing through it: 3,999 signs
    /// overflowed a debug build's stack.
    @Test(arguments: ["-", "+", "\u{2212}"])
    func aRunOfSignsStopsAtTheSignLimit(_ sign: String) {
        #expect(parse(String(repeating: sign, count: 128) + "C1") != nil)
        #expect(defect(String(repeating: sign, count: 129) + "C1") == .syntax)
        #expect(defect(String(repeating: sign, count: 3_999) + "1") == .syntax)
    }

    @Test func cellsListEveryReferenceInOrderWithRepeatsAndLabels() throws {
        let formula = try #require(parse("SUM(C3, C1) - C3 + ARGMIN(C4 @ C5, C6 @ C7) + COUNT(C8)"))
        #expect(formula.cells.map(\.index) == [3, 1, 3, 4, 5, 6, 7, 8])
    }

    @Test func constantsLeaveRoundsDigitsOut() throws {
        let formula = try #require(parse("ROUND(C1 * 1.18 / 4, 2) + 12"))
        #expect(formula.constants == [Decimal(string: "1.18"), 4, 12])
    }

    // M14: `RES<n>`, a kept result.

    @Test(arguments: ["RES1", "res1", "Res1", "rEs1"])
    func aReferenceLexesInAnyCase(_ text: String) {
        #expect(parse(text) == .result(1))
    }

    @Test func aReferenceKeepsItsNumber() {
        #expect(parse("RES12 * 3") == .binary(.multiply, .result(12), n("3")))
        #expect(parse("RES2 - RES1") == .binary(.subtract, .result(2), .result(1)))
        #expect(parse("RES1 + SUM(C1, C2)") == .binary(.add, .result(1), .call(.sum, [c(1), c(2)])))
        #expect(parse("C1 * RES1%") == .binary(.multiply, c(1), .rate(.result(1))))
        #expect(parse("ROUND(RES1, 2)") == .round(.result(1), digits: 2))
        #expect(parse("(RES1)") == .result(1))
    }

    @Test func aReferenceWithAnOverflowingNumberIsNoKeptResult() {
        #expect(parse("RES99999999999999999999999") == .result(Int.max))
    }

    @Test(arguments: ["RESULT", "RES", "RES0", "RES01", "RES1A", "RESA1", "XRES1", "RES1C2"])
    func aGluedOrBareResIsAName(_ text: String) {
        #expect(defect(text) == .unknownFunction)
    }

    @Test func aReferenceAfterADigitIsNotOne() {
        #expect(parse("2RES1") == nil)
    }

    @Test(arguments: ["COUNT(RES1, C1)", "COUNT(RES1)", "ARGMAX(C1 @ RES1, C2 @ C3)", "RES1 RES2"])
    func aReferenceInCountOrAsALabelIsSyntax(_ text: String) {
        #expect(defect(text) == .syntax)
    }

    @Test func aPickArmMayReadAReference() {
        let arms = [PickArm(value: .result(1), label: CellID(1)), PickArm(value: c(2), label: CellID(3))]
        #expect(parse("ARGMAX(RES1 @ C1, C2 @ C3)") == .pick(.argmax, arms))
    }

    @Test(arguments: ["R1", "R1 * 3", "r2"])
    func anRStyleNameStaysAnUnknownFunction(_ text: String) {
        #expect(defect(text) == .unknownFunction)
    }

    @Test func referencesCountAgainstTheLimitWithCells() {
        let cells = (1...499).map { "C\($0)" }.joined(separator: ", ")
        #expect(parse("SUM(\(cells), RES1)") != nil)
        #expect(defect("SUM(\(cells), RES1, RES2)") == .syntax)
    }

    @Test func aReferenceIsNoCellAndNoConstant() throws {
        let formula = try #require(parse("RES2 * 12 + C1 - RES1"))
        #expect(formula.results == [2, 1])
        #expect(formula.cells == [CellID(1)])
        #expect(formula.constants == [12])
    }
}
