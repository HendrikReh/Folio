// Draws Folio's branding from one set of shapes and writes it next to this script:
//
//   AppIcon.svg                 the icon on Apple's 1024 px canvas
//   Folio.icns                  the icon in every size macOS asks for
//   folio-logo-light.svg        icon and name, for a light page
//   folio-logo-dark.svg         icon and name, for a dark page
//   folio-logo-transparent.svg  the seven tiles and the name, without a backplate
//   folio-mark.svg              just the seven tiles, on a transparent background
//   favicon.svg, favicon.ico    small browser icons
//   github-social-preview.png   1280 × 640 repository card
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

/// The F uses 15-unit tiles with 4-unit gaps, except for the pixel-aligned favicon.
struct TileGrid {
    private static let colours: [[String?]] = [
        ["#F6C453", "#F08A4B", "#E0557A"],
        ["#9B5DE5", nil, nil],
        ["#4D8DEB", "#2EC4B6", nil],
        ["#7BC67B", nil, nil],
    ]
    static let tileUnits: CGFloat = 15
    let side: CGFloat
    private let pitch: CGFloat

    init(side: CGFloat, gap: CGFloat? = nil) {
        self.side = side
        self.pitch = side + (gap ?? side * 4 / Self.tileUnits)
    }

    var size: CGSize {
        CGSize(width: side + CGFloat(Self.colours[0].count - 1) * pitch,
               height: side + CGFloat(Self.colours.count - 1) * pitch)
    }

    func forEach(at origin: CGPoint, _ visit: (CGRect, Int, String?) -> Void) {
        let first = CGRect(origin: origin, size: CGSize(width: side, height: side))
        for (row, colours) in Self.colours.enumerated() {
            for (column, colour) in colours.enumerated() {
                let tile = first.offsetBy(dx: CGFloat(column) * pitch, dy: CGFloat(row) * pitch)
                visit(tile, row, colour)
            }
        }
    }

    func marks(at origin: CGPoint, litOnly: Bool) -> [Mark] {
        var marks: [Mark] = []
        forEach(at: origin) { tile, _, colour in
            if colour != nil || !litOnly {
                marks.append(.box(tile, radius: side / 5, fill: colour ?? dimTile))
            }
        }
        return marks
    }
}

/// The icon inside `rect`. Small sizes leave the unlit tiles out, so the F stays readable.
func icon(in rect: CGRect, small: Bool = false, edge: String? = nil) -> [Mark] {
    let unit = rect.width / 100
    return [
        .squircle(rect, radius: 22.5 * unit, fill: bodyColour, stroke: edge, strokeWidth: edge == nil ? 0 : 0.8 * unit)
    ] + tiles(centredAt: CGPoint(x: rect.midX, y: rect.midY), unit: unit, litOnly: small)
}

