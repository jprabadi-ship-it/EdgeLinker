import AppKit
// 離れた2枚の画面の辺を線で結んだアイコン。使い方: swift make-icon.swift <出力.iconset>
let out = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(red: 0.16, green: 0.22, blue: 0.42, alpha: 1), ending: NSColor(red: 0.07, green: 0.09, blue: 0.20, alpha: 1))!.draw(in: body, angle: -90)
    let accent = NSColor(red: 0.30, green: 0.80, blue: 1, alpha: 1)
    for (r, edgeX) in [(NSRect(x: 190, y: 540, width: 300, height: 210), 190.0), (NSRect(x: 534, y: 274, width: 300, height: 210), 834.0)] {
        NSColor(white: 1, alpha: 0.92).setFill()
        NSBezierPath(roundedRect: r, xRadius: 26, yRadius: 26).fill()
        accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: edgeX - 15, y: r.minY + 22, width: 30, height: r.height - 44), xRadius: 15, yRadius: 15).fill()
    }
    let line = NSBezierPath()
    line.move(to: NSPoint(x: 340, y: 540))
    line.curve(to: NSPoint(x: 684, y: 484), controlPoint1: NSPoint(x: 340, y: 380), controlPoint2: NSPoint(x: 684, y: 650))
    line.lineWidth = 28; line.lineCapStyle = .round
    accent.setStroke(); line.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
    try! draw(s).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s).png"))
    try! draw(s * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s)@2x.png"))
}
