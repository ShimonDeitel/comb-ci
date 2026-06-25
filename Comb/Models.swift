import Foundation
import SwiftData

// MARK: - Enums (charge taxonomy)

/// How often a charge recurs.
enum Cadence: String, CaseIterable, Identifiable, Codable {
    case oneTime, monthly, annual

    var id: String { rawValue }

    var label: String {
        switch self {
        case .oneTime: return "One-time"
        case .monthly: return "Monthly"
        case .annual: return "Annual"
        }
    }

    var shortLabel: String {
        switch self {
        case .oneTime: return "once"
        case .monthly: return "/mo"
        case .annual: return "/yr"
        }
    }
}

/// Why a charge got flagged.
enum FlagType: String, CaseIterable, Identifiable, Codable {
    case forgottenSub, trialToPaid, feeCreep, duplicate, priceHike

    var id: String { rawValue }

    var label: String {
        switch self {
        case .forgottenSub: return "Forgotten subscription"
        case .trialToPaid: return "Trial turned paid"
        case .feeCreep: return "Fee creep"
        case .duplicate: return "Duplicate service"
        case .priceHike: return "Price hike"
        }
    }

    var shortLabel: String {
        switch self {
        case .forgottenSub: return "Forgotten"
        case .trialToPaid: return "Trial trap"
        case .feeCreep: return "Fee creep"
        case .duplicate: return "Duplicate"
        case .priceHike: return "Price hike"
        }
    }

    var symbol: String {
        switch self {
        case .forgottenSub: return "questionmark.circle.fill"
        case .trialToPaid: return "clock.badge.exclamationmark.fill"
        case .feeCreep: return "chart.line.uptrend.xyaxis"
        case .duplicate: return "rectangle.on.rectangle.fill"
        case .priceHike: return "arrow.up.right.circle.fill"
        }
    }
}

/// Charge severity, drives the pill colour and sort order.
enum Severity: String, CaseIterable, Identifiable, Codable {
    case low, medium, high

    var id: String { rawValue }

    var label: String { rawValue.capitalized }

    /// Higher rank = more urgent (used to pick the single "biggest flag" for the free tier).
    var rank: Int {
        switch self {
        case .high: return 3
        case .medium: return 2
        case .low: return 1
        }
    }
}

/// What the user decided to do about a flagged charge.
enum ChargeStatus: String, CaseIterable, Identifiable, Codable {
    case open, keeping, cancelling, cancelled

    var id: String { rawValue }

    var label: String {
        switch self {
        case .open: return "Open"
        case .keeping: return "Keeping"
        case .cancelling: return "Cancelling"
        case .cancelled: return "Cancelled"
        }
    }

    var symbol: String {
        switch self {
        case .open: return "circle"
        case .keeping: return "checkmark.shield"
        case .cancelling: return "clock.arrow.circlepath"
        case .cancelled: return "checkmark.circle.fill"
        }
    }
}

/// How a cancel script should be delivered.
enum CancelChannel: String, CaseIterable, Identifiable, Codable {
    case email, phone, chat, inApp, web

    var id: String { rawValue }

    var label: String {
        switch self {
        case .email: return "Email"
        case .phone: return "Phone"
        case .chat: return "Live chat"
        case .inApp: return "In-app"
        case .web: return "Website"
        }
    }

    var symbol: String {
        switch self {
        case .email: return "envelope.fill"
        case .phone: return "phone.fill"
        case .chat: return "bubble.left.and.bubble.right.fill"
        case .inApp: return "iphone"
        case .web: return "globe"
        }
    }

    static func from(_ raw: String?) -> CancelChannel {
        guard let raw = raw?.lowercased() else { return .email }
        if raw.contains("phone") || raw.contains("call") { return .phone }
        if raw.contains("chat") { return .chat }
        if raw.contains("app") { return .inApp }
        if raw.contains("web") || raw.contains("site") || raw.contains("online") { return .web }
        return .email
    }
}

// MARK: - SwiftData models
// Local-only. Every stored property has a default; no unique constraints; relationships optional.

/// One scanned statement and its parsed charges.
@Model
final class Statement {
    var id: UUID = UUID()
    var capturedAt: Date = Date.now
    var sourceLabel: String = ""
    var currency: String = "USD"
    var totalFlaggedMonthly: Double = 0
    var totalFlaggedAnnual: Double = 0
    /// Optional small thumbnail of the redacted statement render (never the full-res photo).
    var thumbnail: Data? = nil

    @Relationship(deleteRule: .cascade, inverse: \Charge.statement)
    var charges: [Charge]? = []

    init(id: UUID = UUID(),
         capturedAt: Date = .now,
         sourceLabel: String = "",
         currency: String = "USD",
         totalFlaggedMonthly: Double = 0,
         totalFlaggedAnnual: Double = 0,
         thumbnail: Data? = nil) {
        self.id = id
        self.capturedAt = capturedAt
        self.sourceLabel = sourceLabel
        self.currency = currency
        self.totalFlaggedMonthly = totalFlaggedMonthly
        self.totalFlaggedAnnual = totalFlaggedAnnual
        self.thumbnail = thumbnail
    }

