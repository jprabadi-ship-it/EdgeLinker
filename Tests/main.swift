import CoreGraphics
import Foundation

// 大きさも向きも違う4枚の並びで、マウスの動きをまねて確かめる
let main_ = Display(uuid: "M", name: "主画面", bounds: CGRect(x: 0, y: 0, width: 2560, height: 1440))
let tall = Display(uuid: "T", name: "縦画面", bounds: CGRect(x: 2560, y: -982, width: 1080, height: 1920))
let tv = Display(uuid: "H", name: "テレビ", bounds: CGRect(x: 0, y: -1440, width: 2560, height: 1440))
let pad = Display(uuid: "S", name: "iPad", bounds: CGRect(x: -1600, y: 0, width: 1600, height: 1116))
let layout = Layout(displays: [main_, tall, tv, pad])
var failed = 0
func check(_ name: String, _ ok: Bool, _ info: Any = "") { print(ok ? "OK  " : "NG  ", name, ok ? "" : info); if !ok { failed += 1 } }
func edge(_ d: Display, _ s: Side) -> EdgeRef { EdgeRef(display: d.uuid, name: d.name, side: s) }
func key(_ d: Display, _ s: Side) -> EdgeKey { EdgeKey(display: d.uuid, side: s) }

/// WindowServer と同じように、画面の外へは出られないポインタ
struct Sim {
    var c = Crosser(); var p: CGPoint; var t: TimeInterval = 100; var hops: [(EdgeKey, EdgeKey)] = []
    init(_ links: [Link], at p: CGPoint, resistance: CGFloat = 40, layout l: Layout = layout) {
        c.configure(layout: l, links: links); c.resistance = resistance; self.p = p
        _ = c.handle(location: p, delta: .zero, time: t)
    }
    mutating func move(_ dx: CGFloat, _ dy: CGFloat, times: Int = 1, dt: TimeInterval = 0.008) {
        for _ in 0..<times {
            t += dt
            var q = CGPoint(x: p.x + dx, y: p.y + dy)
            if !c.layout.displays.contains(where: { $0.bounds.contains(q) }) {
                let b = c.layout.displays.first { $0.bounds.contains(p) }!.bounds
                q = CGPoint(x: min(max(q.x, b.minX), b.maxX - 1), y: min(max(q.y, b.minY), b.maxY - 1))
            }
            p = q
            if let hop = c.handle(location: p, delta: CGVector(dx: dx, dy: dy), time: t) {
                p = hop.point; c.didWarp(to: p); hops.append((hop.from, hop.to))
            }
        }
    }
}

check("主画面 左の空きは 1116〜1440", layout.freeSegments(key(main_, .left)) == [1116...1440], layout.freeSegments(key(main_, .left)))
check("主画面 右の空きは 938〜1440", layout.freeSegments(key(main_, .right)) == [938...1440])
check("縦画面 左は空きなし", layout.freeSegments(key(tall, .left)).isEmpty)
check("主画面 上は空きなし", layout.freeSegments(key(main_, .top)).isEmpty)

let far = Link(a: edge(pad, .left), b: edge(tall, .right))
var s = Sim([far], at: CGPoint(x: -1500, y: 558))
s.move(-20, 0, times: 12)
check("iPad 左 → 縦画面 右へ1回だけ移る", s.hops.count == 1 && s.hops.first?.1 == key(tall, .right), s.hops)
check("同じ高さへ抜ける", abs(s.p.y - 558) < 2, s.p)
// 左 → 左 のように向きが折り返すつなぎ方では、勢いがそのまま着いた辺を外へ押す
let uturn = Link(a: edge(tv, .left), b: edge(main_, .left))
s = Sim([uturn], at: CGPoint(x: 10, y: -720)); s.move(-20, 0, times: 40)
check("折り返しでも、勢いのまま往復しない", s.hops.count == 1 && s.hops.last?.1 == key(main_, .left), s.hops)
s.move(0, 0, times: 1, dt: 0.5); s.move(-20, 0, times: 4)
check("一息おいて押せば戻る", s.hops.count == 2 && s.hops.last?.1 == key(tv, .left), s.hops)

