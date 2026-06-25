import XCTest
import SwiftData
@testable import Comb

/// In-memory model + logic tests for the scan, gating and savings flows.
@MainActor
final class CombLogicTests: XCTestCase {

    private func makeModel() -> AppModel {
        let schema = Schema([Statement.self, Charge.self, CancelScript.self, SavingsLedger.self])
        let cfg = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: schema, configurations: cfg)
        return AppModel(container: container)
    }

    private func seedStatement(_ m: AppModel) -> Statement {
        let s = Statement(sourceLabel: "Test Card", currency: "USD")
        m.context.insert(s)
        let big = Charge(merchantClean: "Planet Fitness", amount: 24.99, cadence: .monthly,
                         flagType: .forgottenSub, severity: .high,
                         rationale: "Forgotten gym.", estAnnualBleed: 299.88)
        let small = Charge(merchantClean: "Account fee", amount: 12, cadence: .monthly,
                           flagType: .feeCreep, severity: .low,
                           rationale: "Waivable fee.", estAnnualBleed: 144)
        let plain = Charge(merchantClean: "Groceries", amount: 60, cadence: .oneTime)
        for c in [big, small, plain] { c.statement = s; m.context.insert(c) }
        s.charges = [big, small, plain]
        let flagged = [big, small]
        s.totalFlaggedMonthly = flagged.reduce(0) { $0 + $1.monthlyBleed }
        s.totalFlaggedAnnual = flagged.reduce(0) { $0 + $1.estAnnualBleed }
        try? m.context.save()
        return s
    }

    func testFlaggedSortingAndBiggestFlag() {
        let m = makeModel()
        let s = seedStatement(m)
        XCTAssertEqual(s.flaggedCharges.count, 2)
        XCTAssertEqual(s.biggestFlag?.displayMerchant, "Planet Fitness")
        XCTAssertEqual(s.orderedCharges.count, 3)
    }

    func testFreeTierScriptGating() {
        let m = makeModel()
        let s = seedStatement(m)
        let big = s.biggestFlag!
        let other = s.flaggedCharges.first { $0.id != big.id }!
        // Free user: only the biggest flag is unlocked.
        XCTAssertTrue(m.canGetScript(for: big))
        XCTAssertFalse(m.canGetScript(for: other))
    }

    func testCancellingChargeCreditsSavingsOnce() {
        let m = makeModel()
        let s = seedStatement(m)
        let charge = s.biggestFlag!
        XCTAssertEqual(m.lifetimeSaved, 0, accuracy: 0.001)
        m.setStatus(.cancelled, for: charge)
        XCTAssertEqual(m.lifetimeSaved, 299.88, accuracy: 0.01)
        // Setting it again shouldn't double-count.
        m.setStatus(.cancelled, for: charge)
        XCTAssertEqual(m.lifetimeSaved, 299.88, accuracy: 0.01)
        // Reverting removes the credit.
        m.setStatus(.keeping, for: charge)
        XCTAssertEqual(m.lifetimeSaved, 0, accuracy: 0.01)
    }

    func testFreeScanGating() {
        let m = makeModel()
        UserDefaults.standard.removeObject(forKey: "comb.free.scanCount")
        UserDefaults.standard.removeObject(forKey: "comb.free.monthScanned")
        // First scan is allowed.
        XCTAssertTrue(m.canScan)
    }

    func testKnownMerchantsCollected() {
        let m = makeModel()
        _ = seedStatement(m)
        let merchants = m.knownMerchants()
        XCTAssertTrue(merchants.contains("Planet Fitness"))
        XCTAssertTrue(merchants.contains("Groceries"))
    }

    func testCSVExportContainsCharges() {
        let m = makeModel()
        _ = seedStatement(m)
        let csv = m.exportCSV()
        XCTAssertTrue(csv.contains("Planet Fitness"))
        XCTAssertTrue(csv.hasPrefix("Statement,Captured,Merchant"))
    }

    func testReportExportContainsBleed() {
        let m = makeModel()
        _ = seedStatement(m)
        let report = m.exportReport()
        XCTAssertTrue(report.contains("Annualized Bleed Report"))
        XCTAssertTrue(report.contains("Planet Fitness"))
    }
}
