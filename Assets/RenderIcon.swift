import AppKit
import SwiftUI

// Run with "swift Render.swift" on macOS. All dimensions are in a 1024-unit artboard.
// Pure vector artwork defined in code, independent of previous PNGs or system fonts.
let target = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

func num(_ x: Double) -> String {
    let r = (x * 1000).rounded() / 1000
    if r == r.rounded() { return String(Int(r)) }
    var s = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), r)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s
}

func squirclePath(x: Double, y: Double, size: Double, radius: Double) -> String {
    let rect = CGRect(x: x, y: y, width: size, height: size)
    let cgPath = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
    var parts: [String] = []
    cgPath.applyWithBlock { ptr in
        let el = ptr.pointee
        switch el.type {
        case .moveToPoint:
            let p = el.points[0]
            parts.append("M\(num(p.x)) \(num(p.y))")
        case .addLineToPoint:
            let p = el.points[0]
            parts.append("L\(num(p.x)) \(num(p.y))")
        case .addQuadCurveToPoint:
            let c = el.points[0], p = el.points[1]
            parts.append("Q\(num(c.x)) \(num(c.y)) \(num(p.x)) \(num(p.y))")
        case .addCurveToPoint:
            let c1 = el.points[0], c2 = el.points[1], p = el.points[2]
            parts.append("C\(num(c1.x)) \(num(c1.y)) \(num(c2.x)) \(num(c2.y)) \(num(p.x)) \(num(p.y))")
        case .closeSubpath:
            parts.append("Z")
        @unknown default:
            break
        }
    }
    return parts.joined(separator: " ")
}

typealias Stop = (Double, String, Double)

