#if os(iOS)
import UIKit
import SwiftUI
import ObjectiveC

private var privateKey: UInt8 = 0
public extension UIView {
    /// Blacked out in report screenshots. Password fields are always hidden.
    var ouchPrivate: Bool {
        get { (objc_getAssociatedObject(self, &privateKey) as? Bool) ?? false }
        set { objc_setAssociatedObject(self, &privateKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
}

/// Our own window above the app: lets touches through everywhere except on the Report button and the sheet.
final class OverlayWindow: UIWindow {
    var takesAllTouches = false
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let v = super.hitTest(point, with: event)
        if takesAllTouches { return v }
        // The whole pill, plus a little around it, belongs to the button. Returning the button itself (not
        // whichever of its inner views was hit) means a tap anywhere on it opens the report, not only on the text.
        if let c = rootViewController as? OverlayController, !c.button.isHidden, c.button.alpha > 0.01 {
            let p = convert(point, to: c.view)
            if c.button.frame.insetBy(dx: -8, dy: -8).contains(p) { return c.button }
        }
        return v === rootViewController?.view ? nil : v
    }
}

final class OverlayController: UIViewController {
    let button = UIButton(type: .system)
    override func loadView() { view = UIView(); view.backgroundColor = .clear }
    override func viewDidLoad() {
        super.viewDidLoad()
        var c = UIButton.Configuration.filled()
        c.title = "Report"; c.image = UIImage(systemName: "bandage.fill")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)); c.imagePadding = 6; c.cornerStyle = .capsule
        c.baseBackgroundColor = UIColor(red: 0.055, green: 0.055, blue: 0.07, alpha: 1); c.baseForegroundColor = .white
        c.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16) // 44pt tall: Apple's minimum tap size
        button.configuration = c
        button.layer.shadowColor = UIColor.black.cgColor; button.layer.shadowOpacity = 0.25; button.layer.shadowRadius = 8; button.layer.shadowOffset = CGSize(width: 0, height: 3)
        button.addTarget(self, action: #selector(tap), for: .touchUpInside)
        button.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(drag(_:))))
        button.accessibilityLabel = "Report an issue"
        button.isHidden = !Presenter.buttonVisible
        view.addSubview(button)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if button.frame == .zero {
            button.frame.size = button.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
            button.frame.size.height = max(button.frame.height, 44)
            let g = view.safeAreaLayoutGuide.layoutFrame
            button.frame.origin = CGPoint(x: g.maxX - button.bounds.width - 16, y: g.maxY - button.bounds.height - 16)
        }
    }
    @objc private func tap() { Presenter.showReport() }
    @objc private func drag(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: view)
        button.center = CGPoint(x: button.center.x + t.x, y: button.center.y + t.y)
        g.setTranslation(.zero, in: view)
        if g.state == .ended {
            let f = view.safeAreaLayoutGuide.layoutFrame.insetBy(dx: 8, dy: 8)
            button.frame.origin.x = min(max(button.frame.minX, f.minX), f.maxX - button.bounds.width)
            button.frame.origin.y = min(max(button.frame.minY, f.minY), f.maxY - button.bounds.height)
        }
    }
    override var preferredStatusBarStyle: UIStatusBarStyle { Presenter.appWindow()?.rootViewController?.preferredStatusBarStyle ?? .default }
}

enum Presenter {
    static var overlay: OverlayWindow?
    static var buttonVisible = true
    static var model: ReportModel?
    static var installTries = 0

    static func install(showButton: Bool, shake: Bool) {
        buttonVisible = showButton
        if shake { swizzleShake() }
        attach()
    }

