import AppKit
import SwiftUI

private func rgb(_ hex: UInt32) -> Color {
    Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
}

/// 接続の色。暗い図の上で光って見え、明るい一覧の番号にも使える濃さ。
private let palette: [Color] = [0x2FA8FF, 0xFF9F2E, 0x2FCB7F, 0xFF5C9A, 0xA07BFF, 0x20C5C9, 0xFF6152, 0xD9B51C].map(rgb)
/// 図の中の画面の色。接続の色を邪魔しないよう、暗めにそろえる。
private let screens: [(Color, Color)] = [(0x34508F, 0x18234A), (0x4B3E86, 0x211B45), (0x1F6572, 0x10303D), (0x6D3F68, 0x301B37)].map { (rgb($0.0), rgb($0.1)) }

/// 設定の窓。試験（Tests/ui）でも同じものを使う。
func makeSettingsWindow(_ store: Store) -> NSWindow {
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 840),
                     styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    w.title = "EdgeLinker"
    w.titleVisibility = .hidden
    w.titlebarAppearsTransparent = true
    w.isReleasedWhenClosed = false
    w.contentView = NSHostingView(rootView: SettingsView(store: store))
    return w
}

struct SettingsView: View {
    @ObservedObject var store: Store
    @State private var message = ""
    @State private var arranging = false

    var body: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 14) {
                MapView(store: store, message: $message, arranging: $arranging).frame(minHeight: 320)
                if !arranging { linkList }   // 配置では、図を広く使う
                options
            }
            .padding([.horizontal, .bottom], 20)
        }
        .ignoresSafeArea(edges: .top)
        .frame(minWidth: 780, minHeight: 720)
        .background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text("EdgeLinker").font(.title2.weight(.semibold))
                HStack(spacing: 5) {
                    Circle().fill(running ? palette[2] : .secondary).frame(width: 7, height: 7)
                    Text(status).font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Toggle("有効", isOn: $store.enabled).toggleStyle(.switch).controlSize(.large).labelsHidden()
                .accessibilityLabel("有効")
        }
        .padding(.leading, 86).padding(.trailing, 22).padding(.vertical, 12)
    }

    private var live: Int { store.links.filter { store.layout.resolve($0.a) != nil && store.layout.resolve($0.b) != nil }.count }
    private var running: Bool { store.enabled && live > 0 }
    private var status: String {
        if !store.enabled { return "停止中" }
        return live == 0 ? "接続はまだありません" : "\(live) 本の接続が働いています"
    }

    @ViewBuilder private var linkList: some View {
        if store.links.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "cursorarrow.and.square.on.square.dashed").font(.title2)
                Text("上の図で辺を2つ選ぶと、ここに接続が並びます。")
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        } else {
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(store.links.enumerated()), id: \.element.id) { index, link in
                        LinkRow(store: store, link: link, color: palette[index % palette.count], number: index + 1)
                    }
                }
            }
            .frame(height: min(CGFloat(store.links.count) * 54 - 8, 236))   // 5本目からは頭だけ見せて、続きがあると分かるように
        }
    }

    private var options: some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                icon("hand.point.right.fill")
                VStack(alignment: .leading, spacing: 3) {
                    Text("移るまでの重さ")
                    HStack(spacing: 6) {
                        Text("軽い").font(.caption).foregroundStyle(.secondary)
                        Slider(value: $store.resistance, in: 0...300).controlSize(.small).frame(width: 130)
                            .accessibilityLabel("移るまでの重さ")
                        Text("重い").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .help("端でさらに外へ、どれだけ押したら移るか。軽くするほどすぐ移ります。")
            Spacer(minLength: 12)
            option("cursorarrow.motionlines", "ドラッグ中も移る", $store.whileDragging)
            Spacer(minLength: 12)
            option("power", "ログイン時に起動", Binding(get: { store.launchAtLogin }, set: { store.launchAtLogin = $0 }))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .modifier(Card())
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 13, weight: .semibold)).foregroundStyle(palette[0])
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 8).fill(palette[0].opacity(0.14)))
    }

    private func option(_ name: String, _ title: String, _ value: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            icon(name)
            Text(title)
            Toggle(title, isOn: value).toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
    }
}

private struct Card: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.09)))
    }
}

