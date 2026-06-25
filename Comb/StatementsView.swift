import SwiftUI
import SwiftData

struct StatementsView: View {
    @EnvironmentObject var appModel: AppModel
    @Query(sort: \Statement.capturedAt, order: .reverse) private var statements: [Statement]

    var body: some View {
        NavigationStack {
            ZStack {
                CombBackground()
                if statements.isEmpty {
                    EmptyStateView(symbol: "doc.text.magnifyingglass",
                                   title: "No statements yet",
                                   message: "Scan a bank or card statement on the Scan tab and it will show up here.")
                } else {
                    list
                }
            }
            .navigationTitle("Statements")
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 14) {
                ForEach(statements) { s in
                    NavigationLink {
                        ResultsView(statement: s)
                    } label: {
                        StatementRow(statement: s)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            appModel.deleteStatement(s)
                        } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
            .padding(20)
        }
    }
}

struct StatementRow: View {
    let statement: Statement

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(statement.displayTitle).font(.headline)
                Spacer()
                Text(DateFmt.relative(statement.capturedAt))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Money.perMonth(statement.totalFlaggedMonthly, currency: statement.currency))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.combAccent)
                    Text("flagged bleed").font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                MetaChip(symbol: "flag.fill", text: "\(statement.flaggedCharges.count) flagged")
                MetaChip(symbol: "list.bullet", text: "\(statement.orderedCharges.count) lines")
            }
        }
        .padding(16)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