func artwork(pixels: Int) -> String {
    var defs = ""
    var body = ""
    func paint(_ line: String) { body += "  " + line + "\n" }

    func linear(_ id: String, x1: String = "14%", y1: String = "4%", x2: String = "86%", y2: String = "96%", _ stops: [Stop]) {
        defs += "    <linearGradient id=\"\(id)\" x1=\"\(x1)\" y1=\"\(y1)\" x2=\"\(x2)\" y2=\"\(y2)\">\n"
        for (pos, hex, alpha) in stops {
            defs += "      <stop offset=\"\(num(pos))\" stop-color=\"#\(hex)\" stop-opacity=\"\(num(alpha))\"/>\n"
        }
        defs += "    </linearGradient>\n"
    }

    func radial(_ id: String, _ x: Double, _ y: Double, _ rx: Double, _ ry: Double, angle: Double = 0, _ stops: [Stop]) {
        defs += "    <radialGradient id=\"\(id)\" gradientUnits=\"userSpaceOnUse\" cx=\"0\" cy=\"0\" r=\"1\" gradientTransform=\"translate(\(num(x)) \(num(y))) rotate(\(num(angle))) scale(\(num(rx)) \(num(ry)))\">\n"
        for (pos, hex, alpha) in stops {
            defs += "      <stop offset=\"\(num(pos))\" stop-color=\"#\(hex)\" stop-opacity=\"\(num(alpha))\"/>\n"
        }
        defs += "    </radialGradient>\n"
    }

    func disc(_ fill: String, radius: Double = 291) {
        paint("<circle cx=\"512\" cy=\"512\" r=\"\(num(radius))\" fill=\"url(#\(fill))\"/>")
    }

    // Soft macOS HIG drop shadow (explicit fill on each path avoids CoreSVG inherited fill-opacity bug)
    paint("<g id=\"drop-shadow\">")
    let steps = 20
    for i in (0..<steps).reversed() {
        let t = Double(i) / Double(steps - 1)
        let spread = 32.0 * t
        let dy = 11.0 + 7.0 * t
        let sz = 832.0 + 2.0 * spread
        let rx = 188.0 + spread * 0.92
        let alpha = 0.0155 * exp(-3.6 * t * t)
        if alpha >= 0.0005 {
            let d = squirclePath(x: 512.0 - sz / 2.0, y: 512.0 - sz / 2.0 + dy, size: sz, radius: rx)
            paint("  <path d=\"\(d)\" fill=\"#1B2433\" fill-opacity=\"\(num(alpha))\"/>")
        }
    }
    paint("</g>")

    // Outer silver tile with Apple continuous squircle silhouette & crisp white bevel rim
    let framePath = squirclePath(x: 96, y: 96, size: 832, radius: 188)
    let facePath = squirclePath(x: 105.5, y: 105.5, size: 813, radius: 179.5)

    linear("rim-grad", [(0, "FFFFFF", 1), (0.48, "FAFBFD", 1), (1, "EEF1F6", 1)])
    linear("silver-grad", [
        (0, "FEFEFF", 1),
        (0.24, "F5F7FA", 1),
        (0.55, "E7EBF1", 1),
        (0.84, "D3DAE2", 1),
        (1, "C4CDD7", 1)
    ])
    linear("rim-stroke", [(0, "D6DCE4", 0.58), (0.5, "C4CDD8", 0.62), (1, "B3BECB", 0.68)])

    paint("<path id=\"frame\" d=\"\(framePath)\" fill=\"url(#rim-grad)\" stroke=\"url(#rim-stroke)\" stroke-width=\"1.5\"/>")
    paint("<path id=\"silver-face\" d=\"\(facePath)\" fill=\"url(#silver-grad)\"/>")

    defs += "    <clipPath id=\"face-clip\"><path d=\"\(facePath)\"/></clipPath>\n"

    // Soft contact shadow & delicate colored light spill around the touch disc
    radial("contact", 512, 521, 330, 330, [
        (0, "5A4D66", 0.145),
        (0.82, "5A4D66", 0.145),
        (0.865, "725E7A", 0.095),
        (0.91, "86708A", 0.042),
        (0.96, "86708A", 0.008),
        (1, "86708A", 0)
    ])

    func cloud(_ id: String, _ hex: String, _ opacity: Double, _ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ angle: Double, outer: Bool = false) {
        let weights: [(Double, Double)] = [
            (0, 1.0), (0.15, 0.94), (0.30, 0.78), (0.45, 0.56),
            (0.60, 0.34), (0.75, 0.15), (0.88, 0.04), (1.0, 0.0)
        ]
        radial(id, x, y, rx, ry, angle: angle, weights.map { ($0.0, hex, $0.1 * opacity) })
        disc(id, radius: outer ? 385 : 291)
    }

    paint("<g id=\"disc-ambience\" clip-path=\"url(#face-clip)\">")
    disc("contact", radius: 345)
    cloud("ice-spill",   "75F0FF", 0.17, 355, 345, 225, 118, -44, outer: true)
    cloud("lilac-spill", "B49EFF", 0.16, 345, 676, 192, 100,  43, outer: true)
    cloud("rose-spill",  "FF9BC3", 0.16, 488, 724, 190,  98,   5, outer: true)
    cloud("peach-spill", "FFC39A", 0.19, 676, 668, 192, 104, -42, outer: true)
    paint("</g>")

    // Illuminated translucent acrylic touch surface (70% of tile width: r = 291)
    linear("opal-base", [(0, "FAFDFE", 1), (0.50, "F2F6FC", 1), (1, "EAEBEF", 1)])
    paint("<g id=\"touch-surface\">")
    disc("opal-base")
    cloud("cool",   "AFCBFF", 0.62, 448, 460, 326, 226, -26)
    cloud("violet", "C997FF", 0.60, 582, 438, 236, 184, -32)
    cloud("lilac",  "DCADFF", 0.58, 418, 580, 216, 158, -36)
    cloud("aqua",   "96FFF7", 0.66, 404, 392, 212, 174, -45)
    cloud("warm",   "FFEEC0", 0.62, 616, 606, 208, 154, -30)
    cloud("blush",  "FF96D0", 0.70, 526, 558, 296, 132, -37)
    cloud("coral",  "FFC399", 0.72, 594, 598, 182, 110, -35)

    radial("diffuser", 512, 512, 291, 291, [
        (0, "FFFFFF", 0.06),
        (0.48, "FFFFFF", 0.09),
        (0.72, "FFFFFF", 0.17),
        (0.90, "FFFFFF", 0.28),
        (1, "FFFFFF", 0.38)
    ])
    disc("diffuser")

    linear("disc-rim", x1: "15%", y1: "10%", x2: "85%", y2: "90%", [
        (0, "FFFFFF", 0.96),
        (0.5, "FFFFFF", 0.86),
        (1, "FFFFFF", 0.92)
    ])
    paint("<circle cx=\"512\" cy=\"512\" r=\"289.6\" fill=\"none\" stroke=\"url(#disc-rim)\" stroke-width=\"2.8\"/>")
    paint("</g>")

    // Crisp geometric vector minus and plus marks with pixel-grid snapping at small sizes
    let s = Double(pixels) / 1024.0
    let baseStroke = pixels <= 32 ? 11.5 : (pixels <= 64 ? 9.0 : 6.6)
    let thickness = max(1.0, (baseStroke * s).rounded())
    let mid = (Double(pixels) / 2.0 - thickness / 2.0).rounded() + thickness / 2.0
    let center = (Double(pixels) * 0.654 - thickness / 2.0).rounded() + thickness / 2.0
    let length = max(3.0, (70.0 * s - thickness).rounded() + thickness)
    let arm = (length - thickness) / 2.0

    let y = num(mid / s)
    let plusX = num(center / s)
    let minusX = Double(pixels) - center

    let minusInk = pixels <= 64 ? "667386" : "7D8A9E"
    let plusInk  = pixels <= 64 ? "826575" : "977D8C"

    paint("<g id=\"volume-marks\" fill=\"none\" stroke-linecap=\"round\" stroke-width=\"\(num(thickness / s))\">")
    paint("  <path id=\"minus\" stroke=\"#\(minusInk)\" d=\"M\(num((minusX - arm) / s)) \(y) H\(num((minusX + arm) / s))\"/>")
    paint("  <path id=\"plus\" stroke=\"#\(plusInk)\" d=\"M\(num((center - arm) / s)) \(y) H\(num((center + arm) / s)) M\(plusX) \(num((mid - arm) / s)) V\(num((mid + arm) / s))\"/>")
    paint("</g>")

    return """
    <svg xmlns="http://www.w3.org/2000/svg" width="\(pixels)" height="\(pixels)" viewBox="0 0 1024 1024">
      <title>HushGlow</title>
      <defs>
    \(defs)  </defs>
    \(body)</svg>
    """
}

let out = target.appendingPathComponent("PNG")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

for px in [16, 32, 48, 64, 128, 256, 512, 1024, 2048] {
    let vector = Data(artwork(pixels: px).utf8)
    if px == 1024 {
        try vector.write(to: target.appendingPathComponent("HushGlow.svg"))
    }
    guard let image = NSImage(data: vector) else {
        fatalError("Failed to render SVG at \(px)px")
    }
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let bounds = NSRect(x: 0, y: 0, width: px, height: px)
    context.cgContext.clear(bounds)
    image.draw(in: bounds)
    context.flushGraphics()
    NSGraphicsContext.current = nil
    try bitmap.representation(using: .png, properties: [:])!
        .write(to: out.appendingPathComponent("HushGlow-\(px).png"))
}
print("Generated HushGlow.svg and PNGs in \(target.path)")
