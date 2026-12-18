import SwiftUI

/// Colours that belong to the app's own look rather than to the system.
enum WoopPalette {
    /// The polished metal of the strap's clasp, lit from above. `span` is how
    /// far down the shape the clasp reaches, as a share of its height.
    static func silver(span: CGFloat) -> LinearGradient {
        LinearGradient(
            colors: [Color(white: 1.0), Color(white: 0.82), Color(white: 0.62)],
            startPoint: UnitPoint(x: 0.5, y: 0),
            endPoint: UnitPoint(x: 0.5, y: span)
        )
    }
}

/// The app's name, with its first "o" drawn as a wrist strap seen from the
/// side: a black band looped into a ring, closed by a silver clasp.
struct WoopWordmark: View {
    /// Letter size. Follows the reader's text size setting.
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 32

    var body: some View {
        // Round letters dip a little below the line the others sit on.
        let dip = size * 0.014

        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("w")
            StrapMark()
                // The size of a lowercase "o" in this typeface.
                .frame(width: size * 0.62, height: size * 0.62)
                .padding(.horizontal, size * 0.02)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - dip }
            Text("op")
        }
        .font(.system(size: size, weight: .heavy, design: .rounded))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Woop")
    }
}

/// A black strap with a silver clasp, standing in for the letter "o". The
/// app icon is the same drawing (see `Tools/AppIcon.swift`).
struct StrapMark: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let band = side * 0.29
            let onDark = colorScheme == .dark

            ZStack {
                Circle()
                    .inset(by: band / 2)
                    .stroke(Color(white: onDark ? 0.17 : 0.06), lineWidth: band)
                if onDark {
                    // A black strap on a dark screen needs its edges picked out.
                    Circle()
                        .strokeBorder(Color(white: 0.46), lineWidth: max(side * 0.03, 0.5))
                    Circle()
                        .inset(by: band)
                        .stroke(Color(white: 0.46), lineWidth: max(side * 0.03, 0.5))
                }
                // The stitching along the middle of the band.
                StrapArc(startDegrees: 0, sweepDegrees: 360)
                    .inset(by: band / 2)
                    .stroke(
                        Color(white: 0.62),
                        style: StrokeStyle(lineWidth: max(side * 0.03, 0.5), lineCap: .round, dash: [side * 0.06, side * 0.1])
                    )
                StrapClasp(
                    spanDegrees: 36,
                    thickness: band * 1.0,
                    centreInset: band / 2,
                    corner: side * 0.035,
                    // A dark edge, so silver shows on a white screen too.
                    edge: max(side * 0.028, 0.5),
                    shine: 0.36
                )
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// The clasp: a short sleeve of metal wrapped around the top of the band.
struct StrapClasp: View {
    /// How much of the circle the clasp covers.
    let spanDegrees: Double
    /// From the clasp's inner face to its outer face, before rounding.
    let thickness: CGFloat
    /// From the edge of the frame to the middle of the band.
    let centreInset: CGFloat
    /// Corner rounding, which also grows the clasp by this much all round.
    let corner: CGFloat
    /// Width of a dark outline, or zero for none.
    var edge: CGFloat = 0
    /// How far down the frame the metal's shading runs, as a share of it.
    let shine: CGFloat

    var body: some View {
        let outline = Outline(spanDegrees: spanDegrees, thickness: thickness, centreInset: centreInset)
        let silver = WoopPalette.silver(span: shine)
        ZStack {
            if edge > 0 {
                outline.stroke(
                    Color(white: 0.26),
                    style: StrokeStyle(lineWidth: (corner + edge) * 2, lineJoin: .round)
                )
            }
            outline.fill(silver)
            outline.stroke(silver, style: StrokeStyle(lineWidth: corner * 2, lineJoin: .round))
        }
    }

    private struct Outline: Shape {
        let spanDegrees: Double
        let thickness: CGFloat
        let centreInset: CGFloat

        func path(in rect: CGRect) -> Path {
            let centre = CGPoint(x: rect.midX, y: rect.midY)
            let middle = min(rect.width, rect.height) / 2 - centreInset
            let start = Angle.degrees(-90 - spanDegrees / 2)
            let end = Angle.degrees(-90 + spanDegrees / 2)

            var path = Path()
            path.addArc(center: centre, radius: middle + thickness / 2, startAngle: start, endAngle: end, clockwise: false)
            path.addArc(center: centre, radius: max(middle - thickness / 2, 0), startAngle: end, endAngle: start, clockwise: true)
            path.closeSubpath()
            return path
        }
    }
}

/// Part of a circle, starting at `startDegrees` (0 is three o'clock, -90 is
/// twelve) and running clockwise for `sweepDegrees`. The sweep animates.
struct StrapArc: InsettableShape {
    var startDegrees: Double
    var sweepDegrees: Double
    var insetAmount: CGFloat = 0

    var animatableData: Double {
        get { sweepDegrees }
        set { sweepDegrees = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: max(min(rect.width, rect.height) / 2 - insetAmount, 0),
            startAngle: .degrees(startDegrees),
            endAngle: .degrees(startDegrees + sweepDegrees),
            clockwise: false
        )
        return path
    }

    func inset(by amount: CGFloat) -> StrapArc {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

#Preview {
    VStack(spacing: 24) {
        WoopWordmark()
        WoopWordmark()
            .padding()
            .background(.black)
            .environment(\.colorScheme, .dark)
    }
}
