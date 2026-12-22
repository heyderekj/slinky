import SwiftUI

/// The top of a sheet that sends a project somewhere: the project's own icon, a short dotted path, and where it's
/// going, over a soft wash of glacier that fades into the sheet. Edge to edge, so the sheet pads itself below it.
struct SheetHero<Source: View, Destination: View>: View {
    let title: String
    let detail: String
    /// Where it starts: the project's icon, unless the sheet isn't about one.
    @ViewBuilder var source: Source
    @ViewBuilder var destination: Destination
    /// A sheet on Tahoe keeps a title bar's height clear at its top, even with no title bar.
    @State private var topInset: CGFloat = 0

    /// The icon's cyan (#1ac8db), not the deeper accent, which turns gray as a pale tint.
    private static var wash: Color { Color(red: 0.102, green: 0.784, blue: 0.859) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                source.frame(width: 52, height: 52)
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
        .padding(.top, max(4, 28 - topInset))
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background {
            // Up to the sheet's own edge: stopping at the safe area left a white strip with a hard line under it.
            LinearGradient(colors: [Self.wash.opacity(0.2), Self.wash.opacity(0)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(.container, edges: .top)
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
    }
}

extension SheetHero where Source == Monogram {
    init(project: String, title: String, detail: String, @ViewBuilder destination: () -> Destination) {
        self.init(title: title, detail: detail, source: { Monogram(text: project, size: 52) }, destination: destination)
    }
}

/// How far along a sheet's list is: the count, and a bar that fills as things are checked off.
struct SheetProgress: View {
    let done: Int
    let total: Int
    let word: String
    let allDone: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                if total > 0, done == total {
                    Image(systemName: "checkmark.circle").foregroundStyle(Color.done).drawOnTransition()
                }
                Text(total > 0 && done == total ? allDone : "\(done) of \(total) \(word)")
                    .font(.headline)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(done)))
            }
            Capsule().fill(Color.secondary.opacity(0.14))
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Capsule().fill(Color.accentColor)
                            .frame(width: done == 0 || total == 0 ? 0 : max(6, g.size.width * CGFloat(done) / CGFloat(total)))
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: done)
    }
}

/// A sheet's size, less what `SheetHero` gives up to the room macOS keeps clear above it, so that room doesn't turn
/// into a gap over the buttons.
private struct HeroSheetFrame: ViewModifier {
    let width: CGFloat
    let height: CGFloat
    @State private var topInset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .frame(width: width, height: height - min(24, topInset), alignment: .top)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
    }
}

extension View {
    func heroSheetFrame(width: CGFloat, height: CGFloat) -> some View { modifier(HeroSheetFrame(width: width, height: height)) }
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
