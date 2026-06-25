import Foundation
import SwiftData
import SwiftUI
import UIKit

/// App state: owns the LOCAL-ONLY SwiftData store, runs the scan pipeline
/// (image -> on-device OCR + redaction -> AIClient -> Statement/Charge), enforces the free-tier
/// limits, and keeps the lifetime savings ledger. Pro is always read from `store` (StoreKit).
@MainActor
final class AppModel: ObservableObject {
    let container: ModelContainer
    weak var store: Store?

    @Published private(set) var lastScanError: String?

    /// Free tier: 1 full scan ever, then 1 scan per calendar month.
    static let freeFirstScans = 1

    private let kFreeScanCount = "comb.free.scanCount"
    private let kFreeMonthKey = "comb.free.monthScanned"

    init(container: ModelContainer) {
        self.container = container
        #if DEBUG
        seedIfRequested()
        #endif
    }

    // MARK: Container (LOCAL-ONLY — no CloudKit, no iCloud entitlement)

    static func makeContainer() -> ModelContainer {
        let schema = Schema([
            Statement.self, Charge.self, CancelScript.self, SavingsLedger.self
        ])
        let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        if let c = try? ModelContainer(for: schema, configurations: local) { return c }
        let mem = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try! ModelContainer(for: schema, configurations: mem)
    }

    var context: ModelContext { container.mainContext }

    // MARK: Statements