func tiles(centredAt centre: CGPoint, unit: CGFloat, litOnly: Bool) -> [Mark] {
    let grid = TileGrid(side: TileGrid.tileUnits * unit)
    let origin = CGPoint(x: centre.x - grid.size.width / 2, y: centre.y - grid.size.height / 2)
    return grid.marks(at: origin, litOnly: litOnly)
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

func svg(_ marks: [Mark], size: CGSize, label: String, adaptiveText: Bool = false) -> String {
    let style = adaptiveText ? " class=\"folio-logo\" color=\"\(bodyColour)\"" : ""
    var lines = [
        "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(number(size.width))\" height=\"\(number(size.height))\" viewBox=\"0 0 \(number(size.width)) \(number(size.height))\" role=\"img\" aria-label=\"\(label)\"\(style)>",
        "  <title>\(label)</title>",
    ]
    if adaptiveText {
        lines.append("  <style>@media (prefers-color-scheme: dark) { .folio-logo { color: #F3F4F6 } }</style>")
    }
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

// MARK: Bitmap rendering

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

/// Use the same top-left origin and units as the SVG.
func bitmap(canvas: CGSize, pixels: Int, draw: (CGContext) -> Void) throws -> CGImage {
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
    draw(context)
    guard let image = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
    return image
}

func draw(_ marks: [Mark], in context: CGContext, shadow: Bool = false) {
    let scale = context.ctm.a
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
}

func write(_ images: [CGImage], as type: UTType, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, images.count, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    for image in images { CGImageDestinationAddImage(destination, image, nil) }
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

func png(_ marks: [Mark], canvas: CGSize, pixels: Int, shadow: Bool, to url: URL) throws {
    let image = try bitmap(canvas: canvas, pixels: pixels) { draw(marks, in: $0, shadow: shadow) }
    try write([image], as: .png, to: url)
}

// MARK: GitHub social preview

/// Clip a panorama to the lit tiles in each row. Coordinates are in 100 px thumbnails.
func landscape(_ tile: CGRect, row: Int, offset: CGFloat, colour: String, in context: CGContext) {
    context.saveGState()
    defer { context.restoreGState() }
    context.translateBy(x: tile.minX, y: tile.minY)
    let frame = CGRect(x: 0, y: 0, width: tile.width, height: tile.height)
    context.addPath(CGPath(roundedRect: frame, cornerWidth: 20, cornerHeight: 20, transform: nil))
    context.clip()
    let sky = ["#FFF1AC", "#F7AADD", "#CDF9FF", "#EBF6A2"][row]
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [cgColour(colour), cgColour(sky)] as CFArray, locations: nil)!
    context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 80), options: [.drawsAfterEndLocation])

    context.translateBy(x: -offset, y: 0)
    func polygon(_ fill: String, _ points: [(Int, Int)]) {
        context.setFillColor(cgColour(fill))
        context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        context.fillPath()
    }
    switch row {
    case 0: // Sunset
        context.setFillColor(cgColour("#FFFADE"))
        context.fillEllipse(in: CGRect(x: 162, y: 20, width: 36, height: 36))
        polygon("#F29353", [(0, 40), (29, 54), (54, 38), (67, 45), (75, 43), (108, 61),
            (146, 41), (180, 59), (215, 46), (253, 57), (288, 39), (298, 42), (334, 23),
            (354, 36), (354, 100), (0, 100)])
        polygon("#E45D45", [(0, 27), (35, 41), (51, 56), (80, 63), (103, 78), (155, 57),
            (164, 60), (192, 69), (239, 51), (286, 67), (324, 44), (354, 40), (354, 100), (0, 100)])
        polygon("#A9314C", [(0, 56), (26, 65), (45, 80), (88, 88), (127, 74), (166, 83),
            (206, 75), (269, 82), (302, 65), (326, 64), (354, 51), (354, 100), (0, 100)])
    case 1: // Twilight
        context.setFillColor(cgColour("#FFF1EA"))
        for (x, y, d) in [(16, 29, 2), (36, 17, 3), (49, 39, 2), (62, 16, 19), (88, 47, 2)] {
            context.fillEllipse(in: CGRect(x: x, y: y, width: d, height: d))
        }
        polygon("#9552C9", [(0, 56), (25, 68), (51, 49), (83, 66), (100, 61), (100, 100), (0, 100)])
        polygon("#552D97", [(0, 71), (15, 64), (58, 84), (100, 53), (100, 100), (0, 100)])
    case 2: // Snow and water
        let rock = offset == 0 ? "#3671C2" : "#128387"
        polygon(rock, [(0, 48), (22, 32), (33, 39), (54, 18), (100, 63), (131, 43),
            (155, 54), (181, 30), (211, 50), (227, 41), (227, 67), (0, 67)])
        polygon("#E7FAFF", [(29, 43), (54, 18), (77, 41), (57, 31), (53, 38), (50, 33)])
        polygon("#E7FAFF", [(163, 47), (181, 30), (196, 40), (183, 38), (179, 43), (177, 40)])
        polygon(colour, [(0, 66), (227, 66), (227, 100), (0, 100)])
        polygon(rock, [(0, 70), (32, 75), (49, 80), (0, 82)])
        polygon(rock, [(227, 68), (153, 85), (227, 89)])
        context.setFillColor(cgColour("#BAF1FB"))
        for (x, y, width) in [(56, 73, 25), (49, 79, 14), (145, 71, 27), (139, 77, 13)] {
            context.fill(CGRect(x: x, y: y, width: width, height: 2))
        }
    default: // Hills
        context.setFillColor(cgColour("#64B569"))
        context.fillEllipse(in: CGRect(x: -128, y: 50, width: 234, height: 125))
        context.setFillColor(cgColour("#258567"))
        context.fillEllipse(in: CGRect(x: 10, y: 66, width: 208, height: 116))
        for (x, y) in [(57, 48), (74, 32), (88, 49)] {
            polygon("#10534F", [(x - 9, 85), (x, y), (x + 9, 85)])
        }
        context.setFillColor(cgColour("#10534F"))
        context.fillEllipse(in: CGRect(x: 24, y: 70, width: 146, height: 98))
    }
}

