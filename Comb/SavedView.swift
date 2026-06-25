import SwiftUI

struct SavedView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var appModel: AppModel

    @State private var showPaywall = false
    @State private var showExport = false
    @State private var refreshToken = 0

    var body: some View {
        NavigationStack {
            ZStack {
                CombBackground()
                ScrollView {
                    VStack(spacing: 18) {
                        savedHeader
                        rescanNudge
                        priceHikeSection
                        exportSection
                    }
                    .padding(20)
                    .id(refreshToken)
                }
            }
            .navigationTitle("Saved")
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showExport) {
                ExportSheet(text: appModel.exportReport(), csv: appModel.exportCSV())
            }
            .onAppear { refreshToken += 1 }
        }
    }

    private var savedHeader: some View {
        VStack(spacing: 8) {
            Image(systemName: "dollarsign.circle.fill")
                .font(.system(size: 34))
                .foregroundStyle(Color.combAccent)
            Text("Money saved with Comb")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            CountingMoney(target: appModel.lifetimeSaved)
                .foregroundStyle(Color.combAccent)
            Text("Tap a flagged charge and mark it Cancelled to add its yearly cost here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var rescanNudge: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "calendar.badge.clock")
                .font(.headline)
                .foregroundStyle(Color.combAccent)
            VStack(alignment: .leading, spacing: 3) {
                Text("Re-comb monthly").font(.headline)
                Text("New trials convert and fees creep in every cycle. A quick monthly scan keeps the leaks closed.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.combAccent.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var priceHikeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            CombSectionHeader(title: "Price-hike tracking", symbol: "chart.line.uptrend.xyaxis")
            if !store.isPro {
                Button { showPaywall = true } label: {
                    ProLockRow(title: "Track price hikes over time",
                               subtitle: "Comb Pro watches each merchant across statements and flags creeping prices.")
                }
                .buttonStyle(.plain)
            } else {
                let histories = appModel.priceHistories()
                if histories.isEmpty {
                    Text("Scan the same account across two or more months and rising prices will appear here.")
                        .font(.footnote).foregroundStyle(.secondary)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    ForEach(histories) { h in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.merchant).font(.subheadline.weight(.medium))
                                Text("\(Money.string(h.first)) → \(Money.string(h.latest))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("+\(Money.string(h.delta))")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.combAccent)
                        }
                        .padding(14)
                        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
    }

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            CombSectionHeader(title: "Export", symbol: "square.and.arrow.up")
            if store.isPro {
                Button { showExport = true } label: {
                    Label("Export report & CSV", systemImage: "square.and.arrow.up")
                }
                .softButton()
            } else {
                Button { showPaywall = true } label: {
                    ProLockRow(title: "Export PDF / CSV report",
                               subtitle: "Get a full annualized bleed report you can save or share. Comb Pro.")
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A simple share/export sheet for the text report and CSV.
struct ExportSheet: View {
    let text: String
    let csv: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text.isEmpty ? "No statements to export yet." : text)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: csv) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
    }
}