    func allStatements() -> [Statement] {
        let d = FetchDescriptor<Statement>(sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        return (try? context.fetch(d)) ?? []
    }

    func statement(id: UUID) -> Statement? {
        let d = FetchDescriptor<Statement>(predicate: #Predicate { $0.id == id })
        return (try? context.fetch(d))?.first
    }

    func deleteStatement(_ s: Statement) {
        context.delete(s)
        try? context.save()
    }

    var totalStatements: Int {
        (try? context.fetchCount(FetchDescriptor<Statement>())) ?? 0
    }

    // MARK: Free-tier gating

    private var monthKey: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM"
        return f.string(from: Date())
    }

    var freeScanCount: Int { UserDefaults.standard.integer(forKey: kFreeScanCount) }

    /// True when the user may run another scan right now.
    var canScan: Bool {
        if store?.isPro == true { return true }
        // First N scans are free outright.
        if freeScanCount < Self.freeFirstScans { return true }
        // After that, one scan per calendar month.
        return UserDefaults.standard.string(forKey: kFreeMonthKey) != monthKey
    }

    /// Human reason a scan is blocked (nil when allowed).
    var scanBlockReason: String? {
        guard !canScan else { return nil }
        return "You've used your free scans this month. Comb Pro unlocks unlimited scans."
    }

    private func recordFreeScan() {
        guard store?.isPro != true else { return }
        UserDefaults.standard.set(freeScanCount + 1, forKey: kFreeScanCount)
        UserDefaults.standard.set(monthKey, forKey: kFreeMonthKey)
    }

    // MARK: Scan pipeline

    /// Full scan: on-device OCR + redaction, then a single AI parse, then persist a Statement.
    /// Returns the created Statement on success, or nil with `lastScanError` set.
    @discardableResult
    func scan(image: UIImage) async -> Statement? {
        lastScanError = nil

        guard canScan else {
            lastScanError = scanBlockReason
            return nil
        }

        // 1) On-device OCR + digit redaction. The photo never leaves the device.
        let ocrText: String
        do {
            ocrText = try await StatementOCR.recognizeRedacted(in: image)
        } catch {
            lastScanError = "We couldn't read that image. Try a sharper, flatter shot of the statement."
            return nil
        }

        // 2) AI parse (only redacted text is sent). Pass prior merchants for cross-statement dupes (Pro).
        let priorMerchants = (store?.isPro == true) ? knownMerchants() : []
        let parsed: ParsedStatement
        do {
            parsed = try await AIClient.shared.parseStatement(ocrText: ocrText, priorMerchants: priorMerchants)
        } catch AIError.rateLimited {
            lastScanError = "Daily limit reached — resets tomorrow."
            return nil
        } catch {
            lastScanError = "Couldn't analyze that statement right now. Please try again."
            return nil
        }

        // 3) Persist.
        let statement = persist(parsed)
        recordFreeScan()
        return statement
    }

    private func persist(_ parsed: ParsedStatement) -> Statement {
        let statement = Statement(sourceLabel: parsed.sourceLabel, currency: parsed.currency)
        context.insert(statement)

        var charges: [Charge] = []
        for w in parsed.charges {
            let charge = Charge(
                merchantRaw: w.merchantRaw,
                merchantClean: w.merchantClean,
                amount: w.amount,
                date: w.date,
                category: w.category,
                cadence: w.cadenceEnum,
                flagType: w.flagTypeEnum,
                severity: w.severityEnum,
                rationale: w.rationale,
                estAnnualBleed: w.estAnnualBleed > 0 ? w.estAnnualBleed : defaultBleed(w))
            charge.statement = statement
            context.insert(charge)
            charges.append(charge)
        }
        statement.charges = charges

        let flagged = charges.filter { $0.isFlagged }
        statement.totalFlaggedMonthly = flagged.reduce(0) { $0 + $1.monthlyBleed }
        statement.totalFlaggedAnnual = flagged.reduce(0) { $0 + $1.estAnnualBleed }

        try? context.save()
        return statement
    }

    private func defaultBleed(_ w: WireCharge) -> Double {
        switch w.cadenceEnum {
        case .monthly: return w.amount * 12
        case .annual: return w.amount
        case .oneTime: return w.amount
        }
    }

    /// Clean merchant names from every prior statement, for cross-statement duplicate detection.
    func knownMerchants() -> [String] {
        let d = FetchDescriptor<Charge>()
        let charges = (try? context.fetch(d)) ?? []
        let names = charges.map { $0.displayMerchant }.filter { !$0.isEmpty }
        return Array(Set(names)).sorted()
    }

    // MARK: Cancel scripts

    /// Whether the user may get a cancel script for this charge. Free = only the statement's biggest flag.
    func canGetScript(for charge: Charge) -> Bool {
        if store?.isPro == true { return true }
        return charge.statement?.biggestFlag?.id == charge.id
    }

    /// Generate (or regenerate) a cancel script for a charge and persist it.
    @discardableResult
    func generateScript(for charge: Charge) async -> CancelScript? {
        lastScanError = nil
        guard canGetScript(for: charge) else {
            lastScanError = "Cancel scripts for every charge are a Comb Pro feature."
            return nil
        }
        do {
            let wire = try await AIClient.shared.cancelScript(
                merchant: charge.displayMerchant,
                category: charge.category,
                amount: charge.amount,
                cadence: charge.cadence,
                flag: charge.flagType)
            let script = CancelScript(channel: CancelChannel.from(wire.channel),
                                      bodyText: wire.bodyText,
                                      contact: wire.contact)
            script.charge = charge
            context.insert(script)
            charge.cancelScript = script
            try? context.save()
            return script
        } catch AIError.rateLimited {
            lastScanError = "Daily limit reached — resets tomorrow."
            return nil
        } catch {
            lastScanError = "Couldn't write that cancel script right now. Please try again."
            return nil
        }
    }

    // MARK: Charge status + savings ledger

    /// Update a charge's status. When it moves to `.cancelled`, credit the lifetime savings ledger
    /// with its annual bleed (once).
    func setStatus(_ status: ChargeStatus, for charge: Charge) {
        let wasCancelled = charge.userStatus == .cancelled
        charge.userStatus = status
        if status == .cancelled && !wasCancelled {
            addSavings(charge.estAnnualBleed)
        } else if status != .cancelled && wasCancelled {
            addSavings(-charge.estAnnualBleed)
        }
        try? context.save()
    }

    // MARK: Savings ledger

    func ledger() -> SavingsLedger {
        let d = FetchDescriptor<SavingsLedger>()
        if let existing = (try? context.fetch(d))?.first { return existing }
        let fresh = SavingsLedger()
        context.insert(fresh)
        try? context.save()
        return fresh
    }

    var lifetimeSaved: Double { ledger().lifetimeSaved }

    private func addSavings(_ amount: Double) {
        let l = ledger()
        l.lifetimeSaved = max(0, l.lifetimeSaved + amount)
        l.updatedAt = .now
        try? context.save()
    }

    // MARK: Price-hike tracking (Pro) — compare a merchant across statements.

    struct PriceHistory: Identifiable {
        var id: String { merchant }
        let merchant: String
        let points: [(date: Date, amount: Double)]
        var first: Double { points.first?.amount ?? 0 }
        var latest: Double { points.last?.amount ?? 0 }
        var delta: Double { latest - first }
    }

    /// For each merchant seen on 2+ statements, the amount over time (oldest -> newest).
    func priceHistories() -> [PriceHistory] {
        let statements = allStatements().sorted { $0.capturedAt < $1.capturedAt }
        var byMerchant: [String: [(Date, Double)]] = [:]
        for s in statements {
            for c in (s.charges ?? []) where c.cadence != .oneTime {
                let key = c.displayMerchant
                guard !key.isEmpty else { continue }
                byMerchant[key, default: []].append((s.capturedAt, c.amount))
            }
        }
        return byMerchant
            .filter { $0.value.count >= 2 }
            .map { PriceHistory(merchant: $0.key, points: $0.value.map { (date: $0.0, amount: $0.1) }) }
            .filter { $0.delta > 0.009 }
            .sorted { $0.delta > $1.delta }
    }

    // MARK: Export (Pro)

    /// CSV of every charge across every statement.
    func exportCSV() -> String {
        var rows = ["Statement,Captured,Merchant,Amount,Cadence,Category,Flag,Severity,Annual Bleed,Status"]
        for s in allStatements() {
            for c in s.orderedCharges {
                let cells = [
                    s.displayTitle,
                    DateFmt.medium(s.capturedAt),
                    c.displayMerchant,
                    String(format: "%.2f", c.amount),
                    c.cadence.label,
                    c.category,
                    c.flagType?.label ?? "",
                    c.isFlagged ? c.severity.label : "",
                    String(format: "%.2f", c.estAnnualBleed),
                    c.userStatus.label
                ].map { "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" }
                rows.append(cells.joined(separator: ","))
            }
        }
        return rows.joined(separator: "\n")
    }

    /// A plain-text annualized report (used for the PDF/share export).
    func exportReport() -> String {
        var out = "Comb — Annualized Bleed Report\n\(DateFmt.medium(.now))\n\n"
        out += "Lifetime saved with Comb: \(Money.string(lifetimeSaved))\n\n"
        for s in allStatements() {
            out += "\(s.displayTitle) — \(DateFmt.medium(s.capturedAt))\n"
            out += "  Bleeding \(Money.perMonth(s.totalFlaggedMonthly)) / \(Money.perYear(s.totalFlaggedAnnual))\n"
            for c in s.flaggedCharges {
                out += "  • \(c.displayMerchant) — \(Money.string(c.amount))\(c.cadence.shortLabel)"
                out += " [\(c.flagType?.shortLabel ?? "Flag")] ~\(Money.perYear(c.estAnnualBleed))\n"
                if !c.rationale.isEmpty { out += "      \(c.rationale)\n" }
            }
            out += "\n"
        }
        return out
    }

    // MARK: Delete all data

    func deleteAllData() {
        try? context.delete(model: Statement.self)
        try? context.delete(model: Charge.self)
        try? context.delete(model: CancelScript.self)
        try? context.delete(model: SavingsLedger.self)
        try? context.save()
        let d = UserDefaults.standard
        d.removeObject(forKey: kFreeScanCount)
        d.removeObject(forKey: kFreeMonthKey)
    }

    // MARK: DEBUG seeding

    #if DEBUG
    private func seedIfRequested() {
        guard ProcessInfo.processInfo.environment["COMB_SEED"] == "1" else { return }
        if ((try? context.fetch(FetchDescriptor<Statement>()))?.isEmpty ?? true) {
            let s = Statement(sourceLabel: "Chase Sapphire", currency: "USD")
            context.insert(s)
            let samples: [(String, String, Double, Cadence, FlagType?, Severity, String, Double)] = [
                ("NETFLIX.COM", "Netflix", 22.99, .monthly, .priceHike, .medium,
                 "This is higher than Netflix's typical plan — likely an unnoticed price increase.", 275.88),
                ("HULU 877-824", "Hulu", 17.99, .monthly, .duplicate, .medium,
                 "You already pay for Netflix — two streaming services may be redundant.", 215.88),
                ("PLANET FITNESS", "Planet Fitness", 24.99, .monthly, .forgottenSub, .high,
                 "A gym membership that hasn't shown related charges in months — possibly forgotten.", 299.88),
                ("AUDIBLE*TRIAL", "Audible", 14.95, .monthly, .trialToPaid, .high,
                 "Looks like a free trial that just converted to a paid plan.", 179.40),
                ("MONTHLY SVC FEE", "Account fee", 12.00, .monthly, .feeCreep, .low,
                 "A recurring account maintenance fee that is often waivable.", 144.00),
                ("WHOLE FOODS", "Whole Foods", 84.20, .oneTime, nil, .low, "", 0)
            ]
            var charges: [Charge] = []
            for x in samples {
                let c = Charge(merchantRaw: x.0, merchantClean: x.1, amount: x.2,
                               date: "Jun 12", category: "Subscription", cadence: x.3,
                               flagType: x.4, severity: x.5, rationale: x.6, estAnnualBleed: x.7)
                c.statement = s
                context.insert(c)
                charges.append(c)
            }
            s.charges = charges
            let flagged = charges.filter { $0.isFlagged }
            s.totalFlaggedMonthly = flagged.reduce(0) { $0 + $1.monthlyBleed }
            s.totalFlaggedAnnual = flagged.reduce(0) { $0 + $1.estAnnualBleed }
            let l = SavingsLedger(lifetimeSaved: 299.88)
            context.insert(l)
            try? context.save()
        }
    }
    #endif
}