private struct LinkRow: View {
    @ObservedObject var store: Store
    let link: Link
    let color: Color
    let number: Int

    private var binding: Binding<Link> {
        Binding(get: { store.links.first { $0.id == link.id } ?? link },
                set: { new in if let i = store.links.firstIndex(where: { $0.id == link.id }) { store.links[i] = new } })
    }
    private var connected: Bool { store.layout.resolve(link.a) != nil && store.layout.resolve(link.b) != nil }
    private var tint: Color { connected ? color : .gray }

    var body: some View {
        HStack(spacing: 14) {
            Badge(number: number, color: tint)
            end(link.a, leaves: link.direction != .bToA)
            direction
            end(link.b, leaves: link.direction != .aToB)
            Spacer(minLength: 0)
            Toggle("位置を逆さに", isOn: binding.reversed)
                .help("辺の上端と下端（左端と右端）の対応を入れ替えます。").fixedSize()
            Button { withAnimation(.snappy) { store.links.removeAll { $0.id == link.id } } } label: {
                Image(systemName: "trash").foregroundStyle(.secondary).frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("この接続を外す").accessibilityLabel("この接続を外す")
        }
        .padding(.leading, 14).padding(.trailing, 10).frame(height: 46)
        .modifier(Card())
    }

    private func end(_ ref: EdgeRef, leaves: Bool) -> some View {
        let key = store.layout.resolve(ref)
        let note = key == nil ? "・未接続" : leaves && store.layout.freeSegments(key!).isEmpty ? "・となりと接していて出られません" : ""
        return HStack(spacing: 8) {
            EdgeGlyph(side: ref.side, color: tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(ref.name).lineLimit(1).truncationMode(.middle)
                Text("\(ref.side.label)の辺\(note)").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 150, maxWidth: 215, alignment: .leading)
    }

    private var direction: some View {
        HStack(spacing: 2) {
            choice(.bToA, "arrow.left", "右から左へだけ")
            choice(.both, "arrow.left.arrow.right", "行き来できる")
            choice(.aToB, "arrow.right", "左から右へだけ")
        }
        .padding(2)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
    }

    private func choice(_ value: Link.Direction, _ symbol: String, _ title: String) -> some View {
        let on = link.direction == value, usable = on || store.canUse(value, for: link)
        return Button { binding.wrappedValue.direction = value } label: {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                .foregroundStyle(on ? Color.white : Color.primary.opacity(usable ? 0.6 : 0.2))
                .frame(width: 32, height: 22)
                .background(Capsule().fill(on ? tint : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).disabled(!usable)
        .help(usable ? title : "\(title)（この辺からは出られないか、ほかの接続が使っています）")
        .accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// どの辺かを示す、小さな画面の印。
private struct EdgeGlyph: View {
    let side: Side
    let color: Color
    var body: some View {
        RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.28), lineWidth: 1.2)
            .frame(width: 30, height: 21)
            .overlay(alignment: side == .left ? .leading : side == .right ? .trailing : side == .top ? .top : .bottom) {
                Capsule().fill(color).frame(width: side.isVertical ? 4 : 24, height: side.isVertical ? 16 : 4)
            }
            .accessibilityHidden(true)
    }
}

private struct Badge: View {
    let number: Int
    let color: Color
    var body: some View {
        Text("\(number)").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.white)
            .shadow(color: .black.opacity(0.35), radius: 1)
            .frame(width: 22, height: 22)
            .background(Circle().fill(color.gradient))
            .overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1))
            .shadow(color: color.opacity(0.6), radius: 4)
    }
}

/// 画面の並びの図。「つなぐ」では辺を2つ選んで結び、「配置」では画面をドラッグして並べ替える。
private struct MapView: View {
    @ObservedObject var store: Store
    @Binding var message: String
    @Binding var arranging: Bool
    @State private var selected: EdgeKey?
    @State private var hovered: EdgeKey?
    @State private var dragPoint: CGPoint?
    /// まだ macOS に反映していない配置
    @State private var draft: Layout?
    @State private var moving: (uuid: String, start: CGRect, base: Layout, offset: CGSize)?

