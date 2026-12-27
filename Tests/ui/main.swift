import AppKit
import SwiftUI

// 本物の設定画面と Watcher を、アプリの中だけで起こしたマウス操作で動かす（許可は要らない）。
//   ui --config <json> shot <png>                画面を PNG に描く
//   ui --config <json> click <png> x,y x,y …     その位置を順にクリックして、できた接続を出す
//                                                x,y>x,y はドラッグ
//   ui --config <json> cross                     接続した辺を押して、実際のポインタが移るかを見る（最後に元の位置へ戻す）
//                                                --at 0.1 で辺のどこを押すかを変える（向きの確認。既定は真ん中）
let args = CommandLine.arguments
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let store = Store()
if let icon = NSImage(contentsOfFile: "Resources/AppIcon.icns") { app.applicationIconImage = icon }
let window = makeSettingsWindow(store)
window.appearance = NSAppearance(named: args.contains("--dark") ? .darkAqua : .aqua)
let view = window.contentView!

func spin(_ s: Double) {
    let end = Date().addingTimeInterval(s)
    while Date() < end {
        if let e = app.nextEvent(matching: .any, until: Date().addingTimeInterval(0.005), inMode: .default, dequeue: true) { app.sendEvent(e) }
    }
}
func shot(_ path: String) {
    spin(0.4)
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
func mouse(_ type: NSEvent.EventType, _ v: [Double]) {
    app.postEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: v[0], y: view.bounds.height - v[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
    spin(0.1)
}
func point(_ s: Substring) -> [Double] { s.split(separator: ",").map { Double($0)! } }
app.finishLaunching()
if let i = args.firstIndex(of: "shot") { shot(args[i + 1]) }
if let i = args.firstIndex(of: "click") {
    window.center(); app.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil); spin(0.8)
    for a in args[(i + 2)...] where a.contains(",") {
        let ends = a.split(separator: ">").map(point), p = ends[0], q = ends.last!
        mouse(.leftMouseDown, p)
        if ends.count > 1 { for k in 1...8 { let f = Double(k) / 8; mouse(.leftMouseDragged, [p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f]) } }
        mouse(.leftMouseUp, q)
    }
    shot(args[i + 1])
    for d in store.layout.displays { print("  ", d.name, Int(d.bounds.minX), Int(d.bounds.minY)) }
    print("有効:", store.enabled, "接続:", store.links.count)
    for l in store.links { print("\(l.a.name) \(l.a.side.label) [\(l.direction.rawValue)] \(l.b.name) \(l.b.side.label)") }
}
if args.contains("cross") {
    let watcher = Watcher(); watcher.apply(store)
    func now() -> CGPoint { CGEvent(source: nil)!.location }
    let home = now(); var bad = 0
    let at = args.firstIndex(of: "--at").map { CGFloat(Double(args[$0 + 1])!) } ?? 0.5
    for link in store.links {
        for (from, to, ok) in [(link.a, link.b, link.direction != .bToA), (link.b, link.a, link.direction != .aToB)] {
            guard ok, let f = store.layout.resolve(from), let t = store.layout.resolve(to),
                  let seg = store.layout.freeSegments(f).first, let target = store.layout.display(t.display) else { continue }
            let b = store.layout.display(f.display)!.bounds, m = seg.lowerBound + (seg.upperBound - seg.lowerBound) * at
            let (p, d): (CGPoint, CGVector) = switch f.side {
            case .left: (CGPoint(x: b.minX, y: m), CGVector(dx: -15, dy: 0))
            case .right: (CGPoint(x: b.maxX - 1, y: m), CGVector(dx: 15, dy: 0))
            case .top: (CGPoint(x: m, y: b.minY), CGVector(dx: 0, dy: -15))
            case .bottom: (CGPoint(x: m, y: b.maxY - 1), CGVector(dx: 0, dy: 15))
            }
            CGWarpMouseCursorPosition(p); CGAssociateMouseAndMouseCursorPosition(1); spin(0.4)
            var pushes = 0
            while pushes < 8, !target.bounds.contains(now()) || f.display == t.display {
                let e = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)!
                e.setIntegerValueField(.mouseEventDeltaX, value: Int64(d.dx)); e.setIntegerValueField(.mouseEventDeltaY, value: Int64(d.dy))
                e.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
                app.postEvent(NSEvent(cgEvent: e)!, atStart: false); spin(0.02); pushes += 1
            }
            spin(0.05); let q = now(), good = target.bounds.contains(q); if !good { bad += 1 }
            print(good ? "OK  " : "NG  ", from.name, from.side.label, "→", to.name, to.side.label, "押した回数", pushes, "着地", Int(q.x), Int(q.y))
        }
    }
    CGWarpMouseCursorPosition(home); CGAssociateMouseAndMouseCursorPosition(1)
    print(bad == 0 ? "すべて合格" : "\(bad) 件不合格"); exit(bad == 0 ? 0 : 1)
}
