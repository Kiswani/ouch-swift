import SwiftUI

/// One report being written, shared by iOS and macOS.
final class ReportModel: ObservableObject {
    enum Step { case write, contents, sent }
    @Published var text = ""
    @Published var element: PickedElement? { didSet { remark() } }
    @Published var sending = false
    @Published var error: String?
    @Published var sent: Ouch.SentReport?
    @Published var step = Step.write { didSet { onStep?(step) } }
    /// The screenshot with the picked spot circled, and a close-up of it for the sheet.
    @Published private(set) var marked: Data?
    @Published private(set) var closeUp: CGImage?
    let screenshot: Data?
    var onPick: (() -> Void)?
    var onClose: (() -> Void)?
    var onStep: ((Step) -> Void)?
    /// Called instead of the full ending when another report went out a few minutes ago.
    var onSentQuietly: ((Ouch.SentReport) -> Void)?
    var onAnother: (() -> Void)?

    static var lastSent: Date?
    static let quietFor: TimeInterval = 5 * 60

    init(screenshot: Data?) { self.screenshot = screenshot; remark() }

    private func remark() {
        guard let screenshot else { return }
        let r = Marker.mark(screenshot, frame: element?.frame)
        marked = r?.full; closeUp = r?.closeUp
    }

    var ready: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 }

    func send() {
        guard ready, !sending else { return }
        sending = true; error = nil
        Sender.send(description: text.trimmingCharacters(in: .whitespacesAndNewlines), severity: nil, element: element, screenshot: marked ?? screenshot) { [weak self] r in
            guard let self else { return }
            self.sending = false
            switch r {
            case .success(let s): self.finish(s)
            case .failure(let e): self.error = e.localizedDescription
            }
        }
    }

    func finish(_ s: Ouch.SentReport, now: Date = Date()) {
        let quiet = Self.lastSent.map { now.timeIntervalSince($0) < Self.quietFor } ?? false
        Self.lastSent = now
        if quiet, let onSentQuietly { onSentQuietly(s); return }
        sent = s; step = .sent
    }

    /// What happens next, in one line. Only people we can write to are told they'll hear back.
    static var afterwards: String { Ouch.reporter["email"]?.isEmpty == false ? "You’ll hear when it’s fixed." : "It’s on the list." }
}

struct ReportView: View {
    @ObservedObject var model: ReportModel
    @Environment(\.colorScheme) private var scheme
    @FocusState private var typing: Bool

    var body: some View {
        let c = Ink(scheme)
        Group {
            switch model.step {
            case .write: write(c)
            case .contents: ContentsView(model: model)
            case .sent: SentView(model: model)
            }
        }
        .foregroundColor(c.text)
        .accentColor(c.link)
    }

    private func write(_ c: Ink) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Wordmark(size: 25); Spacer(); CloseButton { model.onClose?() } }
            Text(Ouch.branded ? "Where does it hurt?" : "What went wrong?").font(Face.display(35)).kerning(-0.85).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 15).accessibilityAddTraits(.isHeader)
            evidence(c).padding(.top, 16)
            field(c).padding(.top, 12)
            HStack(spacing: 4) {
                Text(model.screenshot == nil ? "With the logs." : "With the screenshot and the logs.").foregroundColor(c.quiet)
                Button("See what’s sent") { typing = false; model.step = .contents }.buttonStyle(.plain).foregroundColor(c.link).font(Face.semibold(14, .footnote))
            }
            .font(Face.regular(14, .footnote)).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 14)
            if let e = model.error { Text(e).font(Face.medium(14, .footnote)).foregroundColor(c.bad).fixedSize(horizontal: false, vertical: true).padding(.top, 8) }
            Button(action: model.send) {
                HStack(spacing: 9) { if model.sending { ProgressView().tint(.white).controlSize(.small) }; Text(model.sending ? "Sending" : model.error == nil ? "Send it" : "Try again") }
            }
            .buttonStyle(BlackButton(height: 54, on: model.ready)).disabled(model.sending || !model.ready).padding(.top, 13)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 14)
        .background(Corner().ignoresSafeArea())
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { typing = true } }
    }

    #if os(macOS)
    private static let top: CGFloat = 14, inset: CGFloat = 0
    #else
    private static let top: CGFloat = 7, inset: CGFloat = 8 // UITextView's own
    #endif

    private func evidence(_ c: Ink) -> some View {
        HStack(spacing: 13) {
            if let i = model.closeUp {
                Image(decorative: i, scale: 1).resizable().aspectRatio(contentMode: .fill).frame(width: 62, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(c.line, lineWidth: 1))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.element?.label ?? (model.element == nil ? "The whole screen" : "This spot")).font(Face.semibold(17, .body)).lineLimit(1)
                Text(place).font(Face.regular(14.5, .footnote)).foregroundColor(c.quiet).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button(model.element == nil ? "Point at it" : "Change") { model.onPick?() }.buttonStyle(WhiteButton(height: 38, radius: 13, size: 15, wide: false))
        }
        .padding(9).padding(.leading, model.closeUp == nil ? 7 : 0).frame(minHeight: 80)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.well))
        .accessibilityElement(children: .contain)
    }

    private var place: String {
        if let s = Ouch.screenName ?? Presenter.screenTitle(), !s.isEmpty, s != Device.appName { return "On \(s)" }
        return "In \(Device.appName)"
    }

    private func field(_ c: Ink) -> some View {
        ZStack(alignment: .topLeading) {
            Editor(text: $model.text).focused($typing).font(Face.regular(18, .body)).padding(.horizontal, 11).padding(.top, Self.top).padding(.bottom, 7)
                .accessibilityLabel("What happened?")
            if model.text.isEmpty {
                Text("Say it in your own words").font(Face.regular(18, .body)).foregroundColor(c.quiet).padding(.horizontal, 16).padding(.top, Self.top + Self.inset).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 96, maxHeight: 96)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(c.field))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(typing ? c.ring : c.line, lineWidth: typing ? 2 : 1))
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(c.ring.opacity(typing ? 0.16 : 0)).padding(-4))
    }
}

