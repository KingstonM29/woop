// Draws the app icon: the strap from the wordmark, a black band closed by a
// silver clasp. Run from the repository root after changing the drawing:
//
//     swift Tools/AppIcon.swift
//
// It overwrites App/Assets.xcassets/AppIcon.appiconset/AppIcon.png.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!

func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [white, white, white, alpha])!
}

func gradient(_ stops: [(CGFloat, CGFloat)]) -> CGGradient {
    CGGradient(
        colorsSpace: space,
        colors: stops.map { gray($0.1) } as CFArray,
        locations: stops.map(\.0)
    )!
}

// CoreGraphics measures up from the bottom, so "top" is a large y.
let full = CGFloat(size)
let centre = CGPoint(x: full / 2, y: full * 0.485)
let radius = full * 0.262
let band = full * 0.152

// Background: brushed-metal light, brighter at the top.
context.drawLinearGradient(
    gradient([(0, 0.99), (1, 0.80)]),
    start: CGPoint(x: 0, y: full), end: CGPoint(x: 0, y: 0), options: []
)

// The band, with a soft shadow so it sits above the background.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -full * 0.022), blur: full * 0.05, color: gray(0, 0.38))
context.setStrokeColor(gray(0.055))
context.setLineWidth(band)
context.addArc(center: centre, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
context.strokePath()
context.restoreGState()

// A faint sheen across the top half of the band, as on woven fabric.
context.saveGState()
context.addArc(center: centre, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
context.setLineWidth(band)
context.replacePathWithStrokedPath()
context.clip()
context.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: [gray(1, 0.13), gray(1, 0)] as CFArray, locations: [0, 1])!,
    start: CGPoint(x: 0, y: centre.y + radius + band / 2),
    end: CGPoint(x: 0, y: centre.y),
    options: []
)
context.restoreGState()

// Two rows of stitching.
context.setStrokeColor(gray(0.62, 0.55))
context.setLineWidth(full * 0.007)
context.setLineCap(.round)
context.setLineDash(phase: 0, lengths: [full * 0.02, full * 0.024])
for offset in [-band * 0.3, band * 0.3] {
    context.addArc(center: centre, radius: radius + offset, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    context.strokePath()
}
context.setLineDash(phase: 0, lengths: [])

// The clasp: a short sleeve of metal wrapped around the top of the band.
let claspThickness = band * 1.12
let claspCorner = full * 0.02
let claspHalfSpan = CGFloat.pi * 21 / 180

let clasp = CGMutablePath()
clasp.addArc(
    center: centre, radius: radius + claspThickness / 2,
    startAngle: .pi / 2 + claspHalfSpan, endAngle: .pi / 2 - claspHalfSpan, clockwise: true
)
clasp.addArc(
    center: centre, radius: radius - claspThickness / 2,
    startAngle: .pi / 2 - claspHalfSpan, endAngle: .pi / 2 + claspHalfSpan, clockwise: false
)
clasp.closeSubpath()
// The same outline, thickened, gives the clasp its rounded corners.
let claspRounding = clasp.copy(
    strokingWithWidth: claspCorner * 2, lineCap: .round, lineJoin: .round, miterLimit: 10
)

// A dark edge and a shadow under it.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -full * 0.012), blur: full * 0.03, color: gray(0, 0.55))
context.setStrokeColor(gray(0.26))
context.setFillColor(gray(0.26))
context.setLineJoin(.round)
context.setLineWidth((claspCorner + full * 0.005) * 2)
context.addPath(clasp)
context.drawPath(using: .fillStroke)
context.restoreGState()

// Polished metal, lit from above.
let claspTop = centre.y + radius + claspThickness / 2 + claspCorner
for part in [clasp as CGPath, claspRounding] {
    context.saveGState()
    context.addPath(part)
    context.clip()
    context.drawLinearGradient(
        gradient([(0, 1.0), (0.5, 0.84), (1, 0.62)]),
        start: CGPoint(x: 0, y: claspTop),
        end: CGPoint(x: 0, y: claspTop - claspThickness - claspCorner * 2),
        options: [.drawsAfterEndLocation]
    )
    context.restoreGState()
}

let output = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else {
    FileHandle.standardError.write(Data("Could not write \(output.path)\n".utf8))
    exit(1)
}
print("Wrote \(output.relativePath)")
