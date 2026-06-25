import SwiftUI

struct ChargeDetailView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var appModel: AppModel
    @Bindable var charge: Charge

    @State private var showPaywall = false
    @State private var generating = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            CombBackground()
            ScrollView {
                VStack(spacing: 18) {
                    headerCard
                    if charge.isFlagged { rationaleCard }
                    statusCard
                    scriptSection
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle(charge.displayMerchant)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private var headerCard: some View {
        VStack(spacing: 6) {
            Text(charge.displayMerchant).font(.title2.weight(.bold))
            Text("\(Money.string(charge.amount))\(charge.cadence.shortLabel)")
                .font(.title3.weight(.heavy))
                .foregroundStyle(Color.combAccent)
            if charge.isFlagged {
                FlagPill(flag: charge.flagType!, severity: charge.severity)
                    .padding(.top, 2)
            }
            Text("Roughly \(Money.perYear(charge.estAnnualBleed)) a year if it keeps going.")
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var rationaleCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            CombSectionHeader(title: "Why this is flagged", symbol: "lightbulb.fill")
            Text(charge.rationale.isEmpty ? "This charge stood out as a likely leak." : charge.rationale)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CombSectionHeader(title: "What will you do?", symbol: "hand.point.up.left.fill")
            HStack(spacing: 8) {
                ForEach(ChargeStatus.allCases) { status in
                    Button {
                        appModel.setStatus(status, for: charge)
                        Haptics.tap()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: status.symbol).font(.caption.weight(.semibold))
                            Text(status.label).font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .foregroundStyle(charge.userStatus == status ? .white : .primary)
                        .background(charge.userStatus == status ? Color.combAccent : Color.combField,
                                    in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            if charge.userStatus == .cancelled {
                Text("Nice — we added \(Money.string(charge.estAnnualBleed)) to your lifetime savings.")
                    .font(.footnote).foregroundStyle(Color.combAccent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private var scriptSection: some View {
        if let script = charge.cancelScript {
            CancelScriptView(script: script, onRegenerate: generate)
        } else if appModel.canGetScript(for: charge) {
            Button(action: generate) {
                if generating {
                    ProgressView().tint(.white)
                } else {
                    Label("Get cancel script", systemImage: "text.bubble.fill")
                }
            }
            .prominentButton()
            .disabled(generating)
        } else {
            Button { showPaywall = true } label: {
                ProLockRow(title: "Get cancel script",
                           subtitle: "Free covers your biggest flag. Pro unlocks every charge.")
            }
            .buttonStyle(.plain)
        }
    }

    private func generate() {
        errorMessage = nil
        generating = true
        Task {
            let script = await appModel.generateScript(for: charge)
            generating = false
            if script != nil {
                Haptics.success()
            } else {
                errorMessage = appModel.lastScanError
            }
        }
    }
}
