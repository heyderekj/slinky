import SwiftUI

/// The top of a sheet that sends a project somewhere: the project's own icon, a short dotted path, and where it's
/// going, over a soft wash of glacier that fades into the sheet. Edge to edge, so the sheet pads itself below it.
struct SheetHero<Destination: View>: View {
    let project: String
    let title: String
    let detail: String
    @ViewBuilder var destination: Destination

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Monogram(text: project, size: 52)
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        Circle().fill(Color.glacierInk.opacity(0.25 + Double(i) * 0.17)).frame(width: 5, height: 5)
                    }
                }
                destination.frame(width: 52, height: 52)
            }
            .accessibilityHidden(true)
            Text(title)
                .font(.title2.weight(.semibold))
                .lineLimit(1).truncationMode(.middle)
                .help(title)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 14)
            Text(detail)
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 430)
                .padding(.top, 5)
        }
        .padding(.horizontal, 22)
        .padding(.top, 26)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background {
            // The app icon's own cyan: the deeper accent turns gray this faint.
            let glacier = Color(red: 0.10, green: 0.78, blue: 0.86)
            LinearGradient(colors: [glacier.opacity(0.2), glacier.opacity(0)], startPoint: .top, endPoint: .bottom)
        }
    }
}

extension Color {
    /// The accent for small marks and washes: the accent itself in light mode, the icon's brighter glacier in dark
    /// mode, where the accent is too deep to see on near-black.
    static var glacierInk: Color { Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(red: 0.34, green: 0.80, blue: 0.87, alpha: 1)
            : NSColor(red: 0.043, green: 0.498, blue: 0.561, alpha: 1)
    }) }
}

/// A symbol on a tile the same shape and rim as `Monogram`, for a destination that isn't a service.
struct SymbolTile: View {
    let symbol: String
    var size: CGFloat = 52

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(Color.glacierInk)
            .frame(width: size, height: size)
            .background(Color.paper, in: shape)
            .overlay(shape.strokeBorder(Color.glacierInk.opacity(0.28), lineWidth: 1))
            .shadow(color: .black.opacity(0.08), radius: size * 0.03, y: size * 0.02)
    }
}

/// An item's icon in a sheet's list: the service's own when Slinky knows it, else a quiet symbol, as in a project.
struct SheetRowIcon: View {
    let subject: IconSubject?
    let symbol: String

    var body: some View {
        if let subject, subject.choice != nil || IconResolver.shared.service(for: subject) != nil {
            ServiceIcon(subject: subject, size: 28)
        } else {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .background(Color.secondary.opacity(0.1), in: .rect(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}