    private static func attach() {
        guard overlay == nil else { return }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            installTries += 1
            if installTries < 40 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { attach() } }
            return
        }
        let w = OverlayWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.backgroundColor = .clear
        w.rootViewController = OverlayController()
        w.isHidden = false
        overlay = w
    }

    static func appWindow() -> UIWindow? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.filter { !($0 is OverlayWindow) && !$0.isHidden }
        return windows.first(where: { $0.isKeyWindow }) ?? windows.first
    }

    static func currentScreen() -> String? {
        var vc = appWindow()?.rootViewController
        while true {
            if let p = vc?.presentedViewController, !(p is UIAlertController) { vc = p; continue }
            if let n = vc as? UINavigationController { vc = n.visibleViewController ?? n.topViewController; if vc is UINavigationController { continue } }
            if let t = vc as? UITabBarController, let s = t.selectedViewController { vc = s; continue }
            break
        }
        guard let v = vc else { return nil }
        if let t = title(in: v) { return t }
        let name = String(describing: type(of: v)).components(separatedBy: "<").first ?? ""
        if name.contains("Hosting") || name.hasPrefix("_") { return nil } // SwiftUI's own wrappers say nothing about the screen
        return name.replacingOccurrences(of: "ViewController", with: "").replacingOccurrences(of: "Controller", with: "")
    }
    /// The screen's name as the person sees it, or nil. Never a class name.
    static func screenTitle() -> String? {
        var vc = appWindow()?.rootViewController
        while let p = vc?.presentedViewController, !(p is UIAlertController) { vc = p }
        return vc.flatMap { title(in: $0) }
    }
    /// SwiftUI keeps its navigation bars in child controllers, so look inside, front to back.
    private static func title(in v: UIViewController, depth: Int = 0) -> String? {
        if let n = v as? UINavigationController, let top = n.topViewController { return title(in: top, depth: depth + 1) }
        if let t = v as? UITabBarController, let s = t.selectedViewController { return title(in: s, depth: depth + 1) }
        if let t = v.navigationItem.title ?? v.title, !t.trimmingCharacters(in: .whitespaces).isEmpty { return t }
        guard depth < 6 else { return nil }
        for c in v.children.reversed() where c.viewIfLoaded?.window != nil && c.view.alpha > 0.01 && !c.view.isHidden { if let t = title(in: c, depth: depth + 1) { return t } }
        return nil
    }

    static func showReport() {
        guard Ouch.started else { return }
        if overlay == nil { attach() }
        guard let overlay, let root = overlay.rootViewController, root.presentedViewController == nil else { return }
        hideBanner()
        let m = model ?? ReportModel(screenshot: Screenshot.capture())
        model = m
        let host = UIHostingController(rootView: ReportView(model: m))
        m.onClose = { close() }
        m.onPick = { pick() }
        m.onSentQuietly = { s in root.dismiss(animated: true) { finish(); banner(s.ref) } }
        m.onAnother = { root.dismiss(animated: true) { finish(); showReport() } }
        m.onStep = { [weak host] step in fit(host, step) }
        if let sheet = host.sheetPresentationController {
            sheet.prefersGrabberVisible = false
            sheet.preferredCornerRadius = 34
            sheet.prefersScrollingExpandsWhenScrolledToEdge = false
        }
        fit(host, m.step, animated: false)
        host.presentationController?.delegate = Dismissal.shared
        overlay.takesAllTouches = true
        overlay.makeKey()
        (root as? OverlayController)?.button.isHidden = true
        root.present(host, animated: true)
    }

    /// The sheet is as tall as what's in it: the form, the ending, or the full list of what's sent.
    private static func fit(_ host: UIViewController?, _ step: ReportModel.Step, animated: Bool = true) {
        guard let sheet = host?.sheetPresentationController else { return }
        let change = {
            if step == .contents { sheet.detents = [.large()] }
            else if #available(iOS 16, *) { sheet.detents = [.custom(identifier: .init(step == .sent ? "sent" : "write")) { min(step == .sent ? (Ouch.branded ? 452 : 280) : 474, $0.maximumDetentValue) }] }
            else { sheet.detents = step == .sent ? [.medium()] : [.large()] }
        }
        if step != .write { host?.view.endEditing(true) }
        if animated { sheet.animateChanges(change) } else { change() }
    }

    static func close() {
        overlay?.rootViewController?.dismiss(animated: true) { finish() }
    }

    static func finish() {
        model = nil
        overlay?.takesAllTouches = false
        (overlay?.rootViewController as? OverlayController)?.button.isHidden = !buttonVisible
        appWindow()?.makeKey()
    }

    private static var shownBanner: UIHostingController<NotedBanner>?
    /// The short ending. Touches pass through it, and it leaves by itself.
    static func banner(_ ref: String) {
        guard let root = overlay?.rootViewController else { return }
        hideBanner()
        let h = UIHostingController(rootView: NotedBanner(ref: ref)); h.view.backgroundColor = .clear; h.view.isUserInteractionEnabled = false
        let area = root.view.safeAreaLayoutGuide.layoutFrame, size = h.sizeThatFits(in: CGSize(width: min(area.width - 24, 420), height: 300))
        root.addChild(h); root.view.addSubview(h.view); h.didMove(toParent: root); shownBanner = h
        h.view.frame = CGRect(x: area.midX - min(area.width - 24, 420) / 2, y: area.minY + 4, width: min(area.width - 24, 420), height: size.height)
        let still = UIAccessibility.isReduceMotionEnabled
        h.view.alpha = 0; if !still { h.view.transform = CGAffineTransform(translationX: 0, y: -size.height - area.minY) }
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0) { h.view.alpha = 1; h.view.transform = .identity }
        UIAccessibility.post(notification: .announcement, argument: "Noted. \(ref). \(ReportModel.afterwards)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak h] in if let h, shownBanner === h { hideBanner() } }
    }
    private static func hideBanner() {
        guard let h = shownBanner else { return }; shownBanner = nil
        UIView.animate(withDuration: 0.25, animations: { h.view.alpha = 0 }) { _ in h.willMove(toParent: nil); h.view.removeFromSuperview(); h.removeFromParent() }
    }

    /// Hide the sheet, let the person tap the thing that's wrong, then bring the sheet back with it circled.
    static func pick() {
        guard let root = overlay?.rootViewController else { return }
        root.dismiss(animated: true) {
            let layer = PickView(frame: root.view.bounds, parent: root)
            layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            layer.onPick = { point in
                guard let win = appWindow(), let hit = win.hitTest(root.view.convert(point, to: win), with: nil) else { layer.remove(); showReport(); return }
                Marker.settle(Element.describe(hit, in: win), tap: root.view.convert(point, to: win), screenshot: model?.screenshot) { e in
                    model?.element = e
                    layer.highlight(win.convert(e.frame, to: root.view))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { layer.remove(); showReport() }
                }
            }
            layer.onWhole = { model?.element = nil; layer.remove(); showReport() }
            layer.onCancel = { layer.remove(); showReport() }
            root.view.addSubview(layer)
        }
    }

    /// Wraps UIWindow's motionEnded so a shake opens the report, then hands the event on unchanged.
    /// The original implementation is called with its own selector: UIResponder's default forwards
    /// `_cmd` up the responder chain, so calling it under a swizzled name (ouch_motionEnded) sends an
    /// unknown selector to UIWindowScene and crashes.
    private static var shakeInstalled = false
    private static func swizzleShake() {
        guard !shakeInstalled else { return }
        shakeInstalled = true
        let cls: AnyClass = UIWindow.self
        let sel = #selector(UIResponder.motionEnded(_:with:))
        guard let method = class_getInstanceMethod(cls, sel) else { return }
        typealias Fn = @convention(c) (AnyObject, Selector, Int, UIEvent?) -> Void
        let previous = unsafeBitCast(method_getImplementation(method), to: Fn.self)
        let block: @convention(block) (AnyObject, Int, UIEvent?) -> Void = { window, motion, event in
            if motion == UIEvent.EventSubtype.motionShake.rawValue, !(window is OverlayWindow) {
                Ouch.showReport()
            }
            previous(window, sel, motion, event)
        }
        let imp = imp_implementationWithBlock(block)
        // UIWindow usually inherits motionEnded from UIResponder: add its own. If it has one, replace it.
        if !class_addMethod(cls, sel, imp, method_getTypeEncoding(method)) {
            method_setImplementation(method, imp)
        }
    }
}

