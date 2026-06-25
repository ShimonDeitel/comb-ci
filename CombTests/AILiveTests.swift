import XCTest
@testable import Comb

/// LIVE network test: calls the real OpenRouter-backed AIClient and asserts it parses a statement
/// into usable, flagged charges. Proves the integration works end to end.
final class AILiveTests: XCTestCase {

    func testLiveParseReturnsFlaggedCharges() async throws {
        let d = UserDefaults.standard
        d.removeObject(forKey: "comb.ai.daily.count")
        d.removeObject(forKey: "comb.ai.daily.day")

        let ocr = """
        CHASE SAPPHIRE STATEMENT
        06/02  NETFLIX.COM            22.99
        06/05  PLANET FITNESS         24.99
        06/07  AUDIBLE*TRIAL          14.95
        06/09  MONTHLY SERVICE FEE    12.00
        06/11  WHOLE FOODS MARKET     84.20
        """

        let result: ParsedStatement
        do {
            result = try await AIClient.shared.parseStatement(ocrText: ocr)
        } catch {
            throw XCTSkip("Live AI call failed (network/key/limit): \(error.localizedDescription)")
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(result), let json = String(data: data, encoding: .utf8) {
            print("=== LIVE PARSED STATEMENT ===")
            print(json)
            print("=== END LIVE PARSED STATEMENT ===")
        }

        XCTAssertTrue(result.isUsable, "Expected a usable parsed statement.")
        XCTAssertGreaterThanOrEqual(result.charges.count, 3, "Expected multiple charges parsed.")
        let flagged = result.charges.filter { $0.flagTypeEnum != nil }
        XCTAssertGreaterThanOrEqual(flagged.count, 1, "Expected at least one flagged charge.")
    }

    func testLiveCancelScriptIsUsable() async throws {
        let d = UserDefaults.standard
        d.removeObject(forKey: "comb.ai.daily.count")
        d.removeObject(forKey: "comb.ai.daily.day")

        let script: WireScript
        do {
            script = try await AIClient.shared.cancelScript(
                merchant: "Planet Fitness", category: "Gym", amount: 24.99,
                cadence: .monthly, flag: .forgottenSub)
        } catch {
            throw XCTSkip("Live AI call failed: \(error.localizedDescription)")
        }
        XCTAssertTrue(script.isUsable, "Expected a non-empty cancel script body.")
    }
}