/// A plain text editor without the system's own background, where the system lets us remove it.
private struct Editor: View {
    @Binding var text: String
    var body: some View {
        if #available(iOS 16, macOS 13, *) { TextEditor(text: $text).scrollContentBackground(.hidden) } else { TextEditor(text: $text) }
    }
}

/// Everything the report carries, in words anyone can follow.
struct ContentsView: View {
    @ObservedObject var model: ReportModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let c = Ink(scheme), calls = Array(NetworkCapture.calls.all().suffix(60)), logs = Array(LogCapture.shared.lines.all().suffix(60))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { model.step = .write } label: { Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36).background(Circle().fill(c.well)) }
                    .buttonStyle(.plain).accessibilityLabel("Back")
                Text("What’s sent").font(Face.display(26)).kerning(-0.6).accessibilityAddTraits(.isHeader)
                Spacer()
            }
            .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let d = model.marked ?? model.screenshot, let i = Marker.decode(d) {
                        part("The screenshot", "Passwords and private parts are blacked out.", c) {
                            Image(decorative: i, scale: 1).resizable().frame(width: shown(i).width, height: shown(i).height)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(c.line, lineWidth: 1))
                        }
                    }
                    part("This device", nil, c) { Text([Device.model, Device.os, Device.appVersion.map { "\(Device.appName) \($0)" + (Device.build.map { " (\($0))" } ?? "") }].compactMap { $0 }.joined(separator: ", ")).font(Face.regular(15, .subheadline)) }
                    if !calls.isEmpty { part("The last \(calls.count == 1 ? "request" : "\(calls.count) requests")", "The address, the result and how long it took. Never what was in it.", c) { lines(calls.reversed().map { "\($0.method) \($0.url)  \($0.status == 0 ? "failed" : "\($0.status)")" }, c) } }
                    if !logs.isEmpty { part("The last \(logs.count == 1 ? "log line" : "\(logs.count) log lines")", "What the app printed.", c) { lines(logs.reversed().map(\.message), c) } }
                }
                .padding(.horizontal, 20).padding(.bottom, 28).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Corner().ignoresSafeArea())
    }

    private func part<V: View>(_ title: String, _ note: String?, _ c: Ink, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(Face.semibold(17, .headline)).accessibilityAddTraits(.isHeader)
            if let note { Text(note).font(Face.regular(14.5, .footnote)).foregroundColor(c.quiet).fixedSize(horizontal: false, vertical: true) }
            content().padding(.top, 7)
        }
    }
    private func shown(_ i: CGImage) -> CGSize {
        let r = CGFloat(i.width) / CGFloat(i.height), w = min(330, 300 * r)
        return CGSize(width: w, height: w / r)
    }
    private func lines(_ l: [String], _ c: Ink) -> some View {
        VStack(alignment: .leading, spacing: 6) { ForEach(Array(l.enumerated()), id: \.offset) { Text($0.element).font(.system(size: 12, design: .monospaced)).lineLimit(2).truncationMode(.middle) } }
            .padding(13).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(c.well))
    }
}

