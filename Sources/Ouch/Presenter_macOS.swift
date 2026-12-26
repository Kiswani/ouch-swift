#if os(macOS)
import AppKit
import SwiftUI
import ObjectiveC

private var privateKey: UInt8 = 0
public extension NSView {
    /// Blacked out in report screenshots. Secure text fields are always hidden.
    var ouchPrivate: Bool {
        get { (objc_getAssociatedObject(self, &privateKey) as? Bool) ?? false }
        set { objc_setAssociatedObject(self, &privateKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
}

/// Panels Ouch owns, so they're never mistaken for the app's own window.
final class OuchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

enum Presenter {
    static var model: ReportModel?
    static var sheet: OuchPanel?
    static var button: OuchPanel?
    static var target: NSWindow?
    static var monitor: Any?

    static func install(showButton: Bool, shake: Bool) {
        if shake {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if mods == [.shift, .option], e.charactersIgnoringModifiers?.lowercased() == "r" || e.keyCode == 15 { showReport(); return nil }
                return e
            }
        }
        if showButton { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showFloatingButton() } }
    }

    static func appWindow() -> NSWindow? {
        let ok: (NSWindow) -> Bool = { !($0 is OuchPanel) && $0.isVisible && $0.contentView != nil }
        if let k = NSApplication.shared.keyWindow, ok(k) { return k }
        if let m = NSApplication.shared.mainWindow, ok(m) { return m }
        return NSApplication.shared.orderedWindows.first(where: ok)
    }

    static func currentScreen() -> String? {
        guard let t = appWindow()?.title, !t.isEmpty else { return nil }
        return t
    }

    static func screenTitle() -> String? { currentScreen() }

    private static func showFloatingButton() {
        guard button == nil else { return }
        let p = OuchPanel(contentRect: NSRect(x: 0, y: 0, width: 104, height: 34), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isFloatingPanel = true; p.level = .floating; p.backgroundColor = .clear; p.isOpaque = false; p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.isMovableByWindowBackground = true
        p.contentView = NSHostingView(rootView: FloatingButton())
        if let s = NSScreen.main?.visibleFrame { p.setFrameOrigin(NSPoint(x: s.maxX - 124, y: s.minY + 20)) }
        p.orderFrontRegardless()
        button = p
    }

    static func showReport() {
        guard Ouch.started else { return }
        if let s = sheet { s.makeKeyAndOrderFront(nil); return }
        target = appWindow()
        let m = model ?? ReportModel(screenshot: Screenshot.capture(target))
        model = m
        m.onClose = { close() }
        m.onPick = { pick() }
        m.onSentQuietly = { s in close(); banner(s.ref) }
        m.onAnother = { close(); showReport() }
        m.onStep = { step in fit(step) }
        let p = OuchPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 452), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        p.titleVisibility = .hidden; p.titlebarAppearsTransparent = true; p.level = .floating; p.isReleasedWhenClosed = false; p.isMovableByWindowBackground = true
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { p.standardWindowButton(b)?.isHidden = true }
        let v = NSHostingView(rootView: ReportView(model: m).ignoresSafeArea()); p.contentView = v
        p.setContentSize(NSSize(width: 420, height: 452))
        if let t = target { let f = t.frame; p.setFrameOrigin(NSPoint(x: f.midX - 210, y: f.midY - 226)) } else { p.center() }
        p.delegate = Closer.shared
        sheet = p
        NSApplication.shared.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
    }

    private static func fit(_ step: ReportModel.Step) {
        guard let s = sheet else { return }
        let h: CGFloat = step == .contents ? 600 : 452, f = s.frame
        s.setFrame(NSRect(x: f.minX, y: f.maxY - h, width: f.width, height: h), display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    static func close() { sheet?.close(); sheet = nil; model = nil; target?.makeKeyAndOrderFront(nil) }

    private static var shownBanner: OuchPanel?
    /// The short ending. It leaves by itself.
    static func banner(_ ref: String) {
        shownBanner?.orderOut(nil)
        let v = NSHostingView(rootView: NotedBanner(ref: ref).frame(width: 400).fixedSize(horizontal: false, vertical: true).padding(30)), size = v.fittingSize
        let p = OuchPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .floating; p.backgroundColor = .clear; p.isOpaque = false; p.hasShadow = false; p.ignoresMouseEvents = true; p.contentView = v
        let f = (target ?? appWindow())?.frame ?? NSScreen.main?.visibleFrame ?? .zero
        p.setFrameOrigin(NSPoint(x: f.maxX - size.width + 6, y: f.maxY - size.height - 16)); p.alphaValue = 0; p.orderFrontRegardless(); shownBanner = p
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; p.animator().alphaValue = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; p.animator().alphaValue = 0 }) { p.orderOut(nil); if shownBanner === p { shownBanner = nil } } }
    }