    var orderedCharges: [Charge] {
        (charges ?? []).sorted {
            ($0.severity.rank, $0.estAnnualBleed) > ($1.severity.rank, $1.estAnnualBleed)
        }
    }

    var flaggedCharges: [Charge] { orderedCharges.filter { $0.isFlagged } }

    /// The single most severe / costly flag — the only one a free user can get a cancel script for.
    var biggestFlag: Charge? { flaggedCharges.first }

    var displayTitle: String {
        sourceLabel.isEmpty ? "Statement" : sourceLabel
    }
}

/// A single line item parsed from a statement.
@Model
final class Charge {
    var id: UUID = UUID()
    var merchantRaw: String = ""
    var merchantClean: String = ""
    var amount: Double = 0
    /// Free-text date as printed on the statement (we never need to parse it precisely).
    var date: String = ""
    var category: String = ""
    var cadenceRaw: String = Cadence.monthly.rawValue
    var flagTypeRaw: String? = nil
    var severityRaw: String = Severity.low.rawValue
    var rationale: String = ""
    var estAnnualBleed: Double = 0
    var userStatusRaw: String = ChargeStatus.open.rawValue
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \CancelScript.charge)
    var cancelScript: CancelScript? = nil

    var statement: Statement? = nil

    init(id: UUID = UUID(),
         merchantRaw: String = "",
         merchantClean: String = "",
         amount: Double = 0,
         date: String = "",
         category: String = "",
         cadence: Cadence = .monthly,
         flagType: FlagType? = nil,
         severity: Severity = .low,
         rationale: String = "",
         estAnnualBleed: Double = 0,
         userStatus: ChargeStatus = .open) {
        self.id = id
        self.merchantRaw = merchantRaw
        self.merchantClean = merchantClean
        self.amount = amount
        self.date = date
        self.category = category
        self.cadenceRaw = cadence.rawValue
        self.flagTypeRaw = flagType?.rawValue
        self.severityRaw = severity.rawValue
        self.rationale = rationale
        self.estAnnualBleed = estAnnualBleed
        self.userStatusRaw = userStatus.rawValue
    }

    var cadence: Cadence {
        get { Cadence(rawValue: cadenceRaw) ?? .monthly }
        set { cadenceRaw = newValue.rawValue }
    }

    var flagType: FlagType? {
        get { flagTypeRaw.flatMap { FlagType(rawValue: $0) } }
        set { flagTypeRaw = newValue?.rawValue }
    }

    var severity: Severity {
        get { Severity(rawValue: severityRaw) ?? .low }
        set { severityRaw = newValue.rawValue }
    }

    var userStatus: ChargeStatus {
        get { ChargeStatus(rawValue: userStatusRaw) ?? .open }
        set { userStatusRaw = newValue.rawValue }
    }

    var isFlagged: Bool { flagType != nil }

    var displayMerchant: String {
        merchantClean.isEmpty ? merchantRaw : merchantClean
    }

    /// Estimated monthly bleed for the header counter (annual / 12, or the raw amount for monthly).
    var monthlyBleed: Double {
        switch cadence {
        case .monthly: return amount
        case .annual: return amount / 12
        case .oneTime: return estAnnualBleed / 12
        }
    }
}

/// An AI-generated, copy-ready message to cancel or dispute a charge.
@Model
final class CancelScript {
    var id: UUID = UUID()
    var channelRaw: String = CancelChannel.email.rawValue
    var bodyText: String = ""
    var contact: String = ""
    var createdAt: Date = Date.now

    var charge: Charge? = nil

    init(id: UUID = UUID(),
         channel: CancelChannel = .email,
         bodyText: String = "",
         contact: String = "") {
        self.id = id
        self.channelRaw = channel.rawValue
        self.bodyText = bodyText
        self.contact = contact
    }

    var channel: CancelChannel {
        get { CancelChannel(rawValue: channelRaw) ?? .email }
        set { channelRaw = newValue.rawValue }
    }
}

/// Lifetime "money saved with Comb" ledger. A single row keeps the running total.
@Model
final class SavingsLedger {
    var id: UUID = UUID()
    var lifetimeSaved: Double = 0
    var updatedAt: Date = Date.now

    init(id: UUID = UUID(), lifetimeSaved: Double = 0) {
        self.id = id
        self.lifetimeSaved = lifetimeSaved
    }
}

// MARK: - Formatting helpers

enum Money {
    /// "$12.99" style. Currency code drives the symbol where possible.
    static func string(_ amount: Double, currency: String = "USD") -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = currency
        f.maximumFractionDigits = amount.rounded() == amount ? 0 : 2
        return f.string(from: NSNumber(value: amount)) ?? String(format: "$%.2f", amount)
    }

    /// "$X/mo" for headers.
    static func perMonth(_ amount: Double, currency: String = "USD") -> String {
        string(amount, currency: currency) + "/mo"
    }

    static func perYear(_ amount: Double, currency: String = "USD") -> String {
        string(amount, currency: currency) + "/yr"
    }
}

enum DateFmt {
    static func medium(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: date)
    }

    static func relative(_ date: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: .now)
    }
}
