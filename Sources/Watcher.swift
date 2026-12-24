import AppKit
import os

/// マウスの動きを見て、つないだ辺を押し続けたらポインタを移す。
/// 見るだけ（イベントを止めたり書き換えたりしない）なので、このアプリが固まってもマウスは普通に動く。
final class Watcher {
    private var crosser = Crosser()
    private var monitors: [Any] = []
    private var whileDragging = true
    private var warpedAt: TimeInterval = 0
    private let log = Logger(subsystem: "com.gigowat.edgelinker", category: "cross")

    func apply(_ store: Store) {
        crosser.configure(layout: store.layout, links: store.links)
        crosser.resistance = store.resistance
        whileDragging = store.whileDragging
        let needed = store.enabled && !crosser.routes.isEmpty
        if needed, monitors.isEmpty { start() }
        if !needed { stop() }
    }

    private func start() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        // global は他のアプリの上、local は自分の設定画面の上での動き
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in self?.handle($0) }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] in self?.handle($0); return $0 }) { monitors.append(m) }
        log.notice("watching, monitors=\(self.monitors.count)")
    }

    private func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func handle(_ event: NSEvent) {
        // 移す前に溜まっていた古い動きで、もう一度移ってしまうのを防ぐ
        guard event.timestamp > warpedAt, let location = event.cgEvent?.location else { return }
        if event.type != .mouseMoved, !whileDragging { return }
        guard let hop = crosser.handle(location: location, delta: CGVector(dx: event.deltaX, dy: event.deltaY), time: event.timestamp)
        else { return }
        CGWarpMouseCursorPosition(hop.point)
        // これを呼ばないと、移した直後の約0.25秒マウスが動かなくなる
        CGAssociateMouseAndMouseCursorPosition(1)
        warpedAt = ProcessInfo.processInfo.systemUptime
        crosser.didWarp(to: hop.point)
        log.notice("\(hop.from.side.rawValue, privacy: .public) (\(Int(location.x)),\(Int(location.y))) -> \(hop.to.side.rawValue, privacy: .public) (\(Int(hop.point.x)),\(Int(hop.point.y)))")
    }
}