/// The ending: he felt that one.
struct SentView: View {
    @ObservedObject var model: ReportModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var here = false

    var body: some View {
        let c = Ink(scheme)
        ZStack(alignment: .topLeading) {
            GeometryReader { g in
                Silk().frame(width: g.size.width, height: g.size.height)
                if Ouch.branded { Art.image(.philosopher).resizable().aspectRatio(contentMode: .fit).frame(width: 372)
                    .position(x: g.size.width - 108 + (here || still ? 0 : 46), y: 28 + 232).opacity(here || still ? 1 : 0).accessibilityHidden(true) }
                LinearGradient(stops: [.init(color: c.sheet.opacity(0), location: 0), .init(color: c.sheet.opacity(0.9), location: 0.24), .init(color: c.sheet, location: 0.36)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 190).frame(maxHeight: .infinity, alignment: .bottom)
            }
            .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Wordmark(size: 25)
                Text("Noted.").font(Face.display(50)).kerning(-1.25).padding(.top, 22).accessibilityAddTraits(.isHeader)
                if Ouch.branded { Text("He felt\nthat one.").font(Face.serif(24)).lineSpacing(-2).padding(.top, 6) }
                Spacer(minLength: 0)
                (Text((model.sent?.ref ?? "") + ".").font(Face.semibold(16.5, .body)) + Text(" " + ReportModel.afterwards).font(Face.regular(16.5, .body))).padding(.bottom, 14)
                HStack(spacing: 10) {
                    Button("Report another") { model.onAnother?() }.buttonStyle(WhiteButton(height: 54, radius: 18, size: 17, wide: true))
                    Button("Done") { model.onClose?() }.buttonStyle(BlackButton(height: 54, on: true, size: 17)).keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 16)
        }
        .background(c.sheet.ignoresSafeArea())
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.08)) { here = true } }
    }
}

/// The short ending, for a second report a few minutes after the first.
struct NotedBanner: View {
    let ref: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let c = Ink(scheme)
        VStack(alignment: .leading, spacing: 5) {
            Text("Noted.").font(Face.display(27)).kerning(-0.65)
            (Text(ref + ".").font(Face.semibold(15, .subheadline)) + Text(" " + ReportModel.afterwards).font(Face.regular(15, .subheadline))).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 19).padding(.trailing, Ouch.branded ? 118 : 19).padding(.vertical, 17).frame(maxWidth: 420, alignment: .leading)
        .foregroundColor(c.text)
        .background(ZStack(alignment: .topTrailing) {
            c.sheet
            Silk()
            if Ouch.branded { Color.clear.overlay(Art.image(.philosopher).resizable().frame(width: 158, height: 197.5).offset(x: 40, y: -5), alignment: .topTrailing) }
        })
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color(red: 0.08, green: 0.09, blue: 0.24).opacity(0.26), radius: 20, y: 12)
        .accessibilityElement(children: .combine)
        .ignoresSafeArea()
    }
}

/// While someone points at what's wrong.
struct PickCard: View {
    var atTop: Bool
    let whole: () -> Void, move: () -> Void, cancel: () -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let c = Ink(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(Ouch.branded ? "Tap what hurts." : "Tap what’s wrong.").font(Face.display(25)).kerning(-0.6).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: move) { Image(systemName: atTop ? "arrow.down" : "arrow.up").font(.system(size: 13, weight: .bold)).frame(width: 36, height: 36).background(Circle().fill(c.well)) }
                    .buttonStyle(.plain).accessibilityLabel(atTop ? "Move this to the bottom" : "Move this to the top")
                CloseButton(action: cancel)
            }
            Text("We’ll circle it for whoever fixes it.").font(Face.regular(15.5, .subheadline)).foregroundColor(c.quiet).padding(.top, 5).padding(.bottom, 14)
            Button("It’s the whole screen", action: whole).buttonStyle(WhiteButton(height: 48, radius: 16, size: 16, wide: true))
        }
        .padding(18).foregroundColor(c.text)
        .background(Corner().clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
        .frame(maxWidth: 420).padding(.horizontal, 16)
    }
}
