// Draws Folio's app icon and the logo for the README from one set of shapes and
// writes them next to this script:
//
//   AppIcon.svg            the icon on Apple's 1024 px canvas
//   Folio.icns             the icon in every size macOS asks for
//   folio-logo-light.svg   icon and name, for a light page
//   folio-logo-dark.svg    icon and name, for a dark page
//
// Run from the repository root:
//
//   swift Branding/make-branding.swift [folder for PNG previews]
//
// The icon is an F of lit tiles in a grid of thumbnails. The name is drawn from
// lines and rings, not set in a font, so it looks the same wherever it is shown.

import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: Shapes

/// One step of an outline, kept so that the same outline can go to SVG and to Core Graphics.
enum Step {
    case move(CGPoint)
    case line(CGPoint)
    case curve(CGPoint, CGPoint, CGPoint)
    case close
}

enum Mark {
    /// Apple's rounded square with continuous corners, the outline of a macOS app icon.
    case squircle(CGRect, radius: CGFloat, fill: String, stroke: String? = nil, strokeWidth: CGFloat = 0)
    case box(CGRect, radius: CGFloat, fill: String)
    case bar(CGPoint, CGPoint, width: CGFloat, colour: String)
    case ring(CGPoint, radius: CGFloat, width: CGFloat, colour: String)
    case dot(CGPoint, radius: CGFloat, colour: String)
}

/// The continuous-corner outline (the curve iOS and macOS use for icons), as measured by PaintCode.
func squircleSteps(_ rect: CGRect, radius r: CGFloat) -> [Step] {
    let (x0, y0, x1, y1) = (rect.minX, rect.minY, rect.maxX, rect.maxY)
    // Each corner: offsets from the corner, inward along the edge it leaves and the edge it joins.
    let corner: [(CGFloat, CGFloat)] = [
        (1.08849323, 0), (0.86840689, 0), (0.63149399, 0.07491100),
        (0.37282392, 0.16905899), (0.16905899, 0.37282392), (0.07491100, 0.63149399),
        (0, 0.86840689), (0, 1.08849323), (0, 1.52866483),
    ]
    var steps: [Step] = [.move(CGPoint(x: x0 + 1.52866483 * r, y: y0))]
    // (corner x, corner y, direction along the edge left, direction along the edge joined)
    let corners: [(CGFloat, CGFloat, (CGFloat, CGFloat), (CGFloat, CGFloat))] = [
        (x1, y0, (-1, 0), (0, 1)), (x1, y1, (0, -1), (-1, 0)),
        (x0, y1, (1, 0), (0, -1)), (x0, y0, (0, 1), (1, 0)),
    ]
    for (cx, cy, along, into) in corners {
        steps.append(.line(CGPoint(x: cx + along.0 * 1.52866483 * r, y: cy + along.1 * 1.52866483 * r)))
        for i in stride(from: 0, to: corner.count, by: 3) {
            let p = (0..<3).map { k -> CGPoint in
                let (a, b) = corner[i + k]
                return CGPoint(
                    x: cx + (along.0 * a + into.0 * b) * r,
                    y: cy + (along.1 * a + into.1 * b) * r)
            }
            steps.append(.curve(p[0], p[1], p[2]))
        }
    }
    steps.append(.close)
    return steps
}

// MARK: The design

let bodyColour = "#111827"
let dimTile = "#263041"
/// The tiles that make the F, by row and column of a grid of three columns and four rows.
let litTiles: [(row: Int, column: Int, colour: String)] = [
    (0, 0, "#F6C453"), (0, 1, "#F08A4B"), (0, 2, "#E0557A"),
    (1, 0, "#9B5DE5"),
    (2, 0, "#4D8DEB"), (2, 1, "#2EC4B6"),
    (3, 0, "#7BC67B"),
]

/// The icon inside `rect`. Small sizes leave the unlit tiles out, so the F stays readable.
func icon(in rect: CGRect, small: Bool = false, edge: String? = nil) -> [Mark] {
    let unit = rect.width / 100
    var marks: [Mark] = [
        .squircle(rect, radius: 22.5 * unit, fill: bodyColour, stroke: edge, strokeWidth: edge == nil ? 0 : 0.8 * unit)
    ]
    for row in 0..<4 {
        for column in 0..<3 {
            let colour = litTiles.first { $0.row == row && $0.column == column }?.colour
            if colour == nil && small { continue }
            let tile = CGRect(
                x: rect.minX + (23.5 + 19 * CGFloat(column)) * unit,
                y: rect.minY + (14 + 19 * CGFloat(row)) * unit,
                width: 15 * unit, height: 15 * unit)
            marks.append(.box(tile, radius: 3 * unit, fill: colour ?? dimTile))
        }
    }
    return marks
}

