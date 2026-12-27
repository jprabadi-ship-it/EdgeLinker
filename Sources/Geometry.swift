import CoreGraphics
import Foundation

// 画面の辺と、辺どうしのつなぎ方。AppKit に頼らないので Tests/ から単体で試せる。
// 座標はすべて CoreGraphics のグローバル座標（左上が原点、下が正）。

enum Side: String, Codable, CaseIterable {
    case left, right, top, bottom
    var label: String {
        switch self {
        case .left: "左"
        case .right: "右"
        case .top: "上"
        case .bottom: "下"
        }
    }
    var isVertical: Bool { self == .left || self == .right }
}

struct EdgeKey: Hashable {
    let display: String
    let side: Side
}

/// 保存用の辺。name は、UUID が変わったとき（Sidecar など）の探し直しと、未接続時の表示に使う。
struct EdgeRef: Codable, Equatable {
    var display: String
    var name: String
    var side: Side
}

struct Link: Codable, Identifiable, Equatable {
    enum Direction: String, Codable { case both, aToB, bToA }
    var id = UUID()
    var a: EdgeRef
    var b: EdgeRef
    var direction: Direction = .both
    var reversed = false
}

struct Display: Codable, Equatable {
    let uuid: String
    let name: String
    let bounds: CGRect
}

/// 今の画面の並び。
struct Layout: Equatable {
    var displays: [Display]

    func display(_ uuid: String) -> Display? { displays.first { $0.uuid == uuid } }

    func resolve(_ ref: EdgeRef) -> EdgeKey? {
        if display(ref.display) != nil { return EdgeKey(display: ref.display, side: ref.side) }
        let sameName = displays.filter { $0.name == ref.name }
        return sameName.count == 1 ? EdgeKey(display: sameName[0].uuid, side: ref.side) : nil
    }

    static func range(_ r: CGRect, _ side: Side) -> ClosedRange<CGFloat> {
        side.isVertical ? r.minY...r.maxY : r.minX...r.maxX
    }

    /// 辺の両端と、その場所。
    private static func ends(_ r: CGRect, _ side: Side) -> [(CGFloat, CGPoint)] {
        switch side {
        case .left: [(r.minY, CGPoint(x: r.minX, y: r.minY)), (r.maxY, CGPoint(x: r.minX, y: r.maxY))]
        case .right: [(r.minY, CGPoint(x: r.maxX, y: r.minY)), (r.maxY, CGPoint(x: r.maxX, y: r.maxY))]
        case .top: [(r.minX, CGPoint(x: r.minX, y: r.minY)), (r.maxX, CGPoint(x: r.maxX, y: r.minY))]
        case .bottom: [(r.minX, CGPoint(x: r.minX, y: r.maxY)), (r.maxX, CGPoint(x: r.maxX, y: r.maxY))]
        }
    }

    /// 辺のうち、隣の画面に接していない部分。
    func freeSegments(_ key: EdgeKey) -> [ClosedRange<CGFloat>] {
        guard let me = display(key.display) else { return [] }
        var free = [Self.range(me.bounds, key.side)]
        for other in displays where other.uuid != me.uuid {
            let touches: Bool = switch key.side {
            case .left: abs(other.bounds.maxX - me.bounds.minX) < 1
            case .right: abs(other.bounds.minX - me.bounds.maxX) < 1
            case .top: abs(other.bounds.maxY - me.bounds.minY) < 1
            case .bottom: abs(other.bounds.minY - me.bounds.maxY) < 1
            }
            guard touches else { continue }
            let cut = Self.range(other.bounds, key.side)
            free = free.flatMap { seg -> [ClosedRange<CGFloat>] in
                if cut.upperBound <= seg.lowerBound || cut.lowerBound >= seg.upperBound { return [seg] }
                var rest: [ClosedRange<CGFloat>] = []
                if cut.lowerBound > seg.lowerBound { rest.append(seg.lowerBound...cut.lowerBound) }
                if cut.upperBound < seg.upperBound { rest.append(cut.upperBound...seg.upperBound) }
                return rest
            }
        }
        return free.filter { $0.upperBound - $0.lowerBound >= 2 }
    }

    /// 実際の配置のまま通り抜けたときに出てくる位置。
    /// 向かい合う辺（左→右など）は、同じ高さ・同じ横位置へまっすぐ抜ける。
    /// 並んだ画面の同じ辺どうし（上→上など）は、向きを変えず、辺の端から端までを行き先の端から端へ対応させる。
    /// 曲がるつなぎ方（上→左など）は、近いほうの角を軸に、角からの距離を保って回り込む。
    /// どちらも、行き先の空いている部分から外れたら、いちばん近い所に寄せる。
    /// 行き先が隣の画面で全部ふさがっているときは、辺全体を使う。
    func map(from: EdgeKey, position: CGFloat, to: EdgeKey, reversed: Bool) -> CGPoint? {
        guard let source = display(from.display), let target = display(to.display) else { return nil }
        let s = Self.range(source.bounds, from.side), t = Self.range(target.bounds, to.side)
        var dest = freeSegments(to)
        if dest.isEmpty { dest = [t] }

        let parallel = from.side.isVertical == to.side.isVertical
        let overlap = min(s.upperBound, t.upperBound) - max(s.lowerBound, t.lowerBound) > 1
        var wanted = position
        if parallel {
            if from.side == to.side && !overlap { wanted = t.lowerBound + (position - s.lowerBound) / (s.upperBound - s.lowerBound) * (t.upperBound - t.lowerBound) }
        } else {
            var nearest = CGFloat.infinity
            for (sEnd, sPoint) in Self.ends(source.bounds, from.side) {
                for (tEnd, tPoint) in Self.ends(target.bounds, to.side) {
                    let gap = hypot(sPoint.x - tPoint.x, sPoint.y - tPoint.y)
                    guard gap < nearest else { continue }
                    nearest = gap
                    let distance = abs(position - sEnd)
                    wanted = tEnd == t.lowerBound ? tEnd + distance : tEnd - distance
                }
            }
        }
        if reversed { wanted = dest[0].lowerBound + dest[dest.count - 1].upperBound - wanted }

        // 角の画素ちょうどに置くと、次の動きで別の辺に触れるので少し内側へ
        let along = dest.map { seg -> CGFloat in
            let margin = min(3, (seg.upperBound - seg.lowerBound) / 4)
            return min(max(wanted, seg.lowerBound + margin), seg.upperBound - 1 - margin)
        }.min { abs($0 - wanted) < abs($1 - wanted) }!

        let b = target.bounds, inset: CGFloat = 2
        return switch to.side {
        case .left: CGPoint(x: b.minX + inset, y: along)
        case .right: CGPoint(x: b.maxX - 1 - inset, y: along)
        case .top: CGPoint(x: along, y: b.minY + inset)
        case .bottom: CGPoint(x: along, y: b.maxY - 1 - inset)
        }
    }
}

