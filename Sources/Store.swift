import AppKit
import ServiceManagement
import SwiftUI

/// 設定と、今の画面の並び。変更するとすぐ保存して、動きにも反映する。
final class Store: ObservableObject {
    @Published var links: [Link] = [] { didSet { save(); onChange?() } }
    @Published var enabled = true { didSet { save(); onChange?() } }
    @Published var resistance: Double = 40 { didSet { save(); onChange?() } }
    @Published var whileDragging = true { didSet { save(); onChange?() } }
    @Published private(set) var layout = Layout(displays: [])
    var onChange: (() -> Void)?

    private struct Saved: Codable {
        var links: [Link]; var enabled: Bool; var resistance: Double; var whileDragging: Bool
        var demo: [Display]?   // 紹介用の画像を作るときの、架空の画面（--config のときだけ使う）
    }
    private var loading = true
    private var demo: [Display]?
    /// 動作確認用。--config <ファイル> で起動すると、本来の設定を読まず、書き換えもしない。
    private let testFile: String?

    init() {
        let args = CommandLine.arguments
        testFile = args.firstIndex(of: "--config").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        let data = testFile.map { FileManager.default.contents(atPath: $0) } ?? UserDefaults.standard.data(forKey: "settings")
        if let data, let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            links = saved.links; enabled = saved.enabled
            if testFile != nil { demo = saved.demo }
            resistance = saved.resistance; whileDragging = saved.whileDragging
        }
        loading = false
        reloadLayout()
    }

    private func save() {
        guard !loading, testFile == nil else { return }
        let saved = Saved(links: links, enabled: enabled, resistance: resistance, whileDragging: whileDragging)
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "settings")
    }

    func reloadLayout() {
        if let demo { layout = Layout(displays: demo); return }
        var found: [Display] = []
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                  CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay else { continue }
            let uuid = CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
            found.append(Display(uuid: uuid ?? "id-\(id)", name: screen.localizedName, bounds: CGDisplayBounds(id)))
        }
        // NSScreen の順は主ディスプレイが先頭なので、主を変えても図の色が入れ替わらないよう並べ直す
        found.sort { $0.uuid < $1.uuid }
        guard found != layout.displays else { return }
        layout = Layout(displays: found)
        onChange?()
    }

    // MARK: 配置を変える

    /// 適用する前の配置。「前の配置に戻す」で使う。
    @Published private(set) var before: Layout?

    /// macOS のディスプレイ配置に反映する。結果として画面に出す説明を返す。
    func arrange(_ target: [Display]) -> String {
        let old = layout
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return "配置を変えられませんでした。" }
        for d in target {
            guard let uuid = CFUUIDCreateFromString(nil, d.uuid as CFString) else { continue }
            let id = CGDisplayGetDisplayIDFromUUID(uuid)
            guard id != kCGNullDirectDisplay,
                  CGConfigureDisplayOrigin(config, id, Int32(d.bounds.minX), Int32(d.bounds.minY)) == .success else {
                CGCancelDisplayConfiguration(config)
                return "\(d.name) の配置を変えられませんでした。"
            }
        }
        // 試験中は、アプリを終えると元に戻る形にする
        guard CGCompleteDisplayConfiguration(config, testFile == nil ? .permanently : .forAppOnly) == .success else {
            return "配置を変えられませんでした。"
        }
        reloadLayout()
        guard layout != old else { return "配置は変わりませんでした。" }
        before = old
        return Set(layout.displays.map { "\($0.uuid)\($0.bounds)" }) == Set(target.map { "\($0.uuid)\($0.bounds)" })
            ? "配置を変えました。" : "配置を変えました（一部は macOS が調整しました）。"
    }

    /// 画面の顔ぶれと大きさが変わっていなければ、前の配置に戻せる。
    var canRestore: Bool {
        guard let before else { return false }
        func shape(_ l: Layout) -> Set<String> { Set(l.displays.map { "\($0.uuid)\($0.bounds.size)" }) }
        return shape(before) == shape(layout) && before != layout
    }

    func restore() -> String {
        guard canRestore, let before else { return "" }
        let result = arrange(before.displays)
        if layout == before { self.before = nil; return "前の配置に戻しました。" }
        return result
    }

    // MARK: つなぐ・外す

    func ref(_ key: EdgeKey) -> EdgeRef? {
        layout.display(key.display).map { EdgeRef(display: $0.uuid, name: $0.name, side: key.side) }
    }

    /// 結果として画面に出す説明を返す。
    func connect(_ from: EdgeKey, _ to: EdgeKey) -> String {
        guard from != to, let a = ref(from), let b = ref(to) else { return "" }
        let aFree = !layout.freeSegments(from).isEmpty, bFree = !layout.freeSegments(to).isEmpty
        guard aFree || bFree else {
            return "どちらの辺も、全体がとなりの画面につながっているので結べません。"
        }
        let direction: Link.Direction = aFree && bFree ? .both : (aFree ? .aToB : .bToA)
        var next = links.map { link -> Link? in
            // 1つの辺から出られる先は1つだけ。重なる向きは新しいほうに譲る
            var leavesA = link.direction != .bToA, leavesB = link.direction != .aToB
            let ka = layout.resolve(link.a), kb = layout.resolve(link.b)
            if Set([ka, kb]) == Set([from, to]) { return nil }
            if aFree, ka == from { leavesA = false }
            if bFree, ka == to { leavesA = false }
            if aFree, kb == from { leavesB = false }
            if bFree, kb == to { leavesB = false }
            guard leavesA || leavesB else { return nil }
            var kept = link
            kept.direction = leavesA && leavesB ? .both : (leavesA ? .aToB : .bToA)
            return kept
        }.compactMap { $0 }
        next.append(Link(a: a, b: b, direction: direction))
        links = next
        return direction == .both
            ? "つなぎました。どちらからでも行き来できます。"
            : "片道でつなぎました（片方の辺は全体がとなりの画面につながっているため、行き先にだけ使えます）。"
    }

    /// その向きを選べるか（出る側に空きがあり、ほかの接続と重ならないこと）。
    func canUse(_ direction: Link.Direction, for link: Link) -> Bool {
        func canLeave(_ ref: EdgeRef) -> Bool {
            guard let key = layout.resolve(ref) else { return true }
            guard !layout.freeSegments(key).isEmpty else { return false }
            return !links.contains { other in
                other.id != link.id
                    && ((other.direction != .bToA && layout.resolve(other.a) == key)
                        || (other.direction != .aToB && layout.resolve(other.b) == key))
            }
        }
        return (direction == .bToA || canLeave(link.a)) && (direction == .aToB || canLeave(link.b))
    }

    // MARK: ログイン時に起動

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { NSAlert(error: error).runModal() }
        }
    }
}
