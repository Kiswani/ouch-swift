import SwiftUI
import CoreText
import ImageIO
import UniformTypeIdentifiers
import Vision
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Ouch's colours, light and dark.
struct Ink {
    let text, quiet, sheet, well, field, line, link, ring, bad: Color
    init(_ s: ColorScheme) {
        let h = { (v: UInt32) in Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) }
        if s == .dark {
            text = h(0xF5F5F9); quiet = h(0xA9A9B7); sheet = h(0x1B1B21); well = h(0x2B2B34); field = h(0x121217)
            line = .white.opacity(0.14); link = h(0xA0A9FF); ring = h(0x7C88FF); bad = h(0xFF8F85)
        } else {
            text = h(0x0E0E12); quiet = h(0x5F5F6B); sheet = .white; well = h(0xF1F1F5); field = h(0xF6F6F9)
            line = h(0x1E1E46).opacity(0.14); link = h(0x3A47E0); ring = h(0x4857FC); bad = h(0xB3261E)
        }
    }
}

/// Ouch's typefaces, registered for this app only while it runs. If that fails the system font is used.
enum Face {
    private static let ready: Void = {
        for n in ["FunnelDisplay-ExtraBold", "FunnelSans-Regular", "FunnelSans-Medium", "FunnelSans-SemiBold", "InstrumentSerif-Italic"] {
            if let u = Bundle.module.url(forResource: n, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(u as CFURL, .process, nil) }
        }
    }()
    static func display(_ s: CGFloat) -> Font { _ = ready; return .custom("FunnelDisplay-ExtraBold", fixedSize: s) }
    static func serif(_ s: CGFloat) -> Font { _ = ready; return .custom("InstrumentSerif-Italic", fixedSize: s) }
    static func regular(_ s: CGFloat, _ t: Font.TextStyle) -> Font { _ = ready; return .custom("FunnelSans-Regular", size: s, relativeTo: t) }
    static func medium(_ s: CGFloat, _ t: Font.TextStyle) -> Font { _ = ready; return .custom("FunnelSans-Medium", size: s, relativeTo: t) }
    static func semibold(_ s: CGFloat, _ t: Font.TextStyle) -> Font { _ = ready; return .custom("FunnelSans-SemiBold", size: s, relativeTo: t) }
}

enum Art: String {
    case silk = "silk.webp", philosopher = "philosopher.webp", bang = "bang.png"
    private static var kept: [String: Image] = [:]
    static func image(_ a: Art) -> Image {
        if let i = kept[a.rawValue] { return i }
        guard let u = Bundle.module.url(forResource: a.rawValue, withExtension: nil), let d = try? Data(contentsOf: u), let c = Marker.decode(d) else { return Image(systemName: "bandage") }
        let i = Image(decorative: c, scale: 1); kept[a.rawValue] = i; return i
    }
}

struct Wordmark: View {
    let size: CGFloat
    @ViewBuilder var body: some View { if Ouch.branded { mark } else { Text("Report a problem").font(Face.semibold(16, .headline)) } }
    private var mark: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.058) {
            Text("Ouch").font(Face.display(size)).kerning(-size * 0.025)
            Art.image(.bang).resizable().aspectRatio(contentMode: .fit).frame(height: size * 0.71).alignmentGuide(.firstTextBaseline) { $0[.bottom] }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Ouch")
    }
}

/// The sheet's background: a little warmth in one corner.
struct Corner: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let d = scheme == .dark
        GeometryReader { g in
            ZStack {
                Ink(scheme).sheet
                RadialGradient(colors: [Color(red: 1, green: 0.70, blue: 0.47).opacity(d ? 0.20 : 0.42), .clear], center: UnitPoint(x: 0.96, y: -0.04), startRadius: 0, endRadius: g.size.width * 0.66)
                RadialGradient(colors: [Color(red: 0.44, green: 0.48, blue: 1).opacity(d ? 0.26 : 0.22), .clear], center: UnitPoint(x: 1.08, y: 0.24), startRadius: 0, endRadius: g.size.width * 0.42)
            }
        }
    }
}