final class Dismissal: NSObject, UIAdaptivePresentationControllerDelegate {
    static let shared = Dismissal()
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { Presenter.finish() }
}


final class PickView: UIView, UIGestureRecognizerDelegate {
    var onPick: ((CGPoint) -> Void)?
    var onWhole: (() -> Void)?
    var onCancel: (() -> Void)?
    private let ring = CAGradientLayer(), shape = CAShapeLayer(), dim = CAShapeLayer()
    private var card: UIHostingController<PickCard>!
    private var edge: NSLayoutConstraint?, atTop = false

    init(frame: CGRect, parent: UIViewController) {
        super.init(frame: frame)
        dim.fillColor = UIColor(red: 0.055, green: 0.055, blue: 0.08, alpha: 0.34).cgColor; dim.fillRule = .evenOdd; dim.path = UIBezierPath(rect: bounds).cgPath
        layer.addSublayer(dim)
        ring.colors = Marker.hot; ring.locations = [0, 0.48, 1]; ring.startPoint = .zero; ring.endPoint = CGPoint(x: 1, y: 1)
        shape.fillColor = nil; shape.strokeColor = UIColor.black.cgColor; shape.lineWidth = 4; ring.mask = shape; ring.isHidden = true
        layer.addSublayer(ring)
        card = UIHostingController(rootView: content())
        card.view.backgroundColor = .clear; card.view.translatesAutoresizingMaskIntoConstraints = false
        parent.addChild(card); addSubview(card.view); card.didMove(toParent: parent)
        NSLayoutConstraint.activate([card.view.centerXAnchor.constraint(equalTo: centerXAnchor), card.view.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor), card.view.widthAnchor.constraint(equalToConstant: 452).withPriority(.defaultHigh)])
        place()
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:))); tap.delegate = self
        addGestureRecognizer(tap)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func content() -> PickCard {
        PickCard(atTop: atTop, whole: { [weak self] in self?.onWhole?() }, move: { [weak self] in self?.flip() }, cancel: { [weak self] in self?.onCancel?() })
    }
    private func place() {
        edge?.isActive = false
        edge = atTop ? card.view.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 8) : card.view.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -8)
        edge?.isActive = true
    }
    /// The thing that's wrong may be under the card, so it can go to the other end.
    private func flip() { atTop.toggle(); card.rootView = content(); place(); UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) { self.layoutIfNeeded() } }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { !card.view.frame.contains(touch.location(in: self)) }
    @objc private func tapped(_ g: UITapGestureRecognizer) { isUserInteractionEnabled = false; onPick?(g.location(in: self)) }

    func highlight(_ r: CGRect) {
        let f = r.insetBy(dx: -6, dy: -6), round = min(16, min(f.width, f.height) / 2)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let hole = UIBezierPath(rect: bounds); hole.append(UIBezierPath(roundedRect: f, cornerRadius: round)); dim.path = hole.cgPath
        ring.frame = f.insetBy(dx: -3, dy: -3); shape.path = UIBezierPath(roundedRect: ring.bounds.insetBy(dx: 3, dy: 3), cornerRadius: round).cgPath; ring.isHidden = false
        CATransaction.commit()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    func remove() { card.willMove(toParent: nil); card.removeFromParent(); removeFromSuperview() }
}
private extension NSLayoutConstraint { func withPriority(_ p: UILayoutPriority) -> NSLayoutConstraint { priority = p; return self } }

