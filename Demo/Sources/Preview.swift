#if DEBUG
import SwiftUI
@testable import Ouch
/// Walks the report window through one state, for screenshots: -ouchState picked|contents|pick|sent|banner
enum Preview {
    static func run() {
        guard let s = UserDefaults.standard.string(forKey: "ouchState") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            print("Cart total recalculated: 304.80"); URLSession.shared.dataTask(with: URL(string: "https://www.apple.com/robots.txt")!).resume()
            Ouch.showReport()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard let m = Presenter.model else { print("NO MODEL"); return }
                let r = Ouch.SentReport(ref: "OU-130", url: nil, title: nil)
                switch s {
                case "error": m.text = "The total is wrong."; m.error = "That didn’t go through. Check your connection."
                case "contents": m.step = .contents
                case "send": // two real reports: the first gets the full ending, the second the banner
                    m.element = PickedElement(selector: "UIButton", text: "Pay AED 304.80", frame: CGRect(x: 24, y: 407, width: 149, height: 33)); m.text = "I tapped it twice and nothing happened."; m.send()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 6) { print("FIRST", m.sent as Any, m.error as Any); m.onAnother?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { let n = Presenter.model; print("SECOND", n !== m, n?.text ?? "none"); n?.text = "The total is wrong too."; n?.send() } }
                case "pick": m.onPick?()
                case "sent": m.finish(r)
                case "banner": ReportModel.lastSent = Date(); m.finish(r)
                case "picked":
                    let tap = CGPoint(x: UserDefaults.standard.double(forKey: "tapX"), y: UserDefaults.standard.double(forKey: "tapY"))
                    #if os(iOS)
                    let w = Presenter.appWindow()!, e = Element.describe(w.hitTest(tap, with: nil)!, in: w)
                    #else
                    let w = Presenter.target!.contentView!, e = Element.describe(w.hitTest(w.superview!.convert(w.isFlipped ? tap : CGPoint(x: tap.x, y: w.bounds.height - tap.y), from: w))!, in: w)
                    #endif
                    print("HIT", e, Marker.points)
                    Marker.settle(e, tap: tap, screenshot: m.screenshot) { print("SETTLED", $0); m.element = $0; m.text = "I tapped it twice and nothing happened." }
                default: break
                }
                #if os(macOS)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                    for (i, w) in NSApp.windows.enumerated() where w.frame.width > 100 {
                        guard let v = w.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
                        v.cacheDisplay(in: v.bounds, to: rep)
                        print("WINDOW", i, type(of: w), w.frame, w.isVisible)
                        if let o = ProcessInfo.processInfo.environment["OUCH_SHOTS"] { try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(o)-\(i).png")) }
                    }
                }
                #endif
            }
        }
    }
}
#endif
