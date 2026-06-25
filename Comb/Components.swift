import SwiftUI

// MARK: - Comb mark (thin-ink line-art fine-tooth comb, one blue tooth with a $)

/// The app's signature glyph, drawn in code so it scales crisply anywhere in the UI.
/// A flat, thin-ink fine-tooth comb; one tooth is Apple-blue with a tiny dollar sign snagged in it.
struct CombMark: View {
    var size: CGFloat = 64
    var body: some View {
        Canvas { ctx, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let ink = Color.primary
            let accent = Color.combAccent
            let lineW = max(1.5, w * 0.045)

            // Spine (the comb's back bar).
            let spineY = h * 0.34
            var spine = Path()
            spine.addRoundedRect(in: CGRect(x: w * 0.12, y: spineY - h * 0.05,
                                            width: w * 0.76, height: h * 0.10),
                                 cornerSize: CGSize(width: h * 0.05, height: h * 0.05))
            ctx.stroke(spine, with: .color(ink), lineWidth: lineW)

            // Teeth.
            let toothTop = spineY + h * 0.05
            let toothBottom = h * 0.86
            let count = 9
            let left = w * 0.16
            let right = w * 0.84
            let gap = (right - left) / CGFloat(count - 1)
            let accentIndex = 5
            for i in 0..<count {
                let x = left + CGFloat(i) * gap
                var tooth = Path()
                tooth.move(to: CGPoint(x: x, y: toothTop))
                tooth.addLine(to: CGPoint(x: x, y: toothBottom))
                let color = (i == accentIndex) ? accent : ink
                ctx.stroke(tooth, with: .color(color), lineWidth: lineW)
            }

            // The blue dollar sign snagged in the accent tooth.
            let dx = left + CGFloat(accentIndex) * gap
            let dollar = Text("$")
                .font(.system(size: h * 0.20, weight: .bold))
                .foregroundColor(accent)
            ctx.draw(dollar, at: CGPoint(x: dx, y: toothBottom + h * 0.02))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Section header

struct CombSectionHeader: View {
    let title: String
    var symbol: String? = nil
    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.combAccent)
            }
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Flag pill (over an offending line)

struct FlagPill: View {
    let flag: FlagType
    let severity: Severity
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: flag.symbol).font(.caption2.weight(.bold))
            Text(flag.shortLabel).font(.caption2.weight(.bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(severity.tint, in: Capsule())
    }
}

extension Severity {
    /// Pill colour. High = full accent, medium = lighter accent, low = neutral.
    var tint: Color {
        switch self {
        case .high: return Color.combAccent
        case .medium: return Color.combAccent.opacity(0.72)
        case .low: return Color(uiColor: .systemGray)
        }
    }
}

// MARK: - Counting-up money header

/// A money figure that counts up to its value when it appears.
struct CountingMoney: View {
    let target: Double
    var currency: String = "USD"
    var font: Font = .system(size: 34, weight: .heavy, design: .rounded)
    @State private var shown: Double = 0

    var body: some View {
        Text(Money.string(shown, currency: currency))
            .font(font)
            .monospacedDigit()
            .contentTransition(.numericText(value: shown))
            .onAppear { animate() }
            .onChange(of: target) { _, _ in animate() }
    }

    private func animate() {
        shown = 0
        withAnimation(.easeOut(duration: 0.9)) { shown = target }
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - Meta chip

struct MetaChip: View {
    let symbol: String
    let text: String
    var tint: Color = .secondary
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.caption2.weight(.semibold))
            Text(text).font(.caption.weight(.medium))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Color.combField, in: Capsule())
    }
}

// MARK: - Pro lock row

struct ProLockRow: View {
    let title: String
    let subtitle: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.fill")
                .font(.headline)
                .foregroundStyle(Color.combAccent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Color.combCard, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