/// "Folio" in round-ended strokes, on a canvas 256 high: cap height 140, x-height 112,
/// baseline at 196. Returns the marks and the right edge of the last letter.
func name(colour: String, from x: CGFloat) -> (marks: [Mark], end: CGFloat) {
    let stroke: CGFloat = 28
    let half = stroke / 2
    let top: CGFloat = 56 + half, baseline: CGFloat = 196 - half
    let bowl: CGFloat = 56, bowlCentre: CGFloat = 196 - bowl
    let gap: CGFloat = 22
    var marks: [Mark] = []
    // F
    let f = x + half
    marks += [
        .bar(CGPoint(x: f, y: top), CGPoint(x: f, y: baseline), width: stroke, colour: colour),
        .bar(CGPoint(x: f, y: top), CGPoint(x: f + 80, y: top), width: stroke, colour: colour),
        .bar(CGPoint(x: f, y: 128), CGPoint(x: f + 58, y: 128), width: stroke, colour: colour),
    ]
    // o, closer to the F than the gap, since the F is open on the right
    let o1 = f + 80 + half + 14 + bowl
    marks.append(.ring(CGPoint(x: o1, y: bowlCentre), radius: bowl - half, width: stroke, colour: colour))
    // l
    let l = o1 + bowl + gap + half
    marks.append(.bar(CGPoint(x: l, y: top), CGPoint(x: l, y: baseline), width: stroke, colour: colour))
    // i
    let i = l + half + gap + half
    marks += [
        .bar(CGPoint(x: i, y: 196 - 2 * bowl + half), CGPoint(x: i, y: baseline), width: stroke, colour: colour),
        .dot(CGPoint(x: i, y: 58), radius: 15, colour: colour),
    ]
    // o
    let o2 = i + half + gap + bowl
    marks.append(.ring(CGPoint(x: o2, y: bowlCentre), radius: bowl - half, width: stroke, colour: colour))
    return (marks, o2 + bowl)
}

/// The name starts 48 px right of the icon and ends with as much room as its stroke is wide.
let nameStart: CGFloat = 256 + 48
let logoSize = CGSize(width: (name(colour: "", from: nameStart).end + 28).rounded(.up), height: 256)
func logo(text: String, edge: String?) -> [Mark] {
    icon(in: CGRect(x: 0, y: 0, width: 256, height: 256), edge: edge) + name(colour: text, from: nameStart).marks
}

let iconCanvas = CGSize(width: 1024, height: 1024)
/// Apple's grid: the icon's body is 824 px of the 1024 px canvas, centred.
let iconBody = CGRect(x: 100, y: 100, width: 824, height: 824)

// MARK: SVG

func number(_ value: CGFloat) -> String {
    var text = String(format: "%.2f", Double(value))
    while text.hasSuffix("0") { text.removeLast() }
    if text.hasSuffix(".") { text.removeLast() }
    return text
}

func svgPath(_ steps: [Step]) -> String {
    steps.map { step -> String in
        switch step {
        case .move(let p): return "M\(number(p.x)) \(number(p.y))"
        case .line(let p): return "L\(number(p.x)) \(number(p.y))"
        case .curve(let a, let b, let p):
            return "C\(number(a.x)) \(number(a.y)) \(number(b.x)) \(number(b.y)) \(number(p.x)) \(number(p.y))"
        case .close: return "Z"
        }
    }.joined()
}

func svg(_ marks: [Mark], size: CGSize, label: String) -> String {
    var lines = [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(number(size.width))\" height=\"\(number(size.height))\" viewBox=\"0 0 \(number(size.width)) \(number(size.height))\" role=\"img\" aria-label=\"\(label)\">",
        "  <title>\(label)</title>",
    ]
    for mark in marks {
        switch mark {
        case .squircle(let rect, let radius, let fill, let stroke, let width):
            let outline = stroke.map { " stroke=\"\($0)\" stroke-width=\"\(number(width))\"" } ?? ""
            lines.append("  <path d=\"\(svgPath(squircleSteps(rect, radius: radius)))\" fill=\"\(fill)\"\(outline)/>")
        case .box(let rect, let radius, let fill):
            lines.append(
                "  <rect x=\"\(number(rect.minX))\" y=\"\(number(rect.minY))\" width=\"\(number(rect.width))\" height=\"\(number(rect.height))\" rx=\"\(number(radius))\" fill=\"\(fill)\"/>"
            )
        case .bar(let a, let b, let width, let colour):
            lines.append(
                "  <line x1=\"\(number(a.x))\" y1=\"\(number(a.y))\" x2=\"\(number(b.x))\" y2=\"\(number(b.y))\" stroke=\"\(colour)\" stroke-width=\"\(number(width))\" stroke-linecap=\"round\"/>"
            )
        case .ring(let c, let radius, let width, let colour):
            lines.append(
                "  <circle cx=\"\(number(c.x))\" cy=\"\(number(c.y))\" r=\"\(number(radius))\" fill=\"none\" stroke=\"\(colour)\" stroke-width=\"\(number(width))\"/>"
            )
        case .dot(let c, let radius, let colour):
            lines.append("  <circle cx=\"\(number(c.x))\" cy=\"\(number(c.y))\" r=\"\(number(radius))\" fill=\"\(colour)\"/>")
        }
    }
    lines.append("</svg>")
    return lines.joined(separator: "\n") + "\n"
}