/// マウスの動きを1つずつ受け取り、移す先があれば返す。
struct Crosser {
    struct Route { let to: EdgeKey; let reversed: Bool }

    private(set) var layout = Layout(displays: [])
    private(set) var routes: [EdgeKey: Route] = [:]
    /// 端でこれだけ外へ押し続けたら移る（ポイント）
    var resistance: CGFloat = 40

    private var previous: CGPoint?
    private var pushing: (edge: EdgeKey, amount: CGFloat, time: TimeInterval)?
    /// 着いた場所のそばの辺と、最後に押された時刻。勢いのまま往復したり、角で別の接続へ続けて移ったり
    /// しないよう、離れるか押すのをやめるまで使わない。
    private var arrival: [EdgeKey: TimeInterval] = [:]

    mutating func configure(layout: Layout, links: [Link]) {
        self.layout = layout
        routes = [:]
        for link in links {
            guard let a = layout.resolve(link.a), let b = layout.resolve(link.b), a != b else { continue }
            if link.direction != .bToA { routes[a] = Route(to: b, reversed: link.reversed) }
            if link.direction != .aToB { routes[b] = Route(to: a, reversed: link.reversed) }
        }
        previous = nil; pushing = nil; arrival = [:]
    }

    mutating func handle(location p: CGPoint, delta: CGVector, time: TimeInterval) -> (point: CGPoint, from: EdgeKey, to: EdgeKey)? {
        defer { previous = p }
        guard let screen = layout.displays.first(where: { $0.bounds.contains(p) }) else { return nil }
        let b = screen.bounds
        let moved = previous.map { CGVector(dx: p.x - $0.x, dy: p.y - $0.y) } ?? delta

        arrival = arrival.filter { $0.key.display == screen.uuid && depth(p, b, $0.key.side) <= 20 && time - $0.value <= 0.3 }

        // 端に当たって動けなかった分（外向き）が一番大きい辺を選ぶ
        var best: (edge: EdgeKey, over: CGFloat)?
        for side in Side.allCases where depth(p, b, side) <= 1.5 {
            let (out, went, along): (CGFloat, CGFloat, CGFloat) = switch side {
            case .left: (-delta.dx, -moved.dx, delta.dy)
            case .right: (delta.dx, moved.dx, delta.dy)
            case .top: (-delta.dy, -moved.dy, delta.dx)
            case .bottom: (delta.dy, moved.dy, delta.dx)
            }
            let over = out - max(0, went)
            // 辺に沿って滑らせているだけのときは数えない
            guard out > 0, over > 0, out >= abs(along) * 0.5 else { continue }
            if over > (best?.over ?? 0) { best = (EdgeKey(display: screen.uuid, side: side), over) }
        }
        guard let best else {
            if let q = pushing, depth(p, b, q.edge.side) > 1.5 || q.edge.display != screen.uuid { pushing = nil }
            return nil
        }
        if arrival[best.edge] != nil { arrival[best.edge] = time; return nil }
        guard let route = routes[best.edge] else { pushing = nil; return nil }
        let position = best.edge.side.isVertical ? p.y : p.x
        guard layout.freeSegments(best.edge).contains(where: { $0.contains(position) }) else { pushing = nil; return nil }

        var amount = best.over
        if let q = pushing, q.edge == best.edge, time - q.time < 0.5 { amount += q.amount }
        pushing = (best.edge, amount, time)
        guard amount >= resistance,
              let point = layout.map(from: best.edge, position: position, to: route.to, reversed: route.reversed) else { return nil }
        pushing = nil
        let landed = layout.display(route.to.display)!.bounds
        arrival = [route.to: time]
        for side in Side.allCases where depth(point, landed, side) <= 20 { arrival[EdgeKey(display: route.to.display, side: side)] = time }
        return (point, best.edge, route.to)
    }

    mutating func didWarp(to p: CGPoint) { previous = p }

    /// 辺からの距離。右と下は、いちばん端の画素が max - 1 になる。
    private func depth(_ p: CGPoint, _ b: CGRect, _ side: Side) -> CGFloat {
        switch side {
        case .left: p.x - b.minX
        case .right: b.maxX - 1 - p.x
        case .top: p.y - b.minY
        case .bottom: b.maxY - 1 - p.y
        }
    }
}
