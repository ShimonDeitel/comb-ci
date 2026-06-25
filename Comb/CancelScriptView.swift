import SwiftUI

/// Renders a generated cancel script with copy + regenerate controls.
struct CancelScriptView: View {
    @Bindable var script: CancelScript
    var onRegenerate: () -> Void

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CombSectionHeader(title: "Cancel script", symbol: "text.bubble.fill")
                Spacer()
                MetaChip(symbol: script.channel.symbol, text: script.channel.label, tint: Color.combAccent)
            }

            if !script.contact.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "paperplane.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.combAccent)
                    Text(script.contact)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            Text(script.bodyText)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.combField, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = script.bodyText
                    copied = true
                    Haptics.success()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .softButton()

                ShareLink(item: script.bodyText) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .softButton()

                Spacer()

                Button(action: onRegenerate) {
                    Image(systemName: "arrow.clockwise")
                        .font(.headline)
                        .foregroundStyle(Color.combAccent)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