s = Sim([far], at: CGPoint(x: -1500, y: 558)); s.move(-100, 0); s.move(-30, 0)
check("重さに届かないうちは移らない", s.hops.isEmpty, s.hops)
s.move(-15, 0); check("重さに届いたら移る", s.hops.count == 1)
s = Sim([far], at: CGPoint(x: -1599, y: 100)); s.move(-3, 20, times: 40)
check("辺に沿って滑らせても移らない", s.hops.isEmpty, s.hops)
s = Sim([far], at: CGPoint(x: -1500, y: 558), resistance: 0); s.move(-101, 0)
check("重さ0なら触れてすぐ移る", s.hops.count == 1)

var one = far; one.direction = .aToB
s = Sim([one], at: CGPoint(x: 3600, y: 0)); s.move(20, 0, times: 30)
check("片道は逆から移らない", s.hops.isEmpty)
let partial = Link(a: edge(main_, .left), b: edge(main_, .right))
s = Sim([partial], at: CGPoint(x: 50, y: 500)); s.move(-20, 0, times: 10)
check("隣がある高さでは、ふつうに隣の画面へ行く", s.hops.isEmpty && s.p.x < 0, s.p)
s = Sim([partial], at: CGPoint(x: 50, y: 1300)); s.move(-20, 0, times: 8)
check("空いている高さでは、同じ画面の反対側へ回る", s.hops.count == 1 && s.p.x > 2300 && s.p.y > 938, s.p)
let corner = Link(a: edge(tv, .top), b: edge(main_, .bottom))
s = Sim([corner], at: CGPoint(x: 640, y: -1400)); s.move(0, -20, times: 6)
check("上 → 下、横の位置を保つ", s.hops.count == 1 && abs(s.p.x - 640) < 2 && s.p.y > 1300, s.p)
var rev = corner; rev.reversed = true
s = Sim([rev], at: CGPoint(x: 640, y: -1400)); s.move(0, -20, times: 6)
check("反転", abs(s.p.x - 1920) < 2, s.p)
s = Sim([Link(a: edge(tv, .left), b: edge(tall, .left), direction: .aToB)], at: CGPoint(x: 10, y: -720)); s.move(-60, 0, times: 1)
check("ふさがった辺も行き先にはできる", s.hops.count == 1 && s.p.x >= 2560 && s.p.x < 2570, s.p)

// 角の近くだけ空いている辺から出ても、行き先の真ん中へ飛ばない
func land(_ d: Display, _ sd: Side, _ at: CGFloat, _ d2: Display, _ s2: Side, _ r: Bool = false) -> CGPoint { layout.map(from: key(d, sd), position: at, to: key(d2, s2), reversed: r)! }
check("主画面 右下 → 縦画面の下の端", land(main_, .right, 1189, tall, .left) == CGPoint(x: 2562, y: 934), land(main_, .right, 1189, tall, .left))
check("テレビ 右上 → 縦画面の上の端", land(tv, .right, -1211, tall, .left) == CGPoint(x: 2562, y: -979), land(tv, .right, -1211, tall, .left))
check("主画面 左下 → iPad の下の端", land(main_, .left, 1278, pad, .right) == CGPoint(x: -3, y: 1112), land(main_, .left, 1278, pad, .right))
check("テレビ 左 → iPad の上の端", land(tv, .left, -720, pad, .right) == CGPoint(x: -3, y: 3), land(tv, .left, -720, pad, .right))
check("iPad 上 → 主画面 上は、左右の向きを保つ", land(pad, .top, -1200, main_, .top) == CGPoint(x: 640, y: 2), land(pad, .top, -1218, main_, .top))
check("iPad 上の右寄りは、主画面でも右寄り", land(pad, .top, -200, main_, .top) == CGPoint(x: 2240, y: 2), land(pad, .top, -200, main_, .top))
check("iPad 上の端から端まで → 主画面 上の端から端まで", land(pad, .top, -1600, main_, .top) == CGPoint(x: 3, y: 2) && land(pad, .top, -1, main_, .top) == CGPoint(x: 2556, y: 2), land(pad, .top, -1, main_, .top))
check("縦に離れた 左 → 左は、上下の向きを保つ", land(tv, .left, -200, main_, .left) == CGPoint(x: 2, y: 1240) && land(tv, .left, -100, main_, .left) == CGPoint(x: 2, y: 1340), land(tv, .left, -200, main_, .left))
check("テレビ 左 → iPad 上は、角を曲がる", land(tv, .left, -300, pad, .top) == CGPoint(x: -300, y: 2), land(tv, .left, -300, pad, .top))
let chain = [Link(a: edge(tv, .left), b: edge(pad, .right), direction: .aToB), Link(a: edge(pad, .top), b: edge(main_, .top), direction: .aToB)]
s = Sim(chain, at: CGPoint(x: 10, y: -1300)); s.move(-20, -12, times: 45)
check("角に着いた勢いで、続けて別の接続へ移らない", s.hops.count == 1, s.hops)
s.move(0, 0, times: 1, dt: 0.5); s.move(0, -20, times: 4)
check("一息おけば、その接続も使える", s.hops.count == 2, s.hops)