/// The painted silk behind an ending. In the dark it's the same colours on a dark sheet.
struct Silk: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, r = max(w, h)
            if scheme == .dark {
                ZStack {
                    Ink(scheme).sheet
                    glow(0xFF9A50, 0.62, UnitPoint(x: 0.98, y: 0.12), r * 0.62)
                    glow(0xF0709F, 0.50, UnitPoint(x: 0.86, y: 0.56), r * 0.52)
                    glow(0x5563FF, 0.72, UnitPoint(x: 1.02, y: 0.98), r * 0.66)
                }
            } else { Art.image(.silk).resizable().aspectRatio(contentMode: .fill).frame(width: w, height: h).clipped() }
        }
    }
    private func glow(_ v: UInt32, _ o: Double, _ at: UnitPoint, _ r: CGFloat) -> some View {
        let c = Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
        return RadialGradient(colors: [c.opacity(o), c.opacity(o * 0.35), c.opacity(0)], center: at, startRadius: 0, endRadius: r)
    }
}

struct CloseButton: View {
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Button(action: action) { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 36, height: 36).background(Circle().fill(Ink(scheme).well)) }
            .buttonStyle(.plain).accessibilityLabel("Close").keyboardShortcut(.cancelAction)
    }
}

struct BlackButton: ButtonStyle {
    let height: CGFloat; let on: Bool; var size: CGFloat = 18
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration b: Configuration) -> some View {
        let d = scheme == .dark, top = d ? Color.white : Color(red: 0.20, green: 0.20, blue: 0.235), end = d ? Color(red: 0.87, green: 0.87, blue: 0.90) : Color(red: 0.055, green: 0.055, blue: 0.07)
        b.label.font(Face.semibold(size, .body)).lineLimit(1).minimumScaleFactor(0.8).foregroundColor(d ? Color(red: 0.055, green: 0.055, blue: 0.07) : .white)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(RoundedRectangle(cornerRadius: height / 3, style: .continuous).fill(LinearGradient(colors: [top, end], startPoint: .top, endPoint: .bottom)))
            .shadow(color: .black.opacity(on ? 0.2 : 0), radius: 7, y: 5)
            .opacity(on ? 1 : 0.35).scaleEffect(b.isPressed ? 0.985 : 1).contentShape(Rectangle())
    }
}

struct WhiteButton: ButtonStyle {
    let height: CGFloat, radius: CGFloat, size: CGFloat; let wide: Bool
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration b: Configuration) -> some View {
        let d = scheme == .dark
        b.label.font(Face.semibold(size, .body)).lineLimit(1).minimumScaleFactor(0.8).foregroundColor(Ink(scheme).text)
            .padding(.horizontal, wide ? 8 : 15).frame(maxWidth: wide ? .infinity : nil).frame(height: height)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(LinearGradient(colors: d ? [Color(red: 0.22, green: 0.22, blue: 0.26), Color(red: 0.17, green: 0.17, blue: 0.21)] : [.white, Color(red: 0.955, green: 0.955, blue: 0.97)], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Ink(scheme).line.opacity(0.8), lineWidth: 0.75))
            .shadow(color: Color(red: 0.12, green: 0.12, blue: 0.31).opacity(d ? 0 : 0.08), radius: 5, y: 4)
            .scaleEffect(b.isPressed ? 0.985 : 1).contentShape(Rectangle())
    }
}

/// Circles the picked spot on the screenshot, and reads what's written there.
enum Marker {
    static let hot: [CGColor] = [CGColor(red: 1, green: 0.60, blue: 0.31, alpha: 1), CGColor(red: 0.94, green: 0.44, blue: 0.62, alpha: 1), CGColor(red: 0.33, green: 0.39, blue: 1, alpha: 1)]
    /// The size, in points, of the window the screenshot shows. Set when it's taken.
    static var points = CGSize.zero

