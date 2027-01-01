// Zeichnet das App-Symbol und legt Resources/TouchDeck.icns an: swift tools/icon.swift
import AppKit

let satz = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("TouchDeck.iconset")
try? FileManager.default.createDirectory(at: satz, withIntermediateDirectories: true)

func farbe(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func rund(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius) }

func zeichnen(_ n: Int) -> Data {
    let bild = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4,
                                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bild)
    let skala = NSAffineTransform()
    skala.scale(by: CGFloat(n) / 1024)
    skala.concat()

    let grund = rund(NSRect(x: 100, y: 100, width: 824, height: 824), 185)
    NSGradient(starting: farbe(0x0E1424), ending: farbe(0x35215E))!.draw(in: grund, angle: 90)

    // Tasten: zwei Reihen oben.
    let tasten = [0x33E6FF, 0x3DDC84, 0xFFB13D, 0xB07CFF, 0xFF4D9D, 0x33E6FF]
    for (i, hex) in tasten.enumerated() {
        let r = NSRect(x: 200 + CGFloat(i % 3) * 218, y: 648 - CGFloat(i / 3) * 196, width: 188, height: 166)
        NSGradient(starting: farbe(hex).withAlphaComponent(0.75), ending: farbe(hex))!.draw(in: rund(r, 42), angle: 90)
    }
    // Darunter drei Fader.
    for (i, stand) in [0.72, 0.38, 0.56].enumerated() {
        let x = 294 + CGFloat(i) * 218
        farbe(0x000000).withAlphaComponent(0.55).setFill()
        rund(NSRect(x: x - 14, y: 190, width: 28, height: 210), 14).fill()
        farbe(0xE8ECF6).setFill()
        rund(NSRect(x: x - 62, y: 190 + 154 * stand, width: 124, height: 56), 18).fill()
    }
    NSGraphicsContext.current?.flushGraphics()
    return bild.representation(using: .png, properties: [:])!
}

for g in [16, 32, 128, 256, 512] {
    try zeichnen(g).write(to: satz.appendingPathComponent("icon_\(g)x\(g).png"))
    try zeichnen(g * 2).write(to: satz.appendingPathComponent("icon_\(g)x\(g)@2x.png"))
}
let p = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", satz.path, "-o", "Resources/TouchDeck.icns"])
p.waitUntilExit()
exit(p.terminationStatus)
