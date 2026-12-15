import SwiftUI

/// Palette (docs/DESIGN.md). Règles de contraste (AA, clair comme sombre) :
/// - sur une couleur vive (menthe, citron, corail, lilas), texte et icônes sont toujours `ink` ;
/// - sur un fond système (liste, verre, gris), texte et icônes sont `.primary` / `.secondary`, jamais `ink` ;
/// - pour un vert de mise en avant sur fond système, `accent` (menthe foncé en clair, menthe en sombre).
enum Palette {
    static let ink = Color(red: 0x1E / 255, green: 0x1F / 255, blue: 0x24 / 255)
    static let coral = Color(red: 0xFF / 255, green: 0x5B / 255, blue: 0x3A / 255)
    static let mint = Color(red: 0x7D / 255, green: 0xE8 / 255, blue: 0xC1 / 255)
    static let lemon = Color(red: 0xD4 / 255, green: 0xF2 / 255, blue: 0x4A / 255)
    static let lilac = Color(red: 0xA3 / 255, green: 0x8B / 255, blue: 0xFF / 255)
    static let pink = Color(red: 0xFF / 255, green: 0x8A / 255, blue: 0xD4 / 255)
    /// Vert de mise en avant sur fond système : #0B7350 en clair, #7DE8C1 en sombre (comme AccentColor).
    static let accent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x7D / 255, green: 0xE8 / 255, blue: 0xC1 / 255, alpha: 1)
            : UIColor(red: 0x0B / 255, green: 0x73 / 255, blue: 0x50 / 255, alpha: 1)
    })
    /// Fonds pâles des pastilles de noms (maquette App_Nouvelle).
    static let chipBackgrounds = [
        Color(red: 0xEE / 255, green: 0xF9 / 255, blue: 0xC6 / 255),
        Color(red: 0xE8 / 255, green: 0xE1 / 255, blue: 0xFF / 255),
        Color(red: 0xD8 / 255, green: 0xF8 / 255, blue: 0xEC / 255),
        Color(red: 0xFF / 255, green: 0xE3 / 255, blue: 0xF4 / 255),
    ]
}

/// Pastilles qui passent à la ligne (noms, aperçu d'import).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !row.indices.isEmpty, row.width + spacing + size.width > width {
                rows.append(row)
                row = Row(y: row.y + row.height + spacing)
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

/// Pastille de nom, avec croix pour la retirer.
struct NameChip: View {
    let label: String
    let index: Int
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Text(label)
            if let onRemove {
                Button(action: onRemove) {
                    // Pastille toujours pâle : gris foncé fixe, lisible en clair comme en sombre.
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.black.opacity(0.55))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retirer \(label)")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.black)
        .padding(.leading, 12)
        .padding(.trailing, onRemove == nil ? 12 : 6)
        .frame(minHeight: 34)
        .background(Palette.chipBackgrounds[index % Palette.chipBackgrounds.count], in: Capsule())
    }
}

/// Petit logo : rouleau de ticket (maquette, version SF Symbols).
struct BobineLogo: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18).fill(Palette.lemon)
            Image(systemName: "scroll.fill")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Palette.ink)
        }
        .frame(width: 72, height: 72)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.ink, lineWidth: 2.5))
        .accessibilityHidden(true)
    }
}