enum Element {
    static func describe(_ v: UIView, in w: UIWindow) -> PickedElement {
        var name = String(describing: type(of: v)).components(separatedBy: "<").first ?? "View"
        if let id = v.accessibilityIdentifier, !id.isEmpty { name += "#\(id)" }
        return PickedElement(selector: name, text: text(of: v, depth: 0), frame: v.convert(v.bounds, to: w))
    }
    static func text(of v: UIView, depth: Int) -> String? {
        if let l = v as? UILabel, let t = l.text, !t.isEmpty { return t }
        if let b = v as? UIButton, let t = b.currentTitle, !t.isEmpty { return t }
        if let f = v as? UITextField { return f.isSecureTextEntry ? nil : (f.text?.isEmpty == false ? f.text : f.placeholder) }
        if let a = v.accessibilityLabel, !a.isEmpty { return a }
        guard depth < 3 else { return nil }
        for s in v.subviews { if let t = text(of: s, depth: depth + 1) { return t } }
        return nil
    }
}

enum Screenshot {
    static func capture() -> Data? {
        guard let w = Presenter.appWindow(), w.bounds.width > 0 else { return nil }
        Marker.points = w.bounds.size
        let f = UIGraphicsImageRendererFormat(); f.scale = min(w.screen.scale, 2)
        let img = UIGraphicsImageRenderer(bounds: w.bounds, format: f).image { ctx in
            w.drawHierarchy(in: w.bounds, afterScreenUpdates: false)
            UIColor.black.setFill()
            for v in privateViews(in: w) { ctx.fill(v.convert(v.bounds, to: w)) }
        }
        return img.jpegData(compressionQuality: 0.7)
    }
    static func privateViews(in v: UIView) -> [UIView] {
        if v.isHidden || v.alpha < 0.01 { return [] }
        if v.ouchPrivate || (v as? UITextField)?.isSecureTextEntry == true { return [v] }
        return v.subviews.flatMap { privateViews(in: $0) }
    }
}
#endif