    static func pick() {
        guard let t = target ?? appWindow(), let content = t.contentView else { return }
        sheet?.orderOut(nil)
        let o = OuchPanel(contentRect: t.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        o.level = .floating; o.backgroundColor = NSColor.black.withAlphaComponent(0.26); o.isOpaque = false; o.ignoresMouseEvents = false
        let v = PickNSView(frame: NSRect(origin: .zero, size: t.frame.size))
        let back = { o.orderOut(nil); sheet?.makeKeyAndOrderFront(nil) }
        v.onPick = { pointInOverlay in
            let p = content.superview?.convert(pointInOverlay, from: nil) ?? content.convert(pointInOverlay, from: nil)
            guard let hit = content.hitTest(p) else { return back() }
            var tap = content.convert(pointInOverlay, from: nil); if !content.isFlipped { tap.y = content.bounds.height - tap.y }
            Marker.settle(Element.describe(hit, in: content), tap: tap, screenshot: model?.screenshot) { model?.element = $0; back() }
        }
        v.onWhole = { model?.element = nil; back() }
        v.onCancel = back
        o.contentView = v
        o.makeKeyAndOrderFront(nil)
    }
}

final class Closer: NSObject, NSWindowDelegate {
    static let shared = Closer()
    func windowWillClose(_ notification: Notification) {
        if (notification.object as? OuchPanel) === Presenter.sheet { Presenter.sheet = nil; Presenter.model = nil }
    }
}

struct FloatingButton: View {
    var body: some View {
        Button(action: { Ouch.showReport() }) {
            Label("Report", systemImage: "bandage.fill").font(Face.semibold(13, .callout)).foregroundColor(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(Capsule().fill(Color(red: 0.055, green: 0.055, blue: 0.07)))
        }
        .buttonStyle(.plain).help("Report a problem (⇧⌥R)")
    }
}

private struct PickBar: View {
    let whole: () -> Void, cancel: () -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let c = Ink(scheme)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) { Text(Ouch.branded ? "Click what hurts." : "Click what’s wrong.").font(Face.display(19)).kerning(-0.4); Text("We’ll circle it for whoever fixes it.").font(Face.regular(13, .footnote)).foregroundColor(c.quiet) }
            Button("It’s the whole window", action: whole).buttonStyle(WhiteButton(height: 34, radius: 12, size: 13.5, wide: false))
            CloseButton(action: cancel)
        }
        .foregroundColor(c.text).padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 12)
        .background(Corner().clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))).shadow(color: .black.opacity(0.3), radius: 18, y: 8).fixedSize().padding(30)
    }
}

final class PickNSView: NSView {
    var onPick: ((NSPoint) -> Void)?
    var onWhole: (() -> Void)?
    var onCancel: (() -> Void)?
    override var acceptsFirstResponder: Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        let bar = NSHostingView(rootView: PickBar(whole: { [weak self] in self?.onWhole?() }, cancel: { [weak self] in self?.onCancel?() }))
        let s = bar.fittingSize
        bar.frame = NSRect(x: (frame.width - s.width) / 2, y: 0, width: s.width, height: s.height); bar.autoresizingMask = [.minXMargin, .maxXMargin, .maxYMargin]
        addSubview(bar)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func mouseDown(with event: NSEvent) { onPick?(event.locationInWindow) }
    override func keyDown(with event: NSEvent) { if event.keyCode == 53 { onCancel?() } else { super.keyDown(with: event) } }
    override func viewDidMoveToWindow() { window?.makeFirstResponder(self) }
}

enum Element {
    static func describe(_ v: NSView, in content: NSView) -> PickedElement {
        var name = String(describing: type(of: v)).components(separatedBy: "<").first ?? "View"
        let id = v.identifier?.rawValue ?? ""
        if !id.isEmpty && !id.hasPrefix("_NS") { name += "#\(id)" }
        var f = v.convert(v.bounds, to: content); if !content.isFlipped { f.origin.y = content.bounds.height - f.maxY }
        return PickedElement(selector: name, text: text(of: v, depth: 0), frame: f)
    }
    static func text(of v: NSView, depth: Int) -> String? {
        if v is NSSecureTextField { return nil }
        if let f = v as? NSTextField, !f.stringValue.isEmpty { return f.stringValue }
        if let b = v as? NSButton, !b.title.isEmpty { return b.title }
        if let a = v.accessibilityLabel(), !a.isEmpty { return a }
        guard depth < 3 else { return nil }
        for s in v.subviews { if let t = text(of: s, depth: depth + 1) { return t } }
        return nil
    }
}

enum Screenshot {
    static func capture() -> Data? { capture(Presenter.appWindow()) }
    static func capture(_ window: NSWindow?) -> Data? {
        guard let view = window?.contentView, view.bounds.width > 0, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        Marker.points = view.bounds.size
        let img = NSImage(size: view.bounds.size)
        img.addRepresentation(rep)
        let masked = NSImage(size: view.bounds.size)
        masked.lockFocus()
        img.draw(in: NSRect(origin: .zero, size: view.bounds.size))
        NSColor.black.setFill()
        for p in privateViews(in: view) {
            var r = p.convert(p.bounds, to: view)
            if view.isFlipped { r.origin.y = view.bounds.height - r.maxY }
            r.fill()
        }
        masked.unlockFocus()
        guard let tiff = masked.tiffRepresentation, let bmp = NSBitmapImageRep(data: tiff) else { return nil }
        return bmp.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
    static func privateViews(in v: NSView) -> [NSView] {
        if v.isHidden || v.alphaValue < 0.01 { return [] }
        if v.ouchPrivate || v is NSSecureTextField { return [v] }
        return v.subviews.flatMap { privateViews(in: $0) }
    }
}
#endif