// 全部の辺の組み合わせで、着く場所が必ず相手の画面の中にある
var bad = 0
for d in layout.displays { for sd in Side.allCases { let from = key(d, sd)
    for seg in layout.freeSegments(from) { for d2 in layout.displays { for s2 in Side.allCases { for r in [true, false] {
        for f in stride(from: 0.0, through: 1.0, by: 0.1) {
            let q = layout.map(from: from, position: seg.lowerBound + (seg.upperBound - seg.lowerBound) * f, to: key(d2, s2), reversed: r)
            if q == nil || !d2.bounds.contains(q!) { bad += 1 }
        } } } } } } }
check("着地点は必ず行き先の画面の中", bad == 0, bad)
let changed = Layout(displays: [Display(uuid: "NEW", name: pad.name, bounds: pad.bounds), main_])
check("UUID が変わっても名前で見つける", changed.resolve(edge(pad, .left))?.display == "NEW")
check("つながっていない画面の接続は無視", changed.resolve(edge(tall, .right)) == nil)
// 配置の変更
func rect(_ ds: [Display], _ d: Display) -> CGRect { ds.first { $0.uuid == d.uuid }!.bounds }
var a = Arrange.move("S", to: CGPoint(x: -1650, y: 330), in: layout.displays, snap: 100)
check("左に少し離して置くと 主画面 に接し、下端がそろう", rect(a, pad).origin == CGPoint(x: -1600, y: 324), rect(a, pad))
a = Arrange.move("S", to: CGPoint(x: 500, y: 1500), in: layout.displays, snap: 0)
check("下へ持っていくと 主画面 の下に付く", rect(a, pad).origin == CGPoint(x: 500, y: 1440), rect(a, pad))
a = Arrange.move("M", to: CGPoint(x: 0, y: -2900), in: layout.displays, snap: 100)
check("主ディスプレイを動かしても原点は主ディスプレイ", rect(a, main_).origin == .zero && Arrange.isValid(a), a)
check("動かさない位置に落とせば元のまま", Arrange.move("T", to: tall.bounds.origin, in: layout.displays, snap: 100) == layout.displays)
a = Arrange.setMain("H", in: layout.displays)
check("主を テレビ にすると、並びはそのままで原点だけ移る", rect(a, tv).origin == .zero && rect(a, main_).origin == CGPoint(x: 0, y: 1440) && Arrange.isValid(a), a)
check("主を戻すと元どおり", Arrange.setMain("M", in: a) == layout.displays)
var broken = 0, seed: UInt64 = 7
func random(_ n: Int) -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(Int(seed >> 33) % n) }
var now = layout.displays
for _ in 0..<3000 {
    now = Arrange.move(now[Int(random(4))].uuid, to: CGPoint(x: random(9000) - 4500, y: random(7000) - 3500), in: now, snap: random(200))
    if !Arrange.isValid(now) || rect(now, main_).origin != .zero { broken += 1 }
}
check("でたらめに3000回動かしても、隙間・重なり・孤立が出ない", broken == 0, broken)

print(failed == 0 ? "すべて合格" : "\(failed) 件不合格"); exit(failed == 0 ? 0 : 1)
