import SwiftUI

#if os(iOS)
import UIKit
private struct PrivateMarker: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        v.ouchPrivate = true
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
#elseif os(macOS)
import AppKit
private final class PrivateNSView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
private struct PrivateMarker: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = PrivateNSView()
        v.ouchPrivate = true
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif

public extension View {
    /// Blacks this view out in report screenshots, for example a message body or an account number.
    /// Secure fields are always hidden; use this for anything else private.
    func ouchPrivate(_ isPrivate: Bool = true) -> some View {
        overlay(Group { if isPrivate { PrivateMarker().allowsHitTesting(false).accessibilityHidden(true) } })
    }
}

/// Shows whether Ouch is running and why, for a test-build Settings or About screen.
///
/// ```swift
/// Section("About") { OuchStatus() }
/// ```
public struct OuchStatus: View {
    @State private var running = Ouch.isRunning
    @State private var status = Ouch.status
    @State private var update = Ouch.updateAvailable

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Ouch")
                Spacer()
                Text(running ? "On" : "Off").foregroundColor(running ? .green : .secondary)
            }
            Text(status).font(.caption).foregroundColor(.secondary)
            if let update {
                Text("Update available: Ouch \(update)").font(.caption).foregroundColor(.orange)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: Ouch.statusDidChange).receive(on: RunLoop.main)) { _ in
            running = Ouch.isRunning
            status = Ouch.status
            update = Ouch.updateAvailable
        }
    }
}
