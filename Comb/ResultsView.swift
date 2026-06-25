import SwiftUI

struct ResultsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var appModel: AppModel
    @Bindable var statement: Statement

    @State private var showPaywall = false

    var body: some View {
        ZStack {
            CombBackground()
            ScrollView {
                VStack(spacing: 18) {
                    bleedHeader
                    if statement.flaggedCharges.isEmpty {
                        cleanState
                    } else {
                        flaggedSection
                    }
                    otherChargesSection
                }
                .padding(20)
            }
        }
        .navigationTitle(statement.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private var bleedHeader: some View {
        VStack(spacing: 8) {
            Text("You're bleeding")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            CountingMoney(target: statement.totalFlaggedMonthly, currency: statement.currency)
                .foregroundStyle(Color.combAccent)
            Text("per month · \(Money.perYear(statement.totalFlaggedAnnual, currency: statement.currency)) a year")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var flaggedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            CombSectionHeader(title: "Flagged charges", symbol: "exclamationmark.triangle.fill")
            ForEach(statement.flaggedCharges) { charge in
                NavigationLink {
                    ChargeDetailView(charge: charge)
                } label: {
                    ChargeRow(charge: charge, locked: !appModel.canGetScript(for: charge))
                }
                .buttonStyle(.plain)
            }
            if !store.isPro, statement.flaggedCharges.count > 1 {
                Button { showPaywall = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill")
                        Text("Cancel scripts for all flags with Comb Pro")
                            .font(.footnote.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .foregroundStyle(Color.combAccent)
                    .padding(14)
                    .background(Color.combAccent.opacity(0.10),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var cleanState: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 40))
                .foregroundStyle(Color.combAccent)
            Text("Nothing obvious leaking")
                .font(.headline)
            Text("Comb didn't flag any charges on this statement. Re-scan next month to stay ahead of new fees.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var otherChargesSection: some View {
        let others = statement.orderedCharges.filter { !$0.isFlagged }
        return Group {
            if !others.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    CombSectionHeader(title: "Other charges", symbol: "list.bullet")
                    ForEach(others) { charge in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(charge.displayMerchant).font(.subheadline.weight(.medium))
                                if !charge.category.isEmpty {
                                    Text(charge.category).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(Money.string(charge.amount, currency: statement.currency))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                }
                .padding(16)
                .background(Color.combCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
    }
}

// MARK: - Charge row

struct ChargeRow: View {
    @Bindable var charge: Charge
    var locked: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: charge.flagType?.symbol ?? "circle")
                .font(.headline)
                .foregroundStyle(charge.severity.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(charge.displayMerchant).font(.headline)
                    Spacer()
                    Text("\(Money.string(charge.amount))\(charge.cadence.shortLabel)")
                        .font(.subheadline.weight(.bold))
                }
                if let flag = charge.flagType {
                    HStack(spacing: 8) {
                        FlagPill(flag: flag, severity: charge.severity)
                        if charge.userStatus != .open {
                            MetaChip(symbol: charge.userStatus.symbol, text: charge.userStatus.label,
                                     tint: charge.userStatus == .cancelled ? Color.combAccent : .secondary)
                        }
                    }
                }
                Text("~\(Money.perYear(charge.estAnnualBleed)) a year")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Image(systemName: locked ? "lock.fill" : "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