    private var layout: Layout { draft ?? store.layout }
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let bar: CGFloat = 8
    /// 光を動かすのは、この窓を操作している間だけ
    private var animating: Bool { activeState == .key && store.enabled && !arranging && !reduceMotion && !store.links.isEmpty }

    var body: some View {
        GeometryReader { geo in
            let place = placement(in: geo.size), scale = place(CGRect(x: 0, y: 0, width: 1000, height: 1)).width / 1000
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: [rgb(0x1B2238), rgb(0x0C0F1C)], startPoint: .top, endPoint: .bottom))
                Canvas { context, size in dots(&context, size) }
                ForEach(Array(layout.displays.enumerated()), id: \.element.uuid) { index, display in
                    let r = place(display.bounds).insetBy(dx: 2, dy: 2)
                    let color = screens[index % screens.count]
                    RoundedRectangle(cornerRadius: 8)
                        .fill(LinearGradient(colors: [color.0, color.1], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .fill(LinearGradient(colors: [.white.opacity(0.13), .clear], startPoint: .topLeading, endPoint: .center)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.22)))
                        // 主ディスプレイの印（システム設定と同じ、上の白い帯）
                        .overlay(alignment: .top) {
                            if arranging, display.bounds.origin == .zero {
                                Capsule().fill(.white.opacity(0.9)).frame(height: 5).padding(.horizontal, 10).padding(.top, 5)
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(.white, lineWidth: moving?.uuid == display.uuid ? 2 : 0))
                        .shadow(color: .black.opacity(0.5), radius: 10, y: 5)
                        .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                }
                Canvas { context, _ in edges(&context, place) }.opacity(arranging ? 0.3 : 1)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !animating)) { time in
                    Canvas { context, _ in lines(&context, place, time.date.timeIntervalSinceReferenceDate) }
                }
                .opacity(arranging ? 0 : 1)
                // つかんでいる画面の今の場所。落ち着く先は、図の画面そのものが示す
                if let m = moving {
                    let r = place(m.start).offsetBy(dx: m.offset.width, dy: m.offset.height)
                    RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.12))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                        .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                }
                ForEach(layout.displays, id: \.uuid) { display in
                    let r = place(display.bounds)
                    let font = min(13, max(7, min(r.width / 9, r.height / 6)))   // 小さく描く画面では文字も縮める
                    VStack(spacing: 1) {
                        Text(display.name).font(.system(size: font, weight: .semibold)).foregroundStyle(.white)
                            .lineLimit(2).minimumScaleFactor(0.6)
                        // システム設定の「ディスプレイ」に出る解像度と同じ（Retina の実画素数ではない）
                        Text(verbatim: "\(Int(display.bounds.width)) × \(Int(display.bounds.height))")
                            .font(.system(size: font * 0.82)).monospacedDigit().foregroundStyle(.white.opacity(0.75)).fixedSize()
                        if arranging, moving == nil {
                            if display.bounds.origin == .zero {
                                Text("主ディスプレイ").font(.system(size: max(9, font * 0.8), weight: .semibold))
                                    .foregroundStyle(.white).fixedSize().padding(.top, 3)
                            } else {
                                Button { makeMain(display.uuid) } label: {
                                    Text("主にする").font(.system(size: max(9, font * 0.8), weight: .semibold)).foregroundStyle(.white).fixedSize()
                                        .padding(.horizontal, 9).padding(.vertical, 3)
                                        .background(Capsule().fill(palette[0].opacity(0.75))).contentShape(Capsule())
                                }
                                .buttonStyle(.plain).padding(.top, 3)
                                .help("メニューバーと、新しく開く窓が出る画面にします。").accessibilityLabel("\(display.name) を主ディスプレイにする")
                            }
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, font * 0.7).padding(.vertical, font * 0.35)
                    .background(RoundedRectangle(cornerRadius: 9).fill(rgb(0x0E1324).opacity(0.82)))
                    .frame(width: max(1, r.width - 12)).position(x: r.midX, y: r.midY)
                }
                ForEach(badges(place), id: \.id) { b in
                    Badge(number: b.number, color: b.color).position(b.point).opacity(arranging ? 0 : 1)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if arranging { drag(value, place, scale); return }
                    let moved = hypot(value.translation.width, value.translation.height) > 6
                    if moved, let start = hit(value.startLocation, place) {
                        selected = start; dragPoint = value.location; hovered = hit(value.location, place)
                    }
                }
                .onEnded { value in
                    if arranging { moving = nil; return }
                    let end = hit(value.location, place)
                    if dragPoint != nil {
                        if let start = selected, let end, start != end { message = store.connect(start, end) }
                        selected = nil
                    } else if let end {
                        click(end)
                    } else {
                        selected = nil; message = ""
                    }
                    dragPoint = nil
                })
            .onContinuousHover { phase in
                if !arranging, case .active(let p) = phase { hovered = hit(p, place) } else { hovered = nil }
            }
            .overlay(alignment: .top) { modePicker.padding(.top, 12) }
            .overlay(alignment: .bottom) { footer.padding(.bottom, 12) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        // 外で配置が変わったら、作りかけは捨てる
        .onChange(of: store.layout) { draft = nil; moving = nil; selected = nil }
    }

    // MARK: 配置を変える

    private func drag(_ value: DragGesture.Value, _ place: (CGRect) -> CGRect, _ scale: CGFloat) {
        if moving == nil {
            guard let d = layout.displays.first(where: { place($0.bounds).contains(value.startLocation) }) else { return }
            moving = (d.uuid, d.bounds, layout, .zero)
        }
        guard var m = moving else { return }
        m.offset = value.translation
        moving = m
        let origin = CGPoint(x: m.start.minX + value.translation.width / scale, y: m.start.minY + value.translation.height / scale)
        let next = Layout(displays: Arrange.move(m.uuid, to: origin, in: m.base.displays, snap: 14 / scale))
        draft = next == store.layout ? nil : next
        message = ""
    }

    private func makeMain(_ uuid: String) {
        let next = Layout(displays: Arrange.setMain(uuid, in: layout.displays))
        draft = next == store.layout ? nil : next
        message = ""
    }

    private var modePicker: some View {
        HStack(spacing: 2) {
            mode(false, "link", "つなぐ")
            mode(true, "rectangle.3.group", "配置")
        }
        .padding(3)
        .background(Capsule().fill(rgb(0x0E1324).opacity(0.85)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.16)))
    }

    private func mode(_ value: Bool, _ symbol: String, _ title: String) -> some View {
        Button {
            arranging = value
            draft = nil; moving = nil; selected = nil; hovered = nil; message = ""
        } label: {
            Label(title, systemImage: symbol).font(.callout.weight(.medium))
                .foregroundStyle(.white.opacity(arranging == value ? 1 : 0.6))
                .frame(width: 92, height: 24)
                .background(Capsule().fill(arranging == value ? palette[0].opacity(0.75) : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(arranging == value ? .isSelected : [])
    }

    private var footer: some View {
        HStack(spacing: 8) {
            hint
            if arranging, let draft, moving == nil {
                action("やめる", false) { self.draft = nil }
                action("適用", true) { message = store.arrange(draft.displays); self.draft = nil }
            } else if arranging, store.canRestore, draft == nil {
                action("前の配置に戻す", false) { message = store.restore() }
            }
        }
    }

    private func action(_ title: String, _ main: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.callout.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 16).frame(height: 31)
                .background(Capsule().fill(main ? palette[0].opacity(0.9) : rgb(0x3A435F)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var hint: some View {
        HStack(spacing: 7) {
            Image(systemName: arranging ? "hand.draw" : selected == nil ? "point.topleft.down.to.point.bottomright.curvepath" : "scope")
            Text(!message.isEmpty ? message
                : !arranging ? "つなぎたい辺を、順に2つクリック（ドラッグでも結べます）"
                : draft == nil ? "画面をドラッグして並べ替え・「主にする」で主ディスプレイを変更" : "「適用」を押すと、Mac の配置に反映します")
        }
        .font(.callout).foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Capsule().fill(rgb(0x0E1324).opacity(0.85)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.16)))
    }

    private func click(_ edge: EdgeKey) {
        guard let first = selected else {
            selected = edge
            if let r = store.ref(edge) { message = "\(r.name) の\(r.side.label) を選びました。つなぐ先の辺をクリックしてください。" }
            return
        }
        message = first == edge ? "" : store.connect(first, edge)
        selected = nil
    }

    // MARK: 配置

    private func placement(in size: CGSize) -> (CGRect) -> CGRect {
        // ドラッグ中に図の縮尺が変わると手元がずれるので、つかんだときの並びで決める
        let all = (moving?.base ?? layout).displays.map(\.bounds).reduce(CGRect.null) { $0.union($1) }
        guard !all.isNull, all.width > 0, all.height > 0 else { return { $0 } }
        let margin: CGFloat = 20, band: CGFloat = 36   // 上下は切り替えと案内の分を空ける
        let fit = min((size.width - margin * 2) / all.width, (size.height - (margin + band) * 2) / all.height)
        let scale = max(0.001, fit * (arranging ? 0.72 : 1))   // 配置では、動かす先の余白をとる
        let dx = (size.width - all.width * scale) / 2, dy = (size.height - all.height * scale) / 2
        return { r in
            CGRect(x: dx + (r.minX - all.minX) * scale, y: dy + (r.minY - all.minY) * scale,
                   width: r.width * scale, height: r.height * scale)
        }
    }

    /// 辺の帯。segment を渡すとその範囲だけになる。
    private func strip(_ key: EdgeKey, _ place: (CGRect) -> CGRect, _ segment: ClosedRange<CGFloat>? = nil, trim: CGFloat = 0) -> CGRect {
        guard let d = layout.display(key.display) else { return .null }
        var b = d.bounds
        if let s = segment {
            if key.side.isVertical { b.origin.y = s.lowerBound; b.size.height = s.upperBound - s.lowerBound }
            else { b.origin.x = s.lowerBound; b.size.width = s.upperBound - s.lowerBound }
        }
        // ごく短い区間では余白も縮める（縮めないと、画面の外へはみ出して描かれる）
        let placed = place(b), length = key.side.isVertical ? placed.height : placed.width
        let gap = min(3, length / 4), trim = min(trim, max(0, (length - gap * 2) / 4))
        let r = placed.insetBy(dx: key.side.isVertical ? 3 : gap, dy: key.side.isVertical ? gap : 3)
        return switch key.side {
        case .left: CGRect(x: r.minX, y: r.minY + trim, width: bar, height: max(1, r.height - trim * 2))
        case .right: CGRect(x: r.maxX - bar, y: r.minY + trim, width: bar, height: max(1, r.height - trim * 2))
        case .top: CGRect(x: r.minX + trim, y: r.minY, width: max(1, r.width - trim * 2), height: bar)
        case .bottom: CGRect(x: r.minX + trim, y: r.maxY - bar, width: max(1, r.width - trim * 2), height: bar)
        }
    }

    private var allEdges: [EdgeKey] {
        layout.displays.flatMap { d in Side.allCases.map { EdgeKey(display: d.uuid, side: $0) } }
    }

    /// 押した場所にいちばん近い辺（画面の外側も少し受け付ける）
    private func hit(_ p: CGPoint, _ place: (CGRect) -> CGRect) -> EdgeKey? {
        func distance(_ r: CGRect) -> CGFloat {
            hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY))
        }
        // 接している画面どうしでは、ポインタが乗っている側の画面を優先する
        let inside = layout.displays.first { place($0.bounds).contains(p) }
        let edges = allEdges.filter { inside == nil || $0.display == inside!.uuid }
        return edges.map { ($0, distance(strip($0, place, trim: bar))) }
            .filter { $0.1 <= 12 }.min { $0.1 < $1.1 }?.0
    }

    // MARK: 描画

    private func resolved() -> [(number: Int, color: Color, link: Link, a: EdgeKey, b: EdgeKey)] {
        store.links.enumerated().compactMap { i, link in
            guard let a = layout.resolve(link.a), let b = layout.resolve(link.b) else { return nil }
            return (i + 1, store.enabled ? palette[i % palette.count] : rgb(0x7C8296), link, a, b)
        }
    }

    /// 辺の真ん中（空いている部分があれば、そのいちばん長いところ）
    private func anchor(_ key: EdgeKey, _ place: (CGRect) -> CGRect) -> CGPoint {
        let r = longestStrip(key, place)
        return CGPoint(x: r.midX, y: r.midY)
    }

    private func longestStrip(_ key: EdgeKey, _ place: (CGRect) -> CGRect) -> CGRect {
        strip(key, place, layout.freeSegments(key).max { $0.upperBound - $0.lowerBound < $1.upperBound - $1.lowerBound })
    }

    private struct End: Hashable { let link: UUID; let isA: Bool }

    /// 番号と接続線の付け根の位置。同じ辺に何本もつながるときや、隣の画面の辺と近いときに、
    /// 番号どうしが重ならないよう辺に沿ってずらす。
    private func anchors(_ place: (CGRect) -> CGRect) -> [End: CGPoint] {
        let items = resolved()
        var onEdge: [EdgeKey: [(end: End, partner: CGPoint)]] = [:]
        for item in items {
            onEdge[item.a, default: []].append((End(link: item.link.id, isA: true), anchor(item.b, place)))
            onEdge[item.b, default: []].append((End(link: item.link.id, isA: false), anchor(item.a, place)))
        }
        let labels = layout.displays.map { d -> CGRect in
            let r = place(d.bounds)
            return CGRect(x: r.midX, y: r.midY, width: 0, height: 0).insetBy(dx: -min(r.width / 2 - 6, 60) - 11, dy: -32)
        }
        var wanted: [(end: End, strip: CGRect, vertical: Bool, at: CGFloat)] = []
        for (key, ends) in onEdge {
            let r = longestStrip(key, place), vertical = key.side.isVertical
            // 相手のいる向きの順に並べると、線が交差しにくい
            let sorted = ends.sorted { l, m in
                let (x, y) = vertical ? (l.partner.y, m.partner.y) : (l.partner.x, m.partner.x)
                return x == y ? l.end.link.uuidString < m.end.link.uuidString : x < y
            }
            for (i, e) in sorted.enumerated() {
                let f = CGFloat(i + 1) / CGFloat(sorted.count + 1)
                wanted.append((e.end, r, vertical, vertical ? r.minY + r.height * f : r.minX + r.width * f))
            }
        }
        // 動かせる余地の少ない、短い辺から決める
        wanted.sort {
            let l = max($0.strip.width, $0.strip.height), m = max($1.strip.width, $1.strip.height)
            return l == m ? "\($0.end)" < "\($1.end)" : l < m
        }
        var placed: [End: CGPoint] = [:]
        for w in wanted {
            let lo = (w.vertical ? w.strip.minY : w.strip.minX) + 4, hi = (w.vertical ? w.strip.maxY : w.strip.maxX) - 4
            var best: (point: CGPoint, cost: CGFloat)?
            for c in [min(max(w.at, lo), max(lo, hi))] + Array(stride(from: lo, through: max(lo, hi), by: 3)) {
                let p = w.vertical ? CGPoint(x: w.strip.midX, y: c) : CGPoint(x: c, y: w.strip.midY)
                var cost = abs(c - w.at)
                for q in placed.values { cost += max(0, 26 - hypot(p.x - q.x, p.y - q.y)) * 1000 }
                if labels.contains(where: { $0.contains(p) }) { cost += 300 }
                if cost < (best?.cost ?? .infinity) { best = (p, cost) }
            }
            placed[w.end] = best!.point
        }
        return placed
    }

    private func badges(_ place: (CGRect) -> CGRect) -> [(id: String, number: Int, color: Color, point: CGPoint)] {
        let at = anchors(place)
        return resolved().flatMap { item in
            [true, false].map { isA in
                (item.link.id.uuidString + (isA ? "a" : "b"), item.number, item.color, at[End(link: item.link.id, isA: isA)] ?? .zero)
            }
        }
    }

    private func dots(_ context: inout GraphicsContext, _ size: CGSize) {
        var path = Path()
        for x in stride(from: 14.0, to: size.width - 8, by: 22) {
            for y in stride(from: 14.0, to: size.height - 8, by: 22) { path.addEllipse(in: CGRect(x: x, y: y, width: 1.6, height: 1.6)) }
        }
        context.fill(path, with: .color(.white.opacity(0.08)))
    }

    private func edges(_ context: inout GraphicsContext, _ place: (CGRect) -> CGRect) {
        func capsule(_ r: CGRect) -> Path { Path(roundedRect: r, cornerRadius: min(r.width, r.height) / 2) }
        for key in allEdges {
            // 薄い線は、となりの画面につながっている部分（行き先にだけ使える）
            context.fill(capsule(strip(key, place, trim: bar)), with: .color(.white.opacity(0.07)))
            for seg in layout.freeSegments(key) {
                context.fill(capsule(strip(key, place, seg, trim: bar)), with: .color(.white.opacity(0.34)))
            }
        }
        let at = anchors(place)
        var colors: [EdgeKey: [(color: Color, at: CGFloat)]] = [:]
        for item in resolved() {
            for (key, isA) in [(item.a, true), (item.b, false)] {
                let p = at[End(link: item.link.id, isA: isA)] ?? .zero
                colors[key, default: []].append((item.color, key.side.isVertical ? p.y : p.x))
            }
        }
        for (key, found) in colors {
            let list = found.sorted { $0.at < $1.at }.map(\.color)   // 番号の並びと色の並びをそろえる
            var glow = context
            glow.addFilter(.shadow(color: list[0].opacity(0.9), radius: 7))
            let free = layout.freeSegments(key)
            for r in free.isEmpty ? [strip(key, place, trim: bar)] : free.map({ strip(key, place, $0, trim: bar) }) {
                // 何本もつながる辺は、それぞれの色を並べて見せる
                let end = key.side.isVertical ? CGPoint(x: r.minX, y: r.maxY) : CGPoint(x: r.maxX, y: r.minY)
                glow.fill(capsule(r), with: .linearGradient(Gradient(colors: list), startPoint: r.origin, endPoint: end))
                context.fill(capsule(r.insetBy(dx: 2.5, dy: 2.5)), with: .color(.white.opacity(0.45)))
            }
        }
        for key in [hovered, selected].compactMap({ $0 }) {
            var glow = context
            glow.addFilter(.shadow(color: .white.opacity(0.9), radius: 8))
            let path = capsule(strip(key, place, trim: bar).insetBy(dx: -2, dy: -2))
            if key == selected { glow.fill(path, with: .color(.white)) }
            else { glow.stroke(path, with: .color(.white), lineWidth: 1.5) }
        }
    }

    private func lines(_ context: inout GraphicsContext, _ place: (CGRect) -> CGRect, _ time: TimeInterval) {
        let at = anchors(place)
        for item in resolved() {
            guard let p = at[End(link: item.link.id, isA: true)], let q = at[End(link: item.link.id, isA: false)] else { continue }
            let length = hypot(q.x - p.x, q.y - p.y), reach = max(40, length * 0.3)
            let c = inward(p, item.a.side, reach), d = inward(q, item.b.side, reach)
            var path = Path()
            path.move(to: p)
            path.addCurve(to: q, control1: c, control2: d)
            context.stroke(path, with: .color(item.color.opacity(0.22)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            context.stroke(path, with: .color(item.color.opacity(0.95)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            // 移れる向きへ流れる光
            let count = max(2, Int(length / 110))
            for i in 0..<count {
                let phase = (time * 70 / max(length, 60) + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1)
                let backward = item.link.direction == .bToA || (item.link.direction == .both && i % 2 == 1)
                let t = backward ? 1 - phase : phase, u = 1 - t
                let x = u * u * u * p.x + 3 * u * u * t * c.x + 3 * u * t * t * d.x + t * t * t * q.x
                let y = u * u * u * p.y + 3 * u * u * t * c.y + 3 * u * t * t * d.y + t * t * t * q.y
                context.fill(Path(ellipseIn: CGRect(x: x - 5, y: y - 5, width: 10, height: 10)), with: .color(item.color.opacity(0.45)))
                context.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)), with: .color(.white))
            }
        }
        if let from = selected, let p = dragPoint {
            var path = Path()
            path.move(to: anchor(from, place)); path.addLine(to: p)
            context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 6]))
        }
    }

    private func inward(_ p: CGPoint, _ side: Side, _ d: CGFloat) -> CGPoint {
        switch side {
        case .left: CGPoint(x: p.x + d, y: p.y)
        case .right: CGPoint(x: p.x - d, y: p.y)
        case .top: CGPoint(x: p.x, y: p.y + d)
        case .bottom: CGPoint(x: p.x, y: p.y - d)
        }
    }
}
