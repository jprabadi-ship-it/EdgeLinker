import CoreGraphics
import Foundation

// 画面の並べ替え。macOS は隙間や重なりのある配置を受け付けず勝手に直すので、先にこちらで整える。

extension CGRect {
    func overlaps(_ o: CGRect) -> Bool {
        let i = intersection(o)
        return !i.isNull && i.width > 0.5 && i.height > 0.5
    }
    /// 辺を共有しているか（角だけの接触は含めない）
    func touches(_ o: CGRect) -> Bool {
        let w = min(maxX, o.maxX) - max(minX, o.minX), h = min(maxY, o.maxY) - max(minY, o.minY)
        return (abs(w) < 1 && h >= 1) || (abs(h) < 1 && w >= 1)
    }
}

enum Arrange {
    /// r を、others のどれかに辺で接し、どれとも重ならない、いちばん近い場所へ寄せる。
    /// 端がそろう位置は、snap の距離まで優先する。
    static func settle(_ r: CGRect, among others: [CGRect], snap: CGFloat) -> CGRect {
        var best: (rect: CGRect, score: CGFloat)?
        func consider(_ x: CGFloat, _ y: CGFloat, aligned: Bool) {
            let c = CGRect(x: x.rounded(), y: y.rounded(), width: r.width, height: r.height)
            guard !others.contains(where: { $0.overlaps(c) }) else { return }
            let score = hypot(c.minX - r.minX, c.minY - r.minY) - (aligned ? snap : 0)
            if score < (best?.score ?? .infinity) { best = (c, score) }
        }
        for o in others {
            let contactY = min(60, r.height, o.height), contactX = min(60, r.width, o.width)
            let ys = (o.minY - r.height + contactY)...(o.maxY - contactY)
            let xs = (o.minX - r.width + contactX)...(o.maxX - contactX)
            for x in [o.minX - r.width, o.maxX] {
                consider(x, min(max(r.minY, ys.lowerBound), ys.upperBound), aligned: false)
                for q in others {
                    for y in [q.minY, q.maxY - r.height, q.minY - r.height, q.maxY] where ys.contains(y) { consider(x, y, aligned: true) }
                }
            }
            for y in [o.minY - r.height, o.maxY] {
                consider(min(max(r.minX, xs.lowerBound), xs.upperBound), y, aligned: false)
                for q in others {
                    for x in [q.minX, q.maxX - r.width, q.minX - r.width, q.maxX] where xs.contains(x) { consider(x, y, aligned: true) }
                }
            }
        }
        return best?.rect ?? r
    }

    /// 1枚を動かした後の配置。離れてしまった画面は近くへ寄せ、主ディスプレイを原点に戻す。
    static func move(_ uuid: String, to origin: CGPoint, in displays: [Display], snap: CGFloat) -> [Display] {
        guard displays.count > 1, let moving = displays.first(where: { $0.uuid == uuid }),
              let main = displays.first(where: { $0.bounds.origin == .zero }) else { return displays }
        var rects = Dictionary(uniqueKeysWithValues: displays.map { ($0.uuid, $0.bounds) })
        rects[uuid] = settle(CGRect(origin: origin, size: moving.bounds.size),
                             among: displays.filter { $0.uuid != uuid }.map(\.bounds), snap: snap)

        var placed = [main.uuid], rest = Set(rects.keys).subtracting(placed)
        while !rest.isEmpty {
            let fixed = placed.map { rects[$0]! }
            if let next = rest.sorted().first(where: { id in
                fixed.contains { $0.touches(rects[id]!) } && !fixed.contains { $0.overlaps(rects[id]!) }
            }) {
                placed.append(next); rest.remove(next)
                continue
            }
            let (id, spot) = rest.sorted().map { ($0, settle(rects[$0]!, among: fixed, snap: 0)) }.min {
                hypot($0.1.minX - rects[$0.0]!.minX, $0.1.minY - rects[$0.0]!.minY)
                    < hypot($1.1.minX - rects[$1.0]!.minX, $1.1.minY - rects[$1.0]!.minY)
            }!
            rects[id] = spot; placed.append(id); rest.remove(id)
        }
        let zero = rects[main.uuid]!.origin
        return displays.map { Display(uuid: $0.uuid, name: $0.name, bounds: rects[$0.uuid]!.offsetBy(dx: -zero.x, dy: -zero.y)) }
    }

    /// 主ディスプレイを変える。macOS では、原点にある画面が主ディスプレイになる。並びは変わらない。
    static func setMain(_ uuid: String, in displays: [Display]) -> [Display] {
        guard let zero = displays.first(where: { $0.uuid == uuid })?.bounds.origin else { return displays }
        return displays.map { Display(uuid: $0.uuid, name: $0.name, bounds: $0.bounds.offsetBy(dx: -zero.x, dy: -zero.y)) }
    }

    /// 隙間も重なりもなく、全部がひと続きか
    static func isValid(_ displays: [Display]) -> Bool {
        let r = displays.map(\.bounds)
        for i in r.indices { for j in r.indices where i < j && r[i].overlaps(r[j]) { return false } }
        var seen: Set<Int> = [0], queue = [0]
        while let i = queue.popLast() { for j in r.indices where !seen.contains(j) && r[i].touches(r[j]) { seen.insert(j); queue.append(j) } }
        return seen.count == r.count
    }
}