// MARK: PNG

func cgColour(_ hex: String) -> CGColor {
    let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
    return CGColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255, alpha: 1)
}

func cgPath(_ steps: [Step]) -> CGPath {
    let path = CGMutablePath()
    for step in steps {
        switch step {
        case .move(let p): path.move(to: p)
        case .line(let p): path.addLine(to: p)
        case .curve(let a, let b, let p): path.addCurve(to: p, control1: a, control2: b)
        case .close: path.closeSubpath()
        }
    }
    return path
}

/// Renders `marks` drawn on `canvas` into a square or oblong PNG `pixels` wide. With
/// `shadow`, the first mark casts the soft shadow of Apple's icon template.
func png(_ marks: [Mark], canvas: CGSize, pixels: Int, shadow: Bool, to url: URL) throws {
    let scale = CGFloat(pixels) / canvas.width
    let height = Int((canvas.height * scale).rounded())
    guard
        let context = CGContext(
            data: nil, width: pixels, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    context.setLineCap(.round)
    for (index, mark) in marks.enumerated() {
        context.saveGState()
        if shadow && index == 0 {
            context.setShadow(
                offset: CGSize(width: 0, height: -10 * scale), blur: 20 * scale,
                color: CGColor(gray: 0, alpha: 0.3))
        }
        switch mark {
        case .squircle(let rect, let radius, let fill, let stroke, let width):
            let path = cgPath(squircleSteps(rect, radius: radius))
            context.addPath(path)
            context.setFillColor(cgColour(fill))
            context.fillPath()
            if let stroke {
                context.addPath(path)
                context.setStrokeColor(cgColour(stroke))
                context.setLineWidth(width)
                context.strokePath()
            }
        case .box(let rect, let radius, let fill):
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.setFillColor(cgColour(fill))
            context.fillPath()
        case .bar(let a, let b, let width, let colour):
            context.move(to: a)
            context.addLine(to: b)
            context.setStrokeColor(cgColour(colour))
            context.setLineWidth(width)
            context.strokePath()
        case .ring(let c, let radius, let width, let colour):
            context.addEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius))
            context.setStrokeColor(cgColour(colour))
            context.setLineWidth(width)
            context.strokePath()
        case .dot(let c, let radius, let colour):
            context.setFillColor(cgColour(colour))
            context.fillEllipse(in: CGRect(x: c.x - radius, y: c.y - radius, width: 2 * radius, height: 2 * radius))
        }
        context.restoreGState()
    }
    guard let image = context.makeImage(),
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

// MARK: Writing

let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let previews = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0, isDirectory: true) }
let fileManager = FileManager.default

try svg(icon(in: iconBody), size: iconCanvas, label: "Folio")
    .write(to: here.appending(path: "AppIcon.svg"), atomically: true, encoding: .utf8)
try svg(logo(text: "#111827", edge: nil), size: logoSize, label: "Folio")
    .write(to: here.appending(path: "folio-logo-light.svg"), atomically: true, encoding: .utf8)
try svg(logo(text: "#F3F4F6", edge: "#30363D"), size: logoSize, label: "Folio")
    .write(to: here.appending(path: "folio-logo-dark.svg"), atomically: true, encoding: .utf8)

let iconset = (previews ?? fileManager.temporaryDirectory.appending(path: UUID().uuidString))
    .appending(path: "Folio.iconset", directoryHint: .isDirectory)
try? fileManager.removeItem(at: iconset)
try fileManager.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let pixels = points * factor
        let suffix = factor == 2 ? "@2x" : ""
        try png(
            icon(in: iconBody, small: pixels <= 32), canvas: iconCanvas, pixels: pixels, shadow: true,
            to: iconset.appending(path: "icon_\(points)x\(points)\(suffix).png"))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", "-o", here.appending(path: "Folio.icns").path, iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }

if let previews {
    try png(logo(text: "#111827", edge: nil), canvas: logoSize, pixels: Int(logoSize.width), shadow: false,
        to: previews.appending(path: "folio-logo-light.png"))
    try png(logo(text: "#F3F4F6", edge: "#30363D"), canvas: logoSize, pixels: Int(logoSize.width), shadow: false,
        to: previews.appending(path: "folio-logo-dark.png"))
    print("Previews in \(previews.path)")
} else {
    try fileManager.removeItem(at: iconset.deletingLastPathComponent())
}
print("Wrote AppIcon.svg, Folio.icns, folio-logo-light.svg and folio-logo-dark.svg to \(here.path)")
