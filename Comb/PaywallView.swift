import SwiftUI

struct PaywallView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var working = false
    @State private var restoreMessage: String?

    private let benefits: [(String, String, String)] = [
        ("camera.viewfinder", "Unlimited scans", "Comb every statement, every month — free covers one full scan, then one a month."),
        ("text.bubble.fill", "Every cancel script", "Get a copy-ready cancel message for every flagged charge, not just the biggest one."),
        ("chart.line.uptrend.xyaxis", "Price-hike tracking", "Watch each merchant across statements and catch creeping prices over time."),
        ("rectangle.on.rectangle.fill", "Cross-statement duplicates", "Spot services you're paying for twice across different cards and accounts."),
        ("square.and.arrow.up", "PDF / CSV export", "Export a full annualized bleed report and a CSV of every charge.")
    ]

    var body: some View {
        ZStack {
            CombBackground()
            ScrollView {
                VStack(spacing: 22) {
                    header
                    benefitList
                    purchaseButton
                    disclosure
                    legalLinks
                }
                .padding(20)
                .padding(.bottom, 20)
            }
            .overlay(alignment: .topTrailing) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                .padding(16)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            CombMark(size: 64)
            Text("Comb Pro").font(.largeTitle.weight(.heavy))
            Text("Find every hidden charge and close every leak — for less than a single forgotten subscription.")
                .font(.subheadline).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 28)
    }

    private var benefitList: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(benefits, id: \.1) { item in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: item.0)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.combAccent)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.1).font(.headline)
                        Text(item.2).font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .combCard()
    }

    private var purchaseButton: some View {
        VStack(spacing: 10) {
            Button(action: buy) {
                if working {
                    ProgressView().tint(.white)
                } else {
                    Text("Subscribe — \(store.pricePerMonth)")
                }
            }
            .prominentButton()
            .disabled(working || store.purchaseInFlight)

            Button("Restore Purchases") {
                Task {
                    await store.restore()
                    restoreMessage = store.isPro ? "Pro restored." : "No purchase found."
                    if store.isPro { dismiss() }
                }
            }
            .font(.footnote)
            .tint(.combAccent)

            if let restoreMessage {
                Text(restoreMessage).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Guideline 3.1.2 disclosure

    private var disclosure: some View {
        Text("Comb Pro is \(store.pricePerMonth), billed monthly. Your subscription automatically renews unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in your App Store account settings.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 6)
    }

    private var legalLinks: some View {
        HStack(spacing: 18) {
            Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            Text("·").foregroundStyle(.tertiary)
            Link("Privacy Policy", destination: URL(string: "https://shimondeitel.github.io/cool-apps-legal/comb/privacy.html")!)
        }
        .font(.caption.weight(.medium))
        .tint(.combAccent)
    }

    private func buy() {
        working = true
        Task {
            let ok = await store.purchase()
            working = false
            if ok { Haptics.success(); dismiss() }
        }
    }
}