func socialPreview() throws -> CGImage {
    let canvas = CGSize(width: 1280, height: 640)
    return try bitmap(canvas: canvas, pixels: Int(canvas.width)) { context in
        context.setFillColor(cgColour(bodyColour))
        context.fill(CGRect(origin: .zero, size: canvas))
        let origin = CGPoint(x: 116, y: 80)
        TileGrid(side: 100).forEach(at: origin) { tile, row, colour in
            if let colour {
                landscape(tile, row: row, offset: tile.minX - origin.x, colour: colour, in: context)
            } else {
                draw([.box(tile, radius: 20, fill: dimTile)], in: context)
            }
        }

        context.saveGState()
        context.translateBy(x: 574, y: 129)
        context.scaleBy(x: 1.25, y: 1.25)
        draw(name(colour: "#F3F4F6", from: 0).marks, in: context)
        context.restoreGState()

        let caption = NSAttributedString(string: "RAW photo manager for macOS", attributes: [
            .font: NSFont.systemFont(ofSize: 42, weight: .medium),
            .foregroundColor: NSColor(cgColor: cgColour("#C8D1E0"))!,
        ])
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = CGPoint(x: 574, y: 455)
        CTLineDraw(CTLineCreateWithAttributedString(caption), context)
    }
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

// Leave four units of clear space above and below the standalone F.
let markSize = CGSize(width: 512, height: 512)
let mark = tiles(centredAt: CGPoint(x: 256, y: 256), unit: markSize.width / 80, litOnly: true)
try svg(mark, size: markSize, label: "Folio")
    .write(to: here.appending(path: "folio-mark.svg"), atomically: true, encoding: .utf8)

let lettering = name(colour: "currentColor", from: 208)
let transparentLogo = tiles(centredAt: CGPoint(x: 96, y: 128), unit: 2.56, litOnly: true) + lettering.marks
try svg(transparentLogo, size: CGSize(width: lettering.end + 28, height: 256), label: "Folio", adaptiveText: true)
    .write(to: here.appending(path: "folio-logo-transparent.svg"), atomically: true, encoding: .utf8)

let faviconSize = CGSize(width: 32, height: 32)
// At 32 px each tile covers five whole pixels and each gap is two pixels wide.
let favicon: [Mark] = [
    .squircle(CGRect(origin: .zero, size: faviconSize), radius: 7.2, fill: bodyColour)
] + TileGrid(side: 5, gap: 2).marks(at: CGPoint(x: 7, y: 3), litOnly: true)
try svg(favicon, size: faviconSize, label: "Folio")
    .write(to: here.appending(path: "favicon.svg"), atomically: true, encoding: .utf8)
let faviconImages = try [16, 32, 48].map { pixels in
    try bitmap(canvas: faviconSize, pixels: pixels) { draw(favicon, in: $0) }
}
try write(faviconImages, as: .ico, to: here.appending(path: "favicon.ico"))
try write([socialPreview()], as: .png, to: here.appending(path: "github-social-preview.png"))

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
print("Wrote Folio branding to \(here.path)")
