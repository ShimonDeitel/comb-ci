import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appModel: AppModel
    @EnvironmentObject var store: Store

    @AppStorage("comb.theme") private var themeRaw = AppTheme.system.rawValue

    @State private var showPaywall = false
    @State private var showDeleteConfirm = false
    @State private var showExport = false
    @State private var restoreMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                proSection
                appearanceSection
                exportSection
                privacySection
                aboutSection
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showExport) {
                ExportSheet(text: appModel.exportReport(), csv: appModel.exportCSV())
            }
            .alert("Delete all data?", isPresented: $showDeleteConfirm) {
                Button("Delete", role: .destructive) { appModel.deleteAllData() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently removes every scanned statement, charge and cancel script from this device. This can't be undone.")
            }
        }
    }

    // MARK: Pro

    private var proSection: some View {
        Section {
            if store.isPro {
                Label("Comb Pro is active", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Color.combAccent)
            } else {
                Button { showPaywall = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Comb Pro").font(.headline)
                            Text("Unlimited scans · every cancel script · export")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(store.pricePerMonth).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.combAccent)
                    }
                }
            }
            Button("Restore Purchases") {
                Task {
                    await store.restore()
                    restoreMessage = store.isPro ? "Pro restored." : "No purchase found to restore."
                }
            }
            if let restoreMessage {
                Text(restoreMessage).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Appearance

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: Binding(
                get: { themeRaw },
                set: { themeRaw = $0 })) {
                ForEach(AppTheme.allCases) { t in Text(t.label).tag(t.rawValue) }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: Export

    private var exportSection: some View {
        Section {
            Button {
                if store.isPro { showExport = true } else { showPaywall = true }
            } label: {
                HStack {
                    Label("Export report & CSV", systemImage: "square.and.arrow.up.on.square")
                    Spacer()
                    if !store.isPro {
                        Image(systemName: "lock.fill").font(.caption).foregroundStyle(Color.combAccent)
                    }
                }
            }
            .tint(.primary)
        } header: {
            Text("Export")
        } footer: {
            Text(store.isPro
                 ? "Export a full annualized bleed report plus a CSV of every charge."
                 : "Full report and CSV export is a Comb Pro feature.")
        }
    }

    // MARK: Privacy

    private var privacySection: some View {
        Section {
            Button(role: .destructive) { showDeleteConfirm = true } label: {
                Label("Delete all data", systemImage: "trash")
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text("Your statement photo is read on device and never stored or uploaded. Only digit-redacted text is sent to flag charges — never your full account or card numbers.")
        }
    }

    // MARK: About

    private var aboutSection: some View {
        Section("About") {
            HStack { Text("Statements"); Spacer(); Text("\(appModel.totalStatements)").foregroundStyle(.secondary) }
            HStack { Text("Saved"); Spacer(); Text(Money.string(appModel.lifetimeSaved)).foregroundStyle(.secondary) }
            Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) {
                Label("Terms of Use", systemImage: "doc.text")
            }
            Link(destination: URL(string: "https://shimondeitel.github.io/cool-apps-legal/comb/privacy.html")!) {
                Label("Privacy Policy", systemImage: "hand.raised")
            }
            HStack { Text("Version"); Spacer(); Text("1.0").foregroundStyle(.secondary) }
        }
    }
}
