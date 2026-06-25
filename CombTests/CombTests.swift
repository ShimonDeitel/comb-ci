import XCTest
@testable import Comb

final class CombTests: XCTestCase {

    // MARK: ParsedStatement JSON parsing (robust to field-name variants + loose numbers)

    func testParsedStatementDecodesCanonical() throws {
        let json = """
        {
          "sourceLabel": "Chase Sapphire",
          "currency": "USD",
          "charges": [
            {
              "merchantRaw": "NETFLIX.COM",
              "merchantClean": "Netflix",
              "amount": 22.99,
              "date": "Jun 12",
              "category": "Streaming",
              "cadence": "monthly",
              "flagType": "priceHike",
              "severity": "medium",
              "rationale": "Higher than the usual plan.",
              "estAnnualBleed": 275.88
            }
          ]
        }
        """.data(using: .utf8)!
        let r = try JSONDecoder().decode(ParsedStatement.self, from: json)
        XCTAssertEqual(r.sourceLabel, "Chase Sapphire")
        XCTAssertEqual(r.charges.count, 1)
        let c = r.charges[0]
        XCTAssertEqual(c.merchantClean, "Netflix")
        XCTAssertEqual(c.amount, 22.99, accuracy: 0.001)
        XCTAssertEqual(c.cadenceEnum, .monthly)
        XCTAssertEqual(c.flagTypeEnum, .priceHike)
        XCTAssertEqual(c.severityEnum, .medium)
        XCTAssertTrue(r.isUsable)
    }

    func testWireChargeToleratesStringAmountAndMerchantAlias() throws {
        let json = """
        { "merchant": "HULU", "amount": "$17.99", "cadence": "monthly", "flagType": "duplicate" }
        """.data(using: .utf8)!
        let c = try JSONDecoder().decode(WireCharge.self, from: json)
        XCTAssertEqual(c.merchantRaw, "HULU")
        XCTAssertEqual(c.amount, 17.99, accuracy: 0.001)
        XCTAssertEqual(c.flagTypeEnum, .duplicate)
    }

    func testNullFlagTypeMeansUnflagged() throws {
        let json = """
        { "merchantClean": "Whole Foods", "amount": 84.2, "cadence": "oneTime", "flagType": null }
        """.data(using: .utf8)!
        let c = try JSONDecoder().decode(WireCharge.self, from: json)
        XCTAssertNil(c.flagTypeEnum)
        XCTAssertEqual(c.cadenceEnum, .oneTime)
    }

    func testEmptyStatementIsNotUsable() throws {
        let json = """
        { "sourceLabel": "x", "currency": "USD", "charges": [] }
        """.data(using: .utf8)!
        let r = try JSONDecoder().decode(ParsedStatement.self, from: json)
        XCTAssertFalse(r.isUsable)
    }

    func testWireScriptDecodesBodyAlias() throws {
        let json = """
        { "channel": "email", "body": "Please cancel my subscription.", "contact": "support@x.com" }
        """.data(using: .utf8)!
        let s = try JSONDecoder().decode(WireScript.self, from: json)
        XCTAssertEqual(s.bodyText, "Please cancel my subscription.")
        XCTAssertTrue(s.isUsable)
    }

    // MARK: Enum mapping

    func testCancelChannelFromLooseString() {
        XCTAssertEqual(CancelChannel.from("call the billing line"), .phone)
        XCTAssertEqual(CancelChannel.from("live chat"), .chat)
        XCTAssertEqual(CancelChannel.from("online portal"), .web)
        XCTAssertEqual(CancelChannel.from(nil), .email)
    }

    func testSeverityRankOrders() {
        XCTAssertGreaterThan(Severity.high.rank, Severity.medium.rank)
        XCTAssertGreaterThan(Severity.medium.rank, Severity.low.rank)
    }

    // MARK: Money formatting

    func testMoneyFormatting() {
        XCTAssertEqual(Money.string(0), "$0")
        XCTAssertTrue(Money.perMonth(12.99).contains("/mo"))
        XCTAssertTrue(Money.perYear(120).contains("/yr"))
    }

    // MARK: OCR redaction

    func testRedactionMasksLongDigitRuns() {
        let input = "Card 4539112233445566 charge 12.99"
        let out = StatementOCR.redact(input)
        XCTAssertFalse(out.contains("4539112233445566"))
        XCTAssertTrue(out.contains("66"))      // keeps last two digits
        XCTAssertTrue(out.contains("12.99"))   // leaves money amounts intact
    }
}