    static func decode(_ d: Data) -> CGImage? { CGImageSourceCreateWithData(d as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) } }

    /// `frame` is in points from the window's top left. The close-up is a square around it (or the top of the screen).
    static func mark(_ jpeg: Data, frame: CGRect?) -> (full: Data, closeUp: CGImage?)? {
        guard let img = decode(jpeg), points.width > 0 else { return nil }
        let k = CGFloat(img.width) / points.width, W = CGFloat(img.width), H = CGFloat(img.height)
        guard let frame else { return (jpeg, img.cropping(to: CGRect(x: 0, y: 0, width: W, height: min(W, H)))) }
        guard let g = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        g.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
        let f = frame.insetBy(dx: -6, dy: -6).intersection(CGRect(origin: .zero, size: points).insetBy(dx: 3, dy: 3))
        guard !f.isNull else { return (jpeg, nil) }
        let r = CGRect(x: f.minX * k, y: H - f.maxY * k, width: f.width * k, height: f.height * k), round = min(16 * k, min(r.width, r.height) / 2)
        let ring = { (w: CGFloat) in g.addPath(CGPath(roundedRect: r, cornerWidth: round, cornerHeight: round, transform: nil)); g.setLineWidth(w); g.replacePathWithStrokedPath() }
        ring(6.5 * k); g.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9)); g.fillPath()
        g.saveGState(); ring(4 * k); g.clip()
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: hot as CFArray, locations: [0, 0.48, 1]) { g.drawLinearGradient(grad, start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
        g.restoreGState()
        guard let out = g.makeImage(), let full = jpegData(out) else { return nil }
        // For the close-up the line is drawn thicker, or it would vanish when a wide button is shrunk to fit.
        let side = min(max(f.width + 36, 150) * k, min(W, H)), cx = f.midX * k, cy = f.midY * k
        let crop = CGRect(x: min(max(cx - side / 2, 0), W - side), y: min(max(cy - side / 2, 0), H - side), width: side, height: side)
        let thick = max(side / 62 * 2.4, 4 * k)
        if thick > 4 * k { g.saveGState(); ring(thick); g.clip(); if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: hot as CFArray, locations: [0, 0.48, 1]) { g.drawLinearGradient(grad, start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }; g.restoreGState() }
        return (full, (g.makeImage() ?? out).cropping(to: crop))
    }

    private static func jpegData(_ i: CGImage) -> Data? {
        let d = NSMutableData()
        guard let o = CGImageDestinationCreateWithData(d, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(o, i, [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary)
        return CGImageDestinationFinalize(o) ? d as Data : nil
    }

    /// Settles what was tapped. SwiftUI draws many controls in one big view, so when the tap lands on something large, the words
    /// nearest the finger become the target. Reads only the screenshot, on the device, so blacked-out parts stay unread.
    static func settle(_ e: PickedElement, tap: CGPoint, screenshot: Data?, done: @escaping (PickedElement) -> Void) {
        let all = CGRect(origin: .zero, size: points), big = e.frame.width * e.frame.height > all.width * all.height * 0.3 || e.frame.height > 320
        let near = CGRect(x: tap.x - 66, y: tap.y - 24, width: 132, height: 48).intersection(all)
        if !big, let t = e.text, !t.isEmpty { return done(e) }
        guard let screenshot, let img = decode(screenshot), points.width > 0 else { return done(big ? PickedElement(selector: e.selector, text: nil, frame: near) : e) }
        let look = (big ? CGRect(x: tap.x - 190, y: tap.y - 60, width: 380, height: 120) : e.frame.insetBy(dx: -4, dy: -4)).intersection(all), k = CGFloat(img.width) / points.width
        guard !look.isNull, look.width > 8, look.height > 8, let part = img.cropping(to: CGRect(x: look.minX * k, y: look.minY * k, width: look.width * k, height: look.height * k)) else { return done(e) }
        DispatchQueue.global(qos: .userInitiated).async {
            let q = VNRecognizeTextRequest(); q.recognitionLevel = .accurate; q.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: part).perform([q])
            let found: [(String, CGRect)] = (q.results ?? []).compactMap { o in
                guard let t = o.topCandidates(1).first, t.confidence > 0.3 else { return nil }
                let b = o.boundingBox
                return (t.string, CGRect(x: look.minX + b.minX * look.width, y: look.minY + (1 - b.maxY) * look.height, width: b.width * look.width, height: b.height * look.height))
            }
            let gap = { (r: CGRect) -> CGFloat in hypot(max(r.minX - tap.x, 0, tap.x - r.maxX), max(r.minY - tap.y, 0, tap.y - r.maxY)) }
            let hit = found.min { gap($0.1) < gap($1.1) }
            DispatchQueue.main.async {
                if big {
                    if let hit, gap(hit.1) < 34 { done(PickedElement(selector: e.selector, text: hit.0, frame: hit.1.insetBy(dx: -12, dy: -8).intersection(all))) }
                    else { done(PickedElement(selector: e.selector, text: nil, frame: near)) }
                } else { done(PickedElement(selector: e.selector, text: hit?.0, frame: e.frame)) }
            }
        }
    }
}
